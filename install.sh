#!/usr/bin/env bash
# ============================================================
# OnePesewa NetBoost — online installer
#
# Usage (one-liner):
#   curl -fsSL https://raw.githubusercontent.com/OfficialOnePesewa/OnePesewa-NetBoost/main/install.sh | sudo bash
#
# Or with flags:
#   bash install.sh --base-only     # only netboost.sh
#   bash install.sh --turbo-only    # only zivpn-http-turbo.sh
#   bash install.sh --no-reboot     # skip reboot prompt
#   bash install.sh --yes           # non-interactive
# ============================================================

set -euo pipefail

REPO="OfficialOnePesewa/OnePesewa-NetBoost"
BRANCH="main"
RAW="https://raw.githubusercontent.com/${REPO}/${BRANCH}"
INSTALL_DIR="/opt/OnePesewa-NetBoost"

MODE="full"
DO_REBOOT_PROMPT=1
ASSUME_YES=0

if [[ -t 1 ]]; then
    C_G="\033[32m"; C_Y="\033[33m"; C_R="\033[31m"
    C_C="\033[36m"; C_0="\033[0m"; C_BOLD="\033[1m"
else
    C_G=""; C_Y=""; C_R=""; C_C=""; C_0=""; C_BOLD=""
fi

log()  { printf "${C_C}[install]${C_0} %s\n" "$*"; }
ok()   { printf "${C_G}[  ok   ]${C_0} %s\n" "$*"; }
warn() { printf "${C_Y}[ warn  ]${C_0} %s\n" "$*"; }
die()  { printf "${C_R}[ fail  ]${C_0} %s\n" "$*" >&2; exit 1; }

for arg in "$@"; do
    case "$arg" in
        --base-only)   MODE="base" ;;
        --turbo-only)  MODE="turbo" ;;
        --no-reboot)   DO_REBOOT_PROMPT=0 ;;
        --yes|-y)      ASSUME_YES=1 ;;
        --help|-h)
            sed -n '2,16p' "$0"; exit 0 ;;
        *) die "Unknown argument: $arg" ;;
    esac
done

[[ $EUID -eq 0 ]] || die "Run as root:  sudo bash install.sh"

require() {
    command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1"
}

detect_distro() {
    if [[ -f /etc/os-release ]]; then
        . /etc/os-release
        echo "${ID:-unknown} ${VERSION_ID:-}"
    else
        echo "unknown"
    fi
}

install_base_tools() {
    local distro
    distro="$(detect_distro | awk '{print $1}')"
    local need=()
    for c in curl awk sed grep sysctl; do
        command -v "$c" >/dev/null 2>&1 || need+=("$c")
    done
    ((${#need[@]})) || { ok "Base tools already present"; return 0; }

    log "Installing missing tools: ${need[*]}"
    case "$distro" in
        debian|ubuntu|linuxmint|pop)
            apt-get update -qq
            apt-get install -y -qq curl coreutils gawk procps iproute2 ;;
        fedora|rhel|centos|rocky|almalinux)
            if command -v dnf >/dev/null; then
                dnf install -y -q curl coreutils gawk procps-ng iproute
            else
                yum install -y -q curl coreutils gawk procps-ng iproute
            fi ;;
        alpine)
            apk add --no-cache curl coreutils gawk procps iproute2 bash ;;
        arch|manjaro|endeavouros)
            pacman -Sy --noconfirm --needed curl coreutils gawk procps-ng iproute2 bash ;;
        *)
            warn "Unknown distro; assuming base tools are present";;
    esac
    ok "Base tools ready"
}

fetch_file() {
    local rel="$1"
    local dest="${INSTALL_DIR}/${rel}"
    mkdir -p "$(dirname "$dest")"
    if curl -fsSL --retry 3 --retry-delay 2 "${RAW}/${rel}" -o "$dest"; then
        chmod +x "$dest" 2>/dev/null || true
        ok "Fetched $rel"
    else
        die "Failed to fetch $rel from ${RAW}"
    fi
}

banner() {
    printf "\n${C_BOLD}"
    cat <<'ASCII'
  ___             ___              _   _      _   ____            _
 / _ \ _ __   ___| _ \ ___ ___  __| | | \ | ___| |_| __ )  ___  ___| |_
| | | | '_ \ / _ \  _// _/ __|/ _` | |  \|/ _ \ __|  _ \ / _ \/ __| __|
| |_| | | | |  __/ | |  __\__ \ (_| | | |\  __/ |_| |_) | (_) \__ \ |_
 \___/|_| |_|\___|_| \___|___/\__,_| |_| \___|\__|____/ \___/|___/\__|
ASCII
    printf "${C_0}\n"
    printf "  OnePesewa NetBoost — VPS network tuning for ZIVPN / HTTP-CUSTOM\n\n"
}

main() {
    banner
    log "Repository : $REPO ($BRANCH)"
    log "Install dir: $INSTALL_DIR"
    log "Mode       : $MODE"
    log "Distro     : $(detect_distro)"
    log "Kernel     : $(uname -r)"

    install_base_tools

    mkdir -p "$INSTALL_DIR/extras"

    case "$MODE" in
        full)
            fetch_file "netboost.sh"
            fetch_file "extras/zivpn-http-turbo.sh"
            fetch_file "extras/mtu-diagnostics.sh"
            fetch_file "extras/benchmark.sh"
            fetch_file "extras/measure-mbps.sh"
            ;;
        base)
            fetch_file "netboost.sh"
            ;;
        turbo)
            fetch_file "extras/zivpn-http-turbo.sh"
            ;;
    esac

    printf "\n"
    if [[ "$MODE" == "full" || "$MODE" == "base" ]]; then
        log "Applying base tuning..."
        bash "${INSTALL_DIR}/netboost.sh" apply
    fi

    if [[ "$MODE" == "full" || "$MODE" == "turbo" ]]; then
        printf "\n"
        log "Applying ZIVPN / HTTP-CUSTOM turbo tuning..."
        bash "${INSTALL_DIR}/extras/zivpn-http-turbo.sh" apply
    fi

    printf "\n"
    ok "Installation complete. Scripts available under: $INSTALL_DIR"

    if [[ $DO_REBOOT_PROMPT -eq 1 ]]; then
        printf "\n"
        warn "A reboot is REQUIRED so fq qdisc, BBR, and file descriptor limits take effect."
        if [[ $ASSUME_YES -eq 1 ]]; then
            log "Rebooting in 10 seconds (--yes given)..."
            sleep 10
            reboot
        else
            read -r -p "Reboot now? [y/N]: " ans
            case "$ans" in
                [yY]|[yY][eE][sS])
                    log "Rebooting..."
                    reboot ;;
                *)
                    warn "Skipped reboot. Run 'sudo reboot' when ready." ;;
            esac
        fi
    fi

    cat <<EOF

${C_BOLD}Quick reference after reboot${C_0}
  sudo bash ${INSTALL_DIR}/netboost.sh status
  sudo bash ${INSTALL_DIR}/extras/zivpn-http-turbo.sh status
  bash ${INSTALL_DIR}/extras/benchmark.sh
  bash ${INSTALL_DIR}/extras/measure-mbps.sh 200

Docs: https://github.com/${REPO}
EOF
}

main "$@"
