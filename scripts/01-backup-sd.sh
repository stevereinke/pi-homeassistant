#!/usr/bin/env bash
# Backs up the whole SD card as a zstd-compressed image and verifies it.
#
# Usage: scripts/01-backup-sd.sh /dev/sdX [TARGET_FILE]

source "$(dirname "$0")/lib.sh"

dev="${1:?Usage: $0 /dev/sdX [TARGET_FILE]}"
out="${2:-$HOME/Backups/pi-sd-$(date +%F).img.zst}"

require_removable_usb_device "$dev"
[[ -e "$out" ]] && die "$out already exists"
mkdir -p "$(dirname "$out")"

show_device "$dev"
unmount_all_partitions "$dev"

echo "Backing up $dev to $out ..."
sudo dd if="$dev" bs=4M status=progress | zstd -T0 -o "$out"

echo "Verifying backup ..."
zstd -tq "$out"
card_size="$(lsblk -bdno SIZE "$dev")"
image_size="$(zstd -dc "$out" | wc -c)"
[[ "$card_size" == "$image_size" ]] || die "Size mismatch: card $card_size, image $image_size"

echo "Backup OK: $out ($(du -h "$out" | cut -f1), $image_size bytes uncompressed)"
echo "Restore: zstd -dc '$out' | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync"
