# Stage 2 — VM Build

Goal: create the Windows Server VM, attached to the isolated `vmbr1`
network, with the drivers it needs to actually boot and install.

## VM configuration

| Setting | Value |
|---|---|
| Name | `dc01-lab` |
| OS type | Windows 11/2022 (covers Server 2022 correctly in Proxmox's dropdown) |
| Machine | q35 |
| BIOS | UEFI (`efidisk0`) + TPM (`tpmstate0`) |
| CPU | 2 cores |
| Memory | 8192 MB |
| Disk | 60GB, SCSI (VirtIO SCSI single) |
| Network | `net0`: VirtIO, bridge = `vmbr1` |

60GB is a practical minimum for a DC — AD DS, SYSVOL, and logs need room to
grow.

## VirtIO drivers

Because both the disk controller and NIC are VirtIO (better performance than
emulated IDE/e1000, but not natively supported by Windows Setup), the
VirtIO driver ISO needs to be attached as a second CD-ROM before first boot:

```bash
cd /var/lib/vz/template/iso
curl -L -o virtio-win.iso \
  https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso
```

Attach it in the Proxmox UI: VM → Hardware → Add → CD/DVD Drive → Storage
`local` → ISO image `virtio-win.iso`.

## Installation

Standard Windows Server Setup, with two driver-load points:

1. **Disk selection screen** — the disk list will be empty since Windows
   has no built-in VirtIO SCSI driver. Load driver → Browse → the VirtIO
   ISO → `vioscsi` → `2k22` → `amd64`.
2. **Post-install, Device Manager** — the network adapter shows as an
   unrecognized "Ethernet Controller" under Other devices until its driver
   is loaded the same way: `NetKVM` → `2k22` → `amd64`.

Choose the edition **with Desktop Experience** (not Server Core) for the
first DC build — full GUI makes AD DS configuration much more
straightforward.

## Static IP

Once the NIC driver is loaded:

```
IP address:      10.10.10.10
Subnet mask:      255.255.255.0
Default gateway:  10.10.10.1
Preferred DNS:    1.1.1.1   (temporary, until AD DS/DNS is installed — see Stage 3)
```

## Verification

```
ipconfig            # confirm 10.10.10.10 is set
ping 10.10.10.1      # confirm reachability to the Proxmox gateway
```

Confirm real internet access works (not just ICMP, which can be blocked
independently of actual connectivity) by browsing in Edge or running
Windows Update.
