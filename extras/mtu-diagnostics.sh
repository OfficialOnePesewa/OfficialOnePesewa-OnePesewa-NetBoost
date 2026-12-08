#!/usr/bin/env bash
# ============================================================
# mtu-diagnostics.sh — find the highest MTU your path supports
#
# Usage:
#   sudo bash mtu-diagnostics.sh              # default 8.8.8.8
#   sudo bash mtu-diagnostics.sh <host>
#   sudo bash mtu-diagnostics.sh <host> <iface>
# ============================================================

set -euo pipefail

TARGET="${1:-8.8.8.8}"
IFACE="${2:-}"

if [[ -t 1 ]]; then
    C_G="\033[32m"; C_Y="\033[33m"; C_R="\033[31m"
    C_C="\033[36m"; C_0="\033[0m"; C_BOLD="\033[1m"
else
    C_G=""; C_Y=""; C_R=""; C_C=""; C_0=""; C_BOLD=""
fi

log()  { printf "${C_C}[mtu]${C_0} %s\n" "$*"; }
ok()   { printf "${C_G}[ ok ]${C_0} %s\n" "$*"; }
warn() { printf "${C_Y}[warn]${C_0} %s\n" "$*"; }
die()  { printf "${C_R}[fail]${C_0} %s\n" "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Run as root."
command -v ping >/dev/null || die "ping is required."

log "Target: $TARGET"
ping -c 1 -W 2 "$TARGET" >/dev/null 2>&1 || die "Target unreachable"

PING_DF_FLAG=""
if ping -c 1 -M do -s 1 -W 2 "$TARGET" >/dev/null 2>&1; then
    PING_DF_FLAG="-M do"
elif ping -c 1 -D -s 1 -W 2 "$TARGET" >/dev/null 2>&1; then
    PING_DF_FLAG="-D"
else
    die "Cannot set DF bit with this ping"
fi
ok "Using DF flag: $PING_DF_FLAG"

low=0; high=9000; best=0
while (( low <= high )); do
    mid=$(( (low + high) / 2 ))
    if ping -c 1 -s "$mid" $PING_DF_FLAG -W 2 "$TARGET" >/dev/null 2>&1; then
        best=$mid; low=$(( mid + 1 ))
    else
        high=$(( mid - 1 ))
    fi
done

(( best > 0 )) || die "All DF packets failed — path filters ICMP"
path_mtu=$(( best + 28 ))

printf "\n"
ok "Largest payload: ${best} bytes"
ok "Path MTU       : ${path_mtu} bytes"

if [[ -z "$IFACE" ]]; then
    IFACE="$(ip route show default 2>/dev/null | awk '/default/ {print $5; exit}')"
fi
if [[ -n "$IFACE" ]]; then
    current="$(ip link show "$IFACE" 2>/dev/null | awk '/mtu/ {for(i=1;i<=NF;i++) if($i=="mtu") print $(i+1)}')"
    log "Interface $IFACE MTU: ${current:-unknown}"
    if [[ -n "$current" ]] && (( path_mtu < current )); then
        warn "Suggested: sudo ip link set dev $IFACE mtu $path_mtu"
    else
        ok "Current MTU is safe."
    fi
fi

printf "\n${C_BOLD}Tunnel MTU hints${C_0}\n"
printf "  WireGuard IPv4 : %s\n" "$(( path_mtu - 60 ))"
printf "  WireGuard IPv6 : %s\n" "$(( path_mtu - 80 ))"
printf "  GRE            : %s\n" "$(( path_mtu - 24 ))"
printf "  IPIP           : %s\n" "$(( path_mtu - 20 ))"
printf "  PPPoE          : %s\n" "$(( path_mtu - 8  ))"
printf "\n"

(( path_mtu < 1400 )) && \
    warn "Path MTU < 1400 — likely cause of 'connected but no data'"
