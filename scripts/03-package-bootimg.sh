#!/usr/bin/env bash
# Repack Image.gz + the stock LineageOS 24.0 20261218 ramdisk into a boot.img
# with the same header parameters as the official image:
#   header_version 4, os_version 17.0.0, os_patch_level 2026-12, cmdline ''
#
# usage:
#   03-package-bootimg.sh <Image.gz> <stock-ramdisk> <out-boot.img> [--pad64]
#
# <stock-ramdisk> is the ramdisk payload from the official boot.img (e.g. the
# `ramdisk` file produced by unpack_bootimg.py --boot_img boot.img --out dir).
#   --pad64 pads the image with zeros to 64 MiB (the boot partition size).
#
# MKBOOTIMG must point to a working mkbootimg.py (LineageOS/AOSP mkbootimg).
set -euo pipefail
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$D/00-env.sh"

KERNEL="${1:-$KERNEL_OUT/arch/arm64/boot/Image.gz}"
RAMDISK="${2:?usage: $0 <Image.gz> <stock-ramdisk> <out-boot.img> [--pad64]}"
OUT_IMG="${3:?usage: $0 <Image.gz> <stock-ramdisk> <out-boot.img> [--pad64]}"
PAD="${4:-}"

[ -f "$KERNEL" ] || { echo "missing kernel: $KERNEL"; exit 1; }
[ -f "$RAMDISK" ] || { echo "missing ramdisk: $RAMDISK"; exit 1; }
[ -f "$MKBOOTIMG" ] || { echo "missing mkbootimg.py: $MKBOOTIMG (set MKBOOTIMG=...)"; exit 1; }

echo "kernel : $KERNEL ($(stat -c%s "$KERNEL") bytes)"
echo "ramdisk: $RAMDISK ($(stat -c%s "$RAMDISK") bytes)"

python3 "$MKBOOTIMG" \
    --header_version 4 \
    --os_version 17.0.0 \
    --os_patch_level 2026-12 \
    --kernel "$KERNEL" \
    --ramdisk "$RAMDISK" \
    --cmdline '' \
    -o "$OUT_IMG"

if [ "$PAD" = "--pad64" ]; then
    python3 - "$OUT_IMG" <<'PY'
import sys
p = sys.argv[1]
size = 64 * 1024 * 1024
data = open(p, "rb").read()
if len(data) > size:
    raise SystemExit(f"boot image too large: {len(data)} > {size}")
open(p, "wb").write(data + b"\0" * (size - len(data)))
PY
fi

sha256sum "$OUT_IMG"
ls -la "$OUT_IMG"
