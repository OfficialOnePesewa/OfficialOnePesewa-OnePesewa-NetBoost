# Tuning the ZIVPN server for maximum Mbps

The kernel tuning in `netboost.sh` + `zivpn-http-turbo.sh` sets the ceiling. These server settings let ZIVPN reach it.

---

## 1. Raise file descriptors in the ZIVPN systemd unit

The most common silent bottleneck. Default `LimitNOFILE=1024` caps you at ~1024 streams and slows large downloads.

Edit `/etc/systemd/system/zivpn.service`:

```ini
[Unit]
Description=ZIVPN UDP tunnel
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=nobody
ExecStart=/usr/local/bin/zivpn server -c /etc/zivpn/config.json
Restart=always
RestartSec=2

# ---- CRITICAL FOR THROUGHPUT ----
LimitNOFILE=1048576
LimitNPROC=1048576
LimitCORE=infinity

Nice=-5
IOSchedulingClass=best-effort
IOSchedulingPriority=0

Environment="GOMAXPROCS=4"
Environment="GOGC=200"

[Install]
WantedBy=multi-user.target
```

`GOGC=200` reduces Go GC pauses. `GOMAXPROCS` should equal your vCPU count.

```bash
sudo systemctl daemon-reload
sudo systemctl restart zivpn
```

---

## 2. Verify the limit

```bash
ZPID=$(pgrep -x zivpn | head -n1)
grep -i 'open files' /proc/$ZPID/limits
# expect: Max open files  1048576  1048576  files
```

If still 1024, add to `/etc/systemd/system.conf`:

```ini
DefaultLimitNOFILE=1048576
```

Then `systemctl daemon-reexec && systemctl restart zivpn`.

---

## 3. Tune ZIVPN's UDP socket buffer

If your build exposes buffer settings in `/etc/zivpn/config.json`:

```json
{
  "server": {
    "listen": "0.0.0.0:5667",
    "udp_buffer_size": 8388608,
    "worker_threads": 4,
    "max_sessions": 4096
  }
}
```

The kernel defaults from `zivpn-http-turbo.sh` (`rmem_max=32 MB`) still apply.

---

## 4. Pin to dedicated CPU cores (high-load VPS)

```bash
sudo systemctl edit zivpn
```

```ini
[Service]
CPUAffinity=0 1
```

---

## 5. MTU on the listener

```bash
bash extras/mtu-diagnostics.sh <client-ip>
sudo ip link set dev eth0 mtu 1400
```

---

## 6. Firewall: drop conntrack for UDP tunnel port

```bash
# nftables
nft add rule inet filter input udp dport 5667 notrack
nft add rule inet filter output udp sport 5667 notrack

# iptables
iptables -t raw -I PREROUTING -p udp --dport 5667 -j NOTRACK
iptables -t raw -I OUTPUT     -p udp --sport 5667 -j NOTRACK
```

5-15 % throughput gain at high packet rates.

---

## 7. Realistic throughput

| VPS | Mobile link | Expected Mbps |
|---|---|---|
| 1 vCPU, 1 GB | Clean 4G | 25-60 |
| 1 vCPU, 1 GB | Weak H+ | 8-20 |
| 2 vCPU, 2 GB | Clean 4G | 60-150 |
| 2 vCPU, 2 GB | Weak H+ | 15-40 |
| 4 vCPU, 4 GB | Clean 4G | 150-400 |

The **mobile link is usually the bottleneck** at >100 Mbps.

---

## 8. Diagnose the actual bottleneck

```bash
# CPU during download
top -b -d1 | grep -E 'zivpn|Cpu'

# UDP packet counters
watch -n1 'ss -uan | grep -c 5667'

# Kernel drops
watch -n1 'cat /proc/net/udp | awk "{if (\$NF != 0) print}"'

# Conntrack full
dmesg | grep -i 'conntrack table full' | tail -5
```

- CPU at 100 % on one core → bigger VPS or multi-thread build
- Drops in `/proc/net/udp` → buffers or MTU
- Conntrack full → apply §6
