/*
 * ra-deprecate: send IPv6 Router Advertisements on a LAN interface that
 * deprecate (preferred lifetime 0) old prefixes, so clients stop using stale
 * WAN/previous prefixes and switch to the wglite tunnel prefix.
 *
 * Usage: ra-deprecate <iface> <interval-sec> <prefix/64>...
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <errno.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <netinet/in.h>
#include <arpa/inet.h>

#define MAX_PFX 32
static volatile sig_atomic_t stop_flag = 0;
static void on_sig(int s) { (void)s; stop_flag = 1; }

static uint32_t add16(uint32_t sum, const uint8_t *p, size_t n) {
    while (n > 1) {
        sum += ((uint32_t)p[0] << 8) | p[1];
        p += 2;
        n -= 2;
    }
    if (n)
        sum += ((uint32_t)p[0] << 8);
    return sum;
}

static uint16_t icmp6_csum(const struct in6_addr *src, const struct in6_addr *dst,
                           const uint8_t *msg, size_t len) {
    uint32_t sum = 0;
    uint8_t pseudo[8];
    uint32_t l = htonl((uint32_t)len);
    memset(pseudo, 0, sizeof pseudo);
    memcpy(pseudo, &l, 4);
    pseudo[7] = 58; /* ICMPv6 */
    sum = add16(sum, (const uint8_t *)src, 16);
    sum = add16(sum, (const uint8_t *)dst, 16);
    sum = add16(sum, pseudo, 8);
    sum = add16(sum, msg, len);
    while (sum >> 16)
        sum = (sum & 0xffff) + (sum >> 16);
    return (uint16_t)~sum;
}

static int parse_prefix(const char *s, struct in6_addr *out) {
    char buf[128];
    char *slash;
    snprintf(buf, sizeof buf, "%s", s);
    slash = strchr(buf, '/');
    if (!slash)
        return -1;
    if (atoi(slash + 1) != 64)
        return -1;
    *slash = 0;
    return inet_pton(AF_INET6, buf, out) == 1 ? 0 : -1;
}

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: %s <iface> <interval> <prefix/64>...\n", argv[0]);
        return 2;
    }
    const char *ifname = argv[1];
    int interval = atoi(argv[2]);
    if (interval < 5)
        interval = 60;
    int npfx = argc - 3;
    if (npfx > MAX_PFX)
        npfx = MAX_PFX;
    struct in6_addr pfx[MAX_PFX];
    for (int i = 0; i < npfx; i++) {
        if (parse_prefix(argv[3 + i], &pfx[i]) != 0) {
            fprintf(stderr, "bad prefix (need IPv6 /64): %s\n", argv[3 + i]);
            return 2;
        }
    }
    unsigned ifindex = if_nametoindex(ifname);
    if (!ifindex) {
        perror("if_nametoindex");
        return 1;
    }
    struct in6_addr ll;
    memset(&ll, 0, sizeof ll);
    struct ifaddrs *ifas = NULL;
    if (getifaddrs(&ifas) != 0) {
        perror("getifaddrs");
        return 1;
    }
    for (struct ifaddrs *ifa = ifas; ifa; ifa = ifa->ifa_next) {
        if (ifa->ifa_addr && ifa->ifa_addr->sa_family == AF_INET6 &&
            strcmp(ifa->ifa_name, ifname) == 0) {
            struct sockaddr_in6 *s6 = (struct sockaddr_in6 *)ifa->ifa_addr;
            if (IN6_IS_ADDR_LINKLOCAL(&s6->sin6_addr)) {
                ll = s6->sin6_addr;
                break;
            }
        }
    }
    freeifaddrs(ifas);
    if (IN6_IS_ADDR_UNSPECIFIED(&ll)) {
        fprintf(stderr, "no link-local address on %s\n", ifname);
        return 1;
    }
    int fd = socket(AF_INET6, SOCK_RAW, IPPROTO_ICMPV6);
    if (fd < 0) {
        perror("socket");
        return 1;
    }
    int hops = 255;
    setsockopt(fd, IPPROTO_IPV6, IPV6_MULTICAST_HOPS, &hops, sizeof hops);
    setsockopt(fd, IPPROTO_IPV6, IPV6_UNICAST_HOPS, &hops, sizeof hops);
    setsockopt(fd, IPPROTO_IPV6, IPV6_MULTICAST_IF, &ifindex, sizeof ifindex);
    struct sockaddr_in6 src;
    memset(&src, 0, sizeof src);
    src.sin6_family = AF_INET6;
    src.sin6_addr = ll;
    src.sin6_scope_id = ifindex;
    if (bind(fd, (struct sockaddr *)&src, sizeof src) != 0) {
        perror("bind");
        close(fd);
        return 1;
    }
    struct sockaddr_in6 dst;
    memset(&dst, 0, sizeof dst);
    dst.sin6_family = AF_INET6;
    inet_pton(AF_INET6, "ff02::1", &dst.sin6_addr);
    dst.sin6_scope_id = ifindex;
    size_t pktlen = 16 + (size_t)npfx * 32;
    uint8_t pkt[16 + MAX_PFX * 32];
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = on_sig;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    int count = 0;
    while (!stop_flag) {
        memset(pkt, 0, sizeof pkt);
        pkt[0] = 134; /* ICMPv6 Router Advertisement */
        pkt[4] = 64;  /* Cur Hop Limit */
        pkt[5] = 0;   /* Flags */
        pkt[6] = 0x07;
        pkt[7] = 0x08; /* Router Lifetime = 1800s */
        uint8_t *p = pkt + 16;
        for (int i = 0; i < npfx; i++) {
            p[0] = 3;    /* Prefix Information */
            p[1] = 4;    /* length = 4 * 8 bytes */
            p[2] = 64;   /* prefix length */
            p[3] = 0xC0; /* L=1, A=1 */
            /* Valid Lifetime = 0, Preferred Lifetime = 0 -> deprecate */
            memcpy(p + 16, &pfx[i], 16);
            p += 32;
        }
        uint16_t csum = icmp6_csum(&ll, &dst.sin6_addr, pkt, pktlen);
        pkt[2] = csum >> 8;
        pkt[3] = csum & 0xff;
        if (sendto(fd, pkt, pktlen, 0, (struct sockaddr *)&dst, sizeof dst) < 0) {
            perror("sendto");
        } else if (count < 3) {
            fprintf(stderr, "sent deprecation RA on %s (%d prefixes)\n", ifname, npfx);
            fflush(stderr);
        }
        count++;
        int wait_s = (count <= 3) ? 1 : interval;
        for (int t = 0; t < wait_s && !stop_flag; t++)
            sleep(1);
    }
    close(fd);
    return 0;
}
