#!/usr/bin/env bash
# Shared environment for the build scripts. Every variable can be overridden
# from the shell, e.g.:  CLANG_BIN=/opt/clang/bin bash scripts/01-build-kernel.sh
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# --- target identification -------------------------------------------------
export TARGET_COMMIT="${TARGET_COMMIT:-d2ef5045bfc199f1b2326b859b4386c243c5533c}"
export TARGET_SHORT="${TARGET_SHORT:-d2ef5045bfc1}"
export EXPECT_RELEASE="${EXPECT_RELEASE:-5.10.198-gd2ef5045bfc1}"
export UPSTREAM_REPO="${UPSTREAM_REPO:-https://github.com/LineageOS/android_kernel_xelex_mt6789}"

# --- paths -----------------------------------------------------------------
export REPO
export KERNEL_SRC="${KERNEL_SRC:-$REPO/kernel}"          # kernel source tree
export KERNEL_OUT="${KERNEL_OUT:-$REPO/out}"              # out-of-tree build dir
export CLANG_BIN="${CLANG_BIN:-$REPO/toolchain/clang/bin}" # dir containing clang/ld.lld
export STOCK_CONFIG="${STOCK_CONFIG:-$REPO/configs/official-20261218.config}"
export MKBOOTIMG="${MKBOOTIMG:-$REPO/tools/mkbootimg.py}"

# --- KernelSU --------------------------------------------------------------
export KSU_DIR="${KSU_DIR:-$REPO/KernelSU-3.3.2}"
export KSU_TAG="${KSU_TAG:-v3.3.2}"
export KSU_VERSION="${KSU_VERSION:-32767}"  # manager v3.3.2 (32767-7) expects 32767
