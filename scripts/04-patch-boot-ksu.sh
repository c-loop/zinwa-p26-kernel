#!/usr/bin/env bash
# Patch a boot image with KernelSU's LKM (replace ramdisk init with ksuinit and
# embed kernelsu.ko).  Requires the KernelSU v3.3.2 `ksud` CLI for your host.
#
# usage:
#   04-patch-boot-ksu.sh <ksud> <in-boot.img> <kernelsu.ko> <out-dir>
#
# Download: https://github.com/tiann/KernelSU/releases/tag/v3.3.2
#   Linux/macOS: ksud-x86_64-unknown-linux-musl / ksud-aarch64-apple-darwin
#   Windows:     ksud-x86_64-pc-windows-gnu.exe
set -euo pipefail
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$D/00-env.sh"

KSUD="${1:?usage: $0 <ksud> <in-boot.img> <kernelsu.ko> <out-dir>}"
BOOT="${2:?}"
KO="${3:?}"
OUT="${4:?}"

mkdir -p "$OUT"
"$KSUD" boot-patch -b "$BOOT" -m "$KO" -o "$OUT"
ls -la "$OUT"
echo "== patched boot written under $OUT (file name kernelsu_patched_*.img)"
