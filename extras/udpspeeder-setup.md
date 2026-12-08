# UDPspeeder Setup Guide

**Use case:** very lossy H+ or congested 4G/LTE links. UDPspeeder adds Forward Error Correction (FEC) to UDP traffic so lost packets are reconstructed instead of retransmitted.

**Do NOT run for plain browsing** — this is for VoIP, WebRTC, live streaming, games.

---

## Install on Debian / Ubuntu

```bash
sudo apt-get update
sudo apt-get install -y wget tar
mkdir -p /opt/udpspeeder && cd /opt/udpspeeder

VER="20230206.0"
wget -O udpspeeder.tar.gz \
  "https://github.com/wangyu-/UDPspeeder/releases/download/${VER}/udpspeeder_binaries_${VER}.tar.gz"

tar xzf udpspeeder.tar.gz
install -m 0755 speederv2_amd64 /usr/local/bin/speederv2
```

(Use `speederv2_arm64` on `aarch64`, `speederv2_arm` on `armv7l`.)

---

## Test run

VPS:
```bash
speederv2 -s -l 0.0.0.0:4096 -f 20:10 --mode 0 --timeout 8
```

Client:
```bash
speederv2 -c -l 0.0.0.0:PORT -r VPS_IP:4096 -f 20:10 --mode 0
```

---

## systemd service

`/etc/systemd/system/udpspeeder.service`:

```ini
[Unit]
Description=UDPspeeder FEC tunnel
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/bin/speederv2 -s -l 0.0.0.0:4096 -f 20:10 --mode 0 --timeout 8
Restart=always
RestartSec=2
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now udpspeeder
sudo ufw allow 4096/udp   # or firewall-cmd equivalent
```

---

## FEC ratio

| Link quality | `-f` | Overhead |
|---|---|---|
| Clean 4G (2-5 % loss)    | `10:1`  | ~10 % |
| Typical H+ (5-15 %)      | `20:5`  | ~25 % |
| Very lossy (15-30 %)     | `20:10` | ~50 % |
| Congested LTE at peak    | `30:15` | ~50 % |

Start at `20:5`, increase if stalls persist.

---

## Interop with netboost.sh

- `netboost.sh` → kernel tuning, helps all traffic
- `udpspeeder` → FEC, helps only routed UDP flows

Run `netboost.sh` first, reboot, then layer `udpspeeder` for VoIP/streaming/game traffic.

---

## Alternative: Hysteria2

For a **full tunnel** on unstable mobile, see [Hysteria2](https://v2.hysteria.network/) — QUIC-based, often outperforms TCP VPNs on 4G/LTE.
