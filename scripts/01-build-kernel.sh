#!/usr/bin/env bash
# Fetch the LineageOS P26 kernel source at the target commit, apply the
# Droidspaces kABI patches + the KernelSU export shim, merge the config and
# build Image.gz.
#
# Requirements (Linux x86_64 host): git/curl, tar, bc, bison, flex, python3,
# make, gcc, gzip, xz, cpio, patch, diff, and an aarch64 clang toolchain
# (tested with Android clang-r416183b, clang 12.0.5, LLVM=1 + LLD).
set -euo pipefail
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$D/00-env.sh"

[ -x "$CLANG_BIN/clang" ] || {
    echo "ERROR: clang not found at $CLANG_BIN/clang"
    echo "       set CLANG_BIN to the directory holding clang/ld.lld/llvm-* binaries."
    exit 1
}

# ---------------------------------------------------------------------------
# 1. Kernel source at TARGET_COMMIT
# ---------------------------------------------------------------------------
if [ ! -f "$KERNEL_SRC/Makefile" ]; then
    echo "== fetching $UPSTREAM_REPO @ $TARGET_COMMIT"
    mkdir -p "$KERNEL_SRC"
    TAR="$REPO/kernel-$TARGET_SHORT.tar.gz"
    curl -L --fail --retry 3 -o "$TAR" \
        "https://github.com/LineageOS/android_kernel_xelex_mt6789/archive/$TARGET_COMMIT.tar.gz"
    tar -xzf "$TAR" -C "$KERNEL_SRC" --strip-components=1
fi

# Deterministic release string: localversion comes from .scmversion verbatim.
printf '%s' "-g$TARGET_SHORT" > "$KERNEL_SRC/.scmversion"

# ---------------------------------------------------------------------------
# 2. Droidspaces kABI patches (must be applied before building)
# ---------------------------------------------------------------------------
for p in "$REPO"/patches/kernel/001.*.patch "$REPO"/patches/kernel/002.*.patch; do
    if (cd "$KERNEL_SRC" && patch -p1 -R --dry-run -s < "$p" >/dev/null 2>&1); then
        echo "already applied: $(basename "$p")"
    else
        echo "applying: $(basename "$p")"
        (cd "$KERNEL_SRC" && patch -p1 --forward --no-backup-if-mismatch < "$p")
    fi
done

# ---------------------------------------------------------------------------
# 3. KernelSU export shim
#    The v3.3.2 LKM links against 60 kernel-internal symbols that GKI kernels
#    export for vendor modules but LineageOS' 5.10 tree does not.  Only the
#    ksymtab entries are added; existing exports (and their CRCs) are untouched.
# ---------------------------------------------------------------------------
if [ "${ENABLE_KSU_EXPORTS:-1}" = "1" ]; then
    cp -f "$REPO/patches/ksu/ksu_exports.c" "$KERNEL_SRC/drivers/ksu_exports.c"
    grep -q 'ksu_exports.o' "$KERNEL_SRC/drivers/Makefile" || \
        printf '\nobj-y += ksu_exports.o\n' >> "$KERNEL_SRC/drivers/Makefile"
    echo "KernelSU export shim installed (drivers/ksu_exports.c)"
fi

# ---------------------------------------------------------------------------
# 4. Config: official 20261218 config + droidspaces fragments
# ---------------------------------------------------------------------------
mkdir -p "$KERNEL_OUT"
cp -f "$STOCK_CONFIG" "$KERNEL_OUT/.config"

export PATH="$CLANG_BIN:$PATH"
export ARCH=arm64 LLVM=1 LLVM_IAS=1 CC=clang
export LC_ALL=C

make -C "$KERNEL_SRC" O="$KERNEL_OUT" olddefconfig >/dev/null
"$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$KERNEL_OUT" \
    "$STOCK_CONFIG" \
    "$REPO/patches/config/droidspaces-core.config" \
    "$REPO/patches/config/droidspaces-net.config" >/dev/null
make -C "$KERNEL_SRC" O="$KERNEL_OUT" olddefconfig >/dev/null

echo "== ABI-sensitive options that must stay disabled:"
for o in CGROUP_DEVICE BRIDGE_NETFILTER CGROUP_PIDS CFS_BANDWIDTH NF_TABLES; do
    v=$(grep -E "^(CONFIG_$o=|# CONFIG_$o is not set)" "$KERNEL_OUT/.config" | tail -1)
    printf '   %-20s %s\n' "$o" "${v:-<absent>}"
done

REL=$(make -C "$KERNEL_SRC" O="$KERNEL_OUT" kernelrelease 2>/dev/null | tail -1)
echo "== kernelrelease: $REL"
[ "$REL" = "$EXPECT_RELEASE" ] || {
    echo "ERROR: kernelrelease '$REL' != expected '$EXPECT_RELEASE'"; exit 1; }

# ---------------------------------------------------------------------------
# 5. Build
# ---------------------------------------------------------------------------
make -C "$KERNEL_SRC" O="$KERNEL_OUT" -j"$(nproc)" Image.gz

IMG="$KERNEL_OUT/arch/arm64/boot/Image.gz"
ls -la "$IMG"
sha256sum "$IMG"
echo "== kernel build done: $IMG"
