#!/usr/bin/env bash
# Shared helpers for the scripts in this repo.

set -euo pipefail

die() {
  echo "ERROR: $*" >&2
  exit 1
}

# Aborts unless the device is a removable USB disk.
# Guards against accidentally overwriting the internal drive.
require_removable_usb_device() {
  local dev="$1"
  [[ -b "$dev" ]] || die "$dev is not a block device"
  [[ "$(lsblk -dno TYPE "$dev")" == "disk" ]] || die "$dev is not a whole disk (partition given?)"

  local tran rm
  tran="$(lsblk -dno TRAN "$dev" | tr -d ' ')"
  rm="$(lsblk -dno RM "$dev" | tr -d ' ')"
  [[ "$tran" == "usb" && "$rm" == "1" ]] || die "$dev is not a removable USB device (TRAN=$tran, RM=$rm)"

  if lsblk -lno MOUNTPOINTS "$dev" | grep -qxE '/|/boot|/boot/efi|/home'; then
    die "$dev holds a system filesystem"
  fi
}

show_device() {
  lsblk -o NAME,SIZE,TRAN,MODEL,FSTYPE,LABEL,PARTLABEL,MOUNTPOINTS "$1"
}

# Makes the user type the device name before anything destructive happens.
confirm_device() {
  local dev="$1" action="$2" answer
  echo
  show_device "$dev"
  echo
  read -r -p "$action – type '$dev' to confirm: " answer
  [[ "$answer" == "$dev" ]] || die "Aborted"
}

unmount_all_partitions() {
  local dev="$1" part
  for part in $(lsblk -lnpo NAME "$dev" | tail -n +2); do
    if findmnt -n "$part" >/dev/null; then
      udisksctl unmount -b "$part" >/dev/null
    fi
  done
}

eject_device() {
  local dev="$1"
  sync
  unmount_all_partitions "$dev"
  udisksctl power-off -b "$dev"
  echo "Card can be removed."
}
