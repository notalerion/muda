#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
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
