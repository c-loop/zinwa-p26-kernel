# Zinwa P26 自定义内核（LineageOS 24.0 / Android 17 · Droidspaces + KernelSU）

适用于 **Zinwa P26（MT6789 / Q25）** 的 LineageOS 24.0 nightly（2026-12-18）内核修改版：
在官方内核基础上加入 **Droidspaces 容器所需 kABI 补丁与配置**，并新增 **KernelSU v3.3.2 LKM 的导出符号**，同时保持原有 vendor 模块 ABI 完全兼容。

> **English summary**: Custom Linux 5.10.198 kernel for the Zinwa P26 (MT6789 / Q25) running LineageOS 24.0 / Android 17 (nightly 2026-12-18). It adds the Droidspaces kABI patches and container config (SYSVIPC, POSIX mqueue, IPC/PID/UTS/NET/USER namespaces, NAT/macvlan/veth) and exports the 60 kernel-internal symbols required by the KernelSU v3.3.2 LKM — while keeping the vendor-module ABI untouched (904 vendor modules, 0 CRC mismatches, existing export CRCs unchanged). Prebuilt boot images and `kernelsu.ko` are in `prebuilt/`; everything needed to rebuild from source is in `patches/`, `configs/` and `scripts/`.

## 目录

- [改动内容](#改动内容)
- [验证结果](#验证结果)
- [预编译产物](#预编译产物)
- [刷机](#刷机)
- [从源码构建](#从源码构建)
- [仓库结构](#仓库结构)
- [已知限制](#已知限制)
- [许可证与致谢](#许可证与致谢)

| 项目 | 值 |
|---|---|
| 设备 | Zinwa P26（MT6789 / Q25），A/B 分区，1440×1440 屏 |
| ROM | LineageOS 24.0 nightly `20261218`（Android 17，`CP2A.260605.016`） |
| 内核源码 | [LineageOS/android_kernel_xelex_mt6789](https://github.com/LineageOS/android_kernel_xelex_mt6789) @ `d2ef5045bfc199f1b2326b859b4386c243c5533c` |
| 内核版本 | `5.10.198-gd2ef5045bfc1` |
| 工具链 | Android clang `r416183b`（clang 12.0.5），`LLVM=1 LLVM_IAS=1`，`CONFIG_LTO_CLANG_FULL` + `CONFIG_CFI_CLANG` |
| 官方内核配置 | `configs/official-20261218.config`（从官方 `boot.img` 提取，0 差异基准） |

## 改动内容

### 1. Droidspaces kABI 补丁（`patches/kernel/`）

来源：Droidspaces-OSS `Documentation/resources/kernel-patches/GKI/below-kernel-6.12/`

| 补丁 | 作用 |
|---|---|
| `001.GKI-below-6.12-fix_sysvipc_kabi_6_7_8.patch` | 在 `struct task_struct` 的 Android KABI 保留槽 6/7/8 中放入 `sysv_sem / sysv_shm / sysv_msg`（本树槽 1 已被 `pf_io_worker` 占用，只能用 6/7/8） |
| `002.5.10_or_lower_use_android_abi_padding_for_posix_mqueue.patch` | 把 `struct user_struct` 的 `mq_bytes` 挪进 Android ABI padding，保证 POSIX mqueue 可用且不改结构体布局 |

### 2. Droidspaces 配置片段（`patches/config/`）

在官方配置上合并 `droidspaces-core.config` + `droidspaces-net.config`（最终差异见 `patches/config/config.diff`，共 50+ 项）：

- **开启**：`SYSVIPC`、`POSIX_MQUEUE`、`IPC_NS`、`PID_NS`、`UTS_NS`、`NET_NS`、`USER_NS`、`DEVTMPFS`、`MACVLAN`、`VETH`、`BRIDGE`、`IP6_NF_NAT`、`IP6_NF_TARGET_MASQUERADE`、`NETFILTER_XT_MATCH_ADDRTYPE`、`NETFILTER_XT_TARGET_LOG`、`NETFILTER_XT_MATCH_RECENT`、`IP_SET*`、`TMPFS_POSIX_ACL`、`TMPFS_XATTR` 等（容器、NAT、Docker/沙箱网络所需）。
- **故意不开**（会改变导出符号 CRC / 破坏 GKI kABI，导致 904 个 vendor 模块拒载）：

| 选项 | 不开启的后果 | 不开启的原因 |
|---|---|---|
| `CGROUP_DEVICE` | 容器内按 device cgroup 限制设备节点不可用 | 新增 cgroup 子系统，`struct cgroup` 变大，`module_layout` 等 CRC 全变 |
| `BRIDGE_NETFILTER` | iptables 看不到桥接流量（Docker 桥接过滤受限） | 改变 `SKB_EXT_NUM`、`struct netns_nf`、`nf_queue_entry` |
| `CFS_BANDWIDTH` | Droidspaces `--cpus` 限制不可用 | 改变调度器/cgroup 结构体 |
| `CGROUP_PIDS` | Droidspaces `--pids-limit` 限制不可用 | 改变 cgroup 结构体 |
| `NF_TABLES` | 只能用 legacy iptables（Droidspaces 本来就用 legacy） | 向 `struct net` 添加字段，ABI 风险 |

`CONFIG_MODULE_SIG` 保持官方关闭状态；SELinux 保持 Enforcing；**没有**加 `selinux=permissive`。

### 3. KernelSU v3.3.2 LKM 支持（`patches/ksu/`）

官方 KernelSU 3.x 只支持 GKI 内核且以 LKM 形式加载，而本内核是 LineageOS 自编译的 5.10 非 GKI 树，缺少 LKM 链接所需的 60 个内核内部符号（GKI 会为 vendor 模块导出它们，例如 `selinux_state`、`avc_*`、`ebitmap_*`、`sidtab_*`、`policydb_*`、`kallsyms_lookup_name`、`init_mm`、`path_umount`、`__arm64_sys_setns` 等）。

解决方式：新增 `drivers/ksu_exports.c`，只对这些符号补 `EXPORT_SYMBOL`（不改任何实现），并在 `drivers/Makefile` 追加 `obj-y += ksu_exports.o`。`scripts/01-build-kernel.sh` 会自动安装该文件。

KernelSU 模块以外部模块方式针对本内核树编译（`patches/ksu/KernelSU-3.3.2-kbuild-lkm.patch`）：

- `obj-$(CONFIG_KSU) += kernelsu.o` → `obj-m += kernelsu.o`
- `KSU_VERSION` 固定为 **32767**（= 30000 + KernelSU v3.3.2 提交数 2767，与管理器 `v3.3.2 (32767-7)` 匹配）

> `kernelsu.ko` 中的 CFI 哈希、vermagic、符号 CRC 都与本内核同源同编译器，未做任何 `__versions` 绕过。

## 验证结果

| 检查项 | 结果 |
|---|---|
| 导出符号表（相对官方基线） | 14,449 → 14,509（+60，全部为 KernelSU 所需） |
| 已有导出符号 CRC 变化 | **0** |
| 904 个官方 vendor 模块（721 vendor_dlkm + 183 vendor_boot，35,773 处符号引用） | **0 CRC 不匹配**，vermagic 全部一致 |
| 内核版本字符串 | `5.10.198-gd2ef5045bfc1`（与 ROM 一致） |
| `kernelsu.ko` vermagic | `5.10.198-gd2ef5045bfc1 SMP preempt mod_unload modversions aarch64` |
| 真机启动 | ✅ LineageOS 24.0 正常启动，SELinux Enforcing |
| KernelSU | ✅ 管理器显示“工作中 / 32767-7 / LKM”，`ksud` 开机钩子（post-fs-data / services）正常执行 |
| Droidspaces | ✅ 内核检查通过（`/proc/sysvipc`、ipc/net/pid/user/uts 命名空间、`unshare -Ur` 可用） |

## 预编译产物

位于 `prebuilt/`：

| 文件 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| `boot-droidspaces-20261218.img` | 22,859,776 B | `7101acaa…941ec8` | Droidspaces 内核 + 官方 ramdisk（**无** KernelSU） |
| `boot-droidspaces-ksu-20261218.img` | 25,604,096 B | `63005b7d…66eb1c` | 带 KernelSU 导出符号的内核 + ksud 修补过的 ramdisk（内嵌 `ksuinit` 和 `kernelsu.ko`） |
| `kernelsu-3.3.2.ko` | 9,683,016 B | `aeac914e…b3cfbd` | 针对本内核编译的 KernelSU v3.3.2 LKM |

完整校验值见 `prebuilt/SHA256SUMS`。

## 刷机

前提：已刷入 `lineage-24.0-20261218-nightly-P26-signed.zip` 且 bootloader 已解锁；`adb shell uname -r` 为 `5.10.198-gd2ef5045bfc1`。

```bash
adb reboot bootloader
fastboot flash boot prebuilt/boot-droidspaces-20261218.img       # 只要 Droidspaces
# 或
fastboot flash boot prebuilt/boot-droidspaces-ksu-20261218.img   # Droidspaces + KernelSU
fastboot reboot
```

- **KernelSU**：安装 [KernelSU 管理器 v3.3.2 (32767)](https://github.com/tiann/KernelSU/releases/tag/v3.3.2)，首次打开会自动安装 `ksud` 到 `/data/adb`；首页显示“工作中”即成功。给应用授权 root 在“超级用户”页。
- **Droidspaces**：装 App → 授予 root → 安装后端 → 按需创建容器（Ubuntu 24.04 Base、稀疏镜像 8–16 GB、NAT 模式）。
- **回滚**：刷回官方 boot：`fastboot flash boot boot.img`（从 ROM zip 中提取），或刷不加 KSU 的 `boot-droidspaces-20261218.img`。boot 镜像必须与 ROM 的 `uname -r` 匹配，否则 vendor 模块 vermagic/CRC 不符会无法开机。

## 从源码构建

环境要求：Linux x86_64、`git`/`curl`、`make`、`gcc`、`bc`、`bison`、`flex`、`python3`、`patch`、`diff`、`gzip`、`xz`、`cpio`，以及 aarch64 clang 工具链（实测 Android clang-r416183b / clang 12.0.5；可来自 Android prebuilts 或 LineageOS 预编译工具链）。

```bash
# 1) 编译内核（拉取 LineageOS 源码 @ d2ef5045bfc1 → 打补丁 → 合并配置 → Image.gz）
CLANG_BIN=/path/to/clang-r416183b/bin bash scripts/01-build-kernel.sh
#    可选环境变量：ENABLE_KSU_EXPORTS=0（不装 KSU 导出，纯 droidspaces 内核）

# 2) 编译 kernelsu.ko（克隆 KernelSU v3.3.2 并打外部模块补丁）
CLANG_BIN=/path/to/clang-r416183b/bin bash scripts/02-build-ksu.sh

# 3) 重打包 boot.img（需要 LineageOS/AOSP 的 mkbootimg.py 和官方 boot.img 里的 ramdisk）
MKBOOTIMG=/path/to/mkbootimg.py \
  bash scripts/03-package-bootimg.sh out/arch/arm64/boot/Image.gz stock-ramdisk boot.img --pad64
#    stock-ramdisk 获取：unpack_bootimg.py --boot_img boot.img --out dir  （取 dir/ramdisk）

# 4)（可选）用 ksud 打入 KernelSU LKM
bash scripts/04-patch-boot-ksu.sh /path/to/ksud boot.img kernelsu-v3.3.2.ko out/
#    等价于：ksud boot-patch -b boot.img -m kernelsu-v3.3.2.ko -o out/

# 校验导出符号 ABI（与官方配置编译出的 vmlinux.symvers 对比）
python3 scripts/verify-symvers.py baseline.symvers out/vmlinux.symvers
```

说明：

- 内核 release 字符串由 `.scmversion` 固定为 `-gd2ef5045bfc1`（`scripts/01` 自动写入），保证与 ROM 的 vendor 模块 vermagic 一致。
- `boot-ksu` 镜像的内核是重新编译的（含导出符号），ramdisk 是官方 ramdisk 经 `ksud boot-patch` 修改（`init` → `ksuinit`，新增 `init.real`、`kernelsu.ko`、`ksu_config`）。
- 构建全程使用 `LLVM=1 LLVM_IAS=1`，与官方内核一致的 `CONFIG_LTO_CLANG_FULL` + `CFI_CLANG_SHADOW`；全量 LTO 链接单步较慢（约 15 分钟，视机器而定）。

## 仓库结构

```
configs/official-20261218.config      官方 boot.img 内嵌配置（基线）
patches/kernel/                       Droidspaces kABI 补丁 001/002
patches/config/                       Droidspaces 配置片段 + 相对官方配置的 diff
patches/ksu/ksu_exports.c             60 个缺失符号的 EXPORT_SYMBOL shim
patches/ksu/KernelSU-3.3.2-kbuild-lkm.patch   KernelSU Kbuild 的外部模块/版本适配
scripts/00-env.sh … 04-patch-boot-ksu.sh      构建、打包、打补丁脚本
scripts/verify-symvers.py             导出符号 CRC 对比工具
scripts/verify-vendor-modules.py      vendor 模块 CRC / vermagic 校验工具
prebuilt/                             预编译 boot 镜像与 kernelsu.ko（SHA256SUMS）
LICENSE                               GPL-2.0（Linux 内核）
```

## 已知限制

- **仅适配 2026-12-18 nightly**。nightly 更新后源码提交/官方配置都会变，需要修改 `TARGET_COMMIT`、替换 `configs/official-20261218.config` 并重新构建，不能混刷。
- Droidspaces 的 `--cpus`、`--pids-limit`、device cgroup 限制不可用（见上表）；容器内再跑 Docker 等嵌套场景可能受限（未验证）。
- 内核 `CONFIG_MODULE_SIG` 关闭、SELinux Enforcing，均与官方一致。
- 未做完整功能回归（相机、通话、指纹等厂商功能），仅验证了开机、KernelSU、Droidspaces 内核要求检查与命名空间能力。
- `kernelsu.ko` 未做 strip（9.7 MB），为 LTO 产物，不影响功能。

## 许可证与致谢

- Linux 内核：GPL-2.0（见 `LICENSE`），上游 [LineageOS/android_kernel_xelex_mt6789](https://github.com/LineageOS/android_kernel_xelex_mt6789)。
- Droidspaces kABI 补丁与配置片段：来自 [Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS)（GPL-3.0；内核补丁本身用于 GPL-2.0 内核）。
- [KernelSU](https://github.com/tiann/KernelSU) v3.3.2（GPL-2.0，内核模块部分）。
- `mkbootimg.py` 来自 AOSP/LineageOS（Apache-2.0），未随本仓库分发。

**对应源码声明**：本仓库包含对上游内核的全部修改（补丁、配置、脚本）以及 KernelSU v3.3.2 的适配补丁；结合上游仓库对应提交 `d2ef5045bfc199f1b2326b859b4386c243c5533c` 与 KernelSU `v3.3.2` 即构成预编译产物的完整对应源码。

> 刷机有风险，自行承担。仅用于研究/个人用途，不保证任何明示或暗示的适用性。
