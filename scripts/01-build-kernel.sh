#!/usr/bin/env bash
# Fetch the LineageOS P26 kernel source at the target commit, apply the
# Droidspaces kABI patches + the KernelSU export shim + the built-in NoMount
# driver, merge the config and build Image.gz.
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
# 3b. NoMount built-in driver (fs/nomount + CONFIG_NOMOUNT=y)
#     NoMount's kernel part is a self-contained VFS ops-hijack module (it swaps
#     the target superblock / directory inode operation tables at runtime). It
#     does not patch core VFS code, adds no EXPORT_SYMBOL and changes no struct
#     layout, so the vendor-module ABI stays untouched.
#     Built-in (=y) instead of an LKM: this non-GKI tree does not export the
#     VFS symbols a nomount.ko would need.
#     Set ENABLE_NOMOUNT=0 to build without NoMount.
# ---------------------------------------------------------------------------
if [ "${ENABLE_NOMOUNT:-1}" = "1" ]; then
    NOMOUNT_SRC="$REPO/patches/nomount"
    for f in Kconfig Makefile nomount.c nomount.h; do
        [ -f "$NOMOUNT_SRC/$f" ] || { echo "ERROR: missing $NOMOUNT_SRC/$f"; exit 1; }
    done
    mkdir -p "$KERNEL_SRC/fs/nomount"
    cp -f "$NOMOUNT_SRC/Kconfig" "$NOMOUNT_SRC/Makefile" \
          "$NOMOUNT_SRC/nomount.c" "$NOMOUNT_SRC/nomount.h" "$KERNEL_SRC/fs/nomount/"

    if ! grep -q 'fs/nomount/Kconfig' "$KERNEL_SRC/fs/Kconfig"; then
        # Insert the source line right before the last endmenu of fs/Kconfig.
        awk '
            { lines[NR] = $0 }
            /^endmenu/ { last = NR }
            END {
                for (i = 1; i <= NR; i++) {
                    if (i == last) print "source \"fs/nomount/Kconfig\""
                    print lines[i]
                }
            }
        ' "$KERNEL_SRC/fs/Kconfig" > "$KERNEL_SRC/fs/Kconfig.tmp"
        mv "$KERNEL_SRC/fs/Kconfig.tmp" "$KERNEL_SRC/fs/Kconfig"
        echo "patched: fs/Kconfig (source \"fs/nomount/Kconfig\")"
    fi

    if ! grep -q 'CONFIG_NOMOUNT' "$KERNEL_SRC/fs/Makefile"; then
        printf '\nobj-$(CONFIG_NOMOUNT) += nomount/\n' >> "$KERNEL_SRC/fs/Makefile"
        echo "patched: fs/Makefile (obj-\$(CONFIG_NOMOUNT) += nomount/)"
    fi
    echo "NoMount driver installed (fs/nomount, built-in; upstream v2.4.0)"
else
    # ENABLE_NOMOUNT=0: undo a previous integration so the tree really builds
    # without NoMount (its Kconfig entry defaults to y once present).
    if [ -d "$KERNEL_SRC/fs/nomount" ] || \
       grep -q 'fs/nomount/Kconfig' "$KERNEL_SRC/fs/Kconfig" 2>/dev/null || \
       grep -q 'CONFIG_NOMOUNT' "$KERNEL_SRC/fs/Makefile" 2>/dev/null; then
        rm -rf "$KERNEL_SRC/fs/nomount"
        sed -i '/fs\/nomount\/Kconfig/d' "$KERNEL_SRC/fs/Kconfig"
        sed -i '/CONFIG_NOMOUNT/d' "$KERNEL_SRC/fs/Makefile"
        echo "NoMount driver removed (ENABLE_NOMOUNT=0)"
    fi
fi

# ---------------------------------------------------------------------------
# 4. Config: official 20261218 config + droidspaces fragments (+ nomount)
# ---------------------------------------------------------------------------
mkdir -p "$KERNEL_OUT"
cp -f "$STOCK_CONFIG" "$KERNEL_OUT/.config"

export PATH="$CLANG_BIN:$PATH"
export ARCH=arm64 LLVM=1 LLVM_IAS=1 CC=clang
export LC_ALL=C

# Linux 5.10's scripts (link-vmlinux.sh, mksysmap, ...) invoke a bare `python`;
# distros that only ship `python3` (e.g. Ubuntu 20.04 without python-is-python3)
# would fail at the vmlinux link step. Provide a throwaway shim in that case.
if ! command -v python >/dev/null 2>&1; then
    PYSHIM="$(mktemp -d)"
    ln -sf "$(command -v python3)" "$PYSHIM/python"
    export PATH="$PYSHIM:$PATH"
    echo "note: no 'python' in PATH, using python3 shim ($PYSHIM)"
fi

make -C "$KERNEL_SRC" O="$KERNEL_OUT" olddefconfig >/dev/null
MERGE_CFGS=(
    "$REPO/patches/config/droidspaces-core.config"
    "$REPO/patches/config/droidspaces-net.config"
)
if [ "${ENABLE_NOMOUNT:-1}" = "1" ]; then
    MERGE_CFGS+=("$REPO/patches/config/nomount.config")
fi
"$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$KERNEL_OUT" \
    "$STOCK_CONFIG" \
    "${MERGE_CFGS[@]}" >/dev/null
make -C "$KERNEL_SRC" O="$KERNEL_OUT" olddefconfig >/dev/null

if [ "${ENABLE_NOMOUNT:-1}" = "1" ]; then
    grep -q '^CONFIG_NOMOUNT=y$' "$KERNEL_OUT/.config" || {
        echo "ERROR: CONFIG_NOMOUNT=y missing from final .config"; exit 1; }
    echo "== NoMount: CONFIG_NOMOUNT=y"
fi

echo "== ABI-sensitive options that must stay disabled:"
for o in CGROUP_DEVICE BRIDGE_NETFILTER CGROUP_PIDS CFS_BANDWIDTH NF_TABLES; do
    v=$(grep -E "^(CONFIG_$o=|# CONFIG_$o is not set)" "$KERNEL_OUT/.config" | tail -1)
    printf '   %-20s %s\n' "$o" "${v:-<absent>}"
done

REL=$(make --no-print-directory -C "$KERNEL_SRC" O="$KERNEL_OUT" kernelrelease 2>/dev/null | tail -1)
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
