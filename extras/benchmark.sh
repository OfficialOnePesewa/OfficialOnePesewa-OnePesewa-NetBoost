#!/usr/bin/env bash
# ============================================================
# benchmark.sh — multi-stream throughput test
#
# Usage:
#   bash benchmark.sh                 # 3 streams, 15 s
#   bash benchmark.sh 5 30            # 5 streams, 30 s
#   bash benchmark.sh 3 15 <url>
# ============================================================

set -euo pipefail

STREAMS="${1:-3}"
SECONDS_PER="${2:-15}"
URL="${3:-https://speed.cloudflare.com/__down?bytes=1000000000}"

if [[ -t 1 ]]; then
    C_G="\033[32m"; C_C="\033[36m"; C_0="\033[0m"; C_BOLD="\033[1m"
else
    C_G=""; C_C=""; C_0=""; C_BOLD=""
fi

log() { printf "${C_C}[bench]${C_0} %s\n" "$*"; }
ok()  { printf "${C_G}[ ok  ]${C_0} %s\n" "$*"; }

command -v curl >/dev/null || { echo "curl required"; exit 1; }
command -v awk  >/dev/null || { echo "awk required"; exit 1; }

log "Streams      : $STREAMS"
log "Duration/str : ${SECONDS_PER}s"
log "URL          : $URL"
printf "\n"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pids=()
for i in $(seq 1 "$STREAMS"); do
    (
        curl -s -o /dev/null \
            --max-time "$SECONDS_PER" \
            -w '%{speed_download} %{size_download}\n' \
            "$URL" > "${TMP}/s${i}.out" 2>/dev/null || true
    ) &
    pids+=($!)
done

for p in "${pids[@]}"; do wait "$p" || true; done

total_bps=0; total_bytes=0
printf "${C_BOLD}%-10s %-15s %-15s${C_0}\n" "stream" "MB/s" "Mbps"
for i in $(seq 1 "$STREAMS"); do
    read -r sp sz < "${TMP}/s${i}.out" 2>/dev/null || { sp=0; sz=0; }
    mbs="$(awk -v b="$sp" 'BEGIN{printf "%.2f", b/1000000}')"
    mbps="$(awk -v b="$sp" 'BEGIN{printf "%.2f", b*8/1000000}')"
    printf "%-10s %-15s %-15s\n" "s$i" "$mbs" "$mbps"
    total_bps="$(awk -v a="$total_bps" -v b="$sp" 'BEGIN{print a+b}')"
    total_bytes="$(awk -v a="$total_bytes" -v b="$sz" 'BEGIN{print a+b}')"
done

printf "\n"
ok "Aggregate: $(awk -v b="$total_bps" 'BEGIN{printf "%.2f", b/1000000}') MB/s ($(awk -v b="$total_bps" 'BEGIN{printf "%.2f", b*8/1000000}') Mbps)"
ok "Total    : $(awk -v b="$total_bytes" 'BEGIN{printf "%.2f", b/1000000}') MB"
