#!/usr/bin/env bash
# Grows the root partition and filesystem to use all space on the virtual disk.
# Run it inside the VM after the disk has been enlarged on the host.
# Safe to run more than once: if there is nothing to grow, it changes nothing.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  exec sudo bash "$0" "$@"
fi

echo "== Before =="
df -h /

# 1. Find what is mounted at / (a plain partition or an LVM logical volume)
ROOT_SRC=$(findmnt -n -o SOURCE /)
ROOT_FS=$(findmnt -n -o FSTYPE /)
ROOT_TYPE=$(lsblk -no TYPE "$ROOT_SRC" | head -n1)
echo "Root device: $ROOT_SRC (type: $ROOT_TYPE, filesystem: $ROOT_FS)"

# 2. Make sure growpart is available
if ! command -v growpart >/dev/null 2>&1; then
  apt-get update -qq
  apt-get install -y cloud-guest-utils
fi

# 3. Work out which partition has to grow
if [ "$ROOT_TYPE" = "lvm" ]; then
  VG=$(lvs --noheadings -o vg_name "$ROOT_SRC" | xargs)
  PART=$(pvs --noheadings -o pv_name -S "vg_name=$VG" | head -n1 | xargs)
else
  PART="$ROOT_SRC"
fi
DISK="/dev/$(lsblk -no PKNAME "$PART" | head -n1)"
PARTNUM=$(cat "/sys/class/block/$(basename "$PART")/partition")
echo "Growing partition $PART (disk $DISK, partition number $PARTNUM)"

# 4. Grow the partition to the end of the disk. growpart exits 1 when it is already full.
if growpart "$DISK" "$PARTNUM"; then
  echo "Partition grown."
else
  echo "Partition already uses the whole disk (nothing to grow)."
fi

# 5. Grow the layer above the partition
if [ "$ROOT_TYPE" = "lvm" ]; then
  pvresize "$PART"
  if lvextend -r -l +100%FREE "$ROOT_SRC"; then
    echo "Logical volume and filesystem grown."
  else
    echo "Logical volume already uses all free space (nothing to grow)."
  fi
else
  case "$ROOT_FS" in
    ext2|ext3|ext4) resize2fs "$ROOT_SRC" ;;
    xfs)            xfs_growfs / ;;
    *) echo "Unsupported filesystem: $ROOT_FS" >&2; exit 1 ;;
  esac
fi

# 6. Lower the root-only reserved space from 5% to 1%
tune2fs -m 1 "$ROOT_SRC"

echo "== After =="
df -h /
