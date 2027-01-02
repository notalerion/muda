#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <linux/input.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/prctl.h>
#include <sys/statvfs.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <systemd/sd-bus.h>
#include <time.h>
#include <unistd.h>

static volatile sig_atomic_t g_a_stop = 0;

static void on_a_stop(int sig) {
    (void)sig;
    g_a_stop = 1;
}

static void install_stop_handlers(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = on_a_stop;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGHUP, &sa, NULL);
    signal(SIGPIPE, SIG_IGN);
}

static int64_t a_mono_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static double a_mono_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static double a_real_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static int a_read_file(const char *path, char *buf, size_t cap) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        if (cap > 0)
            buf[0] = '\0';
        return -1;
    }
    ssize_t n = read(fd, buf, cap - 1);
    close(fd);
    if (n < 0) {
        if (cap > 0)
            buf[0] = '\0';
        return -1;
    }
    buf[n] = '\0';
    return (int)n;
}

static int capture_argv(char *const argv[], uint8_t *out_ptr, size_t out_cap, int timeout_ms) {
    if (out_cap == 0)
        return -1;
    out_ptr[0] = '\0';
    int pfd[2];
    if (pipe2(pfd, O_CLOEXEC | O_NONBLOCK) != 0)
        return -1;
    pid_t pid = fork();
    if (pid < 0) {
        close(pfd[0]);
        close(pfd[1]);
        return -1;
    }
    if (pid == 0) {
        close(pfd[0]);
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            dup2(devnull, STDERR_FILENO);
            if (devnull > 2)
                close(devnull);
        }
        int flags = fcntl(pfd[1], F_GETFL);
        if (flags >= 0)
            (void)fcntl(pfd[1], F_SETFL, flags & ~O_NONBLOCK);
        dup2(pfd[1], STDOUT_FILENO);
        if (pfd[1] > 2)
            close(pfd[1]);
        execvp(argv[0], argv);
        _exit(127);
    }
    close(pfd[1]);

    size_t pos = 0;
    int64_t deadline = a_mono_ms() + timeout_ms;
    while (pos + 1 < out_cap) {
        int rem = (int)(deadline - a_mono_ms());
        if (rem <= 0) {
            kill(pid, SIGKILL);
            break;
        }
        struct pollfd fds = { .fd = pfd[0], .events = POLLIN | POLLHUP, .revents = 0 };
        int rc = poll(&fds, 1, rem);
        if (rc < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (rc == 0) {
            kill(pid, SIGKILL);
            break;
        }
        ssize_t n = read(pfd[0], out_ptr + pos, out_cap - 1 - pos);
        if (n > 0) {
            pos += (size_t)n;
        } else if (n == 0 || (errno != EAGAIN && errno != EINTR)) {
            break;
        }
    }
    out_ptr[pos] = '\0';
    close(pfd[0]);
    int status = 0;
    (void)waitpid(pid, &status, 0);
    return (int)pos;
}

int muda_sys_journal_net(int64_t since_sec, uint8_t *out_ptr, size_t out_cap) {
    char since_arg[48];
    snprintf(since_arg, sizeof(since_arg), "@%lld", (long long)since_sec);
    char *const argv[] = {
        "journalctl", "-q", "-o", "cat", "--no-pager",
        "--since", since_arg,
        "-u", "NetworkManager", "-u", "wpa_supplicant", "-u", "iwd",
        NULL
    };
    return capture_argv(argv, out_ptr, out_cap, 5000);
}

int muda_sys_no_country(void) {
    uint8_t buf[8192];
    char *const argv[] = { "iw", "reg", "get", NULL };
    int n = capture_argv(argv, buf, sizeof(buf), 4000);
    if (n <= 0)
        return 0;
    int has_00 = 0, has_real = 0;
    const char *p = (const char *)buf;
    while (*p) {
        if (strncmp(p, "country 00", 10) == 0) {
            has_00 = 1;
        } else if (strncmp(p, "country ", 8) == 0 &&
                   p[8] >= 'A' && p[8] <= 'Z' && p[9] >= 'A' && p[9] <= 'Z') {
            has_real = 1;
        }
        const char *nl = strchr(p, '\n');
        if (!nl)
            break;
        p = nl + 1;
    }
    return (has_00 && !has_real) ? 1 : 0;
}

static int match_mangohud_log(const char *name, int *is_summary) {
    *is_summary = 0;
    size_t len = strlen(name);
    if (len < 24 || strcmp(name + len - 4, ".csv") != 0)
        return 0;
    size_t end = len - 4;
    if (end >= 8 && strncmp(name + end - 8, "_summary", 8) == 0) {
        *is_summary = 1;
        end -= 8;
    }
    if (end < 20)
        return 0;
    const char *ts = name + end - 20;
    static const char pat[20] = "_dddd-dd-dd_dd-dd-dd";
    for (int i = 0; i < 20; i++) {
        if (pat[i] == 'd') {
            if (!isdigit((unsigned char)ts[i]))
                return 0;
        } else if (ts[i] != pat[i]) {
            return 0;
        }
    }
    return 1;
}

static int open_place_nofollow(const char *base, const char *s1, const char *s2, const char *s3) {
    int fd = open(base, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fd < 0)
        return -1;
    const char *subs[3] = { s1, s2, s3 };
    for (int i = 0; i < 3 && subs[i] != NULL; i++) {
        int next = openat(fd, subs[i], O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        close(fd);
        if (next < 0)
            return -1;
        fd = next;
    }
    return fd;
}

static void unlink_logs_in_fd(int dfd) {
    int dup_fd = dup(dfd);
    if (dup_fd < 0)
        return;
    DIR *dir = fdopendir(dup_fd);
    if (!dir) {
        close(dup_fd);
        return;
    }
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        int sum = 0;
        if (match_mangohud_log(ent->d_name, &sum))
            (void)unlinkat(dfd, ent->d_name, 0);
    }
    closedir(dir);
}

static void scan_newest_in_fd(int dfd, double *best_mt, int *best_dfd, char *best_name, size_t name_cap) {
    int dup_fd = dup(dfd);
    if (dup_fd < 0)
        return;
    DIR *dir = fdopendir(dup_fd);
    if (!dir) {
        close(dup_fd);
        return;
    }
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        int is_sum = 0;
        if (!match_mangohud_log(ent->d_name, &is_sum) || is_sum)
            continue;
        struct stat st;
        if (fstatat(dfd, ent->d_name, &st, AT_SYMLINK_NOFOLLOW) != 0 || !S_ISREG(st.st_mode))
            continue;
        double mt = (double)st.st_mtim.tv_sec + (double)st.st_mtim.tv_nsec * 1e-9;
        if (mt > *best_mt) {
            *best_mt = mt;
            if (*best_dfd >= 0)
                close(*best_dfd);
            *best_dfd = dup(dfd);
            snprintf(best_name, name_cap, "%s", ent->d_name);
        }
    }
    closedir(dir);
}

static int compute_last_second_fps(const char *buf, size_t len) {
    const char *first_nl = memchr(buf, '\n', len);
    if (!first_nl)
        return -1;
    size_t floor_idx = (size_t)(first_nl - buf) + 1;
    if (floor_idx >= len)
        return -1;

    double spent = 0.0;
    int frames = 0;
    size_t end = len;
    while (end > floor_idx && (buf[end - 1] == '\n' || buf[end - 1] == '\r'))
        end--;

    while (end > floor_idx) {
        size_t ls = end;
        while (ls > floor_idx && buf[ls - 1] != '\n')
            ls--;
        const char *line = buf + ls;
        size_t lenu = end - ls;
        const char *comma = memchr(line, ',', lenu);
        if (!comma)
            break;
        const char *col2 = comma + 1;
        char tmp[64];
        size_t rem = (size_t)((line + lenu) - col2);
        const char *comma2 = memchr(col2, ',', rem);
        size_t clen = comma2 ? (size_t)(comma2 - col2) : rem;
        if (clen == 0 || clen >= sizeof(tmp))
            break;
        memcpy(tmp, col2, clen);
        tmp[clen] = '\0';
        char *ep = NULL;
        double took = strtod(tmp, &ep);
        if (ep == tmp || !(took >= 0.01 && took <= 60000.0))
            break;
        spent += took;
        frames++;
        if (spent >= 1000.0)
            break;
        end = ls;
        while (end > floor_idx && (buf[end - 1] == '\n' || buf[end - 1] == '\r'))
            end--;
    }
    return (frames > 0 && spent > 0.0) ? (int)llround(1000.0 * (double)frames / spent) : -1;
}

static void build_fps_roots(char *frames_dir, size_t fcap, char *sandboxes_dir, size_t scap, int *use_sandboxes) {
    const char *home = getenv("HOME");
    if (!home)
        home = "";
    const char *xdg_cache = getenv("XDG_CACHE_HOME");
    if (xdg_cache && *xdg_cache)
        snprintf(frames_dir, fcap, "%s/muda/frames", xdg_cache);
    else
        snprintf(frames_dir, fcap, "%s/.cache/muda/frames", home);

    const char *xdg_state = getenv("XDG_STATE_HOME");
    char def_state[PATH_MAX];
    snprintf(def_state, sizeof(def_state), "%s/.local/state", home);
    int on_trial = (xdg_state && *xdg_state && strcmp(xdg_state, def_state) != 0) ? 1 : 0;
    snprintf(sandboxes_dir, scap, "%s/.var/app", home);
    struct stat st;
    *use_sandboxes = (!on_trial && stat(sandboxes_dir, &st) == 0 && S_ISDIR(st.st_mode)) ? 1 : 0;
}

static void forget_all_frames(const char *frames_dir, const char *sandboxes_dir, int use_sandboxes) {
    int fd = open_place_nofollow(frames_dir, NULL, NULL, NULL);
    if (fd >= 0) {
        unlink_logs_in_fd(fd);
        close(fd);
    }
    if (!use_sandboxes)
        return;
    DIR *sdir = opendir(sandboxes_dir);
    if (!sdir)
        return;
    struct dirent *ent;
    while ((ent = readdir(sdir)) != NULL) {
        if (ent->d_name[0] == '.')
            continue;
        int sfd = open_place_nofollow(sandboxes_dir, ent->d_name, "cache", "muda-frames");
        if (sfd >= 0) {
            unlink_logs_in_fd(sfd);
            close(sfd);
        }
    }
    closedir(sdir);
}

static int sample_fps_now(const char *frames_dir, const char *sandboxes_dir, int use_sandboxes, char *io_buf, size_t io_cap) {
    double best_mt = 0.0;
    int best_dfd = -1;
    char best_name[256] = "";

    int fd = open_place_nofollow(frames_dir, NULL, NULL, NULL);
    if (fd >= 0) {
        scan_newest_in_fd(fd, &best_mt, &best_dfd, best_name, sizeof(best_name));
        close(fd);
    }
    if (use_sandboxes) {
        DIR *sdir = opendir(sandboxes_dir);
        if (sdir) {
            struct dirent *ent;
            while ((ent = readdir(sdir)) != NULL) {
                if (ent->d_name[0] == '.')
                    continue;
                int sfd = open_place_nofollow(sandboxes_dir, ent->d_name, "cache", "muda-frames");
                if (sfd >= 0) {
                    scan_newest_in_fd(sfd, &best_mt, &best_dfd, best_name, sizeof(best_name));
                    close(sfd);
                }
            }
            closedir(sdir);
        }
    }

    if (best_dfd < 0 || a_real_sec() - best_mt >= 2.0) {
        if (best_dfd >= 0)
            close(best_dfd);
        return -1;
    }

    int lfd = openat(best_dfd, best_name, O_RDWR | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    close(best_dfd);
    if (lfd < 0)
        return -1;
    struct stat st;
    if (fstat(lfd, &st) != 0 || !S_ISREG(st.st_mode)) {
        close(lfd);
        return -1;
    }
    off_t size = st.st_size;
    off_t off = size > (off_t)io_cap ? size - (off_t)io_cap : 0;
    ssize_t rn = pread(lfd, io_buf, io_cap, off);
    int fps = rn > 0 ? compute_last_second_fps(io_buf, (size_t)rn) : -1;
    if (size > (2 << 20))
        (void)ftruncate(lfd, 0);
    close(lfd);
    return fps;
}

int muda_sys_fps_watch(void) {
    g_a_stop = 0;
    install_stop_handlers();

    char frames_dir[PATH_MAX], sandboxes_dir[PATH_MAX];
    int use_sandboxes = 0;
    build_fps_roots(frames_dir, sizeof(frames_dir), sandboxes_dir, sizeof(sandboxes_dir), &use_sandboxes);
    forget_all_frames(frames_dir, sandboxes_dir, use_sandboxes);

    char *io_buf = malloc(200000);
    if (!io_buf)
        return 1;

    while (!g_a_stop) {
        struct pollfd dummy;
        memset(&dummy, 0, sizeof(dummy));
        if (poll(NULL, 0, 1000) < 0 && errno == EINTR && g_a_stop)
            break;
        if (g_a_stop)
            break;
        int fps = sample_fps_now(frames_dir, sandboxes_dir, use_sandboxes, io_buf, 200000);
        if (fprintf(stdout, "{\"fps\": %d}\n", fps) < 0 || fflush(stdout) != 0)
            break;
    }

    free(io_buf);
    return 0;
}

int muda_sys_boot_try_lock(const uint8_t *path_p, size_t path_n) {
    char path[PATH_MAX];
    if (path_n == 0 || path_n >= sizeof(path))
        return -1;
    memcpy(path, path_p, path_n);
    path[path_n] = '\0';
    int fd = open(path, O_WRONLY | O_CREAT | O_CLOEXEC, 0600);
    if (fd < 0)
        return -1;
    if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

void muda_sys_boot_unlock(int fd) {
    if (fd >= 0)
        close(fd);
}

int muda_sys_boot_stamps(uint8_t *out_ptr, size_t out_cap) {
    sd_bus *bus = NULL;
    if (sd_bus_open_system(&bus) < 0 || !bus)
        return -1;

    static const char *const props[4] = {
        "FirmwareTimestampMonotonic",
        "LoaderTimestampMonotonic",
        "InitRDTimestampMonotonic",
        "UserspaceTimestampMonotonic"
    };
    double vals[4] = { 0.0, 0.0, 0.0, 0.0 };
    for (int i = 0; i < 4; i++) {
        uint64_t usec = 0;
        sd_bus_error err = SD_BUS_ERROR_NULL;
        int r = sd_bus_get_property_trivial(
            bus,
            "org.freedesktop.systemd1",
            "/org/freedesktop/systemd1",
            "org.freedesktop.systemd1.Manager",
            props[i],
            &err,
            't',
            &usec);
        sd_bus_error_free(&err);
        if (r < 0) {
            sd_bus_unref(bus);
            return -1;
        }
        vals[i] = (double)usec * 1e-6;
    }

    double session_sec = 0.0;
    char user_path[128];
    snprintf(user_path, sizeof(user_path), "/org/freedesktop/login1/user/_%u", (unsigned)getuid());
    sd_bus_message *reply = NULL;
    sd_bus_error err = SD_BUS_ERROR_NULL;
    if (sd_bus_get_property(
            bus,
            "org.freedesktop.login1",
            user_path,
            "org.freedesktop.login1.User",
            "Display",
            &err,
            &reply,
            "(so)") >= 0 && reply) {
        const char *sid = NULL;
        const char *spath = NULL;
        if (sd_bus_message_read(reply, "(so)", &sid, &spath) >= 0 && spath && *spath && strcmp(spath, "/") != 0) {
            uint64_t susec = 0;
            sd_bus_error serr = SD_BUS_ERROR_NULL;
            if (sd_bus_get_property_trivial(
                    bus,
                    "org.freedesktop.login1",
                    spath,
                    "org.freedesktop.login1.Session",
                    "TimestampMonotonic",
                    &serr,
                    't',
                    &susec) >= 0) {
                session_sec = (double)susec * 1e-6;
            }
            sd_bus_error_free(&serr);
        }
    }
    sd_bus_error_free(&err);
    if (reply)
        sd_bus_message_unref(reply);
    sd_bus_unref(bus);

    double mono_now = a_mono_sec();
    double real_now = a_real_sec();
    double stood = 0.0;
    const char *rt = getenv("XDG_RUNTIME_DIR");
    char up_path[512];
    if (rt && *rt)
        snprintf(up_path, sizeof(up_path), "%s/muda-shell.up", rt);
    else
        snprintf(up_path, sizeof(up_path), "/run/user/%u/muda-shell.up", (unsigned)getuid());
    struct stat st;
    if (stat(up_path, &st) == 0) {
        double ctime_s = (double)st.st_ctim.tv_sec + (double)st.st_ctim.tv_nsec * 1e-9;
        stood = ctime_s - real_now + mono_now;
    }

    int encrypted = 0;
    DIR *bdir = opendir("/sys/class/block");
    if (bdir) {
        struct dirent *ent;
        char upath[320], ubuf[64];
        while ((ent = readdir(bdir)) != NULL) {
            if (strncmp(ent->d_name, "dm-", 3) != 0)
                continue;
            snprintf(upath, sizeof(upath), "/sys/class/block/%s/dm/uuid", ent->d_name);
            if (a_read_file(upath, ubuf, sizeof(ubuf)) > 0 && strncmp(ubuf, "CRYPT-", 6) == 0) {
                encrypted = 1;
                break;
            }
        }
        closedir(bdir);
    }

    int n = snprintf(
        (char *)out_ptr,
        out_cap,
        "{\"firmware\":%.6f,\"loader\":%.6f,\"initrd\":%.6f,\"userspace\":%.6f,"
        "\"session\":%.6f,\"mono_now\":%.6f,\"now_s\":%lld,\"stood\":%.6f,\"encrypted\":%s}",
        vals[0], vals[1], vals[2], vals[3],
        session_sec, mono_now, (long long)time(NULL), stood,
        encrypted ? "true" : "false");
    return (n > 0 && (size_t)n < out_cap) ? n : -1;
}

int muda_sys_boot_cmd(int which, uint8_t *out_ptr, size_t out_cap) {
    if (which == 0) {
        char *const argv[] = {
            "systemctl", "show", "*",
            "-p", "Id,Names,After,Description,Where,Type,InactiveExitTimestampMonotonic,ActiveEnterTimestampMonotonic,InactiveEnterTimestampMonotonic",
            NULL
        };
        return capture_argv(argv, out_ptr, out_cap, 15000);
    }
    if (which == 1) {
        char *const argv[] = {
            "systemctl", "--user", "show", "app-*@autostart.service", "app-*.scope",
            "-p", "Id,InvocationID,CPUUsageNSec,ControlGroup",
            NULL
        };
        return capture_argv(argv, out_ptr, out_cap, 10000);
    }
    if (which == 2) {
        char *const argv[] = {
            "journalctl", "--user", "-b", "-q", "--no-pager", "-o", "json",
            "MESSAGE_ID=ae8f7b866b0347b9af31fe1c80b127c0",
            NULL
        };
        return capture_argv(argv, out_ptr, out_cap, 10000);
    }
    return -1;
}

int muda_sys_cgroup_inv_id(const uint8_t *cg_p, size_t cg_n, uint8_t *out_ptr, size_t out_cap) {
    if (cg_n == 0 || cg_n >= 512 || out_cap < 40)
        return 0;
    char cg[512], ppath[640], pbuf[128];
    memcpy(cg, cg_p, cg_n);
    cg[cg_n] = '\0';
    snprintf(ppath, sizeof(ppath), "/sys/fs/cgroup%s/cgroup.procs", cg);
    if (a_read_file(ppath, pbuf, sizeof(pbuf)) <= 0)
        return 0;
    long pid = strtol(pbuf, NULL, 10);
    if (pid <= 1)
        return 0;
    char epath[128];
    snprintf(epath, sizeof(epath), "/proc/%ld/environ", pid);
    int fd = open(epath, O_RDONLY | O_CLOEXEC);
    if (fd < 0)
        return 0;
    char ebuf[16384];
    ssize_t en = read(fd, ebuf, sizeof(ebuf));
    close(fd);
    if (en <= 0)
        return 0;
    ssize_t i = 0;
    while (i < en) {
        const char *entry = ebuf + i;
        size_t rem = (size_t)(en - i);
        const char *nul = memchr(entry, '\0', rem);
        size_t elen = nul ? (size_t)(nul - entry) : rem;
        if (elen > 14 && strncmp(entry, "INVOCATION_ID=", 14) == 0) {
            size_t vlen = elen - 14;
            if (vlen + 1 < out_cap) {
                memcpy(out_ptr, entry + 14, vlen);
                out_ptr[vlen] = '\0';
                return (int)vlen;
            }
        }
        i += (ssize_t)elen + 1;
    }
    return 0;
}

static int g_key_fds[16];
static int g_nkey_fds = 0;
static char g_glow_inbuf[65536];
static size_t g_glow_inlen = 0;
static sd_bus *g_sys_bus = NULL;
static sd_bus *g_usr_bus = NULL;

void muda_sys_glow_init(void) {
    g_a_stop = 0;
    g_glow_inlen = 0;
    install_stop_handlers();
    int fl = fcntl(STDIN_FILENO, F_GETFL);
    if (fl >= 0)
        (void)fcntl(STDIN_FILENO, F_SETFL, fl | O_NONBLOCK);
}

int64_t muda_sys_glow_mono_ms(void) {
    return a_mono_ms();
}

int muda_sys_glow_temp(void) {
    DIR *dir = opendir("/sys/class/hwmon");
    if (!dir)
        return -1000;
    static const char *const chips[5] = { "k10temp", "zenpower", "coretemp", "cpu_thermal", "amdgpu" };
    int found[5] = { 0, 0, 0, 0, 0 };
    long deg[5] = { 0, 0, 0, 0, 0 };
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        if (ent->d_name[0] == '.')
            continue;
        char npath[300], chip[64];
        snprintf(npath, sizeof(npath), "/sys/class/hwmon/%s/name", ent->d_name);
        if (a_read_file(npath, chip, sizeof(chip)) <= 0)
            continue;
        size_t l = strlen(chip);
        while (l > 0 && (chip[l - 1] == '\n' || chip[l - 1] == '\r' || chip[l - 1] == ' '))
            chip[--l] = '\0';
        for (int c = 0; c < 5; c++) {
            if (!found[c] && strcmp(chip, chips[c]) == 0) {
                char tpath[300], tbuf[64];
                snprintf(tpath, sizeof(tpath), "/sys/class/hwmon/%s/temp1_input", ent->d_name);
                if (a_read_file(tpath, tbuf, sizeof(tbuf)) > 0) {
                    char *ep = NULL;
                    long m = strtol(tbuf, &ep, 10);
                    if (ep != tbuf) {
                        deg[c] = m >= 0 ? (m + 500) / 1000 : (m - 500) / 1000;
                        found[c] = 1;
                    }
                }
            }
        }
    }
    closedir(dir);
    for (int c = 0; c < 5; c++) {
        if (found[c])
            return (int)deg[c];
    }
    return -1000;
}

static void close_all_keys(void) {
    for (int i = 0; i < g_nkey_fds; i++)
        close(g_key_fds[i]);
    g_nkey_fds = 0;
}

int muda_sys_glow_set_keys(int enable, uint8_t *why_out, size_t why_cap) {
    if (why_cap > 0)
        why_out[0] = '\0';
    if (!enable) {
        close_all_keys();
        return 0;
    }
    if (g_nkey_fds > 0)
        return 0;

    const char *env_root = getenv("MUDA_DEVICES_ROOT");
    char root[512] = "";
    if (env_root && *env_root) {
        snprintf(root, sizeof(root), "%s", env_root);
        size_t rl = strlen(root);
        while (rl > 0 && root[rl - 1] == '/')
            root[--rl] = '\0';
    }

    char class_dir[640];
    snprintf(class_dir, sizeof(class_dir), "%s/sys/class/input", root);
    DIR *dir = opendir(class_dir);
    int saw_kbd = 0;
    if (dir) {
        struct dirent *ent;
        while ((ent = readdir(dir)) != NULL && g_nkey_fds < 16) {
            if (strncmp(ent->d_name, "event", 5) != 0)
                continue;
            char kpath[768], kbuf[512];
            snprintf(kpath, sizeof(kpath), "%s/%s/device/capabilities/key", class_dir, ent->d_name);
            if (a_read_file(kpath, kbuf, sizeof(kbuf)) <= 0)
                continue;
            size_t kl = strlen(kbuf);
            while (kl > 0 && (kbuf[kl - 1] == '\n' || kbuf[kl - 1] == '\r' || kbuf[kl - 1] == ' '))
                kbuf[--kl] = '\0';
            const char *last_sp = strrchr(kbuf, ' ');
            const char *word = last_sp ? last_sp + 1 : kbuf;
            unsigned long long low = strtoull(word, NULL, 16);
            if (((low >> 16) & 0x3FFULL) != 0x3FFULL)
                continue;
            saw_kbd = 1;
            char devpath[640];
            snprintf(devpath, sizeof(devpath), "%s/dev/input/%s", root, ent->d_name);
            int fd = open(devpath, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
            if (fd >= 0)
                g_key_fds[g_nkey_fds++] = fd;
        }
        closedir(dir);
    }

    if (g_nkey_fds > 0)
        return 0;
    const char *msg = saw_kbd
        ? "This user may not see that keys are pressed. Members of the group input may; programs of such a user can then read every key"
        : "No keyboard was found";
    int n = snprintf((char *)why_out, why_cap, "%s", msg);
    return (n > 0 && (size_t)n < why_cap) ? n : 0;
}

static int pop_glow_line(uint8_t *line_out, size_t line_cap, int *out_len) {
    char *nl = memchr(g_glow_inbuf, '\n', g_glow_inlen);
    if (!nl)
        return 0;
    size_t llen = (size_t)(nl - g_glow_inbuf);
    size_t copy_n = llen < line_cap - 1 ? llen : line_cap - 1;
    memcpy(line_out, g_glow_inbuf, copy_n);
    line_out[copy_n] = '\0';
    size_t rem = g_glow_inlen - (llen + 1);
    if (rem > 0)
        memmove(g_glow_inbuf, nl + 1, rem);
    g_glow_inlen = rem;
    *out_len = (int)copy_n;
    return 1;
}

int muda_sys_glow_wait(
    int wait_ms,
    uint8_t *line_out,
    size_t line_cap,
    int32_t *keys_out,
    size_t keys_cap,
    int32_t *out_len
) {
    *out_len = 0;
    if (g_a_stop)
        return -1;
    while (pop_glow_line(line_out, line_cap, out_len)) {
        if (*out_len > 0)
            return 1;
    }

    struct pollfd pfds[18];
    pfds[0].fd = STDIN_FILENO;
    pfds[0].events = POLLIN | POLLHUP;
    pfds[0].revents = 0;
    for (int i = 0; i < g_nkey_fds; i++) {
        pfds[i + 1].fd = g_key_fds[i];
        pfds[i + 1].events = POLLIN;
        pfds[i + 1].revents = 0;
    }

    int rc = poll(pfds, (nfds_t)(1 + g_nkey_fds), wait_ms);
    if (rc < 0) {
        if (errno == EINTR)
            return g_a_stop ? -1 : 0;
        return -1;
    }
    if (rc == 0)
        return 0;

    int32_t nkeys = 0;
    for (int i = 0; i < g_nkey_fds; ) {
        if (!pfds[i + 1].revents) {
            i++;
            continue;
        }
        struct input_event evs[64];
        ssize_t n = read(g_key_fds[i], evs, sizeof(evs));
        if (n < 0 && errno == EAGAIN) {
            i++;
            continue;
        }
        if (n <= 0) {
            close(g_key_fds[i]);
            g_key_fds[i] = g_key_fds[--g_nkey_fds];
            pfds[i + 1] = pfds[g_nkey_fds + 1];
            continue;
        }
        size_t count = (size_t)n / sizeof(struct input_event);
        for (size_t k = 0; k < count && (size_t)nkeys < keys_cap; k++) {
            if (evs[k].type == 1 && evs[k].value == 1)
                keys_out[nkeys++] = (int32_t)evs[k].code;
        }
        i++;
    }

    if (pfds[0].revents) {
        ssize_t n = read(STDIN_FILENO, g_glow_inbuf + g_glow_inlen, sizeof(g_glow_inbuf) - 1 - g_glow_inlen);
        if (n == 0 || (n < 0 && errno != EAGAIN && errno != EINTR))
            return -1;
        if (n > 0) {
            g_glow_inlen += (size_t)n;
            while (pop_glow_line(line_out, line_cap, out_len)) {
                if (*out_len > 0)
                    return 1;
            }
            if (g_glow_inlen >= sizeof(g_glow_inbuf) - 2)
                g_glow_inlen = 0;
        }
    }

    if (nkeys > 0) {
        *out_len = nkeys;
        return 2;
    }
    return 0;
}

int muda_sys_glow_write_file(
    const uint8_t *file_p, size_t file_n,
    const uint8_t *order_p, size_t order_n,
    int r, int g, int b,
    int use_hex,
    uint8_t *err_out, size_t err_cap
) {
    char fpath[PATH_MAX], opath[PATH_MAX];
    const char *env_root = getenv("MUDA_DEVICES_ROOT");
    char root[512] = "";
    if (env_root && *env_root) {
        snprintf(root, sizeof(root), "%s", env_root);
        size_t rl = strlen(root);
        while (rl > 0 && root[rl - 1] == '/')
            root[--rl] = '\0';
    }
    if (file_n == 0 || file_n + strlen(root) + 2 >= sizeof(fpath))
        return -1;
    memcpy(fpath, root, strlen(root));
    memcpy(fpath + strlen(root), file_p, file_n);
    fpath[strlen(root) + file_n] = '\0';

    char val[128];
    if (use_hex) {
        snprintf(val, sizeof(val), "%02x%02x%02x", r, g, b);
    } else if (order_n > 0 && order_n + strlen(root) + 2 < sizeof(opath)) {
        memcpy(opath, root, strlen(root));
        memcpy(opath + strlen(root), order_p, order_n);
        opath[strlen(root) + order_n] = '\0';
        char obuf[128];
        if (a_read_file(opath, obuf, sizeof(obuf)) > 0) {
            size_t pos = 0;
            char *save = NULL;
            for (char *tok = strtok_r(obuf, " \t\r\n", &save); tok != NULL; tok = strtok_r(NULL, " \t\r\n", &save)) {
                int v = strcmp(tok, "red") == 0 ? r : strcmp(tok, "green") == 0 ? g : strcmp(tok, "blue") == 0 ? b : 0;
                pos += (size_t)snprintf(val + pos, sizeof(val) - pos, "%s%d", pos > 0 ? " " : "", v);
            }
            if (pos == 0)
                snprintf(val, sizeof(val), "%d %d %d", r, g, b);
        } else {
            snprintf(val, sizeof(val), "%d %d %d", r, g, b);
        }
    } else {
        snprintf(val, sizeof(val), "%d %d %d", r, g, b);
    }

    int fd = open(fpath, O_WRONLY | O_TRUNC | O_CLOEXEC);
    if (fd < 0) {
        int en = snprintf((char *)err_out, err_cap, "%s: %s", fpath + strlen(root), strerror(errno));
        return en > 0 ? en : 1;
    }
    ssize_t wn = write(fd, val, strlen(val));
    int saved_err = errno;
    close(fd);
    if (wn < 0) {
        int en = snprintf((char *)err_out, err_cap, "%s: %s", fpath + strlen(root), strerror(saved_err));
        return en > 0 ? en : 1;
    }
    return 0;
}

static int resolve_dbus_wildcard(sd_bus *bus, const char *service, const char *pattern, char *out, size_t cap) {
    size_t plen = strlen(pattern);
    if (plen < 2 || strcmp(pattern + plen - 2, "/*") != 0) {
        snprintf(out, cap, "%s", pattern);
        return 1;
    }
    char parent[256];
    size_t base_len = plen - 2;
    if (base_len == 0)
        snprintf(parent, sizeof(parent), "/");
    else {
        if (base_len >= sizeof(parent))
            return 0;
        memcpy(parent, pattern, base_len);
        parent[base_len] = '\0';
    }
    sd_bus_error err = SD_BUS_ERROR_NULL;
    sd_bus_message *reply = NULL;
    int r = sd_bus_call_method(
        bus, service, parent,
        "org.freedesktop.DBus.Introspectable", "Introspect",
        &err, &reply, "");
    sd_bus_error_free(&err);
    if (r < 0 || !reply) {
        if (reply)
            sd_bus_message_unref(reply);
        return 0;
    }
    const char *xml = NULL;
    int ok = 0;
    if (sd_bus_message_read(reply, "s", &xml) >= 0 && xml) {
        const char *p = xml;
        char best_child[128] = "";
        while ((p = strstr(p, "<node name=\"")) != NULL) {
            p += 12;
            const char *q = strchr(p, '"');
            if (!q)
                break;
            size_t nlen = (size_t)(q - p);
            if (nlen > 0 && nlen < sizeof(best_child) && memchr(p, '/', nlen) == NULL) {
                char cand[128];
                memcpy(cand, p, nlen);
                cand[nlen] = '\0';
                if (best_child[0] == '\0' || strcmp(cand, best_child) < 0)
                    snprintf(best_child, sizeof(best_child), "%s", cand);
            }
            p = q + 1;
        }
        if (best_child[0] != '\0') {
            if (strcmp(parent, "/") == 0)
                snprintf(out, cap, "/%s", best_child);
            else
                snprintf(out, cap, "%s/%s", parent, best_child);
            ok = 1;
        }
    }
    sd_bus_message_unref(reply);
    return ok;
}

int muda_sys_glow_send_dbus(
    int is_session,
    const uint8_t *srv_p, size_t srv_n,
    const uint8_t *path_p, size_t path_n,
    const uint8_t *iface_p, size_t iface_n,
    const uint8_t *meth_p, size_t meth_n,
    const uint8_t *reports_p, size_t reports_n,
    int report_size,
    uint8_t *err_out, size_t err_cap
) {
    if (srv_n >= 128 || path_n >= 256 || iface_n >= 128 || meth_n >= 128 || report_size <= 0 || reports_n % (size_t)report_size != 0)
        return 1;
    char srv[128], raw_path[256], obj_path[320], iface[128], meth[128];
    memcpy(srv, srv_p, srv_n); srv[srv_n] = '\0';
    memcpy(raw_path, path_p, path_n); raw_path[path_n] = '\0';
    memcpy(iface, iface_p, iface_n); iface[iface_n] = '\0';
    memcpy(meth, meth_p, meth_n); meth[meth_n] = '\0';

    sd_bus **slot = is_session ? &g_usr_bus : &g_sys_bus;
    if (!*slot) {
        int r = is_session ? sd_bus_open_user(slot) : sd_bus_open_system(slot);
        if (r < 0 || !*slot) {
            int en = snprintf((char *)err_out, err_cap, "D-Bus unavailable");
            return en > 0 ? en : 1;
        }
    }

    if (!resolve_dbus_wildcard(*slot, srv, raw_path, obj_path, sizeof(obj_path))) {
        int en = snprintf((char *)err_out, err_cap, "%s has nothing at %s", srv, raw_path);
        return en > 0 ? en : 1;
    }

    sd_bus_message *m = NULL;
    if (sd_bus_message_new_method_call(*slot, &m, srv, obj_path, iface, meth) < 0 || !m)
        return 1;
    (void)sd_bus_message_set_auto_start(m, 0);
    (void)sd_bus_message_set_allow_interactive_authorization(m, 0);

    if (sd_bus_message_open_container(m, 'a', "ay") < 0) {
        sd_bus_message_unref(m);
        return 1;
    }
    size_t count = reports_n / (size_t)report_size;
    for (size_t i = 0; i < count; i++) {
        if (sd_bus_message_append_array(m, 'y', reports_p + i * (size_t)report_size, (size_t)report_size) < 0) {
            sd_bus_message_unref(m);
            return 1;
        }
    }
    if (sd_bus_message_close_container(m) < 0) {
        sd_bus_message_unref(m);
        return 1;
    }

    sd_bus_error err = SD_BUS_ERROR_NULL;
    int r = sd_bus_call(*slot, m, 2000000ULL, &err, NULL);
    sd_bus_message_unref(m);
    if (r < 0) {
        const char *emsg = err.message ? err.message : (err.name ? err.name : "D-Bus call failed");
        int en = snprintf((char *)err_out, err_cap, "%s", emsg);
        sd_bus_error_free(&err);
        return en > 0 ? en : 1;
    }
    sd_bus_error_free(&err);
    return 0;
}

void muda_sys_glow_cleanup(void) {
    close_all_keys();
    if (g_sys_bus) {
        sd_bus_unref(g_sys_bus);
        g_sys_bus = NULL;
    }
    if (g_usr_bus) {
        sd_bus_unref(g_usr_bus);
        g_usr_bus = NULL;
    }
}

int muda_sys_glow_handoff(
    const uint8_t *script_p, size_t script_n,
    const uint8_t *state_p, size_t state_n,
    const uint8_t *extra_p, size_t extra_n
) {
    char script[PATH_MAX];
    if (script_n == 0 || script_n >= sizeof(script))
        return 1;
    memcpy(script, script_p, script_n);
    script[script_n] = '\0';

    muda_sys_glow_cleanup();
    int fl = fcntl(STDIN_FILENO, F_GETFL);
    if (fl >= 0)
        (void)fcntl(STDIN_FILENO, F_SETFL, fl & ~O_NONBLOCK);

    int pipefd[2];
    if (pipe2(pipefd, O_CLOEXEC) != 0)
        return 1;
    pid_t pid = fork();
    if (pid == 0) {
        close(pipefd[0]);
        if (state_n > 0) {
            (void)write(pipefd[1], state_p, state_n);
            (void)write(pipefd[1], "\n", 1);
        }
        if (extra_n > 0) {
            (void)write(pipefd[1], extra_p, extra_n);
            (void)write(pipefd[1], "\n", 1);
        }
        if (g_glow_inlen > 0)
            (void)write(pipefd[1], g_glow_inbuf, g_glow_inlen);
        char buf[4096];
        ssize_t n;
        while ((n = read(STDIN_FILENO, buf, sizeof(buf))) > 0) {
            if (write(pipefd[1], buf, (size_t)n) <= 0)
                break;
        }
        close(pipefd[1]);
        _exit(0);
    }
    if (pid > 0) {
        dup2(pipefd[0], STDIN_FILENO);
        close(pipefd[0]);
        close(pipefd[1]);
        char *argv[] = { "python3", script, "glow", NULL };
        execvp("python3", argv);
    }
    return 1;
}

void muda_sys_glow_reset_light(
    const uint8_t *script_p, size_t script_n,
    const uint8_t *id_p, size_t id_n,
    const uint8_t *json_p, size_t json_n
) {
    char script[PATH_MAX], lid[128], jbuf[2048];
    if (script_n == 0 || script_n >= sizeof(script) || id_n == 0 || id_n >= sizeof(lid) || json_n == 0 || json_n >= sizeof(jbuf))
        return;
    memcpy(script, script_p, script_n); script[script_n] = '\0';
    memcpy(lid, id_p, id_n); lid[id_n] = '\0';
    memcpy(jbuf, json_p, json_n); jbuf[json_n] = '\0';

    uint8_t dummy[256];
    char *const argv[] = { "python3", script, "light", lid, jbuf, NULL };
    (void)capture_argv(argv, dummy, sizeof(dummy), 4000);
}

static void remove_still_dir(const char *dpath) {
    const char *base = strrchr(dpath, '/');
    base = base ? base + 1 : dpath;
    if (strncmp(base, "muda-still-", 11) != 0)
        return;
    DIR *dir = opendir(dpath);
    if (!dir)
        return;
    struct dirent *ent;
    char fpath[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0)
            continue;
        snprintf(fpath, sizeof(fpath), "%s/%s", dpath, ent->d_name);
        (void)unlink(fpath);
    }
    closedir(dir);
    (void)rmdir(dpath);
}

void muda_sys_snip_pdeathsig(void) {
    pid_t pp = getppid();
    (void)prctl(PR_SET_PDEATHSIG, SIGTERM, 0, 0, 0);
    if (getppid() != pp)
        _exit(0);
}

int muda_sys_snip_freeze(const uint8_t *names_p, size_t names_n, uint8_t *dir_out, size_t dir_cap) {
    const char *rt = getenv("XDG_RUNTIME_DIR");
    if (!rt || !*rt || dir_cap < 64)
        return -1;

    DIR *rdir = opendir(rt);
    if (rdir) {
        struct dirent *ent;
        char oldp[PATH_MAX];
        while ((ent = readdir(rdir)) != NULL) {
            if (strncmp(ent->d_name, "muda-still-", 11) == 0) {
                snprintf(oldp, sizeof(oldp), "%s/%s", rt, ent->d_name);
                remove_still_dir(oldp);
            }
        }
        closedir(rdir);
    }

    char tmpl[PATH_MAX];
    snprintf(tmpl, sizeof(tmpl), "%s/muda-still-XXXXXX", rt);
    if (!mkdtemp(tmpl))
        return -1;

    char nbuf[2048];
    if (names_n >= sizeof(nbuf)) {
        remove_still_dir(tmpl);
        return -1;
    }
    memcpy(nbuf, names_p, names_n);
    nbuf[names_n] = '\0';

    pid_t pids[32];
    int npids = 0;
    char *save = NULL;
    for (char *tok = strtok_r(nbuf, "\x1f", &save); tok != NULL && npids < 32; tok = strtok_r(NULL, "\x1f", &save)) {
        char out_ppm[PATH_MAX];
        snprintf(out_ppm, sizeof(out_ppm), "%s/%d.ppm", tmpl, npids);
        pid_t pid = fork();
        if (pid < 0) {
            for (int k = 0; k < npids; k++)
                (void)waitpid(pids[k], NULL, 0);
            remove_still_dir(tmpl);
            return -1;
        }
        if (pid == 0) {
            char *argv[] = { "grim", "-t", "ppm", "-o", tok, out_ppm, NULL };
            execvp("grim", argv);
            _exit(127);
        }
        pids[npids++] = pid;
    }

    int failed = (npids == 0) ? 1 : 0;
    for (int k = 0; k < npids; k++) {
        int st = 0;
        if (waitpid(pids[k], &st, 0) < 0 || !WIFEXITED(st) || WEXITSTATUS(st) != 0)
            failed = 1;
    }
    if (failed) {
        remove_still_dir(tmpl);
        return -1;
    }
    int n = snprintf((char *)dir_out, dir_cap, "%s", tmpl);
    return (n > 0 && (size_t)n < dir_cap) ? n : -1;
}

void muda_sys_snip_thaw(const uint8_t *dirs_p, size_t dirs_n) {
    char dbuf[4096];
    if (dirs_n == 0 || dirs_n >= sizeof(dbuf))
        return;
    memcpy(dbuf, dirs_p, dirs_n);
    dbuf[dirs_n] = '\0';
    char *save = NULL;
    for (char *tok = strtok_r(dbuf, "\x1f", &save); tok != NULL; tok = strtok_r(NULL, "\x1f", &save))
        remove_still_dir(tok);
}

int muda_sys_snip_grim_area(const uint8_t *area_p, size_t area_n, uint8_t *out_ptr, size_t out_cap) {
    char area[128];
    if (area_n == 0 || area_n >= sizeof(area))
        return -1;
    memcpy(area, area_p, area_n);
    area[area_n] = '\0';
    char *const argv[] = { "grim", "-g", area, "-", NULL };
    return capture_argv(argv, out_ptr, out_cap, 10000);
}

void muda_sys_snip_open(const uint8_t *file_p, size_t file_n, const uint8_t *run_app_p, size_t run_app_n) {
    char file[PATH_MAX], run_app[PATH_MAX];
    if (file_n == 0 || file_n >= sizeof(file) || run_app_n >= sizeof(run_app))
        return;
    memcpy(file, file_p, file_n); file[file_n] = '\0';
    memcpy(run_app, run_app_p, run_app_n); run_app[run_app_n] = '\0';

    pid_t pid = fork();
    if (pid != 0)
        return;
    (void)setsid();
    int devnull = open("/dev/null", O_RDWR);
    if (devnull >= 0) {
        dup2(devnull, STDIN_FILENO);
        dup2(devnull, STDOUT_FILENO);
        dup2(devnull, STDERR_FILENO);
        if (devnull > 2)
            close(devnull);
    }
    int has_satty = (access("/usr/bin/satty", X_OK) == 0 || access("/usr/local/bin/satty", X_OK) == 0);
    if (run_app[0] != '\0' && access(run_app, F_OK) == 0) {
        if (has_satty) {
            char *argv[] = { "bash", run_app, "satty", "--filename", file, NULL };
            execvp("bash", argv);
        } else {
            char *argv[] = { "bash", run_app, "xdg-open", file, NULL };
            execvp("bash", argv);
        }
    } else if (has_satty) {
        char *argv[] = { "satty", "--filename", file, NULL };
        execvp("satty", argv);
    } else {
        char *argv[] = { "xdg-open", file, NULL };
        execvp("xdg-open", argv);
    }
    _exit(127);
}

static int mkdir_p(const char *dir) {
    char tmp[PATH_MAX];
    size_t len = strlen(dir);
    if (len == 0 || len >= sizeof(tmp))
        return -1;
    memcpy(tmp, dir, len + 1);
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            (void)mkdir(tmp, 0755);
            *p = '/';
        }
    }
    return (mkdir(tmp, 0755) == 0 || errno == EEXIST) ? 0 : -1;
}

static int dir_can_fit(const char *folder, size_t bytes) {
    char probe[PATH_MAX];
    snprintf(probe, sizeof(probe), "%s/.muda-snip-XXXXXX", folder);
    int fd = mkstemp(probe);
    if (fd < 0)
        return 0;
    close(fd);
    (void)unlink(probe);
    struct statvfs vfs;
    if (statvfs(folder, &vfs) != 0)
        return 0;
    uint64_t avail = (uint64_t)vfs.f_bavail * (uint64_t)vfs.f_frsize;
    return avail > (uint64_t)bytes;
}

static int write_reserved_png(const char *dir, const char *more, const uint8_t *png_p, size_t png_n, char *saved_out, size_t saved_cap) {
    if (mkdir_p(dir) != 0)
        return -1;
    time_t now = time(NULL);
    struct tm tmv;
    localtime_r(&now, &tmv);
    char stem[128];
    strftime(stem, sizeof(stem), "Screenshot %Y-%m-%d %H%M%S", &tmv);

    int fd = -1;
    for (int n = 0; n < 1000; n++) {
        if (n == 0)
            snprintf(saved_out, saved_cap, "%s/%s%s.png", dir, stem, more);
        else
            snprintf(saved_out, saved_cap, "%s/%s%s (%d).png", dir, stem, more, n);
        fd = open(saved_out, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0644);
        if (fd >= 0)
            break;
        if (errno != EEXIST)
            return -1;
    }
    if (fd < 0)
        return -1;

    size_t off = 0;
    while (off < png_n) {
        ssize_t w = write(fd, png_p + off, png_n - off);
        if (w <= 0) {
            if (w < 0 && errno == EINTR)
                continue;
            close(fd);
            (void)unlink(saved_out);
            return -1;
        }
        off += (size_t)w;
    }
    (void)fsync(fd);
    close(fd);
    return 0;
}

int muda_sys_snip_save_and_copy(
    const uint8_t *png_p, size_t png_n,
    const uint8_t *folder_p, size_t folder_n,
    const uint8_t *usual_p, size_t usual_n,
    const uint8_t *more_p, size_t more_n,
    const uint8_t *unlink_p, size_t unlink_n,
    int loose
) {
    char folder[PATH_MAX], usual[PATH_MAX], more[128], unlink_src[PATH_MAX];
    if (folder_n == 0 || folder_n >= sizeof(folder) || usual_n == 0 || usual_n >= sizeof(usual) ||
        more_n >= sizeof(more) || unlink_n >= sizeof(unlink_src))
        return 1;
    memcpy(folder, folder_p, folder_n); folder[folder_n] = '\0';
    memcpy(usual, usual_p, usual_n); usual[usual_n] = '\0';
    memcpy(more, more_p, more_n); more[more_n] = '\0';
    memcpy(unlink_src, unlink_p, unlink_n); unlink_src[unlink_n] = '\0';

    if (loose) {
        DIR *ldir = opendir(folder);
        if (ldir) {
            time_t cutoff = time(NULL) - 86400;
            struct dirent *ent;
            char fpath[PATH_MAX];
            while ((ent = readdir(ldir)) != NULL) {
                size_t nl = strlen(ent->d_name);
                if (nl > 15 && strncmp(ent->d_name, "Screenshot ", 11) == 0 && strcmp(ent->d_name + nl - 4, ".png") == 0) {
                    snprintf(fpath, sizeof(fpath), "%s/%s", folder, ent->d_name);
                    struct stat st;
                    if (stat(fpath, &st) == 0 && S_ISREG(st.st_mode) && st.st_mtime < cutoff)
                        (void)unlink(fpath);
                }
            }
            closedir(ldir);
        }
    }

    const char *chosen = (strcmp(folder, usual) != 0 && dir_can_fit(folder, png_n)) ? folder : usual;
    char saved[PATH_MAX];
    if (write_reserved_png(chosen, more, png_p, png_n, saved, sizeof(saved)) != 0) {
        if (strcmp(chosen, usual) == 0 || write_reserved_png(usual, more, png_p, png_n, saved, sizeof(saved)) != 0)
            return 1;
    }

    if (unlink_src[0] != '\0')
        (void)unlink(unlink_src);

    fprintf(stdout, "%s\n", saved);
    fflush(stdout);

    int rfd = open(saved, O_RDONLY);
    int devnull = open("/dev/null", O_WRONLY);
    if (rfd < 0 || devnull < 0) {
        if (rfd >= 0) close(rfd);
        if (devnull >= 0) close(devnull);
        return 1;
    }
    dup2(rfd, STDIN_FILENO);
    dup2(devnull, STDOUT_FILENO);
    dup2(devnull, STDERR_FILENO);
    if (rfd > 2) close(rfd);
    if (devnull > 2) close(devnull);
    signal(SIGPIPE, SIG_DFL);
    signal(SIGXFSZ, SIG_DFL);
    char *argv[] = { "wl-copy", "--foreground", "-t", "image/png", NULL };
    execvp("wl-copy", argv);
    return 1;
}
