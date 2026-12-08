#!/usr/bin/env bash
# ============================================================
# zivpn-http-turbo.sh
# Specialized tuning for ZIVPN UDP tunneling and HTTP-CUSTOM
# throughput on H+ / 4G / LTE links.
#
# Run AFTER netboost.sh apply, then reboot.
#
# Usage:
#   sudo bash extras/zivpn-http-turbo.sh apply
#   sudo bash extras/zivpn-http-turbo.sh status
#   sudo bash extras/zivpn-http-turbo.sh restore
# ============================================================

set -euo pipefail

SYSCTL_DIR="/etc/sysctl.d"
TURBO_CONF="${SYSCTL_DIR}/98-netboost-turbo.conf"
LIMITS_CONF="/etc/security/limits.d/99-netboost.conf"
BACKUP_ROOT="/root/netboost-backups"
BACKUP_DIR="${BACKUP_ROOT}/turbo-$(date +%Y%m%d-%H%M%S)"

if [[ -t 1 ]]; then
    C_G="\033[32m"; C_Y="\033[33m"; C_R="\033[31m"
    C_C="\033[36m"; C_0="\033[0m"; C_BOLD="\033[1m"
else
    C_G=""; C_Y=""; C_R=""; C_C=""; C_0=""; C_BOLD=""
fi

log()  { printf "${C_C}[turbo]${C_0} %s\n" "$*"; }
ok()   { printf "${C_G}[ ok  ]${C_0} %s\n" "$*"; }
warn() { printf "${C_Y}[warn]${C_0} %s\n" "$*"; }
die()  { printf "${C_R}[fail]${C_0} %s\n" "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Run as root."

backup() {
    mkdir -p "$BACKUP_DIR"
    [[ -f "$TURBO_CONF"  ]] && cp -a "$TURBO_CONF"  "${BACKUP_DIR}/" || true
    [[ -f "$LIMITS_CONF" ]] && cp -a "$LIMITS_CONF" "${BACKUP_DIR}/" || true
    ok "Backup: $BACKUP_DIR"
}

write_sysctl() {
    cat > "$TURBO_CONF" <<'EOF'
# ============================================================
# OnePesewa NetBoost — ZIVPN / HTTP-CUSTOM turbo profile
# Layered on top of 99-netboost.conf.
# ============================================================

# ---- File descriptors ----
fs.file-max = 1048576
fs.nr_open  = 1048576

# ---- UDP buffers (ZIVPN is UDP) ----
net.core.rmem_max       = 33554432
net.core.wmem_max       = 33554432
net.core.rmem_default   = 1048576
net.core.wmem_default   = 1048576
net.core.optmem_max     = 33554432
net.core.netdev_max_backlog = 32768

net.ipv4.udp_mem        = 65536 131072 262144
net.ipv4.udp_rmem_min   = 16384
net.ipv4.udp_wmem_min   = 16384

net.unix.max_dgram_qlen = 1024

# ---- TCP tuning for HTTP-CUSTOM ----
net.ipv4.tcp_rmem       = 4096 262144 33554432
net.ipv4.tcp_wmem       = 4096 262144 33554432
net.ipv4.tcp_mem        = 65536 131072 262144

net.ipv4.tcp_notsent_lowat = 16384
net.ipv4.tcp_user_timeout  = 60000
net.ipv4.tcp_retries2      = 8

net.ipv4.tcp_mtu_probing   = 2
net.ipv4.tcp_base_mss      = 1024

# ---- Conntrack (guarded — some kernels lack the module) ----
net.netfilter.nf_conntrack_max                     = 524288
net.netfilter.nf_conntrack_tcp_timeout_established = 1200
net.netfilter.nf_conntrack_tcp_timeout_time_wait   = 30
net.netfilter.nf_conntrack_udp_timeout             = 60
net.netfilter.nf_conntrack_udp_timeout_stream      = 180

# ---- Socket backlog ----
net.core.somaxconn         = 16384
net.ipv4.tcp_max_syn_backlog = 16384
net.ipv4.tcp_max_tw_buckets  = 400000

# ---- VM ----
vm.swappiness             = 5
vm.dirty_ratio            = 15
vm.dirty_background_ratio = 5
vm.overcommit_memory      = 1
EOF
    ok "Turbo sysctl: $TURBO_CONF"
}

write_limits() {
    mkdir -p "$(dirname "$LIMITS_CONF")"
    cat > "$LIMITS_CONF" <<'EOF'
*    soft nofile 1048576
*    hard nofile 1048576
root soft nofile 1048576
root hard nofile 1048576
EOF
    ok "Limits: $LIMITS_CONF"

    [[ -f /etc/pam.d/common-session ]] && \
        grep -q 'pam_limits.so' /etc/pam.d/common-session || \
        echo 'session required pam_limits.so' >> /etc/pam.d/common-session

    [[ -f /etc/pam.d/login ]] && \
        grep -q 'pam_limits.so' /etc/pam.d/login || \
        echo 'session required pam_limits.so' >> /etc/pam.d/login
}

load_conntrack() {
    modprobe nf_conntrack 2>/dev/null || true
    if [[ -f /proc/sys/net/netfilter/nf_conntrack_max ]]; then
        ok "nf_conntrack available"
    else
        warn "nf_conntrack not available — conntrack limits will be skipped (harmless)"
    fi
}

# Strip out netfilter.* lines when the module is not loaded so sysctl doesn't error.
filter_conntrack_lines() {
    if [[ ! -f /proc/sys/net/netfilter/nf_conntrack_max ]]; then
        sed -i '/^net\.netfilter\./d' "$TURBO_CONF"
        warn "Removed netfilter.* lines (conntrack module not present)"
    fi
}

apply() {
    log "Applying ZIVPN / HTTP-CUSTOM turbo tuning"
    backup
    load_conntrack
    write_sysctl
    filter_conntrack_lines
    write_limits

    if command -v sysctl >/dev/null 2>&1; then
        sysctl --system >/dev/null 2>&1 || true
        ok "sysctl reloaded"
    fi

    log "REBOOT REQUIRED so new file descriptor limits take effect."
}

show_status() {
    printf "\n${C_BOLD}ZIVPN / HTTP-CUSTOM turbo status${C_0}\n\n"
    printf "  kernel               : %s\n" "$(uname -r)"
    printf "  fs.file-max          : %s\n" "$(cat /proc/sys/fs/file-max 2>/dev/null || echo n/a)"
    printf "  current nofile limit : %s\n" "$(ulimit -n)"
    printf "  conntrack max        : %s\n" "$(cat /proc/sys/net/netfilter/nf_conntrack_max 2>/dev/null || echo 'n/a')"
    printf "  conntrack count      : %s\n" "$(cat /proc/sys/net/netfilter/nf_conntrack_count 2>/dev/null || echo n/a)"

    printf "\n  --- buffers ---\n"
    printf "  net.core.rmem_max    : %s\n" "$(sysctl -n net.core.rmem_max)"
    printf "  net.core.wmem_max    : %s\n" "$(sysctl -n net.core.wmem_max)"
    printf "  tcp_rmem             : %s\n" "$(sysctl -n net.ipv4.tcp_rmem)"
    printf "  tcp_wmem             : %s\n" "$(sysctl -n net.ipv4.tcp_wmem)"
    printf "  udp_mem              : %s\n" "$(sysctl -n net.ipv4.udp_mem 2>/dev/null || echo n/a)"

    printf "\n  --- tunnel-relevant ---\n"
    printf "  tcp_mtu_probing      : %s\n" "$(sysctl -n net.ipv4.tcp_mtu_probing)"
    printf "  tcp_notsent_lowat    : %s\n" "$(sysctl -n net.ipv4.tcp_notsent_lowat)"
    printf "  congestion_control   : %s\n" "$(sysctl -n net.ipv4.tcp_congestion_control)"
    printf "  default_qdisc        : %s\n" "$(sysctl -n net.core.default_qdisc)"

    printf "\n  --- tunnel processes ---\n"
    local p pid maxfd
    for p in zivpn sshd dropbear nginx; do
        pid="$(pgrep -x "$p" 2>/dev/null | head -n1 || true)"
        if [[ -n "$pid" ]]; then
            maxfd="$(awk '/Max open files/ {print $4}' "/proc/$pid/limits" 2>/dev/null || echo n/a)"
            ok "process '$p' (pid $pid) Max open files: $maxfd"
        fi
    done
    printf "\n"
}

restore() {
    local latest
    latest="$(ls -1d "${BACKUP_ROOT}"/turbo-* 2>/dev/null | sort | tail -n1 || true)"
    [[ -n "$latest" ]] || die "No turbo backup found"
    rm -f "$TURBO_CONF" "$LIMITS_CONF"
    sysctl --system >/dev/null 2>&1 || true
    ok "Turbo tuning removed. Reboot recommended."
}

main() {
    case "${1:-apply}" in
        apply)   apply ;;
        status)  show_status ;;
        restore) restore ;;
        *) echo "usage: $0 [apply|status|restore]" >&2; exit 1 ;;
    esac
}
main "$@"
