# Stage 1 — Network Isolation

Goal: give the domain controller its own private subnet that nothing on the
home LAN can reach directly, while still allowing outbound internet access
for Windows Update and general use.

## Approach

Rather than VLAN tagging (not supported by the Nest WiFi mesh) or bridging
the VM straight onto the existing LAN, this uses an **internal-only Proxmox
bridge** with the Proxmox host itself acting as router/NAT gateway.

## 1. Create the isolated bridge

On the Proxmox host, edit `/etc/network/interfaces` and add:

```
auto vmbr1
iface vmbr1 inet static
    address 10.10.10.1/24
    bridge-ports none
    bridge-stp off
    bridge-fd 0
```

`bridge-ports none` is what makes this internal-only — no physical NIC is
attached, so nothing outside Proxmox itself can reach this bridge.

Apply without a reboot:

```bash
ifreload -a
```

Verify:

```bash
ip addr show vmbr1
# should show UP, inet 10.10.10.1/24
```

## 2. Enable IP forwarding

```bash
echo "net.ipv4.ip_forward=1" >> /etc/sysctl.conf
sysctl -p
```

Verify:

```bash
cat /proc/sys/net/ipv4/ip_forward
# should return 1
```

## 3. Add the NAT (MASQUERADE) rule

First confirm the LAN-facing bridge and its IP:

```bash
ip addr show vmbr0
```

Then add the rule — this rewrites the source address of anything leaving
`10.10.10.0/24` via `vmbr0` so it looks like normal traffic from the Proxmox
host's own LAN IP:

```bash
iptables -t nat -A POSTROUTING -s 10.10.10.0/24 -o vmbr0 -j MASQUERADE
```

Verify:

```bash
iptables -t nat -L POSTROUTING -n -v
# should show MASQUERADE, source 10.10.10.0/24, out vmbr0
```

## 4. Persist the rule across reboots

```bash
apt update && apt install -y iptables-persistent
# choose "Yes" to save current IPv4 rules when prompted
```

Confirm it saved:

```bash
cat /etc/iptables/rules.v4
```

## Result

At this point, any VM attached to `vmbr1` with a static IP in
`10.10.10.0/24` (gateway `10.10.10.1`) can reach the internet, but nothing
on the `192.168.86.x` home network can initiate a connection into that
subnet — full isolation with outbound-only access.
