#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <netdb.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <pwd.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

static volatile sig_atomic_t g_stop = 0;

static void on_stop_sig(int sig) {
    (void)sig;
    g_stop = 1;
}

void muda_netmon_init(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = on_stop_sig;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGHUP, &sa, NULL);
    signal(SIGPIPE, SIG_IGN);
}

int64_t muda_netmon_now_sec(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_REALTIME, &ts) == 0) {
        return (int64_t)ts.tv_sec;
    }
    return (int64_t)time(NULL);
}

static int64_t mono_ms_now(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

int32_t muda_netmon_wait(int32_t wait_ms) {
    if (g_stop) {
        return 0;
    }
    int64_t deadline = mono_ms_now() + (wait_ms > 0 ? wait_ms : 0);
    for (;;) {
        if (g_stop) {
            return 0;
        }
        int64_t rem = deadline - mono_ms_now();
        if (rem < 0) {
            rem = 0;
        }
        struct pollfd pfd;
        pfd.fd = STDIN_FILENO;
        pfd.events = POLLIN | POLLHUP | POLLERR;
        pfd.revents = 0;
        int rc = poll(&pfd, 1, (int)rem);
        if (g_stop) {
            return 0;
        }
        if (rc < 0) {
            if (errno == EINTR) {
                continue;
            }
            return 0;
        }
        if (rc == 0) {
            return 1;
        }
        if (pfd.revents & (POLLIN | POLLHUP | POLLERR | POLLNVAL)) {
            char buf[256];
            ssize_t n = read(STDIN_FILENO, buf, sizeof(buf) - 1);
            if (n == 0) {
                return 0;
            }
            if (n < 0) {
                if (errno == EINTR || errno == EAGAIN) {
                    continue;
                }
                return 0;
            }
            buf[n] = '\0';
            if (strstr(buf, "quit") != NULL || strstr(buf, "stop") != NULL) {
                return 0;
            }
            if (strstr(buf, "clear") != NULL) {
                return 2;
            }
            return 1;
        }
    }
}

static void sanitize_copy(char *dst, size_t cap, const char *src) {
    if (cap == 0) {
        return;
    }
    size_t j = 0;
    for (size_t i = 0; src && src[i] != '\0' && j + 1 < cap; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c < 32 || c == '\t' || c == '\n' || c == '\r') {
            dst[j++] = ' ';
        } else {
            dst[j++] = (char)c;
        }
    }
    while (j > 0 && dst[j - 1] == ' ') {
        j--;
    }
    dst[j] = '\0';
}

static void ascii_lower_copy(char *dst, size_t cap, const char *src) {
    if (cap == 0) {
        return;
    }
    size_t j = 0;
    for (size_t i = 0; src && src[i] != '\0' && j + 1 < cap; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c >= 'A' && c <= 'Z') {
            dst[j++] = (char)(c + 32);
        } else {
            dst[j++] = (char)c;
        }
    }
    dst[j] = '\0';
}

#define MAX_HOSTS_ENTRIES 256
#define MAX_DNS_CACHE 512

typedef struct {
    char ip[64];
    char host[192];
} HostsEntry;

typedef struct {
    char ip[64];
    char host[192];
    int state;
} DnsEntry;

static HostsEntry g_hosts[MAX_HOSTS_ENTRIES];
static int g_hosts_count = 0;
static time_t g_hosts_mtime = 0;
static int g_hosts_loaded = 0;

static DnsEntry g_dns[MAX_DNS_CACHE];
static int g_dns_count = 0;
static int g_dns_evict = 0;
static int g_dns_inflight = 0;
static int g_dns_thread_started = 0;
static pthread_mutex_t g_dns_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_dns_cv = PTHREAD_COND_INITIALIZER;
static pthread_cond_t g_dns_done_cv = PTHREAD_COND_INITIALIZER;

static int is_ignored_hostname(const char *h) {
    if (!h || h[0] == '\0') {
        return 1;
    }
    if (strcasecmp(h, "localhost") == 0 ||
        strcasecmp(h, "localhost.localdomain") == 0 ||
        strcasecmp(h, "ip6-localhost") == 0 ||
        strcasecmp(h, "ip6-loopback") == 0 ||
        strcasecmp(h, "broadcasthost") == 0) {
        return 1;
    }
    struct in_addr a4;
    struct in6_addr a6;
    if (inet_pton(AF_INET, h, &a4) == 1 || inet_pton(AF_INET6, h, &a6) == 1) {
        return 1;
    }
    return 0;
}

static void refresh_etc_hosts(void) {
    struct stat st;
    if (stat("/etc/hosts", &st) != 0) {
        return;
    }
    if (g_hosts_loaded && st.st_mtime == g_hosts_mtime) {
        return;
    }
    FILE *fp = fopen("/etc/hosts", "re");
    if (!fp) {
        return;
    }
    g_hosts_count = 0;
    g_hosts_mtime = st.st_mtime;
    g_hosts_loaded = 1;
    char line[1024];
    while (fgets(line, sizeof(line), fp) != NULL && g_hosts_count < MAX_HOSTS_ENTRIES) {
        char *hash = strchr(line, 35);
        if (hash) {
            *hash = '\0';
        }
        char *p = line;
        while (*p && isspace((unsigned char)*p)) {
            p++;
        }
        if (*p == '\0') {
            continue;
        }
        char *ip_tok = p;
        while (*p && !isspace((unsigned char)*p)) {
            p++;
        }
        if (*p == '\0') {
            continue;
        }
        *p++ = '\0';
        char norm_ip[64];
        struct in_addr a4;
        struct in6_addr a6;
        if (inet_pton(AF_INET, ip_tok, &a4) == 1) {
            if ((ntohl(a4.s_addr) >> 24) == 127 || a4.s_addr == 0) {
                continue;
            }
            inet_ntop(AF_INET, &a4, norm_ip, sizeof(norm_ip));
        } else if (inet_pton(AF_INET6, ip_tok, &a6) == 1) {
            if (IN6_IS_ADDR_LOOPBACK(&a6) || IN6_IS_ADDR_UNSPECIFIED(&a6)) {
                continue;
            }
            inet_ntop(AF_INET6, &a6, norm_ip, sizeof(norm_ip));
        } else {
            continue;
        }
        while (*p) {
            while (*p && isspace((unsigned char)*p)) {
                p++;
            }
            if (*p == '\0') {
                break;
            }
            char *name_tok = p;
            while (*p && !isspace((unsigned char)*p)) {
                p++;
            }
            if (*p) {
                *p++ = '\0';
            }
            if (!is_ignored_hostname(name_tok)) {
                sanitize_copy(g_hosts[g_hosts_count].ip, sizeof(g_hosts[0].ip), norm_ip);
                ascii_lower_copy(g_hosts[g_hosts_count].host, sizeof(g_hosts[0].host), name_tok);
                g_hosts_count++;
                break;
            }
        }
    }
    fclose(fp);
}

static void *dns_worker_main(void *arg) {
    (void)arg;
    pthread_mutex_lock(&g_dns_mu);
    for (;;) {
        int idx = -1;
        for (int i = 0; i < g_dns_count; i++) {
            if (g_dns[i].state == 1) {
                idx = i;
                g_dns[i].state = 3;
                break;
            }
        }
        if (idx < 0) {
            pthread_cond_wait(&g_dns_cv, &g_dns_mu);
            continue;
        }
        char ip_copy[64];
        snprintf(ip_copy, sizeof(ip_copy), "%s", g_dns[idx].ip);
        pthread_mutex_unlock(&g_dns_mu);

        char resolved[192];
        resolved[0] = '\0';
        struct in_addr a4;
        struct in6_addr a6;
        char hostbuf[192];
        if (inet_pton(AF_INET, ip_copy, &a4) == 1) {
            struct sockaddr_in sin;
            memset(&sin, 0, sizeof(sin));
            sin.sin_family = AF_INET;
            sin.sin_addr = a4;
            if (getnameinfo((struct sockaddr *)&sin, sizeof(sin), hostbuf, sizeof(hostbuf), NULL, 0, NI_NAMEREQD) == 0) {
                if (!is_ignored_hostname(hostbuf)) {
                    ascii_lower_copy(resolved, sizeof(resolved), hostbuf);
                }
            }
        } else if (inet_pton(AF_INET6, ip_copy, &a6) == 1) {
            struct sockaddr_in6 sin6;
            memset(&sin6, 0, sizeof(sin6));
            sin6.sin6_family = AF_INET6;
            sin6.sin6_addr = a6;
            if (getnameinfo((struct sockaddr *)&sin6, sizeof(sin6), hostbuf, sizeof(hostbuf), NULL, 0, NI_NAMEREQD) == 0) {
                if (!is_ignored_hostname(hostbuf)) {
                    ascii_lower_copy(resolved, sizeof(resolved), hostbuf);
                }
            }
        }
        size_t rlen = strlen(resolved);
        if (rlen > 0 && resolved[rlen - 1] == '.') {
            resolved[rlen - 1] = '\0';
        }

        pthread_mutex_lock(&g_dns_mu);
        if (strcmp(g_dns[idx].ip, ip_copy) == 0) {
            sanitize_copy(g_dns[idx].host, sizeof(g_dns[idx].host), resolved);
            g_dns[idx].state = 2;
        }
        if (g_dns_inflight > 0) {
            g_dns_inflight--;
        }
        pthread_cond_broadcast(&g_dns_done_cv);
    }
    pthread_mutex_unlock(&g_dns_mu);
    return NULL;
}

static void lookup_or_enqueue_dns(const char *ip, char *out, size_t cap) {
    out[0] = '\0';
    if (!ip || ip[0] == '\0') {
        return;
    }
    for (int i = 0; i < g_hosts_count; i++) {
        if (strcmp(g_hosts[i].ip, ip) == 0) {
            sanitize_copy(out, cap, g_hosts[i].host);
            return;
        }
    }
    pthread_mutex_lock(&g_dns_mu);
    for (int i = 0; i < g_dns_count; i++) {
        if (strcmp(g_dns[i].ip, ip) == 0) {
            if (g_dns[i].state == 2) {
                sanitize_copy(out, cap, g_dns[i].host);
            }
            pthread_mutex_unlock(&g_dns_mu);
            return;
        }
    }
    int slot = -1;
    if (g_dns_count < MAX_DNS_CACHE) {
        slot = g_dns_count++;
    } else {
        for (int tries = 0; tries < MAX_DNS_CACHE; tries++) {
            int cand = (g_dns_evict + tries) % MAX_DNS_CACHE;
            if (g_dns[cand].state == 2) {
                slot = cand;
                g_dns_evict = (cand + 1) % MAX_DNS_CACHE;
                break;
            }
        }
    }
    if (slot >= 0) {
        sanitize_copy(g_dns[slot].ip, sizeof(g_dns[slot].ip), ip);
        g_dns[slot].host[0] = '\0';
        g_dns[slot].state = 1;
        g_dns_inflight++;
        if (!g_dns_thread_started) {
            pthread_t tid;
            pthread_attr_t attr;
            pthread_attr_init(&attr);
            pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
            if (pthread_create(&tid, &attr, dns_worker_main, NULL) == 0) {
                g_dns_thread_started = 1;
            } else {
                g_dns[slot].state = 2;
                g_dns_inflight--;
            }
            pthread_attr_destroy(&attr);
        }
        pthread_cond_signal(&g_dns_cv);
    }
    pthread_mutex_unlock(&g_dns_mu);
}

static void peek_dns_only(const char *ip, char *out, size_t cap) {
    out[0] = '\0';
    if (!ip || ip[0] == '\0') {
        return;
    }
    for (int i = 0; i < g_hosts_count; i++) {
        if (strcmp(g_hosts[i].ip, ip) == 0) {
            sanitize_copy(out, cap, g_hosts[i].host);
            return;
        }
    }
    pthread_mutex_lock(&g_dns_mu);
    for (int i = 0; i < g_dns_count; i++) {
        if (strcmp(g_dns[i].ip, ip) == 0) {
            if (g_dns[i].state == 2) {
                sanitize_copy(out, cap, g_dns[i].host);
            }
            break;
        }
    }
    pthread_mutex_unlock(&g_dns_mu);
}

int32_t muda_netmon_lookup_host(const uint8_t *ip_ptr, size_t ip_len, uint8_t *out, size_t out_cap) {
    if (!ip_ptr || ip_len == 0 || ip_len >= 64 || !out || out_cap == 0) {
        return 0;
    }
    char ip[64];
    memcpy(ip, ip_ptr, ip_len);
    ip[ip_len] = '\0';
    char host[192];
    peek_dns_only(ip, host, sizeof(host));
    size_t hlen = strlen(host);
    if (hlen == 0 || hlen > out_cap) {
        return 0;
    }
    memcpy(out, host, hlen);
    return (int32_t)hlen;
}

#define MAX_SOCKETS 1024
#define MAX_LISTEN_PORTS 256
#define MAX_HYPR_WINDOWS 256

typedef struct {
    char proto[8];
    char state[16];
    char local_ip[64];
    uint16_t local_port;
    char rem_ip[64];
    uint16_t rem_port;
    uint32_t uid;
    uint64_t inode;
    int pid;
    int has_window;
    char app_id[96];
    char app_name[96];
    char comm[64];
    char exe[256];
    char user_name[64];
    char host[192];
} RawSocket;

typedef struct {
    int pid;
    char cls[96];
} HyprWin;

static const char *tcp_state_name(unsigned int st) {
    switch (st) {
        case 0x01: return "ESTABLISHED";
        case 0x02: return "SYN_SENT";
        case 0x03: return "SYN_RECV";
        case 0x04: return "FIN_WAIT1";
        case 0x05: return "FIN_WAIT2";
        case 0x06: return "TIME_WAIT";
        case 0x07: return "CLOSE";
        case 0x08: return "CLOSE_WAIT";
        case 0x09: return "LAST_ACK";
        case 0x0A: return "LISTEN";
        case 0x0B: return "CLOSING";
        default: return "ACTIVE";
    }
}

static int parse_v4_endpoint(const char *tok, char *ip_out, size_t ip_cap, uint16_t *port_out, int *is_zero, int *is_loop) {
    const char *colon = strchr(tok, ':');
    if (!colon || (size_t)(colon - tok) != 8) {
        return 0;
    }
    char addr_hex[9];
    memcpy(addr_hex, tok, 8);
    addr_hex[8] = '\0';
    uint32_t raw = (uint32_t)strtoul(addr_hex, NULL, 16);
    unsigned long p = strtoul(colon + 1, NULL, 16);
    if (p > 65535) {
        return 0;
    }
    struct in_addr in;
    memcpy(&in.s_addr, &raw, 4);
    uint32_t host_order = ntohl(in.s_addr);
    *is_zero = (host_order == 0);
    *is_loop = ((host_order >> 24) == 127);
    *port_out = (uint16_t)p;
    if (!inet_ntop(AF_INET, &in, ip_out, (socklen_t)ip_cap)) {
        return 0;
    }
    return 1;
}

static int parse_v6_endpoint(const char *tok, char *ip_out, size_t ip_cap, uint16_t *port_out, int *is_zero, int *is_loop) {
    const char *colon = strchr(tok, ':');
    if (!colon || (size_t)(colon - tok) != 32) {
        return 0;
    }
    struct in6_addr in6;
    for (int k = 0; k < 4; k++) {
        char chunk[9];
        memcpy(chunk, tok + k * 8, 8);
        chunk[8] = '\0';
        uint32_t w = (uint32_t)strtoul(chunk, NULL, 16);
        memcpy(&in6.s6_addr[k * 4], &w, 4);
    }
    unsigned long p = strtoul(colon + 1, NULL, 16);
    if (p > 65535) {
        return 0;
    }
    *port_out = (uint16_t)p;
    if (IN6_IS_ADDR_V4MAPPED(&in6)) {
        struct in_addr in4;
        memcpy(&in4.s_addr, &in6.s6_addr[12], 4);
        uint32_t host_order = ntohl(in4.s_addr);
        *is_zero = (host_order == 0);
        *is_loop = ((host_order >> 24) == 127);
        if (!inet_ntop(AF_INET, &in4, ip_out, (socklen_t)ip_cap)) {
            return 0;
        }
        return 1;
    }
    *is_zero = IN6_IS_ADDR_UNSPECIFIED(&in6) ? 1 : 0;
    *is_loop = IN6_IS_ADDR_LOOPBACK(&in6) ? 1 : 0;
    if (!inet_ntop(AF_INET6, &in6, ip_out, (socklen_t)ip_cap)) {
        return 0;
    }
    return 1;
}

static int has_port(const uint16_t *ports, int count, uint16_t port) {
    for (int i = 0; i < count; i++) {
        if (ports[i] == port) {
            return 1;
        }
    }
    return 0;
}

static void read_proc_net_file(
    const char *path,
    const char *proto,
    int is_v6,
    int is_tcp,
    int pass,
    uint16_t *listen_ports,
    int *listen_count,
    RawSocket *socks,
    int *sock_count
) {
    FILE *fp = fopen(path, "re");
    if (!fp) {
        return;
    }
    char line[1024];
    if (!fgets(line, sizeof(line), fp)) {
        fclose(fp);
        return;
    }
    while (fgets(line, sizeof(line), fp) != NULL) {
        char local_tok[64];
        char rem_tok[64];
        unsigned int st = 0;
        unsigned int uid = 0;
        unsigned long long inode = 0;
        int matched = sscanf(
            line,
            " %*d: %63s %63s %x %*s %*s %*s %u %*d %llu",
            local_tok,
            rem_tok,
            &st,
            &uid,
            &inode
        );
        if (matched < 5) {
            continue;
        }
        char lip[64];
        char rip[64];
        uint16_t lport = 0;
        uint16_t rport = 0;
        int lzero = 0, lloop = 0, rzero = 0, rloop = 0;
        int ok = is_v6
            ? (parse_v6_endpoint(local_tok, lip, sizeof(lip), &lport, &lzero, &lloop) &&
               parse_v6_endpoint(rem_tok, rip, sizeof(rip), &rport, &rzero, &rloop))
            : (parse_v4_endpoint(local_tok, lip, sizeof(lip), &lport, &lzero, &lloop) &&
               parse_v4_endpoint(rem_tok, rip, sizeof(rip), &rport, &rzero, &rloop));
        if (!ok) {
            continue;
        }
        if (pass == 0) {
            if (is_tcp && st == 0x0A && lport > 0 && *listen_count < MAX_LISTEN_PORTS) {
                if (!has_port(listen_ports, *listen_count, lport)) {
                    listen_ports[(*listen_count)++] = lport;
                }
            }
            continue;
        }
        if (is_tcp && st == 0x0A) {
            continue;
        }
        if (rzero || rloop || lloop || rport == 0) {
            continue;
        }
        if (is_tcp && has_port(listen_ports, *listen_count, lport) && lport != rport) {
            continue;
        }
        if (*sock_count >= MAX_SOCKETS) {
            break;
        }
        RawSocket *s = &socks[(*sock_count)++];
        memset(s, 0, sizeof(*s));
        sanitize_copy(s->proto, sizeof(s->proto), proto);
        sanitize_copy(s->state, sizeof(s->state), is_tcp ? tcp_state_name(st) : (st == 0x01 ? "ESTABLISHED" : "ACTIVE"));
        sanitize_copy(s->local_ip, sizeof(s->local_ip), lip);
        s->local_port = lport;
        sanitize_copy(s->rem_ip, sizeof(s->rem_ip), rip);
        s->rem_port = rport;
        s->uid = uid;
        s->inode = (uint64_t)inode;
    }
    fclose(fp);
}

static int extract_json_str_field(const char *obj, size_t len, const char *key, char *out, size_t cap) {
    out[0] = '\0';
    size_t klen = strlen(key);
    for (size_t i = 0; i + klen + 3 < len; i++) {
        if (obj[i] == '"' && strncmp(obj + i + 1, key, klen) == 0 && obj[i + 1 + klen] == '"') {
            size_t p = i + 2 + klen;
            while (p < len && (obj[p] == ' ' || obj[p] == '\t' || obj[p] == '\n' || obj[p] == '\r')) {
                p++;
            }
            if (p >= len || obj[p] != ':') {
                continue;
            }
            p++;
            while (p < len && (obj[p] == ' ' || obj[p] == '\t' || obj[p] == '\n' || obj[p] == '\r')) {
                p++;
            }
            if (p >= len || obj[p] != '"') {
                continue;
            }
            p++;
            size_t j = 0;
            while (p < len && obj[p] != '"' && j + 1 < cap) {
                if (obj[p] == '\\' && p + 1 < len) {
                    p++;
                }
                out[j++] = obj[p++];
            }
            out[j] = '\0';
            return 1;
        }
    }
    return 0;
}

static int extract_json_int_field(const char *obj, size_t len, const char *key, int *val_out) {
    size_t klen = strlen(key);
    for (size_t i = 0; i + klen + 3 < len; i++) {
        if (obj[i] == '"' && strncmp(obj + i + 1, key, klen) == 0 && obj[i + 1 + klen] == '"') {
            size_t p = i + 2 + klen;
            while (p < len && (obj[p] == ' ' || obj[p] == '\t' || obj[p] == '\n' || obj[p] == '\r')) {
                p++;
            }
            if (p >= len || obj[p] != ':') {
                continue;
            }
            p++;
            while (p < len && (obj[p] == ' ' || obj[p] == '\t' || obj[p] == '\n' || obj[p] == '\r')) {
                p++;
            }
            if (p < len && (obj[p] == '-' || isdigit((unsigned char)obj[p]))) {
                *val_out = (int)strtol(obj + p, NULL, 10);
                return 1;
            }
        }
    }
    return 0;
}

static int query_hypr_windows(HyprWin *wins, int max_wins) {
    const char *sig = getenv("HYPRLAND_INSTANCE_SIGNATURE");
    if (!sig || sig[0] == '\0') {
        return 0;
    }
    char sock_path[512];
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    if (xdg && xdg[0] != '\0') {
        snprintf(sock_path, sizeof(sock_path), "%s/hypr/%s/.socket.sock", xdg, sig);
    } else {
        snprintf(sock_path, sizeof(sock_path), "/tmp/hypr/%s/.socket.sock", sig);
    }
    struct stat st;
    if (stat(sock_path, &st) != 0) {
        snprintf(sock_path, sizeof(sock_path), "/tmp/hypr/%s/.socket.sock", sig);
        if (stat(sock_path, &st) != 0) {
            return 0;
        }
    }
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) {
        return 0;
    }
    struct timeval tv;
    tv.tv_sec = 0;
    tv.tv_usec = 80000;
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    if (strlen(sock_path) >= sizeof(addr.sun_path)) {
        close(fd);
        return 0;
    }
    memcpy(addr.sun_path, sock_path, strlen(sock_path) + 1);
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(fd);
        return 0;
    }
    if (write(fd, "j/clients", 9) != 9) {
        close(fd);
        return 0;
    }
    size_t cap = 65536;
    size_t len = 0;
    char *buf = (char *)malloc(cap);
    if (!buf) {
        close(fd);
        return 0;
    }
    for (;;) {
        if (len + 8192 > cap) {
            if (cap >= 524288) {
                break;
            }
            size_t ncap = cap * 2;
            char *nb = (char *)realloc(buf, ncap);
            if (!nb) {
                break;
            }
            buf = nb;
            cap = ncap;
        }
        ssize_t n = read(fd, buf + len, cap - len - 1);
        if (n <= 0) {
            break;
        }
        len += (size_t)n;
    }
    close(fd);
    buf[len] = '\0';

    int count = 0;
    int depth = 0;
    int in_str = 0;
    size_t obj_start = 0;
    for (size_t i = 0; i < len && count < max_wins; i++) {
        char c = buf[i];
        if (in_str) {
            if (c == '\\' && i + 1 < len) {
                i++;
            } else if (c == '"') {
                in_str = 0;
            }
            continue;
        }
        if (c == '"') {
            in_str = 1;
        } else if (c == '{') {
            if (depth == 0) {
                obj_start = i;
            }
            depth++;
        } else if (c == '}') {
            depth--;
            if (depth == 0) {
                size_t olen = i - obj_start + 1;
                int pid = 0;
                if (extract_json_int_field(buf + obj_start, olen, "pid", &pid) && pid > 1) {
                    char cls[96];
                    if (!extract_json_str_field(buf + obj_start, olen, "class", cls, sizeof(cls)) || cls[0] == '\0') {
                        extract_json_str_field(buf + obj_start, olen, "initialClass", cls, sizeof(cls));
                    }
                    wins[count].pid = pid;
                    sanitize_copy(wins[count].cls, sizeof(wins[count].cls), cls);
                    count++;
                }
            }
        }
    }
    free(buf);
    return count;
}

static int read_small_file(const char *path, char *out, size_t cap) {
    out[0] = '\0';
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        return 0;
    }
    ssize_t n = read(fd, out, cap - 1);
    close(fd);
    if (n <= 0) {
        out[0] = '\0';
        return 0;
    }
    out[n] = '\0';
    return (int)n;
}

static int read_proc_stat_ppid_comm(int pid, int *ppid_out, char *comm_out, size_t comm_cap) {
    char path[64];
    char buf[1024];
    snprintf(path, sizeof(path), "/proc/%d/stat", pid);
    if (read_small_file(path, buf, sizeof(buf)) <= 0) {
        return 0;
    }
    char *lpar = strchr(buf, '(');
    char *rpar = strrchr(buf, ')');
    if (!lpar || !rpar || rpar <= lpar) {
        return 0;
    }
    size_t clen = (size_t)(rpar - lpar - 1);
    if (clen >= comm_cap) {
        clen = comm_cap - 1;
    }
    memcpy(comm_out, lpar + 1, clen);
    comm_out[clen] = '\0';
    char st = 0;
    int ppid = 0;
    if (sscanf(rpar + 2, "%c %d", &st, &ppid) != 2) {
        return 0;
    }
    *ppid_out = ppid;
    return 1;
}

static int is_session_root_comm(const char *comm) {
    if (!comm || comm[0] == '\0') {
        return 1;
    }
    if (strcmp(comm, "systemd") == 0 ||
        strcmp(comm, "init") == 0 ||
        strcmp(comm, "Hyprland") == 0 ||
        strcmp(comm, "hyprland") == 0 ||
        strcmp(comm, "qs") == 0 ||
        strcmp(comm, "quickshell") == 0 ||
        strcmp(comm, "dbus-daemon") == 0 ||
        strcmp(comm, "dbus-broker") == 0 ||
        strcmp(comm, "dbus-broker-lau") == 0) {
        return 1;
    }
    return 0;
}

static int is_generic_thread_comm(const char *comm) {
    if (!comm || comm[0] == '\0') {
        return 1;
    }
    if (strncmp(comm, "Socket ", 7) == 0 ||
        strncmp(comm, "ThreadPool", 10) == 0 ||
        strncmp(comm, "NetworkService", 14) == 0 ||
        strncmp(comm, "tokio-", 6) == 0 ||
        strncmp(comm, "reqwest-", 8) == 0 ||
        strncmp(comm, "pool-", 5) == 0 ||
        strncmp(comm, "gmain", 5) == 0 ||
        strncmp(comm, "gdbus", 5) == 0 ||
        strcmp(comm, "Web Content") == 0 ||
        strcmp(comm, "Isolated Web Co") == 0 ||
        strcmp(comm, "Privileged Cont") == 0) {
        return 1;
    }
    return 0;
}

static int is_generic_runtime_bin(const char *base) {
    if (!base || base[0] == '\0') {
        return 1;
    }
    if (strcmp(base, "electron") == 0 ||
        strncmp(base, "electron", 8) == 0 ||
        strcmp(base, "python") == 0 ||
        strncmp(base, "python3", 7) == 0 ||
        strcmp(base, "node") == 0 ||
        strcmp(base, "java") == 0 ||
        strcmp(base, "sh") == 0 ||
        strcmp(base, "bash") == 0 ||
        strcmp(base, "zsh") == 0 ||
        strcmp(base, "bwrap") == 0 ||
        strcmp(base, "ld-linux-x86-64.so.2") == 0) {
        return 1;
    }
    return 0;
}

static void pretty_app_name(const char *app_id, char *out, size_t cap) {
    static const char *const map[][2] = {
        {"firefox", "Firefox"},
        {"org.mozilla.firefox", "Firefox"},
        {"firefox-esr", "Firefox"},
        {"librewolf", "LibreWolf"},
        {"zen", "Zen Browser"},
        {"zen-bin", "Zen Browser"},
        {"chromium", "Chromium"},
        {"org.chromium.chromium", "Chromium"},
        {"chrome", "Google Chrome"},
        {"google-chrome", "Google Chrome"},
        {"google-chrome-stable", "Google Chrome"},
        {"brave", "Brave"},
        {"brave-browser", "Brave"},
        {"vivaldi", "Vivaldi"},
        {"vivaldi-bin", "Vivaldi"},
        {"code", "Visual Studio Code"},
        {"code-oss", "Code - OSS"},
        {"codium", "VSCodium"},
        {"cursor", "Cursor"},
        {"zed", "Zed"},
        {"zed-editor", "Zed"},
        {"discord", "Discord"},
        {"com.discordapp.discord", "Discord"},
        {"vesktop", "Vesktop"},
        {"equibop", "Equibop"},
        {"spotify", "Spotify"},
        {"com.spotify.client", "Spotify"},
        {"steam", "Steam"},
        {"steamwebhelper", "Steam"},
        {"telegram-desktop", "Telegram"},
        {"org.telegram.desktop", "Telegram"},
        {"slack", "Slack"},
        {"signal-desktop", "Signal"},
        {"thunderbird", "Thunderbird"},
        {"obs", "OBS Studio"},
        {"vlc", "VLC"},
        {"mpv", "mpv"},
        {"kitty", "Kitty"},
        {"foot", "Foot"},
        {"alacritty", "Alacritty"},
        {"konsole", "Konsole"},
        {"wezterm-gui", "WezTerm"},
        {"dolphin", "Dolphin"},
        {"git", "Git"},
        {"git-remote-https", "Git"},
        {"git-remote-http", "Git"},
        {"curl", "curl"},
        {"wget", "wget"},
        {"ssh", "SSH"},
        {"pacman", "Pacman"},
        {"flatpak", "Flatpak"},
        {"flatpak-oci-authenticator", "Flatpak"},
        {"networkmanager", "NetworkManager"},
        {"wpa_supplicant", "Wi-Fi Supplicant"},
        {"systemd-resolved", "System DNS Resolver"},
        {"systemd-timesyncd", "System Clock Sync"},
        {"avahi-daemon", "Local Device Discovery"},
        {"tailscaled", "Tailscale"},
        {"syncthing", "Syncthing"},
        {"kdeconnectd", "KDE Connect"},
        {"muda-store", "Muda Store"},
        {NULL, NULL}
    };
    char low[96];
    ascii_lower_copy(low, sizeof(low), app_id);
    for (int i = 0; map[i][0] != NULL; i++) {
        if (strcmp(low, map[i][0]) == 0) {
            sanitize_copy(out, cap, map[i][1]);
            return;
        }
    }
    const char *stem = app_id;
    const char *last_dot = strrchr(app_id, '.');
    if (last_dot && last_dot[1] != '\0' && strchr(app_id, '.') != last_dot) {
        stem = last_dot + 1;
    }
    sanitize_copy(out, cap, stem);
    int new_word = 1;
    for (size_t i = 0; out[i] != '\0'; i++) {
        if (out[i] == '-' || out[i] == '_') {
            out[i] = ' ';
            new_word = 1;
        } else if (new_word) {
            if (out[i] >= 'a' && out[i] <= 'z') {
                out[i] = (char)(out[i] - 32);
            }
            new_word = 0;
        }
    }
}

static void extract_cgroup_app(int pid, char *out, size_t cap) {
    out[0] = '\0';
    char path[64];
    char buf[1024];
    snprintf(path, sizeof(path), "/proc/%d/cgroup", pid);
    if (read_small_file(path, buf, sizeof(buf)) <= 0) {
        return;
    }
    const char *fp = strstr(buf, "app-flatpak-");
    if (fp) {
        fp += 12;
        size_t j = 0;
        while (fp[j] && fp[j] != '-' && fp[j] != '@' && fp[j] != '/' && fp[j] != '\n' && j + 1 < cap) {
            out[j] = fp[j];
            j++;
        }
        out[j] = '\0';
        return;
    }
}

static void extract_cmdline_hint(int pid, char *out, size_t cap) {
    out[0] = '\0';
    char path[64];
    snprintf(path, sizeof(path), "/proc/%d/cmdline", pid);
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        return;
    }
    char buf[2048];
    ssize_t n = read(fd, buf, sizeof(buf) - 1);
    close(fd);
    if (n <= 0) {
        return;
    }
    buf[n] = '\0';
    size_t pos = 0;
    int arg_idx = 0;
    while (pos < (size_t)n) {
        const char *arg = buf + pos;
        size_t alen = strlen(arg);
        pos += alen + 1;
        if (arg_idx++ == 0) {
            continue;
        }
        if (arg[0] == '-') {
            continue;
        }
        const char *prefixes[] = {"/usr/lib/", "/usr/share/", "/opt/", "/app/bin/", "/app/lib/", NULL};
        for (int p = 0; prefixes[p] != NULL; p++) {
            size_t plen = strlen(prefixes[p]);
            if (strncmp(arg, prefixes[p], plen) == 0) {
                const char *seg = arg + plen;
                size_t j = 0;
                char cand[96];
                while (seg[j] && seg[j] != '/' && seg[j] != ' ' && j + 1 < sizeof(cand)) {
                    cand[j] = seg[j];
                    j++;
                }
                cand[j] = '\0';
                if (!is_generic_runtime_bin(cand) && strcmp(cand, "resources") != 0 && strcmp(cand, "app.asar") != 0) {
                    sanitize_copy(out, cap, cand);
                    return;
                }
            }
        }
        const char *slash = strrchr(arg, '/');
        const char *base = slash ? (slash + 1) : arg;
        size_t blen = strlen(base);
        if (blen > 3 && strcmp(base + blen - 3, ".py") == 0) {
            char cand[96];
            size_t copy_len = blen - 3;
            if (copy_len >= sizeof(cand)) {
                copy_len = sizeof(cand) - 1;
            }
            memcpy(cand, base, copy_len);
            cand[copy_len] = '\0';
            if (cand[0] != '\0' && strcmp(cand, "__main__") != 0 && strcmp(cand, "main") != 0) {
                sanitize_copy(out, cap, cand);
                return;
            }
        }
    }
}

static int class_matches_app(const char *win_cls, const char *app_id) {
    if (!win_cls || win_cls[0] == '\0' || !app_id || app_id[0] == '\0') {
        return 0;
    }
    char lcls[96];
    char lapp[96];
    ascii_lower_copy(lcls, sizeof(lcls), win_cls);
    ascii_lower_copy(lapp, sizeof(lapp), app_id);
    if (strcmp(lcls, lapp) == 0) {
        return 1;
    }
    const char *dot = strrchr(lcls, '.');
    if (dot && strcmp(dot + 1, lapp) == 0) {
        return 1;
    }
    const char *adot = strrchr(lapp, '.');
    if (adot && strcmp(lcls, adot + 1) == 0) {
        return 1;
    }
    if (strcmp(lapp, "steamwebhelper") == 0 && strcmp(lcls, "steam") == 0) {
        return 1;
    }
    return 0;
}

static void resolve_uid_name(uint32_t uid, char *user_out, size_t cap) {
    char pwbuf[1024];
    struct passwd pw;
    struct passwd *res = NULL;
    if (getpwuid_r((uid_t)uid, &pw, pwbuf, sizeof(pwbuf), &res) == 0 && res && res->pw_name) {
        sanitize_copy(user_out, cap, res->pw_name);
    } else {
        snprintf(user_out, cap, "%u", uid);
    }
}

static void populate_process_info(
    int pid,
    const HyprWin *wins,
    int win_count,
    int *has_win_out,
    char *app_id_out,
    size_t app_id_cap,
    char *app_name_out,
    size_t app_name_cap,
    char *comm_out,
    size_t comm_cap,
    char *exe_out,
    size_t exe_cap
) {
    *has_win_out = 0;
    app_id_out[0] = '\0';
    app_name_out[0] = '\0';
    comm_out[0] = '\0';
    exe_out[0] = '\0';

    char path[64];
    char comm_raw[128];
    snprintf(path, sizeof(path), "/proc/%d/comm", pid);
    if (read_small_file(path, comm_raw, sizeof(comm_raw)) > 0) {
        sanitize_copy(comm_out, comm_cap, comm_raw);
    }

    char linkbuf[512];
    snprintf(path, sizeof(path), "/proc/%d/exe", pid);
    ssize_t elen = readlink(path, linkbuf, sizeof(linkbuf) - 1);
    if (elen > 0) {
        linkbuf[elen] = '\0';
        char *del = strstr(linkbuf, " (deleted)");
        if (del) {
            *del = '\0';
        }
        sanitize_copy(exe_out, exe_cap, linkbuf);
    }

    char matched_cls[96];
    matched_cls[0] = '\0';
    int cur = pid;
    for (int depth = 0; depth < 8 && cur > 1; depth++) {
        for (int w = 0; w < win_count; w++) {
            if (wins[w].pid == cur) {
                *has_win_out = 1;
                if (wins[w].cls[0] != '\0') {
                    sanitize_copy(matched_cls, sizeof(matched_cls), wins[w].cls);
                }
                break;
            }
        }
        int ppid = 0;
        char ccomm[64];
        if (!read_proc_stat_ppid_comm(cur, &ppid, ccomm, sizeof(ccomm))) {
            break;
        }
        if (depth > 0 && is_session_root_comm(ccomm)) {
            *has_win_out = (*has_win_out && matched_cls[0] != '\0') ? 1 : *has_win_out;
            break;
        }
        if (ppid <= 1 || is_session_root_comm(ccomm)) {
            break;
        }
        int next_ppid = 0;
        char pcomm[64];
        if (!read_proc_stat_ppid_comm(ppid, &next_ppid, pcomm, sizeof(pcomm)) || is_session_root_comm(pcomm)) {
            for (int w = 0; w < win_count; w++) {
                if (wins[w].pid == cur) {
                    *has_win_out = 1;
                    if (wins[w].cls[0] != '\0') {
                        sanitize_copy(matched_cls, sizeof(matched_cls), wins[w].cls);
                    }
                }
            }
            break;
        }
        cur = ppid;
    }

    const char *exe_base = "";
    if (exe_out[0] != '\0') {
        const char *slash = strrchr(exe_out, '/');
        exe_base = slash ? (slash + 1) : exe_out;
    }

    char cg_app[96];
    extract_cgroup_app(pid, cg_app, sizeof(cg_app));

    char cmd_hint[96];
    cmd_hint[0] = '\0';
    if (is_generic_runtime_bin(exe_base)) {
        extract_cmdline_hint(pid, cmd_hint, sizeof(cmd_hint));
    }

    if (matched_cls[0] != '\0' && (is_generic_runtime_bin(exe_base) || is_generic_thread_comm(comm_out))) {
        sanitize_copy(app_id_out, app_id_cap, matched_cls);
    } else if (cg_app[0] != '\0') {
        sanitize_copy(app_id_out, app_id_cap, cg_app);
    } else if (cmd_hint[0] != '\0') {
        sanitize_copy(app_id_out, app_id_cap, cmd_hint);
    } else if (matched_cls[0] != '\0') {
        sanitize_copy(app_id_out, app_id_cap, matched_cls);
    } else if (exe_base[0] != '\0' && !is_generic_runtime_bin(exe_base)) {
        sanitize_copy(app_id_out, app_id_cap, exe_base);
    } else if (!is_generic_thread_comm(comm_out) && comm_out[0] != '\0') {
        sanitize_copy(app_id_out, app_id_cap, comm_out);
    } else if (exe_base[0] != '\0') {
        sanitize_copy(app_id_out, app_id_cap, exe_base);
    } else {
        snprintf(app_id_out, app_id_cap, "pid-%d", pid);
    }

    if (!(*has_win_out)) {
        for (int w = 0; w < win_count; w++) {
            if (class_matches_app(wins[w].cls, app_id_out) || class_matches_app(wins[w].cls, exe_base)) {
                *has_win_out = 1;
                break;
            }
        }
    }

    if (strcmp(app_id_out, "steamwebhelper") == 0) {
        sanitize_copy(app_id_out, app_id_cap, "steam");
    } else if (strcmp(app_id_out, "git-remote-https") == 0 || strcmp(app_id_out, "git-remote-http") == 0) {
        sanitize_copy(app_id_out, app_id_cap, "git");
    }

    pretty_app_name(app_id_out, app_name_out, app_name_cap);
}

static void map_inodes_to_procs(RawSocket *socks, int sock_count, const HyprWin *wins, int win_count) {
    pid_t self_pid = getpid();
    int remaining = 0;
    for (int i = 0; i < sock_count; i++) {
        if (socks[i].inode > 0) {
            remaining++;
        }
    }
    if (remaining > 0) {
        DIR *proc_dir = opendir("/proc");
        if (proc_dir) {
            struct dirent *pent;
            while ((pent = readdir(proc_dir)) != NULL && remaining > 0) {
                if (!isdigit((unsigned char)pent->d_name[0])) {
                    continue;
                }
                int pid = atoi(pent->d_name);
                if (pid <= 0) {
                    continue;
                }
                char fd_dir_path[64];
                snprintf(fd_dir_path, sizeof(fd_dir_path), "/proc/%d/fd", pid);
                DIR *fd_dir = opendir(fd_dir_path);
                if (!fd_dir) {
                    continue;
                }
                int info_loaded = 0;
                int has_win = 0;
                char app_id[96];
                char app_name[96];
                char comm[64];
                char exe[256];
                struct dirent *fent;
                while ((fent = readdir(fd_dir)) != NULL && remaining > 0) {
                    if (fent->d_name[0] == '.') {
                        continue;
                    }
                    char lpath[128];
                    char target[128];
                    snprintf(lpath, sizeof(lpath), "/proc/%d/fd/%s", pid, fent->d_name);
                    ssize_t llen = readlink(lpath, target, sizeof(target) - 1);
                    if (llen <= 9) {
                        continue;
                    }
                    target[llen] = '\0';
                    if (strncmp(target, "socket:[", 8) != 0) {
                        continue;
                    }
                    uint64_t ino = (uint64_t)strtoull(target + 8, NULL, 10);
                    if (ino == 0) {
                        continue;
                    }
                    for (int i = 0; i < sock_count; i++) {
                        if (socks[i].inode == ino && socks[i].pid == 0) {
                            if ((pid_t)pid == self_pid) {
                                socks[i].pid = -1;
                                remaining--;
                                continue;
                            }
                            if (!info_loaded) {
                                populate_process_info(
                                    pid,
                                    wins,
                                    win_count,
                                    &has_win,
                                    app_id,
                                    sizeof(app_id),
                                    app_name,
                                    sizeof(app_name),
                                    comm,
                                    sizeof(comm),
                                    exe,
                                    sizeof(exe)
                                );
                                info_loaded = 1;
                            }
                            socks[i].pid = pid;
                            socks[i].has_window = has_win;
                            sanitize_copy(socks[i].app_id, sizeof(socks[i].app_id), app_id);
                            sanitize_copy(socks[i].app_name, sizeof(socks[i].app_name), app_name);
                            sanitize_copy(socks[i].comm, sizeof(socks[i].comm), comm);
                            sanitize_copy(socks[i].exe, sizeof(socks[i].exe), exe);
                            remaining--;
                        }
                    }
                }
                closedir(fd_dir);
            }
            closedir(proc_dir);
        }
    }

    for (int i = 0; i < sock_count; i++) {
        if (socks[i].pid < 0) {
            continue;
        }
        resolve_uid_name(socks[i].uid, socks[i].user_name, sizeof(socks[i].user_name));
        if (socks[i].pid == 0 && socks[i].inode > 0) {
            if (strcmp(socks[i].user_name, "systemd-resolve") == 0) {
                sanitize_copy(socks[i].app_id, sizeof(socks[i].app_id), "systemd-resolved");
                sanitize_copy(socks[i].app_name, sizeof(socks[i].app_name), "System DNS Resolver");
                sanitize_copy(socks[i].comm, sizeof(socks[i].comm), "systemd-resolved");
            } else if (strcmp(socks[i].user_name, "systemd-timesync") == 0) {
                sanitize_copy(socks[i].app_id, sizeof(socks[i].app_id), "systemd-timesyncd");
                sanitize_copy(socks[i].app_name, sizeof(socks[i].app_name), "System Clock Sync");
                sanitize_copy(socks[i].comm, sizeof(socks[i].comm), "systemd-timesyncd");
            } else if (strcmp(socks[i].user_name, "avahi") == 0) {
                sanitize_copy(socks[i].app_id, sizeof(socks[i].app_id), "avahi-daemon");
                sanitize_copy(socks[i].app_name, sizeof(socks[i].app_name), "Local Device Discovery");
                sanitize_copy(socks[i].comm, sizeof(socks[i].comm), "avahi-daemon");
            } else if (socks[i].uid == 0) {
                sanitize_copy(socks[i].app_id, sizeof(socks[i].app_id), "system");
                sanitize_copy(socks[i].app_name, sizeof(socks[i].app_name), "System Service");
                sanitize_copy(socks[i].comm, sizeof(socks[i].comm), "root");
            } else {
                sanitize_copy(socks[i].app_id, sizeof(socks[i].app_id), socks[i].user_name);
                pretty_app_name(socks[i].user_name, socks[i].app_name, sizeof(socks[i].app_name));
                sanitize_copy(socks[i].comm, sizeof(socks[i].comm), socks[i].user_name);
            }
        }
    }
}

int32_t muda_netmon_scan(int32_t wait_dns_ms, uint8_t *out, size_t out_cap) {
    if (!out || out_cap == 0) {
        return -1;
    }
    refresh_etc_hosts();

    RawSocket *socks = (RawSocket *)calloc(MAX_SOCKETS, sizeof(RawSocket));
    if (!socks) {
        return -1;
    }
    uint16_t listen_ports[MAX_LISTEN_PORTS];
    int listen_count = 0;
    int sock_count = 0;

    read_proc_net_file("/proc/net/tcp", "tcp", 0, 1, 0, listen_ports, &listen_count, socks, &sock_count);
    read_proc_net_file("/proc/net/tcp6", "tcp6", 1, 1, 0, listen_ports, &listen_count, socks, &sock_count);

    read_proc_net_file("/proc/net/tcp", "tcp", 0, 1, 1, listen_ports, &listen_count, socks, &sock_count);
    read_proc_net_file("/proc/net/tcp6", "tcp6", 1, 1, 1, listen_ports, &listen_count, socks, &sock_count);
    read_proc_net_file("/proc/net/udp", "udp", 0, 0, 1, listen_ports, &listen_count, socks, &sock_count);
    read_proc_net_file("/proc/net/udp6", "udp6", 1, 0, 1, listen_ports, &listen_count, socks, &sock_count);

    HyprWin wins[MAX_HYPR_WINDOWS];
    int win_count = query_hypr_windows(wins, MAX_HYPR_WINDOWS);

    map_inodes_to_procs(socks, sock_count, wins, win_count);

    for (int i = 0; i < sock_count; i++) {
        if (socks[i].pid < 0) {
            continue;
        }
        lookup_or_enqueue_dns(socks[i].rem_ip, socks[i].host, sizeof(socks[i].host));
    }

    if (wait_dns_ms > 0) {
        struct timespec deadline;
        clock_gettime(CLOCK_REALTIME, &deadline);
        deadline.tv_sec += wait_dns_ms / 1000;
        deadline.tv_nsec += (long)(wait_dns_ms % 1000) * 1000000L;
        if (deadline.tv_nsec >= 1000000000L) {
            deadline.tv_sec += 1;
            deadline.tv_nsec -= 1000000000L;
        }
        pthread_mutex_lock(&g_dns_mu);
        while (g_dns_inflight > 0) {
            if (pthread_cond_timedwait(&g_dns_done_cv, &g_dns_mu, &deadline) == ETIMEDOUT) {
                break;
            }
        }
        pthread_mutex_unlock(&g_dns_mu);

        for (int i = 0; i < sock_count; i++) {
            if (socks[i].pid < 0 || socks[i].host[0] != '\0') {
                continue;
            }
            peek_dns_only(socks[i].rem_ip, socks[i].host, sizeof(socks[i].host));
        }
    }

    size_t pos = 0;
    for (int i = 0; i < sock_count; i++) {
        RawSocket *s = &socks[i];
        if (s->pid < 0) {
            continue;
        }
        char row[1280];
        int n = snprintf(
            row,
            sizeof(row),
            "%s\t%s\t%s\t%u\t%s\t%u\t%s\t%d\t%u\t%d\t%s\t%s\t%s\t%s\t%s\n",
            s->proto,
            s->state,
            s->local_ip,
            (unsigned int)s->local_port,
            s->rem_ip,
            (unsigned int)s->rem_port,
            s->host,
            s->pid,
            s->uid,
            s->has_window,
            s->app_id,
            s->app_name,
            s->comm,
            s->exe,
            s->user_name
        );
        if (n <= 0) {
            continue;
        }
        if (pos + (size_t)n > out_cap) {
            break;
        }
        memcpy(out + pos, row, (size_t)n);
        pos += (size_t)n;
    }

    free(socks);
    return (int32_t)pos;
}
