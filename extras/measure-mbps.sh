#!/usr/bin/env bash
# ============================================================
# measure-mbps.sh — measure real tunnel throughput
#
# Run on VPS for VPS-side, or on client (Termux) with tunnel
# active for tunnel-side throughput.
#
# Usage:
#   bash measure-mbps.sh                    # 100 MB
#   bash measure-mbps.sh 500                # 500 MB
#   bash measure-mbps.sh 100 <custom-url>
# ============================================================

set -euo pipefail

MB="${1:-100}"
URL="${2:-https://speed.cloudflare.com/__down?bytes=$((MB*1024*1024))}"

command -v curl >/dev/null || { echo "curl required"; exit 1; }

echo "Target : $URL"
echo "Size   : ${MB} MB"
echo "Testing..."
echo

result="$(curl -o /dev/null -s \
    --max-time 120 \
    -w '%{speed_download} %{time_total} %{size_download}\n' \
    "$URL" 2>&1 || true)"

read -r spd secs bytes <<<"$result"

[[ "${spd:-}" =~ ^[0-9.]+$ ]] || { echo "Download failed." >&2; exit 1; }

mbps="$(awk -v b="$spd" 'BEGIN{printf "%.2f", b*8/1000000}')"
mbs="$(awk -v b="$spd" 'BEGIN{printf "%.2f", b/1000000}')"
mbytes="$(awk -v b="$bytes" 'BEGIN{printf "%.1f", b/1000000}')"

printf "\n  Time    : %s s\n"  "$secs"
printf "  Bytes   : %s MB\n"   "$mbytes"
printf "  Average : %s MB/s  (%s Mbps)\n\n" "$mbs" "$mbps"

if (( $(awk -v m="$mbps" 'BEGIN{print (m<5)}') )); then
    echo "  ⚠  Below 5 Mbps — check kernel settings + MTU."
elif (( $(awk -v m="$mbps" 'BEGIN{print (m<20)}') )); then
    echo "  ⚠  5-20 Mbps — typical for weak H+. Consider UDPspeeder FEC."
else
    echo "  ✅ Above 20 Mbps — good for HD streaming."
fi
