# dc01-lab — Isolated Windows Server AD DS Lab

A self-contained Active Directory domain controller built on Proxmox, running on
a fully isolated internal network with NAT'd internet access. Part of an
ongoing homelab focused on practical IT infrastructure and cybersecurity
skills.

## Overview

| | |
|---|---|
| **Hypervisor** | Proxmox VE |
| **Guest OS** | Windows Server 2022 (Evaluation) |
| **Domain** | `lab.local` |
| **DC hostname** | `dc01-lab` |
| **Network** | `10.10.10.0/24` on isolated bridge `vmbr1` |
| **Gateway** | `10.10.10.1` (Proxmox host) |
| **Internet access** | Yes, via NAT/MASQUERADE through `vmbr0` |
| **Isolation** | No physical NIC on `vmbr1` — nothing on the home LAN can reach this subnet directly |

## Why this setup

The goal was a domain controller that behaves like a real internal
environment — reachable from nowhere on the home network, but still able to
patch itself — rather than either fully air-gapped (unrealistic, can't
Windows Update) or bridged onto the main LAN (defeats the point of practicing
network segmentation).

## Architecture

```
                    Internet
                        │
                 [Nest WiFi mesh]
                  192.168.86.x
                        │
                     vmbr0 (192.168.86.100)
                        │
                 ┌──────┴──────┐
                 │  Proxmox    │
                 │  (NAT/      │
                 │  forwarding)│
                 └──────┬──────┘
                     vmbr1 (10.10.10.1)
                  [isolated, no physical NIC]
                        │
                 ┌──────┴──────┐
                 │  dc01-lab   │
                 │ 10.10.10.10 │
                 │ Server 2022 │
                 │   AD DS     │
                 └─────────────┘
```

## Build stages

1. [Network isolation](docs/01-network-isolation.md) — isolated Proxmox
   bridge, IP forwarding, NAT rule
2. [VM build](docs/02-vm-build.md) — VM creation, VirtIO drivers, Windows
   Server install
3. [AD DS promotion](docs/03-ad-ds-promotion.md) — role install, forest
   promotion, health verification

## Scripts

- [`scripts/get-isos.sh`](scripts/get-isos.sh) — pulls the current release of
  each ISO used across the homelab (Ubuntu Server, Debian, Kali, OPNsense,
  Security Onion, Rocky Linux), auto-detecting the latest version each run
  and cleaning up superseded files so nothing piles up.

## Known quirks

- `dcdiag` output on a fresh Server 2022 eval install is riddled with
  `EvtFormatMessage failed, error 15033` / `Resource ID not found` noise.
  This is a missing MUI (language resource) rendering bug, not an actual
  test failure — the underlying checks (Advertising, SYSVOL/NETLOGON shares,
  FSMO roles, KCC replication, services) all passed correctly underneath it.

## Status

- [x] Isolated network with internet access via NAT
- [x] Windows Server 2022 installed with VirtIO drivers
- [x] AD DS installed, forest `lab.local` promoted
- [x] Health-checked via `dcdiag`
- [ ] DNS forwarders configured for internet name resolution
- [ ] OU structure + test accounts
- [ ] Second VM joined to domain (client-side proof)
- [ ] GPOs
