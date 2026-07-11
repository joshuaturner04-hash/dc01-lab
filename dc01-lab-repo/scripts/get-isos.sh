#!/usr/bin/env bash
#
# get-isos.sh — grabs the core ISOs for a Proxmox homelab
#
# Covers: Ubuntu Server LTS, Debian stable netinst, Kali Linux,
#         OPNsense, Security Onion, Rocky Linux
#
# Windows Server Eval is NOT automated here — Microsoft gates it behind a
# registration form (name/email) that generates a one-time signed download
# URL, so it can't be scripted without you grabbing that link yourself.
# Instructions for that step are printed at the end.
#
# Every distro here auto-detects its CURRENT release rather than a
# hardcoded version, and before downloading, any older file for that
# same distro sitting in DEST gets deleted — so re-running this after
# a new point release drops won't leave stale duplicates behind.
#
# Usage:
#   chmod +x get-isos.sh
#   ./get-isos.sh
#
# Optional: set DEST to override the download folder
# (default: /extra/isos — the "extra" volume on your file server)

set -euo pipefail

DEST="${DEST:-/extra/isos}"
mkdir -p "$DEST"
cd "$DEST"

echo "==> Downloading ISOs into: $(pwd)"
echo

# ---- helper: remove any old file(s) for this distro before fetching new one ----
# $1 = glob pattern matching this distro's old files (e.g. "ubuntu-*-live-server-amd64.iso")
# $2 = the current filename we're about to download — never deletes this one
dedupe() {
  local pattern="$1"
  local keep="$2"
  shopt -s nullglob
  for old in $pattern; do
    if [[ "$old" != "$keep" ]]; then
      echo "  [dedupe] removing outdated file: $old"
      rm -f -- "$old"
    fi
  done
  shopt -u nullglob
}

# ---- helper: download (skips if the current version is already present) ----
fetch() {
  local url="$1"
  local out="$2"
  if [[ -f "$out" ]]; then
    echo "  [skip] $out already exists"
    return
  fi
  echo "  [get]  $out"
  curl -L --fail --progress-bar -o "$out" "$url"
}

# ---------------------------------------------------------------------
# Ubuntu Server 24.04 LTS (Noble Numbat) — good general-purpose LXC/VM base
# ---------------------------------------------------------------------
echo "--- Ubuntu Server 24.04 LTS ---"
UBUNTU_INDEX="https://releases.ubuntu.com/noble/"
UBUNTU_ISO_NAME=$(curl -s "$UBUNTU_INDEX" | grep -oE 'ubuntu-24\.04[0-9.]*-live-server-amd64\.iso' | head -n1)

if [[ -z "$UBUNTU_ISO_NAME" ]]; then
  echo "  [warn] Couldn't auto-detect the current Ubuntu ISO filename."
  echo "         Check $UBUNTU_INDEX manually."
else
  dedupe "ubuntu-*-live-server-amd64.iso" "$UBUNTU_ISO_NAME"
  fetch "${UBUNTU_INDEX}${UBUNTU_ISO_NAME}" "$UBUNTU_ISO_NAME"
  rm -f ubuntu-current-SHA256SUMS
  fetch "${UBUNTU_INDEX}SHA256SUMS" "ubuntu-current-SHA256SUMS"
fi
echo

# ---------------------------------------------------------------------
# Debian stable netinst — lighter base for minimal LXC containers
# ---------------------------------------------------------------------
echo "--- Debian stable netinst ---"
DEBIAN_INDEX="https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/"
DEBIAN_ISO_NAME=$(curl -s "$DEBIAN_INDEX" | grep -oE 'debian-[0-9.]+-amd64-netinst\.iso' | head -n1)

if [[ -z "$DEBIAN_ISO_NAME" ]]; then
  echo "  [warn] Couldn't auto-detect the current Debian ISO filename."
  echo "         Check $DEBIAN_INDEX manually."
else
  dedupe "debian-*-amd64-netinst.iso" "$DEBIAN_ISO_NAME"
  fetch "${DEBIAN_INDEX}${DEBIAN_ISO_NAME}" "$DEBIAN_ISO_NAME"
  rm -f debian-current-SHA256SUMS
  fetch "${DEBIAN_INDEX}SHA256SUMS" "debian-current-SHA256SUMS"
fi
echo

# ---------------------------------------------------------------------
# Kali Linux (rolling) — for your ethical hacking / cybersec lab
# ---------------------------------------------------------------------
echo "--- Kali Linux ---"
KALI_INDEX="https://cdimage.kali.org/current/"
KALI_ISO_NAME=$(curl -s "$KALI_INDEX" | grep -oE 'kali-linux-[0-9.]+-installer-amd64\.iso' | head -n1)

if [[ -z "$KALI_ISO_NAME" ]]; then
  echo "  [warn] Couldn't auto-detect the current Kali ISO filename."
  echo "         Check $KALI_INDEX manually."
else
  dedupe "kali-linux-*-installer-amd64.iso" "$KALI_ISO_NAME"
  fetch "${KALI_INDEX}${KALI_ISO_NAME}" "$KALI_ISO_NAME"
  rm -f kali-current-SHA256SUMS
  fetch "${KALI_INDEX}SHA256SUMS" "kali-current-SHA256SUMS"
fi
echo

# ---------------------------------------------------------------------
# OPNsense — free firewall/router OS, great for VLAN/firewall/VPN practice
#
# Official images ship bz2-compressed. We download the .bz2 and decompress
# it to a plain .iso so it's ready to attach to a Proxmox VM directly.
# ---------------------------------------------------------------------
echo "--- OPNsense ---"
OPNSENSE_INDEX="https://pkg.opnsense.org/releases/mirror/"
OPNSENSE_BZ2_NAME=$(curl -s "$OPNSENSE_INDEX" | grep -oE 'OPNsense-[0-9.]+-dvd-amd64\.iso\.bz2' | sort -V | tail -n1)

if [[ -z "$OPNSENSE_BZ2_NAME" ]]; then
  echo "  [warn] Couldn't auto-detect the current OPNsense ISO filename."
  echo "         Check $OPNSENSE_INDEX manually."
else
  OPNSENSE_ISO_NAME="${OPNSENSE_BZ2_NAME%.bz2}"
  dedupe "OPNsense-*-dvd-amd64.iso" "$OPNSENSE_ISO_NAME"
  dedupe "OPNsense-*-dvd-amd64.iso.bz2" "$OPNSENSE_BZ2_NAME"
  if [[ -f "$OPNSENSE_ISO_NAME" ]]; then
    echo "  [skip] $OPNSENSE_ISO_NAME already exists"
  else
    fetch "${OPNSENSE_INDEX}${OPNSENSE_BZ2_NAME}" "$OPNSENSE_BZ2_NAME"
    echo "  [unpack] decompressing $OPNSENSE_BZ2_NAME"
    bunzip2 -k -- "$OPNSENSE_BZ2_NAME"
    rm -f -- "$OPNSENSE_BZ2_NAME"
  fi
fi
echo

# ---------------------------------------------------------------------
# Security Onion — free IDS/IPS + SIEM distro (Suricata, Zeek, Elastic).
# Pairs with your existing offensive lab (Kali/Metasploitable/DVWA) to
# give you a blue-team side too.
#
# Note: this one is heavy — Security Onion officially wants 16GB+ RAM
# and a good chunk of disk for a standalone eval install, so plan the
# VM sizing accordingly before you deploy it.
#
# There's no simple index page for this one — the download link lives
# inside a markdown doc on GitHub that gets updated each release, so we
# scrape that instead.
# ---------------------------------------------------------------------
echo "--- Security Onion ---"
SO_DOC="https://raw.githubusercontent.com/Security-Onion-Solutions/securityonion/2.4/main/DOWNLOAD_AND_VERIFY_ISO.md"
SO_URL=$(curl -s "$SO_DOC" | grep -oE 'https://download\.securityonion\.net/file/securityonion/securityonion-[0-9.]+-[0-9]+\.iso' | head -n1)

if [[ -z "$SO_URL" ]]; then
  echo "  [warn] Couldn't auto-detect the current Security Onion ISO link."
  echo "         Check https://github.com/Security-Onion-Solutions/securityonion/blob/2.4/main/DOWNLOAD_AND_VERIFY_ISO.md manually."
else
  SO_ISO_NAME="${SO_URL##*/}"
  dedupe "securityonion-*.iso" "$SO_ISO_NAME"
  fetch "$SO_URL" "$SO_ISO_NAME"
  echo "  [note] Verify this one with GPG, not just checksum — see the DOWNLOAD_AND_VERIFY_ISO.md instructions."
fi
echo

# ---------------------------------------------------------------------
# Rocky Linux 9 — free RHEL clone, useful if you want RHEL-flavoured
# practice (RHCSA-style work) distinct from your Debian/Ubuntu boxes.
# ---------------------------------------------------------------------
echo "--- Rocky Linux 9 (minimal) ---"
ROCKY_INDEX="https://dl.rockylinux.org/pub/rocky/9/isos/x86_64/"
ROCKY_ISO_NAME=$(curl -s "$ROCKY_INDEX" | grep -oE 'Rocky-9\.[0-9]+-x86_64-minimal\.iso' | sort -V | tail -n1)

if [[ -z "$ROCKY_ISO_NAME" ]]; then
  echo "  [warn] Couldn't auto-detect the current Rocky Linux ISO filename."
  echo "         Check $ROCKY_INDEX manually."
else
  dedupe "Rocky-*-x86_64-minimal.iso" "$ROCKY_ISO_NAME"
  fetch "${ROCKY_INDEX}${ROCKY_ISO_NAME}" "$ROCKY_ISO_NAME"
  rm -f rocky-current-CHECKSUM
  fetch "${ROCKY_INDEX}CHECKSUM" "rocky-current-CHECKSUM"
fi
echo

# ---------------------------------------------------------------------
# Windows Server Evaluation — manual step required
# ---------------------------------------------------------------------
cat <<'EOF'
--- Windows Server Evaluation ---
Skipped automatically. To get this one:

  1. Go to: https://www.microsoft.com/evalcenter/evaluate-windows-server-2025
  2. Fill in name/email/country (no payment needed)
  3. Copy the direct ISO link they email/show you — it's a signed URL
     tied to your session and will expire after a while
  4. Then run:

       curl -L -o "windows-server-2025-eval.iso" "PASTE_URL_HERE"

     from inside this same folder ($DEST) so it sits with the rest.

EOF

echo "==> Done. Files saved in: $(pwd)"
echo "==> Verify checksums with: sha256sum -c <file>-SHA256SUMS (or CHECKSUM for Rocky)"
