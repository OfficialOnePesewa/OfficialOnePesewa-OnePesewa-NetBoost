# OnePesewa NetBoost

**VPS network optimization for streaming, VoIP, downloading, ZIVPN UDP tunneling, and HTTP-CUSTOM on weak H+ / 4G / LTE links.**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Shell: bash](https://img.shields.io/badge/shell-bash-4EAA25.svg)](netboost.sh)

---

## 🚀 One-line install

```bash
curl -fsSL https://raw.githubusercontent.com/OfficialOnePesewa/OnePesewa-NetBoost/main/install.sh | sudo bash
```

The installer:

1. Detects your distro
2. Installs missing base tools
3. Downloads the scripts to `/opt/OnePesewa-NetBoost`
4. Applies base + turbo tuning
5. Prompts for reboot

### Installer flags

```bash
# Non-interactive (auto-reboot in 10 s):
curl -fsSL .../install.sh | sudo bash -s -- --yes

# Base only (no ZIVPN/HTTP-CUSTOM turbo layer):
curl -fsSL .../install.sh | sudo bash -s -- --base-only

# Turbo only (skip base):
curl -fsSL .../install.sh | sudo bash -s -- --turbo-only

# Skip reboot prompt:
curl -fsSL .../install.sh | sudo bash -s -- --no-reboot
```

---

## 📦 Manual install

```bash
git clone https://github.com/OfficialOnePesewa/OnePesewa-NetBoost.git
cd OnePesewa-NetBoost

sudo bash netboost.sh apply
sudo bash extras/zivpn-http-turbo.sh apply
sudo reboot
```

After reboot:

```bash
sudo bash netboost.sh status
sudo bash extras/zivpn-http-turbo.sh status
bash extras/measure-mbps.sh 200
```

---

## 🎯 What this does

| Symptom | Fix applied |
|---|---|
| Slow throughput on mobile | BBR + fq congestion control |
| Downloads break mid-transfer | TCP keepalive + `tcp_user_timeout` |
| Streaming buffers / stalls | UDP buffers + notsent_lowat |
| VoIP choppy | Deeper backlog + UDP buffer enlargement |
| ZIVPN stalls at high speed | `rmem_max=32 MB` + `LimitNOFILE=1048576` |
| HTTP-CUSTOM slow | ChaCha20 cipher + no compression + MTU probing |
| "Connected but no data" on 4G | `tcp_mtu_probing=2` + `tcp_base_mss=1024` |
| High jitter / tower handoff | `tcp_tw_reuse` + shorter FIN timeout |

---

## 📁 Files

```
OnePesewa-NetBoost/
├── install.sh                      # online one-shot installer
├── netboost.sh                     # main tuning script
├── README.md
├── LICENSE
└── extras/
    ├── zivpn-http-turbo.sh         # ZIVPN + HTTP-CUSTOM turbo layer
    ├── mtu-diagnostics.sh          # path MTU discovery
    ├── benchmark.sh                # multi-stream throughput test
    ├── measure-mbps.sh             # single-shot Mbps measurement
    ├── tune-zivpn-server.md        # systemd + config for ZIVPN
    ├── tune-http-custom.md         # SSH/WS tuning for HTTP-CUSTOM
    └── udpspeeder-setup.md         # FEC tunnel for very lossy links
```

---

## 🛠 Commands

| Command | Action |
|---|---|
| `sudo bash netboost.sh apply` | Apply base tuning, backup old config |
| `sudo bash netboost.sh status` | Show current kernel values |
| `sudo bash netboost.sh benchmark` | Quick 10 s throughput test |
| `sudo bash netboost.sh restore` | Roll back to latest backup |
| `sudo bash extras/zivpn-http-turbo.sh apply` | Apply turbo layer |
| `sudo bash extras/zivpn-http-turbo.sh status` | Show turbo values + tunnel FD limits |
| `sudo bash extras/zivpn-http-turbo.sh restore` | Remove turbo layer |
| `bash extras/measure-mbps.sh 200` | Measure 200 MB download in Mbps |
| `bash extras/benchmark.sh 5 30` | 5 streams × 30 s throughput test |
| `sudo bash extras/mtu-diagnostics.sh` | Find the correct MTU for your path |

---

## ✅ Requirements

- **Root**
- **bash**
- **Kernel ≥ 4.9** for BBR (Debian 11+, Ubuntu 20.04+, RHEL 8+, Alpine 3.12+)
- **KVM / Xen / bare metal** for full effect. OpenVZ / LXC / Docker often block BBR — script warns and continues.

The scripts never touch running services. They only write `/etc/sysctl.d/*.conf` and `/etc/security/limits.d/99-netboost.conf`.

---

## 🔧 Compatibility

| Distro | Status |
|---|---|
| Debian 11 / 12 | ✅ |
| Ubuntu 20.04 / 22.04 / 24.04 | ✅ |
| RHEL 8 / 9, Rocky, Alma, CentOS Stream | ✅ |
| Alpine 3.16+ | ✅ |
| Arch / Manjaro | ✅ |
| OpenVZ / LXC / Docker | ⚠️ Partial (BBR usually blocked) |

---

## 📊 Expected gains

| Setup | ZIVPN streaming | HTTP-CUSTOM |
|---|---|---|
| Untuned VPS | 3-8 Mbps | 2-5 Mbps |
| + `netboost.sh` | 15-40 Mbps | 8-20 Mbps |
| + `zivpn-http-turbo.sh` | 25-80 Mbps | 12-35 Mbps |
| + server config guides | 40-150+ Mbps | 20-60 Mbps |
| + UDPspeeder FEC | +30-80 % | +20-50 % |

**Caveat:** mobile carrier throttling sets a hard ceiling. If native phone speedtest gives 15 Mbps, no tunnel will exceed ~15 Mbps sustained — tuning removes *tunnel overhead* to get you closer to the raw link.

---

## 🛡 Safety

- Timestamped backups in `/root/netboost-backups/<timestamp>/` on every `apply`
- Roll back any time: `sudo bash netboost.sh restore`
- **Keep a rescue console open** on first run (provider VNC / web console)
- All settings are conservative; no security features are disabled

---

## 📖 Further reading

- [`extras/tune-zivpn-server.md`](extras/tune-zivpn-server.md) — file descriptors, GOMAXPROCS, conntrack, notrack
- [`extras/tune-http-custom.md`](extras/tune-http-custom.md) — cipher, compression, sshd limits, Dropbear
- [`extras/udpspeeder-setup.md`](extras/udpspeeder-setup.md) — FEC for very lossy links

---

## 📜 License

MIT — see [LICENSE](LICENSE).
