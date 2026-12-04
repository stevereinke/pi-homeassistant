#!/usr/bin/env bash
# Writes the Home Assistant OS image to the SD card. ERASES EVERYTHING on the card.
#
# Usage: scripts/03-flash-sd.sh /dev/sdX images/haos_rpi4-64-<VERSION>.img.xz

source "$(dirname "$0")/lib.sh"

dev="${1:?Usage: $0 /dev/sdX IMAGE.img.xz}"
image="${2:?Usage: $0 /dev/sdX IMAGE.img.xz}"

require_removable_usb_device "$dev"
[[ -f "$image" ]] || die "$image not found"

confirm_device "$dev" "ALL data on $dev will be erased"
unmount_all_partitions "$dev"

xz -dc "$image" | sudo dd of="$dev" bs=4M status=progress conv=fsync

# Have the kernel re-read the partition table so the new partitions show up.
sudo partprobe "$dev" 2>/dev/null || true
udevadm settle

lsblk -lno PARTLABEL "$dev" | grep -qx hassos-boot || die "No hassos-boot partition found – did writing fail?"
show_device "$dev"
echo "Image written. Continue with scripts/04-configure-wifi.sh (optional) or eject the card."
