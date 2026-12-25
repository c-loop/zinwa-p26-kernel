#!/usr/bin/env bash
# Build kernelsu.ko (KernelSU v3.3.2 LKM) against the tree produced by
# 01-build-kernel.sh.
#
# The kernel must have been built with the export shim (ENABLE_KSU_EXPORTS=1,
# the default), otherwise modpost fails on the 60 unexported symbols.
set -euo pipefail
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$D/00-env.sh"

[ -f "$KERNEL_OUT/vmlinux.symvers" ] || {
    echo "ERROR: $KERNEL_OUT/vmlinux.symvers missing, run 01-build-kernel.sh first"; exit 1; }

# ---------------------------------------------------------------------------
# 1. KernelSU source (pinned tag)
# ---------------------------------------------------------------------------
if [ ! -f "$KSU_DIR/kernel/Kbuild" ]; then
    echo "== cloning KernelSU $KSU_TAG"
    git clone --depth 1 --branch "$KSU_TAG" https://github.com/tiann/KernelSU.git "$KSU_DIR"
fi

# ---------------------------------------------------------------------------
# 2. Adapt kernel/Kbuild for an out-of-tree module build on this kernel
#    - obj-$(CONFIG_KSU) -> obj-m (there is no CONFIG_KSU in the kernel .config)
#    - pin KSU_VERSION to 32767 (what the v3.3.2 manager / UAPI 7 expects)
# ---------------------------------------------------------------------------
python3 - "$KSU_DIR/kernel/Kbuild" "$KSU_VERSION" <<'PY'
import sys
from pathlib import Path
kb, ver = Path(sys.argv[1]), sys.argv[2]
s = kb.read_text()
s = s.replace("obj-$(CONFIG_KSU) += kernelsu.o", "obj-m += kernelsu.o")
s = s.replace("$(eval KSU_VERSION=$(shell expr 30000 + $(KSU_GIT_VERSION)))",
              f"$(eval KSU_VERSION={ver})")
s = s.replace("ccflags-y += -DKSU_VERSION=16", f"ccflags-y += -DKSU_VERSION={ver}")
kb.write_text(s)
print("patched Kbuild: obj-m, KSU_VERSION =", ver)
PY

# ---------------------------------------------------------------------------
# 3. Symbol tables / module.lds needed by modpost + final module link
# ---------------------------------------------------------------------------
cp -f "$KERNEL_OUT/vmlinux.symvers" "$KERNEL_OUT/Module.symvers"

export PATH="$CLANG_BIN:$PATH"
export ARCH=arm64 LLVM=1 LLVM_IAS=1 CC=clang
if [ ! -f "$KERNEL_OUT/scripts/module.lds" ]; then
    echo "== generating scripts/module.lds (modules_prepare)"
    make -C "$KERNEL_SRC" O="$KERNEL_OUT" modules_prepare -j"$(nproc)"
fi

# ---------------------------------------------------------------------------
# 4. Build the module
# ---------------------------------------------------------------------------
make -C "$KERNEL_SRC" O="$KERNEL_OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 CC=clang \
     M="$KSU_DIR/kernel" modules -j"$(nproc)"

cp -f "$KSU_DIR/kernel/kernelsu.ko" "$REPO/kernelsu-$KSU_TAG.ko"
ls -la "$REPO/kernelsu-$KSU_TAG.ko"
sha256sum "$REPO/kernelsu-$KSU_TAG.ko"
modinfo "$REPO/kernelsu-$KSU_TAG.ko" 2>/dev/null | head -12 || true
echo "== kernelsu.ko build done"
