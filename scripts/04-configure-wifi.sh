#!/usr/bin/env bash
# Puts a Wi-Fi configuration into the CONFIG folder on the boot partition.
# Home Assistant OS imports it on the next boot (see README).
# The password is read without echo and never printed.
#
# Usage: scripts/04-configure-wifi.sh /dev/sdX SSID

source "$(dirname "$0")/lib.sh"

dev="${1:?Usage: $0 /dev/sdX SSID}"
ssid="${2:?Usage: $0 /dev/sdX SSID}"

require_removable_usb_device "$dev"

boot_part="$(lsblk -lnpo NAME,PARTLABEL "$dev" | awk '$2 == "hassos-boot" { print $1 }')"
[[ -n "$boot_part" ]] || die "No hassos-boot partition on $dev – run scripts/03-flash-sd.sh first"

read -r -s -p "Wi-Fi password for '$ssid': " psk; echo
read -r -s -p "Repeat password: " psk2; echo
[[ "$psk" == "$psk2" ]] || die "Passwords do not match"
(( ${#psk} >= 8 && ${#psk} <= 63 )) || die "WPA password must be 8–63 characters"

mountpoint="$(findmnt -nro TARGET "$boot_part" || true)"
if [[ -z "$mountpoint" ]]; then
  udisksctl mount -b "$boot_part" >/dev/null
  mountpoint="$(findmnt -nro TARGET "$boot_part")"
fi

mkdir -p "$mountpoint/CONFIG/network"
# Template from the official docs:
# https://developers.home-assistant.io/docs/operating-system/network
cat >"$mountpoint/CONFIG/network/my-network" <<EOF
[connection]
id=my-network
uuid=$(cat /proc/sys/kernel/random/uuid)
type=802-11-wireless

[802-11-wireless]
mode=infrastructure
ssid=$ssid

[802-11-wireless-security]
auth-alg=open
key-mgmt=wpa-psk
psk=$psk

[ipv4]
method=auto

[ipv6]
addr-gen-mode=stable-privacy
method=auto
EOF

echo "Wi-Fi configuration for '$ssid' written."
eject_device "$dev"
