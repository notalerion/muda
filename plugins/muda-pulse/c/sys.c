#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <net/if.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

static volatile sig_atomic_t g_stop = 0;

static void on_stop(int sig) {
    (void)sig;
    g_stop = 1;
}

static int64_t mono_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static int find_kbd_hw_changed(const char *root, char *out, size_t cap) {
    char leds[512];
    snprintf(leds, sizeof(leds), "%s/sys/class/leds", root);
    DIR *dir = opendir(leds);
    if (!dir)
        return -1;
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        size_t len = strlen(ent->d_name);
        if (len >= 13 && strcmp(ent->d_name + len - 13, "kbd_backlight") == 0) {
            snprintf(out, cap, "%s/%s/brightness_hw_changed", leds, ent->d_name);
            int fd = open(out, O_RDONLY | O_CLOEXEC);
            if (fd >= 0) {
                closedir(dir);
                return fd;
            }
        }
    }
    closedir(dir);
    return -1;
}

static int read_sysfs_word(int fd, char *buf, size_t cap) {
    if (lseek(fd, 0, SEEK_SET) < 0)
        return errno == ENODATA ? 0 : -1;
    ssize_t n = read(fd, buf, cap - 1);
    if (n < 0)
        return errno == ENODATA ? 0 : -1;
    while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r' || buf[n - 1] == ' ' || buf[n - 1] == '\t'))
        n--;
    buf[n] = '\0';
    return 1;
}

static const char *map_kernel_mode(const char *raw) {
    if (strcmp(raw, "low-power") == 0 || strcmp(raw, "cool") == 0 || strcmp(raw, "quiet") == 0)
        return "quiet";
    if (strcmp(raw, "balanced") == 0)
        return "balanced";
    if (strcmp(raw, "balanced-performance") == 0 || strcmp(raw, "performance") == 0)
        return "performance";
    return "";
}

static int is_empty_curves(const char *line) {
    while (*line == ' ' || *line == '\t' || *line == '\r')
        line++;
    if (*line != '{')
        return 0;
    line++;
    while (*line == ' ' || *line == '\t' || *line == '\r')
        line++;
    return *line == '}';
}

static void handoff_curves_to_python(const char *script, const char *first_line, const char *rest, size_t rest_len) {
    int pipefd[2];
    if (pipe2(pipefd, O_CLOEXEC) != 0)
        return;
    pid_t pid = fork();
    if (pid == 0) {
        close(pipefd[0]);
        size_t flen = strlen(first_line);
        (void)write(pipefd[1], first_line, flen);
        (void)write(pipefd[1], "\n", 1);
        if (rest_len > 0)
            (void)write(pipefd[1], rest, rest_len);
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
        char *argv[] = { "python3", (char *)script, "stay", NULL };
        execvp("python3", argv);
    }
}

int muda_sys_stay(const uint8_t *script_ptr, size_t script_len) {
    char script[1024];
    if (script_len >= sizeof(script))
        return 1;
    memcpy(script, script_ptr, script_len);
    script[script_len] = '\0';

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = on_stop;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGHUP, &sa, NULL);

    const char *env_root = getenv("MUDA_DEVICES_ROOT");
    char root[512] = "";
    if (env_root && *env_root) {
        snprintf(root, sizeof(root), "%s", env_root);
        size_t rlen = strlen(root);
        while (rlen > 0 && root[rlen - 1] == '/')
            root[--rlen] = '\0';
    }

    char mode_path[640], light_path[640];
    snprintf(mode_path, sizeof(mode_path), "%s/sys/firmware/acpi/platform_profile", root);
    int mode_fd = open(mode_path, O_RDONLY | O_CLOEXEC);
    int light_fd = find_kbd_hw_changed(root, light_path, sizeof(light_path));

    char last_mode[64] = "", last_light[64] = "";
    int have_mode = 0, have_light = 0;
    if (mode_fd >= 0 && read_sysfs_word(mode_fd, last_mode, sizeof(last_mode)) == 1)
        have_mode = 1;
    if (light_fd >= 0 && read_sysfs_word(light_fd, last_light, sizeof(last_light)) == 1)
        have_light = 1;

    fputs("{\"ok\": true}\n", stdout);
    fflush(stdout);

    char inbuf[16384];
    size_t inlen = 0;
    int burst = 0;
    int64_t since = mono_ms();

    while (!g_stop) {
        struct pollfd fds[3];
        int kinds[3];
        nfds_t nfds = 0;

        fds[nfds].fd = STDIN_FILENO;
        fds[nfds].events = POLLIN | POLLHUP;
        fds[nfds].revents = 0;
        kinds[nfds++] = 0;

        if (mode_fd >= 0 && root[0] == '\0') {
            fds[nfds].fd = mode_fd;
            fds[nfds].events = POLLPRI | POLLERR;
            fds[nfds].revents = 0;
            kinds[nfds++] = 1;
        }
        if (light_fd >= 0 && root[0] == '\0') {
            fds[nfds].fd = light_fd;
            fds[nfds].events = POLLPRI | POLLERR;
            fds[nfds].revents = 0;
            kinds[nfds++] = 2;
        }

        int rc = poll(fds, nfds, -1);
        if (rc < 0) {
            if (errno == EINTR)
                continue;
            break;
        }

        for (nfds_t i = 0; i < nfds; i++) {
            if (!fds[i].revents)
                continue;
            if (kinds[i] == 1) {
                char now[64] = "";
                int st = read_sysfs_word(mode_fd, now, sizeof(now));
                if (st < 0 || (fds[i].revents & POLLNVAL)) {
                    close(mode_fd);
                    mode_fd = -1;
                    continue;
                }
                if (st == 1 && (!have_mode || strcmp(now, last_mode) != 0)) {
                    fprintf(stdout, "{\"what\": \"mode\", \"value\": \"%s\"}\n", map_kernel_mode(now));
                    fflush(stdout);
                    snprintf(last_mode, sizeof(last_mode), "%s", now);
                    have_mode = 1;
                }
            } else if (kinds[i] == 2) {
                char now[64] = "";
                int st = read_sysfs_word(light_fd, now, sizeof(now));
                if (st < 0 || (fds[i].revents & POLLNVAL)) {
                    close(light_fd);
                    light_fd = -1;
                    continue;
                }
                if (st == 1) {
                    fprintf(stdout, "{\"what\": \"light\", \"value\": \"%s\"}\n", now);
                    fflush(stdout);
                    snprintf(last_light, sizeof(last_light), "%s", now);
                    have_light = 1;
                }
            } else {
                ssize_t n = read(STDIN_FILENO, inbuf + inlen, sizeof(inbuf) - 1 - inlen);
                if (n <= 0) {
                    g_stop = 1;
                    break;
                }
                inlen += (size_t)n;
                inbuf[inlen] = '\0';
                char *nl = strrchr(inbuf, '\n');
                if (!nl) {
                    if (inlen >= sizeof(inbuf) - 2)
                        inlen = 0;
                    continue;
                }
                *nl = '\0';
                char *prev = strrchr(inbuf, '\n');
                char *latest = prev ? prev + 1 : inbuf;
                size_t rem = (size_t)((inbuf + inlen) - (nl + 1));
                if (*latest) {
                    if (is_empty_curves(latest)) {
                        fputs("{\"what\": \"curves\", \"ok\": true, \"error\": \"\"}\n", stdout);
                        fflush(stdout);
                    } else {
                        if (mode_fd >= 0)
                            close(mode_fd);
                        if (light_fd >= 0)
                            close(light_fd);
                        handoff_curves_to_python(script, latest, nl + 1, rem);
                        return 0;
                    }
                }
                if (rem > 0)
                    memmove(inbuf, nl + 1, rem);
                inlen = rem;
            }
        }

        burst++;
        int64_t now_ms = mono_ms();
        if (now_ms - since >= 1000) {
            burst = 0;
            since = now_ms;
        } else if (burst > 40) {
            usleep(1000000);
        }
    }

    if (mode_fd >= 0)
        close(mode_fd);
    if (light_fd >= 0)
        close(light_fd);
    return 0;
}

static int open_hyprland_pidfd(void) {
    const char *rt = getenv("XDG_RUNTIME_DIR");
    const char *sig = getenv("HYPRLAND_INSTANCE_SIGNATURE");
    if (!rt || !sig || !*rt || !*sig)
        return -1;
    char path[512];
    snprintf(path, sizeof(path), "%s/hypr/%s/hyprland.lock", rt, sig);
    FILE *f = fopen(path, "re");
    if (!f)
        return -1;
    long pid = 0;
    int ok = fscanf(f, "%ld", &pid);
    fclose(f);
    if (ok != 1 || pid <= 1)
        return -1;
    return (int)syscall(SYS_pidfd_open, (pid_t)pid, 0);
}

static int bind_udp(int port) {
    int fd = socket(AF_INET, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return -1;
    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
    setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &one, sizeof(one));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons((uint16_t)port);
    addr.sin_addr.s_addr = htonl(INADDR_ANY);
    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static int bind_tcp(int port) {
    int fd = socket(AF_INET, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return -1;
    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons((uint16_t)port);
    addr.sin_addr.s_addr = htonl(INADDR_ANY);
    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0 || listen(fd, 1) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static void send_beacon_all(int fd, int port, const uint8_t *msg, size_t len, const uint32_t *extra_ips, size_t extra_n) {
    uint32_t dests[64];
    size_t ndests = 0;
    dests[ndests++] = htonl(INADDR_BROADCAST);

    struct if_nameindex *ifs = if_nameindex();
    if (ifs) {
        for (struct if_nameindex *it = ifs; it->if_index != 0 && ndests < 48; it++) {
            struct ifreq ifr;
            memset(&ifr, 0, sizeof(ifr));
            snprintf(ifr.ifr_name, IFNAMSIZ, "%s", it->if_name);
            if (ioctl(fd, SIOCGIFBRDADDR, &ifr) == 0) {
                uint32_t ip = ((struct sockaddr_in *)&ifr.ifr_broadaddr)->sin_addr.s_addr;
                if (ip != 0) {
                    size_t j = 0;
                    for (; j < ndests; j++) {
                        if (dests[j] == ip)
                            break;
                    }
                    if (j == ndests)
                        dests[ndests++] = ip;
                }
            }
        }
        if_freenameindex(ifs);
    }

    for (size_t k = 0; k < extra_n && ndests < 64; k++) {
        uint32_t ip = extra_ips[k];
        size_t j = 0;
        for (; j < ndests; j++) {
            if (dests[j] == ip)
                break;
        }
        if (j == ndests)
            dests[ndests++] = ip;
    }

    struct sockaddr_in to;
    memset(&to, 0, sizeof(to));
    to.sin_family = AF_INET;
    to.sin_port = htons((uint16_t)port);
    for (size_t i = 0; i < ndests; i++) {
        to.sin_addr.s_addr = dests[i];
        (void)sendto(fd, msg, len, 0, (struct sockaddr *)&to, sizeof(to));
    }
}

static int json_str_field(const char *buf, const char *key, char *out, size_t cap) {
    char pat[64];
    snprintf(pat, sizeof(pat), "\"%s\"", key);
    const char *p = strstr(buf, pat);
    if (!p)
        return 0;
    p += strlen(pat);
    while (*p == ' ' || *p == '\t' || *p == '\n')
        p++;
    if (*p != ':')
        return 0;
    p++;
    while (*p == ' ' || *p == '\t' || *p == '\n')
        p++;
    if (*p != '"')
        return 0;
    p++;
    size_t i = 0;
    while (*p && *p != '"' && i + 1 < cap) {
        if (*p == '\\' && p[1])
            p++;
        out[i++] = *p++;
    }
    if (*p != '"')
        return 0;
    out[i] = '\0';
    return 1;
}

static int json_int_eq(const char *buf, const char *key, int wanted) {
    char pat[64];
    snprintf(pat, sizeof(pat), "\"%s\"", key);
    const char *p = strstr(buf, pat);
    if (!p)
        return 0;
    p += strlen(pat);
    while (*p == ' ' || *p == '\t' || *p == '\n')
        p++;
    if (*p != ':')
        return 0;
    p++;
    while (*p == ' ' || *p == '\t' || *p == '\n')
        p++;
    char *end = NULL;
    long v = strtol(p, &end, 10);
    return end != p && v == wanted;
}

static int csv_has(const char *csv, const char *item) {
    size_t len = strlen(item);
    if (len == 0)
        return 0;
    const char *p = csv;
    while (*p) {
        const char *comma = strchr(p, ',');
        size_t seg = comma ? (size_t)(comma - p) : strlen(p);
        if (seg == len && memcmp(p, item, len) == 0)
            return 1;
        if (!comma)
            break;
        p = comma + 1;
    }
    return 0;
}

struct stranger_entry {
    char id[72];
    int64_t at_ms;
};

int muda_sys_listen(
    const uint8_t *own_id_p, size_t own_id_n,
    const uint8_t *beacon_p, size_t beacon_n,
    int tcp_port, int udp1, int udp2,
    const uint8_t *peers_p, size_t peers_n,
    const uint8_t *addrs_p, size_t addrs_n,
    const uint8_t *cmd_p, size_t cmd_n
) {
    char own_id[96], peers[4096], addrs[1024], cmd_buf[4096];
    if (own_id_n >= sizeof(own_id) || peers_n >= sizeof(peers) || addrs_n >= sizeof(addrs) || cmd_n >= sizeof(cmd_buf))
        return 2;
    memcpy(own_id, own_id_p, own_id_n);
    own_id[own_id_n] = '\0';
    memcpy(peers, peers_p, peers_n);
    peers[peers_n] = '\0';
    memcpy(addrs, addrs_p, addrs_n);
    addrs[addrs_n] = '\0';
    memcpy(cmd_buf, cmd_p, cmd_n);
    cmd_buf[cmd_n] = '\0';

    uint32_t extra_ips[16];
    size_t extra_n = 0;
    char *save = NULL;
    for (char *tok = strtok_r(addrs, ",", &save); tok && extra_n < 16; tok = strtok_r(NULL, ",", &save)) {
        struct in_addr in;
        if (inet_pton(AF_INET, tok, &in) == 1)
            extra_ips[extra_n++] = in.s_addr;
    }

    int ears[2] = { -1, -1 };
    int ear_ports[2] = { 0, 0 };
    int nears = 0;
    ears[nears] = bind_udp(udp1);
    if (ears[nears] < 0)
        return 2;
    ear_ports[nears++] = udp1;
    if (udp2 > 0 && udp2 != udp1) {
        ears[nears] = bind_udp(udp2);
        if (ears[nears] < 0) {
            close(ears[0]);
            return 2;
        }
        ear_ports[nears++] = udp2;
    }

    int session_fd = open_hyprland_pidfd();
    int door_fd = bind_tcp(tcp_port);

    struct stranger_entry strangers[128];
    size_t nstrangers = 0;
    int64_t began = mono_ms();
    int64_t next_say = began;
    int wake = 0;

    while (1) {
        int64_t now = mono_ms();
        if (now >= next_say) {
            for (int i = 0; i < nears; i++)
                send_beacon_all(ears[i], ear_ports[i], beacon_p, beacon_n, extra_ips, extra_n);
            next_say = now + 4000;
        }

        struct pollfd pfds[4];
        int kinds[4];
        nfds_t nfds = 0;
        for (int i = 0; i < nears; i++) {
            pfds[nfds].fd = ears[i];
            pfds[nfds].events = POLLIN;
            pfds[nfds].revents = 0;
            kinds[nfds++] = i;
        }
        if (session_fd >= 0) {
            pfds[nfds].fd = session_fd;
            pfds[nfds].events = POLLIN;
            pfds[nfds].revents = 0;
            kinds[nfds++] = 10;
        }
        if (door_fd >= 0) {
            pfds[nfds].fd = door_fd;
            pfds[nfds].events = POLLIN;
            pfds[nfds].revents = 0;
            kinds[nfds++] = 11;
        }

        int wait_ms = (int)(next_say - mono_ms());
        if (wait_ms < 0)
            wait_ms = 0;
        int rc = poll(pfds, nfds, wait_ms);
        if (rc < 0) {
            if (errno == EINTR)
                continue;
            wake = 1;
            break;
        }

        now = mono_ms();
        int done = 0;
        for (nfds_t i = 0; i < nfds; i++) {
            if (!pfds[i].revents)
                continue;
            if (kinds[i] == 10) {
                wake = 0;
                done = 1;
                break;
            }
            if (kinds[i] == 11) {
                wake = 1;
                done = 1;
                break;
            }
            int efd = ears[kinds[i]];
            char pkt[4096];
            struct sockaddr_in sender;
            socklen_t slen = sizeof(sender);
            ssize_t n = recvfrom(efd, pkt, sizeof(pkt) - 1, 0, (struct sockaddr *)&sender, &slen);
            if (n <= 0)
                continue;
            pkt[n] = '\0';
            if (!json_int_eq(pkt, "v", 1))
                continue;
            char sid[96];
            if (!json_str_field(pkt, "id", sid, sizeof(sid)) || strcmp(sid, own_id) == 0)
                continue;
            if (csv_has(peers, sid)) {
                wake = 1;
                done = 1;
                break;
            }
            char kind[32];
            if (!json_str_field(pkt, "t", kind, sizeof(kind)))
                continue;
            if (strcmp(kind, "probe") == 0) {
                (void)sendto(efd, beacon_p, beacon_n, 0, (struct sockaddr *)&sender, slen);
            } else if (strcmp(kind, "beacon") == 0 && !json_int_eq(pkt, "rest", 1)) {
                size_t w = 0;
                int seen = 0;
                for (size_t s = 0; s < nstrangers; s++) {
                    if (now - strangers[s].at_ms <= 12000) {
                        if (strcmp(strangers[s].id, sid) == 0) {
                            strangers[s].at_ms = now;
                            seen = 1;
                        }
                        strangers[w++] = strangers[s];
                    }
                }
                nstrangers = w;
                if (!seen && nstrangers < 128) {
                    snprintf(strangers[nstrangers].id, sizeof(strangers[nstrangers].id), "%s", sid);
                    strangers[nstrangers].at_ms = now;
                    nstrangers++;
                    if (now - began > 12000) {
                        wake = 1;
                        done = 1;
                        break;
                    }
                }
            }
        }
        if (done)
            break;
    }

    for (int i = 0; i < nears; i++)
        close(ears[i]);
    if (session_fd >= 0)
        close(session_fd);
    if (door_fd >= 0)
        close(door_fd);

    if (!wake)
        return 0;

    char *argv[32];
    int argc = 0;
    char *p = cmd_buf;
    while (*p && argc < 31) {
        argv[argc++] = p;
        char *sep = strchr(p, '\x1f');
        if (!sep)
            break;
        *sep = '\0';
        p = sep + 1;
    }
    argv[argc] = NULL;
    if (argc > 0)
        execvp(argv[0], argv);
    return 2;
}

static int read_small_file(const char *path, char *buf, size_t cap) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        buf[0] = '\0';
        return -1;
    }
    ssize_t n = read(fd, buf, cap - 1);
    close(fd);
    if (n < 0) {
        buf[0] = '\0';
        return -1;
    }
    buf[n] = '\0';
    return (int)n;
}

static uint64_t parse_psi_total(const char *path) {
    char buf[512];
    if (read_small_file(path, buf, sizeof(buf)) <= 0)
        return 0;
    const char *p = strstr(buf, "total=");
    if (!p)
        return 0;
    return (uint64_t)strtoull(p + 6, NULL, 10);
}

static int read_proc_usage(long pid, long *pss_kb, int *threads, double *cpu_sec, double *began_sec) {
    *pss_kb = -1;
    *threads = 0;
    *cpu_sec = 0.0;
    *began_sec = 0.0;
    if (pid <= 1)
        return 0;

    char path[128], buf[4096];
    snprintf(path, sizeof(path), "/proc/%ld/stat", pid);
    if (read_small_file(path, buf, sizeof(buf)) <= 0)
        return 0;
    char *rp = strrchr(buf, ')');
    if (!rp || rp[1] != ' ')
        return 0;

    char *p = rp + 2;
    long utime = 0, stime = 0, num_threads = 0;
    unsigned long long starttime = 0;
    for (int idx = 0; idx < 21 && *p; idx++) {
        while (*p == ' ')
            p++;
        char *end = p;
        while (*end && *end != ' ')
            end++;
        if (idx == 11)
            utime = strtol(p, NULL, 10);
        else if (idx == 12)
            stime = strtol(p, NULL, 10);
        else if (idx == 17)
            num_threads = strtol(p, NULL, 10);
        else if (idx == 19)
            starttime = strtoull(p, NULL, 10);
        p = end;
    }

    long hz = sysconf(_SC_CLK_TCK);
    if (hz <= 0)
        hz = 100;
    *threads = (int)num_threads;
    *cpu_sec = (double)(utime + stime) / (double)hz;
    *began_sec = (double)starttime / (double)hz;

    snprintf(path, sizeof(path), "/proc/%ld/smaps_rollup", pid);
    if (read_small_file(path, buf, sizeof(buf)) > 0) {
        char *pss = strstr(buf, "Pss:");
        if (pss)
            *pss_kb = strtol(pss + 4, NULL, 10);
    }
    if (*pss_kb < 0) {
        snprintf(path, sizeof(path), "/proc/%ld/status", pid);
        if (read_small_file(path, buf, sizeof(buf)) > 0) {
            char *rss = strstr(buf, "VmRSS:");
            if (rss)
                *pss_kb = strtol(rss + 6, NULL, 10);
        }
    }
    return 1;
}

static int is_muda_helper(const char *comm, const char *cmdline) {
    if (strncmp(comm, "muda-", 5) == 0 || strcmp(comm, "twindesk") == 0 ||
        strcmp(comm, "kdeconnectd") == 0 || strcmp(comm, "Xwayland") == 0 ||
        strcmp(comm, "wl-paste") == 0 || strcmp(comm, "wl-clip-persist") == 0 ||
        strcmp(comm, "mpris-proxy") == 0 || strcmp(comm, "lan-mouse") == 0)
        return 1;
    if (strstr(cmdline, "/muda/releases/") != NULL || strstr(cmdline, "/muda/twindesk/") != NULL)
        return 1;
    return 0;
}

static void scan_muda_helpers(long shell_pid, long hypr_pid, int *out_count, long *out_kb) {
    *out_count = 0;
    *out_kb = 0;
    uid_t my_uid = getuid();
    pid_t self_pid = getpid();
    DIR *dir = opendir("/proc");
    if (!dir)
        return;

    struct dirent *ent;
    char path[128], buf[4096], cmd[1024];
    while ((ent = readdir(dir)) != NULL) {
        if (!isdigit((unsigned char)ent->d_name[0]))
            continue;
        long pid = strtol(ent->d_name, NULL, 10);
        if (pid <= 1 || pid == (long)self_pid || pid == shell_pid || pid == hypr_pid)
            continue;

        snprintf(path, sizeof(path), "/proc/%ld/status", pid);
        if (read_small_file(path, buf, sizeof(buf)) <= 0)
            continue;
        char *u = strstr(buf, "\nUid:");
        if (!u)
            continue;
        long uid = strtol(u + 5, NULL, 10);
        if ((uid_t)uid != my_uid)
            continue;

        char comm[64] = "";
        if (strncmp(buf, "Name:", 5) == 0) {
            const char *c = buf + 5;
            while (*c == ' ' || *c == '\t')
                c++;
            size_t i = 0;
            while (*c && *c != '\n' && i + 1 < sizeof(comm))
                comm[i++] = *c++;
            comm[i] = '\0';
        }
        if (strcmp(comm, "qs") == 0 || strcmp(comm, "quickshell") == 0 || strcmp(comm, "Hyprland") == 0)
            continue;

        snprintf(path, sizeof(path), "/proc/%ld/cmdline", pid);
        int clen = read_small_file(path, cmd, sizeof(cmd));
        for (int i = 0; i < clen; i++) {
            if (cmd[i] == '\0')
                cmd[i] = ' ';
        }
        if (!is_muda_helper(comm, cmd))
            continue;

        long kb = -1;
        snprintf(path, sizeof(path), "/proc/%ld/smaps_rollup", pid);
        char sbuf[2048];
        if (read_small_file(path, sbuf, sizeof(sbuf)) > 0) {
            char *pss = strstr(sbuf, "Pss:");
            if (pss)
                kb = strtol(pss + 4, NULL, 10);
        }
        if (kb < 0) {
            char *rss = strstr(buf, "\nVmRSS:");
            if (rss)
                kb = strtol(rss + 7, NULL, 10);
        }
        if (kb > 0) {
            (*out_count)++;
            *out_kb += kb;
        }
    }
    closedir(dir);
}

int muda_sys_probe(uint8_t *out_ptr, size_t out_cap) {
    char buf[4096];
    double uptime = 0.0;
    if (read_small_file("/proc/uptime", buf, sizeof(buf)) > 0)
        uptime = strtod(buf, NULL);

    double load1 = 0.0;
    if (read_small_file("/proc/loadavg", buf, sizeof(buf)) > 0)
        load1 = strtod(buf, NULL);

    long cores = sysconf(_SC_NPROCESSORS_ONLN);
    if (cores < 1)
        cores = 1;

    long mem_total = 0, mem_avail = 0, swap_total = 0, swap_free = 0;
    if (read_small_file("/proc/meminfo", buf, sizeof(buf)) > 0) {
        char *p;
        if ((p = strstr(buf, "MemTotal:")) != NULL)
            mem_total = strtol(p + 9, NULL, 10);
        if ((p = strstr(buf, "MemAvailable:")) != NULL)
            mem_avail = strtol(p + 13, NULL, 10);
        if ((p = strstr(buf, "SwapTotal:")) != NULL)
            swap_total = strtol(p + 10, NULL, 10);
        if ((p = strstr(buf, "SwapFree:")) != NULL)
            swap_free = strtol(p + 9, NULL, 10);
    }

    uint64_t pgmajfault = 0;
    int vmfd = open("/proc/vmstat", O_RDONLY | O_CLOEXEC);
    if (vmfd >= 0) {
        char vmbuf[16384];
        ssize_t vn = read(vmfd, vmbuf, sizeof(vmbuf) - 1);
        close(vmfd);
        if (vn > 0) {
            vmbuf[vn] = '\0';
            char *p = strstr(vmbuf, "\npgmajfault ");
            if (p)
                pgmajfault = (uint64_t)strtoull(p + 12, NULL, 10);
        }
    }

    uint64_t psi_cpu = parse_psi_total("/proc/pressure/cpu");
    uint64_t psi_mem = parse_psi_total("/proc/pressure/memory");
    uint64_t psi_io = parse_psi_total("/proc/pressure/io");

    const char *rt = getenv("XDG_RUNTIME_DIR");
    const char *sig = getenv("HYPRLAND_INSTANCE_SIGNATURE");
    long shell_pid = 0, hypr_pid = 0;
    if (rt && *rt) {
        char ppath[512], pbuf[128];
        snprintf(ppath, sizeof(ppath), "%s/muda-shell.up", rt);
        if (read_small_file(ppath, pbuf, sizeof(pbuf)) > 0)
            shell_pid = strtol(pbuf, NULL, 10);
        if (sig && *sig) {
            snprintf(ppath, sizeof(ppath), "%s/hypr/%s/hyprland.lock", rt, sig);
            if (read_small_file(ppath, pbuf, sizeof(pbuf)) > 0)
                hypr_pid = strtol(pbuf, NULL, 10);
        }
    }

    long sh_kb = -1, hy_kb = -1;
    int sh_thr = 0, hy_thr = 0;
    double sh_cpu = 0.0, sh_beg = 0.0, hy_cpu = 0.0, hy_beg = 0.0;
    int sh_ok = read_proc_usage(shell_pid, &sh_kb, &sh_thr, &sh_cpu, &sh_beg);
    int hy_ok = read_proc_usage(hypr_pid, &hy_kb, &hy_thr, &hy_cpu, &hy_beg);

    int helpers_n = 0;
    long helpers_kb = 0;
    scan_muda_helpers(shell_pid, hypr_pid, &helpers_n, &helpers_kb);

    int n = snprintf(
        (char *)out_ptr, out_cap,
        "{\"now_s\":%lld,\"uptime\":%.3f,\"load1\":%.2f,\"cores\":%ld,"
        "\"mem_total_kb\":%ld,\"mem_avail_kb\":%ld,\"swap_total_kb\":%ld,\"swap_free_kb\":%ld,"
        "\"pgmajfault\":%llu,\"psi_cpu_us\":%llu,\"psi_mem_us\":%llu,\"psi_io_us\":%llu,"
        "\"shell_ok\":%s,\"shell_pid\":%ld,\"shell_kb\":%ld,\"shell_threads\":%d,\"shell_cpu\":%.3f,\"shell_began\":%.3f,"
        "\"hypr_ok\":%s,\"hypr_pid\":%ld,\"hypr_kb\":%ld,\"hypr_threads\":%d,\"hypr_cpu\":%.3f,\"hypr_began\":%.3f,"
        "\"helpers_n\":%d,\"helpers_kb\":%ld}",
        (long long)time(NULL), uptime, load1, cores,
        mem_total, mem_avail, swap_total, swap_free,
        (unsigned long long)pgmajfault,
        (unsigned long long)psi_cpu, (unsigned long long)psi_mem, (unsigned long long)psi_io,
        sh_ok ? "true" : "false", shell_pid, sh_kb, sh_thr, sh_cpu, sh_beg,
        hy_ok ? "true" : "false", hypr_pid, hy_kb, hy_thr, hy_cpu, hy_beg,
        helpers_n, helpers_kb
    );
    return (n > 0 && (size_t)n < out_cap) ? n : -1;
}

int muda_sys_claim_once(const uint8_t *path_p, size_t path_n) {
    char path[1024];
    if (path_n == 0 || path_n >= sizeof(path))
        return -1;
    memcpy(path, path_p, path_n);
    path[path_n] = '\0';
    int fd = open(path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0600);
    if (fd >= 0) {
        close(fd);
        return 1;
    }
    return errno == EEXIST ? 0 : -1;
}

static int find_primary_carrier(char *iface_out, size_t cap, int *ifindex_out) {
    char buf[8192];
    if (read_small_file("/proc/net/route", buf, sizeof(buf)) <= 0)
        return 0;
    char *save = NULL;
    char *line = strtok_r(buf, "\n", &save);
    int best_rank = 99;
    long best_metric = 2147483647L;
    char best_iface[64] = "";

    for (line = strtok_r(NULL, "\n", &save); line != NULL; line = strtok_r(NULL, "\n", &save)) {
        char ifname[64];
        unsigned long dest = 1, gw = 0, flags = 0;
        int refc = 0, use = 0;
        long metric = 0;
        if (sscanf(line, "%63s %lx %lx %lx %d %d %ld", ifname, &dest, &gw, &flags, &refc, &use, &metric) < 7)
            continue;
        if (dest != 0 || (flags & 0x3UL) != 0x3UL)
            continue;
        char devpath[160];
        snprintf(devpath, sizeof(devpath), "/sys/class/net/%s/device", ifname);
        if (access(devpath, F_OK) != 0)
            continue;
        char wipath[160], phypath[160];
        snprintf(wipath, sizeof(wipath), "/sys/class/net/%s/wireless", ifname);
        snprintf(phypath, sizeof(phypath), "/sys/class/net/%s/phy80211", ifname);
        int is_wifi = (access(wipath, F_OK) == 0 || access(phypath, F_OK) == 0) ? 1 : 0;
        if (is_wifi < best_rank || (is_wifi == best_rank && metric < best_metric)) {
            best_rank = is_wifi;
            best_metric = metric;
            snprintf(best_iface, sizeof(best_iface), "%s", ifname);
        }
    }

    if (best_iface[0] == '\0')
        return 0;
    char idxpath[160], idxbuf[32];
    snprintf(idxpath, sizeof(idxpath), "/sys/class/net/%s/ifindex", best_iface);
    if (read_small_file(idxpath, idxbuf, sizeof(idxbuf)) <= 0)
        return 0;
    int idx = (int)strtol(idxbuf, NULL, 10);
    if (idx <= 0)
        return 0;
    snprintf(iface_out, cap, "%s", best_iface);
    *ifindex_out = idx;
    return 1;
}

static int dns_resolve_on_iface(const char *host, const char *server_ip, const char *iface, struct in_addr *out_addr) {
    uint8_t pkt[512];
    uint16_t qid = (uint16_t)((getpid() ^ (int)mono_ms()) & 0xFFFF);
    pkt[0] = (uint8_t)(qid >> 8);
    pkt[1] = (uint8_t)(qid & 0xFF);
    pkt[2] = 0x01;
    pkt[3] = 0x00;
    pkt[4] = 0x00;
    pkt[5] = 0x01;
    memset(pkt + 6, 0, 6);

    size_t pos = 12;
    const char *p = host;
    while (*p) {
        const char *dot = strchr(p, '.');
        size_t len = dot ? (size_t)(dot - p) : strlen(p);
        if (len == 0 || len > 63 || pos + 1 + len + 5 >= sizeof(pkt))
            return 0;
        pkt[pos++] = (uint8_t)len;
        memcpy(pkt + pos, p, len);
        pos += len;
        if (!dot)
            break;
        p = dot + 1;
    }
    pkt[pos++] = 0;
    pkt[pos++] = 0;
    pkt[pos++] = 1;
    pkt[pos++] = 0;
    pkt[pos++] = 1;
    size_t qlen = pos;

    int fd = socket(AF_INET, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return 0;
    (void)setsockopt(fd, SOL_SOCKET, SO_BINDTODEVICE, iface, (socklen_t)(strlen(iface) + 1));

    struct sockaddr_in srv;
    memset(&srv, 0, sizeof(srv));
    srv.sin_family = AF_INET;
    srv.sin_port = htons(53);
    if (inet_pton(AF_INET, server_ip, &srv.sin_addr) != 1) {
        close(fd);
        return 0;
    }
    if (sendto(fd, pkt, qlen, 0, (struct sockaddr *)&srv, sizeof(srv)) < 0) {
        close(fd);
        return 0;
    }

    struct pollfd pfd = { .fd = fd, .events = POLLIN, .revents = 0 };
    int rc = poll(&pfd, 1, 2500);
    if (rc <= 0) {
        close(fd);
        return 0;
    }
    uint8_t ans[1500];
    ssize_t n = recv(fd, ans, sizeof(ans), 0);
    close(fd);
    if (n < (ssize_t)qlen || ans[0] != pkt[0] || ans[1] != pkt[1])
        return 0;

    uint16_t ancount = (uint16_t)(((uint16_t)ans[6] << 8) | ans[7]);
    size_t at = qlen;
    for (uint16_t a = 0; a < ancount && at < (size_t)n; a++) {
        while (at < (size_t)n && ans[at] != 0 && (ans[at] & 0xC0) != 0xC0)
            at += (size_t)ans[at] + 1;
        if (at >= (size_t)n)
            return 0;
        if ((ans[at] & 0xC0) == 0xC0)
            at += 2;
        else
            at += 1;
        if (at + 10 > (size_t)n)
            return 0;
        uint16_t rtype = (uint16_t)(((uint16_t)ans[at] << 8) | ans[at + 1]);
        uint16_t rdlen = (uint16_t)(((uint16_t)ans[at + 8] << 8) | ans[at + 9]);
        at += 10;
        if (at + rdlen > (size_t)n)
            return 0;
        if (rtype == 1 && rdlen == 4) {
            memcpy(&out_addr->s_addr, ans + at, 4);
            return 1;
        }
        at += rdlen;
    }
    return 0;
}

int muda_sys_net_probe(void) {
    char iface[64];
    int ifindex = 0;
    if (!find_primary_carrier(iface, sizeof(iface), &ifindex))
        return 2;

    char nmpath[128], nmbuf[4096];
    snprintf(nmpath, sizeof(nmpath), "/run/NetworkManager/devices/%d", ifindex);
    if (read_small_file(nmpath, nmbuf, sizeof(nmbuf)) <= 0)
        return 2;

    const char *key = "dhcp4.domain_name_servers=";
    char *p = strstr(nmbuf, key);
    if (!p)
        return 2;
    p += strlen(key);
    char *eol = strchr(p, '\n');
    if (eol)
        *eol = '\0';

    const char *host = "ping.archlinux.org";
    char *save = NULL;
    for (char *srv = strtok_r(p, " \t\r", &save); srv != NULL; srv = strtok_r(NULL, " \t\r", &save)) {
        struct in_addr target;
        if (!dns_resolve_on_iface(host, srv, iface, &target))
            continue;

        int fd = socket(AF_INET, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (fd < 0)
            continue;
        (void)setsockopt(fd, SOL_SOCKET, SO_BINDTODEVICE, iface, (socklen_t)(strlen(iface) + 1));

        struct sockaddr_in dst;
        memset(&dst, 0, sizeof(dst));
        dst.sin_family = AF_INET;
        dst.sin_port = htons(80);
        dst.sin_addr = target;

        int cr = connect(fd, (struct sockaddr *)&dst, sizeof(dst));
        if (cr < 0 && errno != EINPROGRESS) {
            close(fd);
            continue;
        }
        if (cr < 0) {
            struct pollfd wpfd = { .fd = fd, .events = POLLOUT, .revents = 0 };
            if (poll(&wpfd, 1, 2500) <= 0) {
                close(fd);
                continue;
            }
            int so_err = 0;
            socklen_t slen = sizeof(so_err);
            if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &so_err, &slen) < 0 || so_err != 0) {
                close(fd);
                continue;
            }
        }

        const char req[] = "GET /nm-check.txt HTTP/1.1\r\nHost: ping.archlinux.org\r\nConnection: close\r\n\r\n";
        if (send(fd, req, sizeof(req) - 1, MSG_NOSIGNAL) <= 0) {
            close(fd);
            continue;
        }

        struct pollfd rpfd = { .fd = fd, .events = POLLIN, .revents = 0 };
        if (poll(&rpfd, 1, 2500) <= 0) {
            close(fd);
            continue;
        }
        char resp[4096];
        ssize_t rn = recv(fd, resp, sizeof(resp) - 1, 0);
        close(fd);
        if (rn <= 0)
            continue;
        resp[rn] = '\0';

        int code = 0;
        if (strncmp(resp, "HTTP/1.", 7) == 0 && strlen(resp) >= 12)
            code = (int)strtol(resp + 9, NULL, 10);
        if ((code >= 300 && code < 400) || code == 511 || (code == 200 && strstr(resp, "NetworkManager is online") == NULL))
            return 1;
        return code == 200 ? 0 : 2;
    }
    return 2;
}

static int is_session_shell(long child) {
    char path[128], buf[2048];
    snprintf(path, sizeof(path), "/proc/%ld/stat", child);
    if (read_small_file(path, buf, sizeof(buf)) <= 0)
        return 0;
    char *rp = strrchr(buf, ')');
    if (!rp || rp[1] != ' ')
        return 0;
    char st = '\0';
    long ppid = 0, pgrp = 0, sid = 0, tty_nr = 0;
    if (sscanf(rp + 2, "%c %ld %ld %ld %ld", &st, &ppid, &pgrp, &sid, &tty_nr) < 5)
        return 0;
    return sid == child && tty_nr != 0;
}

static void clean_join_path(const char *cwd, const char *word, char *out, size_t cap) {
    char combined[PATH_MAX * 2];
    if (word[0] == '/')
        snprintf(combined, sizeof(combined), "%s", word);
    else
        snprintf(combined, sizeof(combined), "%s/%s", cwd, word);

    const char *segs[256];
    size_t lens[256];
    size_t nsegs = 0;
    const char *p = combined;
    while (*p) {
        while (*p == '/')
            p++;
        if (!*p)
            break;
        const char *end = p;
        while (*end && *end != '/')
            end++;
        size_t len = (size_t)(end - p);
        if (len == 1 && p[0] == '.') {
        } else if (len == 2 && p[0] == '.' && p[1] == '.') {
            if (nsegs > 0)
                nsegs--;
        } else if (nsegs < 256) {
            segs[nsegs] = p;
            lens[nsegs] = len;
            nsegs++;
        }
        p = end;
    }

    if (nsegs == 0) {
        snprintf(out, cap, "/");
        return;
    }
    size_t pos = 0;
    for (size_t i = 0; i < nsegs && pos + 2 + lens[i] < cap; i++) {
        out[pos++] = '/';
        memcpy(out + pos, segs[i], lens[i]);
        pos += lens[i];
    }
    out[pos] = '\0';
}

static int has_ignored_ext(const char *word) {
    size_t n = strlen(word);
    static const char *const exts[] = { ".asar", ".js", ".py", ".jar", ".so" };
    for (size_t i = 0; i < sizeof(exts) / sizeof(exts[0]); i++) {
        size_t el = strlen(exts[i]);
        if (n >= el && strcmp(word + n - el, exts[i]) == 0)
            return 1;
    }
    return 0;
}

int muda_sys_window_work(int kind, long pid, uint8_t *out_ptr, size_t out_cap) {
    if (pid <= 1 || out_cap < 4)
        return -1;

    char cwd_link[128], cwd[PATH_MAX];
    snprintf(cwd_link, sizeof(cwd_link), "/proc/%ld/cwd", pid);
    ssize_t cn = readlink(cwd_link, cwd, sizeof(cwd) - 1);
    if (cn <= 0)
        return -1;
    cwd[cn] = '\0';

    if (kind == 0) {
        char task_dir[128];
        snprintf(task_dir, sizeof(task_dir), "/proc/%ld/task", pid);
        DIR *dir = opendir(task_dir);
        if (dir) {
            struct dirent *ent;
            char cpath[256], cbuf[2048];
            while ((ent = readdir(dir)) != NULL) {
                if (!isdigit((unsigned char)ent->d_name[0]))
                    continue;
                snprintf(cpath, sizeof(cpath), "%s/%s/children", task_dir, ent->d_name);
                if (read_small_file(cpath, cbuf, sizeof(cbuf)) <= 0)
                    continue;
                char *save = NULL;
                for (char *tok = strtok_r(cbuf, " \t\n", &save); tok != NULL; tok = strtok_r(NULL, " \t\n", &save)) {
                    long child = strtol(tok, NULL, 10);
                    if (child > 1 && is_session_shell(child)) {
                        char clink[128], ccwd[PATH_MAX];
                        snprintf(clink, sizeof(clink), "/proc/%ld/cwd", child);
                        ssize_t ccn = readlink(clink, ccwd, sizeof(ccwd) - 1);
                        if (ccn > 0) {
                            ccwd[ccn] = '\0';
                            snprintf(cwd, sizeof(cwd), "%s", ccwd);
                        }
                    }
                }
            }
            closedir(dir);
        }
        int wn = snprintf((char *)out_ptr, out_cap, "%s\n", cwd);
        return (wn > 0 && (size_t)wn < out_cap) ? wn : -1;
    }

    if (kind == 1) {
        char cmd_path[128], cmd_buf[16384];
        snprintf(cmd_path, sizeof(cmd_path), "/proc/%ld/cmdline", pid);
        int fd = open(cmd_path, O_RDONLY | O_CLOEXEC);
        if (fd < 0)
            return -1;
        ssize_t n = read(fd, cmd_buf, sizeof(cmd_buf) - 1);
        close(fd);
        if (n <= 0)
            return 0;
        cmd_buf[n] = '\0';

        size_t out_pos = 0;
        out_ptr[0] = '\0';
        int arg_idx = 0;
        ssize_t i = 0;
        while (i < n) {
            const char *word = cmd_buf + i;
            size_t wlen = strlen(word);
            i += (ssize_t)wlen + 1;
            if (arg_idx++ == 0 || wlen == 0 || word[0] == '-' || has_ignored_ext(word))
                continue;
            char candidate[PATH_MAX];
            clean_join_path(cwd, word, candidate, sizeof(candidate));
            struct stat st;
            if (stat(candidate, &st) == 0 && S_ISREG(st.st_mode)) {
                size_t clen = strlen(candidate);
                if (out_pos + clen + 2 < out_cap) {
                    memcpy(out_ptr + out_pos, candidate, clen);
                    out_pos += clen;
                    out_ptr[out_pos++] = '\n';
                    out_ptr[out_pos] = '\0';
                }
            }
        }
        return (int)out_pos;
    }

    return -1;
}

static size_t json_append_escaped(char *dst, size_t cap, size_t pos, const char *src) {
    if (pos + 2 >= cap)
        return pos;
    dst[pos++] = '"';
    for (; *src && pos + 6 < cap; src++) {
        unsigned char c = (unsigned char)*src;
        if (c == '"' || c == '\\') {
            dst[pos++] = '\\';
            dst[pos++] = (char)c;
        } else if (c >= 0x20) {
            dst[pos++] = (char)c;
        }
    }
    if (pos + 1 < cap)
        dst[pos++] = '"';
    dst[pos] = '\0';
    return pos;
}

int muda_sys_fans(uint8_t *out_ptr, size_t out_cap) {
    DIR *dir = opendir("/sys/class/hwmon");
    if (!dir) {
        int n = snprintf((char *)out_ptr, out_cap, "{\"ok\":true,\"fans\":[],\"temps\":[]}");
        return (n > 0 && (size_t)n < out_cap) ? n : -1;
    }

    struct fan_row {
        char name[64];
        char chip[64];
        long rpm;
    } fans[32];
    size_t nfans = 0;
    int any_spinning = 0;

    static const char *const chip_ids[] = { "k10temp", "zenpower", "coretemp", "cpu_thermal", "amdgpu" };
    static const char *const chip_labels[] = { "Processor", "Processor", "Processor", "Processor", "Graphics" };
    int chip_seen[5] = { 0, 0, 0, 0, 0 };
    long chip_deg[5] = { 0, 0, 0, 0, 0 };

    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        if (ent->d_name[0] == '.')
            continue;
        char hdir[256], npath[300], chip[64];
        snprintf(hdir, sizeof(hdir), "/sys/class/hwmon/%s", ent->d_name);
        snprintf(npath, sizeof(npath), "%s/name", hdir);
        if (read_small_file(npath, chip, sizeof(chip)) > 0) {
            size_t cl = strlen(chip);
            while (cl > 0 && (chip[cl - 1] == '\n' || chip[cl - 1] == '\r' || chip[cl - 1] == ' '))
                chip[--cl] = '\0';
        } else {
            chip[0] = '\0';
        }

        for (size_t c = 0; c < 5; c++) {
            if (!chip_seen[c] && strcmp(chip, chip_ids[c]) == 0) {
                char tpath[300], tbuf[64];
                snprintf(tpath, sizeof(tpath), "%s/temp1_input", hdir);
                if (read_small_file(tpath, tbuf, sizeof(tbuf)) > 0) {
                    char *end = NULL;
                    long milli = strtol(tbuf, &end, 10);
                    if (end != tbuf) {
                        chip_deg[c] = milli >= 0 ? (milli + 500) / 1000 : (milli - 500) / 1000;
                        chip_seen[c] = 1;
                    }
                }
            }
        }

        DIR *sub = opendir(hdir);
        if (!sub)
            continue;
        struct dirent *fent;
        while ((fent = readdir(sub)) != NULL && nfans < 32) {
            if (strncmp(fent->d_name, "fan", 3) != 0)
                continue;
            const char *us = strchr(fent->d_name + 3, '_');
            if (!us || strcmp(us, "_input") != 0)
                continue;
            char fpath[320], fbuf[64];
            snprintf(fpath, sizeof(fpath), "%s/%s", hdir, fent->d_name);
            if (read_small_file(fpath, fbuf, sizeof(fbuf)) <= 0)
                continue;
            size_t fl = strlen(fbuf);
            while (fl > 0 && (fbuf[fl - 1] == '\n' || fbuf[fl - 1] == '\r' || fbuf[fl - 1] == ' '))
                fbuf[--fl] = '\0';
            if (fl == 0)
                continue;
            int all_digits = 1;
            for (size_t k = 0; k < fl; k++) {
                if (!isdigit((unsigned char)fbuf[k])) {
                    all_digits = 0;
                    break;
                }
            }
            if (!all_digits)
                continue;
            long rpm = strtol(fbuf, NULL, 10);
            if (rpm < 0 || rpm >= 20000)
                continue;
            if (rpm > 0)
                any_spinning = 1;

            char num[16];
            size_t nlen = (size_t)(us - (fent->d_name + 3));
            if (nlen >= sizeof(num))
                nlen = sizeof(num) - 1;
            memcpy(num, fent->d_name + 3, nlen);
            num[nlen] = '\0';

            char lpath[320], lbuf[64];
            snprintf(lpath, sizeof(lpath), "%s/fan%s_label", hdir, num);
            if (read_small_file(lpath, lbuf, sizeof(lbuf)) > 0) {
                size_t ll = strlen(lbuf);
                while (ll > 0 && (lbuf[ll - 1] == '\n' || lbuf[ll - 1] == '\r' || lbuf[ll - 1] == ' '))
                    lbuf[--ll] = '\0';
                for (size_t k = 0; k < ll; k++) {
                    if (lbuf[k] == '_')
                        lbuf[k] = ' ';
                }
            } else {
                lbuf[0] = '\0';
            }
            if (lbuf[0] != '\0')
                snprintf(fans[nfans].name, sizeof(fans[nfans].name), "%s", lbuf);
            else
                snprintf(fans[nfans].name, sizeof(fans[nfans].name), "Fan %s", num);
            snprintf(fans[nfans].chip, sizeof(fans[nfans].chip), "%s", chip);
            fans[nfans].rpm = rpm;
            nfans++;
        }
        closedir(sub);
    }
    closedir(dir);

    char *dst = (char *)out_ptr;
    size_t pos = (size_t)snprintf(dst, out_cap, "{\"ok\":true,\"fans\":[");
    int first_fan = 1;
    for (size_t i = 0; i < nfans; i++) {
        if (any_spinning && fans[i].rpm == 0 &&
            (strncmp(fans[i].chip, "nct", 3) == 0 || strncmp(fans[i].chip, "it8", 3) == 0 || strncmp(fans[i].chip, "w83", 3) == 0))
            continue;
        if (!first_fan && pos + 2 < out_cap)
            dst[pos++] = ',';
        first_fan = 0;
        pos += (size_t)snprintf(dst + pos, out_cap - pos, "{\"name\":");
        pos = json_append_escaped(dst, out_cap, pos, fans[i].name);
        pos += (size_t)snprintf(dst + pos, out_cap - pos, ",\"chip\":");
        pos = json_append_escaped(dst, out_cap, pos, fans[i].chip);
        pos += (size_t)snprintf(dst + pos, out_cap - pos, ",\"rpm\":%ld}", fans[i].rpm);
    }
    pos += (size_t)snprintf(dst + pos, out_cap - pos, "],\"temps\":[");
    int first_temp = 1;
    for (size_t c = 0; c < 5; c++) {
        if (!chip_seen[c])
            continue;
        if (!first_temp && pos + 2 < out_cap)
            dst[pos++] = ',';
        first_temp = 0;
        pos += (size_t)snprintf(dst + pos, out_cap - pos, "{\"name\":\"%s\",\"degrees\":%ld}", chip_labels[c], chip_deg[c]);
    }
    pos += (size_t)snprintf(dst + pos, out_cap - pos, "]}");
    return pos + 1 < out_cap ? (int)pos : -1;
}
