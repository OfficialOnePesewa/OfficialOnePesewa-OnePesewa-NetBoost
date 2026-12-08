# Tuning HTTP-CUSTOM payloads for maximum Mbps

HTTP-CUSTOM (HTTP Injector / HTTP Custom / HA Tunnel) wraps SSH over WebSocket or HTTP CONNECT. Bottlenecks:

1. Payload header size
2. TLS handshake cost
3. SSH cipher choice
4. MTU mismatch ← biggest cause of "connected but slow"

---

## 1. Keep the payload header small

Aim for **under 300 bytes** total. Avoid long User-Agents, cookie stacks, nested subprotocols.

```http
CONNECT example.com:443 HTTP/1.1[crlf]
Host: example.com[crlf]
User-Agent: Mozilla/5.0[crlf]
Upgrade: websocket[crlf]
Connection: Upgrade[crlf]
[crlf]
```

~150 bytes vs 500+ for padded payloads.

---

## 2. Use ChaCha20-Poly1305 cipher

`aes128-ctr` is slow on ARM phones. Edit `/etc/ssh/sshd_config`:

```ini
Ciphers chacha20-poly1305@openssh.com,aes128-gcm@openssh.com,aes256-gcm@openssh.com
MACs hmac-sha2-256-etm@openssh.com,umac-128-etm@openssh.com
KexAlgorithms curve25519-sha256,curve25519-sha256@libssh.org
```

Then `sudo systemctl restart sshd`. 20-40 % gain on Android.

---

## 3. Disable SSH compression

```ini
# /etc/ssh/sshd_config
Compression no
```

Saves CPU, no benefit on already-compressed video/audio.

---

## 4. Align MTU

HTTP-CUSTOM wraps `TCP → TLS → WS → SSH → payload`. Each layer adds bytes. On a 4G link at MTU 1420, effective SSH MTU falls to **1320-1360**.

```bash
sudo ip link set dev eth0 mtu 1400
```

Verify from phone (Termux):
```bash
ping -s 1400 -M do example.com
```

---

## 5. Raise sshd limits

```ini
# /etc/ssh/sshd_config
MaxStartups 100:30:500
MaxSessions 50
MaxAuthTries 3
LoginGraceTime 20
ClientAliveInterval 30
ClientAliveCountMax 3
```

Then `sudo systemctl restart sshd`.

---

## 6. Dropbear alternative

For 1 vCPU VPS:

```bash
sudo apt install dropbear
sudo sed -i 's/^NO_START=1/NO_START=0/' /etc/default/dropbear
sudo systemctl restart dropbear
```

~30 % less CPU per connection than OpenSSH.

---

## 7. Realistic throughput

| VPS | Mobile link | Expected Mbps |
|---|---|---|
| 1 vCPU, 1 GB | Clean 4G | 15-40 |
| 1 vCPU, 1 GB | Weak H+ | 5-15 |
| 2 vCPU, 2 GB | Clean 4G | 40-100 |
| 2 vCPU, 2 GB | Weak H+ | 10-25 |

HTTP-CUSTOM is slower than ZIVPN by design (SSH + TLS + WS overhead).

---

## 8. Diagnose

```bash
top -b -n1 | grep -E 'sshd|dropbear|nginx'
ss -tn state established '( sport = :22 or sport = :443 )' | wc -l
netstat -s | grep -E 'listen|overflow'
```
