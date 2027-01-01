# Zinwa P26 自定义内核（LineageOS 24.0 / Android 17 · Droidspaces + KernelSU + NoMount）

适用于 **Zinwa P26（MT6789 / Q25）** 的 LineageOS 24.0 nightly（2026-12-18 / 2026-12-25 / 2027-01-01，内核源码与官方配置相同）内核修改版：
在官方内核基础上加入 **Droidspaces 容器所需 kABI 补丁与配置**，新增 **KernelSU v3.3.2 LKM 的导出符号**，并内置 **NoMount v2.4.0 免挂载 VFS 路径重定向驱动**，同时保持原有 vendor 模块 ABI 完全兼容。

> **English summary**: Custom Linux 5.10.198 kernel for the Zinwa P26 (MT6789 / Q25) running LineageOS 24.0 / Android 17 (nightly 2026-12-18, 2026-12-25 and 2027-01-01 share the same kernel source, config and vendor modules; the `*-20270101.img` images are repacked with the 2027-01-01 ramdisk and have neutralized build strings). It adds the Droidspaces kABI patches and container config (SYSVIPC, POSIX mqueue, IPC/PID/UTS/NET/USER namespaces, NAT/macvlan/veth), exports the 60 kernel-internal symbols required by the KernelSU v3.3.2 LKM, and builds in the NoMount v2.4.0 VFS path-redirection driver (`CONFIG_NOMOUNT=y`, self-contained in `fs/nomount`, no core VFS patches, no new exports) — while keeping the vendor-module ABI untouched (904 vendor modules, 0 CRC mismatches, existing export CRCs unchanged). Prebuilt boot images and `kernelsu.ko` are in `prebuilt/`; everything needed to rebuild from source is in `patches/`, `configs/` and `scripts/`.

## 目录

- [版本与 root 说明（先看这里）](#版本与-root-说明先看这里)
- [改动内容](#改动内容)
- [验证结果](#验证结果)
- [预编译产物](#预编译产物)
- [使用说明](#使用说明)
- [从源码构建](#从源码构建)
- [仓库结构](#仓库结构)
- [已知限制](#已知限制)
- [许可证与致谢](#许可证与致谢)

| 项目 | 值 |
|---|---|
| 设备 | Zinwa P26（MT6789 / Q25），A/B 分区，1440×1440 屏 |
| ROM | LineageOS 24.0 nightly `20261218` / `20261225`（Android 17，`CP2A.260605.016`；两版内核源码、配置与 vendor 模块相同） |
| 内核源码 | [LineageOS/android_kernel_xelex_mt6789](https://github.com/LineageOS/android_kernel_xelex_mt6789) @ `d2ef5045bfc199f1b2326b859b4386c243c5533c` |
| 内核版本 | `5.10.198-gd2ef5045bfc1` |
| 工具链 | Android clang `r416183b`（clang 12.0.5），`LLVM=1 LLVM_IAS=1`，`CONFIG_LTO_CLANG_FULL` + `CONFIG_CFI_CLANG` |
| 官方内核配置 | `configs/official-20261218.config`（从官方 `boot.img` 提取，0 差异基准；与 20261225 官方配置逐项一致） |

## 版本与 root 说明（先看这里）

**本仓库不改动系统分区，root 完全取决于你刷的是哪个 boot 镜像：**

| 镜像 | 内容 | 带 root？ |
|---|---|---|
| `prebuilt/boot-droidspaces-20261218.img` | Droidspaces 内核（kABI 补丁 + 容器配置）+ 官方原始 ramdisk（v1.0，**不含 NoMount**） | ❌ **不带 root** |
| `prebuilt/boot-droidspaces-ksu-20261218.img` | 重新编译的内核（含 KernelSU 所需 60 个导出符号）+ `ksud` 修补过的 ramdisk（v1.0，**不含 NoMount**） | ✅ **带 root（KernelSU v3.3.2 LKM）** |
| `prebuilt/boot-droidspaces-nomount-20261218.img` | 同上 Droidspaces 内核 + **内置 NoMount v2.4.0**（`CONFIG_NOMOUNT=y`）+ 官方原始 ramdisk（v1.1） | ❌ **不带 root** |
| `prebuilt/boot-droidspaces-ksu-nomount-20261218.img` | Droidspaces 内核 + **内置 NoMount v2.4.0** + KernelSU 60 个导出符号 + `ksud` 修补过的 ramdisk（v1.1，适配 20261218 / 20261225） | ✅ **带 root（KernelSU v3.3.2 LKM）** |
| `prebuilt/boot-droidspaces-nomount-20270101.img` | 同上内核 + NoMount，**使用 2027-01-01 官方 ramdisk 重新打包**（v1.2，无 root；内核构建串已脱敏） | ❌ **不带 root** |
| `prebuilt/boot-droidspaces-ksu-nomount-20270101.img` | Droidspaces + NoMount + KernelSU，**2027-01-01 官方 ramdisk + 脱敏内核与 `kernelsu.ko`**（v1.2，**2027-01-01 推荐**） | ✅ **带 root（KernelSU v3.3.2 LKM）** |
| `prebuilt/kernelsu-3.3.2.ko` | 针对本内核编译的 KernelSU LKM 模块（v1.2 已去除 `/home/cloop` 构建路径，与两代 KSU 镜像均兼容） | 供自行用 `ksud` 打包/升级 |

- 刷了 **`boot-droidspaces-ksu-20261218.img`** / **`boot-droidspaces-ksu-nomount-20261218.img`**：开机时 ramdisk 里的 `ksuinit` 会 `finit_module` 加载 `kernelsu.ko`，KernelSU 管理器首页显示“**工作中**”就表示 root 已生效。`su` 执行、应用授权、模块管理全部由 KernelSU 管理器负责，**内核里没有内置 su 二进制，也不是“全员 root”**。
- 刷了 **`boot-droidspaces-20261218.img`** / **`boot-droidspaces-nomount-20261218.img`**：只有 Droidspaces 容器所需的 kABI 补丁、内核配置（后者外加 NoMount 驱动），**没有任何 root**。
- 同一代的两个镜像内核是同一份源码编译的，区别只在“是否带 60 个 KSU 导出符号 + ramdisk 是否换成 KSU 启动器”。想关掉 root 直接刷回不带 ksu 的镜像即可，数据不受影响。
- **NoMount 驱动是内置的（`CONFIG_NOMOUNT=y`），不需要额外的 `.ko`**；安装 NoMount 模块必须用带 KSU 的镜像（`boot-droidspaces-ksu-nomount-20261218.img`）。v1.1 的两个 NoMount 镜像已用 Ubuntu 20.04 + clang 12.0.0 实际编译、打包并通过镜像内容校验，并已在真机（P26，boot_b）刷入验证通过（详见[验证结果](#验证结果)）。

### 版本信息

| 项目 | 版本 / 值 |
|---|---|
| 仓库版本 | **v1.2**（2027-01-01，适配 20270101 nightly：用 20270101 官方 ramdisk 重打 boot 镜像，并脱敏内核构建串；v1.1 为 2026-12-26 新增 NoMount；v1.0 为 2026-12-25 首次发布） |
| 适配 ROM | LineageOS 24.0 nightly `20261218` / `20261225` / `20270101`（`lineage-24.0-20261218-nightly-P26-signed.zip`、`lineage-24.0-20261225-nightly-P26-signed.zip`、`lineage-24.0-20270101-nightly-P26-signed.zip`）· Android 17 / API 37 · build `CP2A.260605.016` |
| 内核 | `5.10.198-gd2ef5045bfc1` · 源码 `LineageOS/android_kernel_xelex_mt6789` @ `d2ef5045bfc199f1b2326b859b4386c243c5533c` |
| 内核编译（v1.0 官方对齐） | Android clang `r416183b`（clang 12.0.5）· `LLVM=1 LLVM_IAS=1` · `CONFIG_LTO_CLANG_FULL` + `CONFIG_CFI_CLANG` · `LLVM=1` 链接 |
| 内核编译（v1.1 本次实测） | Ubuntu 20.04 `clang-12` / `lld-12`（clang **12.0.0**）· 相同配置与 LTO/CFI 选项 · kernelrelease 仍为 `5.10.198-gd2ef5045bfc1`；构建产物与 v1.0 的 `kernelsu.ko` 239 个符号 CRC 全部一致 |
| NoMount | **v2.4.0 内置**（`CONFIG_NOMOUNT=y`，驱动协议 v24，`fs/nomount`，无新增导出符号）· 需配合 KernelSU 的 NoMount metamodule（`NoMount-v2.4.0-release-875.zip`）使用 |
| KernelSU 管理器 | **v3.3.2（32767-7）**，APK 文件名 `KernelSU_v3.3.2_32767-release.apk` |
| KernelSU 内核驱动 | v3.3.2 **LKM** · `KSU_VERSION=32767` · UAPI 7 · `vermagic 5.10.198-gd2ef5045bfc1 SMP preempt mod_unload modversions aarch64` |
| 打包用 ksud | v3.3.2（`ksud boot-patch`） |
| Droidspaces 兼容 | 内核侧要求已满足：`/proc/sysvipc`、ipc/net/pid/user/uts 命名空间、`unshare -Ur` 均可用；ABI 与官方 904 个 vendor 模块 0 冲突 |

### v1.2（20270101 适配与脱敏）

- **内核源码零改动**：20270101 nightly 的内核 revision 仍为 `d2ef5045bfc1`，官方内核配置与 20261225 逐行一致；`vendor_boot` 的 dtb、bootconfig 和 183 个 `.ko` 与 20261225 逐字节一致，仅 userspace ramdisk 的 `init`、`ueventd`、`sepolicy`、`default.prop`、`prop.default` 更新。故沿用 v1.1 编译的 `Image.gz`，仅用 **20270101 官方 boot ramdisk** 重新打包出 `boot-droidspaces-{nomount,ksu-nomount}-20270101.img`。
- **个人信息脱敏**：v1.1 内核 banner 中的 `cloop@LAPTOP-OOHMGTKN` 替换为中性串 `android-mt6789-build`（不含 `@`、项目代号或主机名；两处 banner 字符串原位缩短并补 NUL）；clang 串对齐为 `Android (12019328) clang version 17.0.2`，真实 build stamp `#6 SMP PREEMPT Sun Dec 27 01:26:48 CST 2026` 保持不变。`kernelsu.ko` 中 84 处构建路径 `/home/cloop` 替换为 `/builds/p26`。`/proc/version` 不再含任何个人信息，且与 `uname -v` 完全一致。
- **真机验证（P26，A/B 槽 `_b`）**：官方 20261225 → `adb sideload lineage-24.0-20270101-nightly-P26-signed.zip` 保留数据升级成功；刷入 `boot-droidspaces-ksu-nomount-20270101.img` 后正常开机，`/proc/version` 为 `Linux version 5.10.198-gd2ef5045bfc1 (android-mt6789-build) (Android (12019328) clang version 17.0.2) #6 SMP PREEMPT Sun Dec 27 01:26:48 CST 2026`，KernelSU LKM 加载、13 个模块与数据保留、SELinux Enforcing、NoMount `nm version` 24、`nomount: boot completed safely.`。
- **电量补丁（dtbo）**：20270101 的 `dtbo.img` DTB 载荷与 20261225 完全相同（仅 AVB 指纹尾部变化），保留原电池 4.53 V/3860 mAh 补丁：以 20270101 官方 dtbo 为底替换补丁 DTB 生成，刷入后 `charge_full_design = 3860000`。
- **GApps 提醒**：A/B OTA 后若未在 recovery 重启并重新 sideload GApps，`/system` 里的 GApps 不会自动恢复（本次实测 `30-gapps.sh` 会丢失，需重新 sideload `MindTheGapps-17.0.0-arm64-20261127_104311.zip`），数据本身不受影响。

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

### 4. NoMount v2.4.0 内置支持（`patches/nomount/` + `patches/config/nomount.config`）

来源：[maxsteeel/nomount](https://github.com/maxsteeel/nomount) `v2.4.0` 的 `kernel/src/`（GPL-2.0），原样放入 `patches/nomount/`（仅 `Makefile` 追加一行 `-Wno-error`，避免第三方代码的 warning 在本树的 `CONFIG_WERROR=y` 下变成编译错误）。

- **内置而非 LKM（`CONFIG_NOMOUNT=y`）**：NoMount 驱动本身是自包含模块——初始化只 `register_key_type("nomount")`，之后在运行时替换**目标** superblock 的 `s_op`、目标目录 inode 的 `i_op/f_op/d_op` 来接管查找/读取/readdir，**不修改 VFS 核心代码、不注册 kprobe、不新增 `EXPORT_SYMBOL`、不改任何结构体布局**。因此它不像 KernelSU 那样需要补 60 个导出符号，也不会改变已有导出符号的 CRC（vendor 模块 ABI 不受影响）。
- **不用外部 `nomount.ko` 的原因**：本树是非 GKI，GKI 为 vendor 模块导出的那批 VFS 符号这里没有；上游发布的预编译 LKM 只面向 GKI KMI（`android12-5.10` 等），vermagic（`5.10.x-android12-…` vs `5.10.198-gd2ef5045bfc1`）和 modversions CRC 都对不上，无法直接加载。内置后不依赖任何导出符号。
- **构建脚本改动**（`scripts/01-build-kernel.sh`，可用 `ENABLE_NOMOUNT=0` 关闭）：
  1. 把 `patches/nomount/{Kconfig,Makefile,nomount.c,nomount.h}` 复制到 `$KERNEL_SRC/fs/nomount/`；
  2. 在 `fs/Kconfig` 最后一个 `endmenu` 前插入 `source "fs/nomount/Kconfig"`，在 `fs/Makefile` 末尾追加 `obj-$(CONFIG_NOMOUNT) += nomount/`（幂等，重复执行不会重复插入）；
  3. 配置合并阶段追加 `patches/config/nomount.config`（`CONFIG_NOMOUNT=y`；其 `select KEYS` 在官方配置里已是 `=y`），并在 `olddefconfig` 后校验 `.config` 中确实存在 `CONFIG_NOMOUNT=y`。
- **内核侧依赖均已满足**：`CONFIG_KEYS=y`、`CONFIG_JUMP_LABEL=y`、`CONFIG_MODULE_SIG` 关闭；驱动源码对 5.10 有对应兼容分支（`inode_permission` 双参数、`vfs_getattr_nosec` 探测、`iterate`/`iterate_shared` 等）。
- **与 KernelSU 的关系**：驱动不依赖任何 KSU 内核符号；NoMount 以 metamodule 形式安装（`metamodule=true`），由 `ksud` 负责在 `post-fs-data` 阶段执行其 `metamount.sh`——KernelSU v3.3.2 的 `ksud` 已包含 metamodule 逻辑，本仓库的 KSU LKM 方案可直接用。模块安装脚本会用 `nm version` 探测驱动，发现已内置就跳过 LKM 加载。
- **编译验证（v1.1）**：已在 Ubuntu 20.04（WSL2）+ `clang-12`/`lld-12` 12.0.0 上实际构建通过：`fs/nomount/nomount.o` 在 `CONFIG_WERROR=y` 下**零告警**编出，`vmlinux` 中包含 `nomount_init` / `__initcall_..._nomount_init5` 及 `NoMount: Loaded successfully` 字符串，`vmlinux.symvers` 共 14,509 个导出符号（与 v1.0 相同，NoMount 未新增/修改任何导出），并据此打包出两个 NoMount boot 镜像。**已真机刷入验证**（P26 / boot_b：正常开机、KernelSU LKM 加载、Droidspaces 守护进程运行、NoMount metamodule 安装后开机日志正常）。

## 验证结果

| 检查项 | 结果 |
|---|---|
| 导出符号表（相对官方基线） | 14,449 → 14,509（+60，全部为 KernelSU 所需） |
| 已有导出符号 CRC 变化 | **0** |
| 904 个官方 vendor 模块（721 vendor_dlkm + 183 vendor_boot，35,773 处符号引用） | ✅ v1.1 重建内核已复跑 `verify-vendor-modules.py`（模块取自官方 `vendor_boot.img` 与 ROM `payload.bin` 的 `vendor_dlkm`）：**0 CRC 不匹配**，904 个模块 vermagic 均为 `5.10.198-gd2ef5045bfc1 SMP preempt mod_unload modversions aarch64`；6,153 处引用由其它 vendor 模块自行导出（正常） |
| 内核版本字符串 | `5.10.198-gd2ef5045bfc1`（与 ROM 一致） |
| `kernelsu.ko` vermagic | `5.10.198-gd2ef5045bfc1 SMP preempt mod_unload modversions aarch64` |
| 真机启动 | ✅ LineageOS 24.0 正常启动，SELinux Enforcing |
| KernelSU | ✅ 管理器显示“工作中 / 32767-7 / LKM”，`ksud` 开机钩子（post-fs-data / services）正常执行；`/data/adb/ksud` 自动安装成功 |
| Droidspaces | ✅ 内核侧能力已验证：`/proc/sysvipc`（msg/sem/shm）、ipc/net/pid/user/uts 命名空间、`unshare -Ur` 可用；`SYSVIPC/NAMESPACES/...` 配置项齐全（容器实际运行以 Droidspaces App 检查为准） |
| NoMount 编译（v1.1） | ✅ 已在 Ubuntu 20.04 + clang 12.0.0 实际编译通过：`fs/nomount/nomount.o` 零告警（`CONFIG_WERROR=y`），`fs/nomount/built-in.a` 纳入内核 |
| NoMount 符号（v1.1） | ✅ `vmlinux` 含 `nomount_init`、`__initcall__kmod_nomount__504_2808_nomount_init5`、`nomount_exit` 及 `NoMount: Loaded successfully` 字符串；`vmlinux.symvers` 无任何 `nomount` 导出符号 |
| 导出符号表（v1.1 重建） | 14,509 个（与 v1.0 相同）；`patches/ksu/ksu_exports.c` 的 60 个 KSU 导出符号全部存在 |
| `kernelsu.ko` 兼容性（v1.1） | ✅ v1.0 预编译 `kernelsu.ko` 的 239 个 `__versions` 符号引用与新 `vmlinux.symvers` 对比 **0 差异 / 0 缺失**；v1.1 用 clang 12.0.0 重新编译的 `kernelsu.ko` 与之 vermagic 一致（`5.10.198-gd2ef5045bfc1 SMP preempt mod_unload modversions aarch64`） |
| NoMount 镜像（v1.1） | ✅ 已打包 `boot-droidspaces-nomount-20261218.img` 与 `boot-droidspaces-ksu-nomount-20261218.img`（各 64 MiB 填充）；解包核对：内核与 `Image.gz` 逐字节一致、普通版 ramdisk 为官方原版、KSU 版内嵌本次编译的 `kernelsu.ko`（SHA-256 `2f7dbf02…c25295d`） |
| NoMount 真机（v1.1） | ✅ 已刷入 `boot-droidspaces-ksu-nomount-20261218.img`（P26 / `boot_b`）：`/proc/version` 为本次 clang 12.0.0 构建；KernelSU LKM 已加载（`/proc/modules` 含 `kernelsu (O)`，logcat `KernelSU: post-fs-data triggered`）；vendor 模块（wlan/wmt 等）正常加载；安装 NoMount v2.4.0 metamodule 后开机日志 `NoMount module boot log started` → `Kernel API ready (post-fs-data)` → `boot completed safely.`，root 终端 `nm version` 输出 `24`、`dmesg` 可见 `NoMount: Loaded successfully` |
| 20261225 兼容性（v1.1） | ✅ 已实测：OTA 升级到 `24.0-20261225-NIGHTLY-P26`（未清 `/data`）后刷回同一 v1.1 boot，正常开机；`/proc/version` 为 clang 12.0.0 构建，KernelSU LKM 加载、`KernelSU: post-fs-data triggered`、NoMount 模块 `boot completed safely.` 均正常 |

## 预编译产物

位于 `prebuilt/`（v1.0 两个旧镜像保持不变，v1.1 新增两个内置 NoMount 的镜像）：

| 文件 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| `boot-droidspaces-20261218.img` | 22,859,776 B | `7101acaa…941ec8` | v1.0：Droidspaces 内核 + 官方 ramdisk（**无** KernelSU、无 NoMount） |
| `boot-droidspaces-ksu-20261218.img` | 25,604,096 B | `63005b7d…66eb1c` | v1.0：带 KernelSU 导出符号的内核 + ksud 修补过的 ramdisk（无 NoMount） |
| `boot-droidspaces-nomount-20261218.img` | 67,108,864 B | `59b3182b…476645` | v1.1：Droidspaces 内核 + **内置 NoMount** + 官方 ramdisk（无 KernelSU，64 MiB 填充） |
| `boot-droidspaces-ksu-nomount-20261218.img` | 67,108,864 B | `3405c734…e43f2e1` | v1.1：Droidspaces 内核 + **内置 NoMount** + KernelSU 导出符号 + ksud 修补过的 ramdisk（**推荐**，64 MiB 填充） |
| `kernelsu-3.3.2.ko` | 9,680,216 B | `2f7dbf02…c25295d` | v1.1 用 clang 12.0.0 重编的 KernelSU v3.3.2 LKM（与新旧镜像均兼容） |

> v1.1 的两个 NoMount 镜像由 clang 12.0.0 编译（v1.0 镜像为 r416183b / 12.0.5），kernelrelease、vermagic 与导出符号 CRC 均一致；KSU 镜像已内嵌配套的 v1.1 `kernelsu.ko`，无需另行替换。

完整校验值见 `prebuilt/SHA256SUMS`。

## 使用说明

### 1. 刷机前确认

```bash
adb shell getprop ro.build.display.id        # 应为 CP2A.260605.016（LineageOS 24.0 20261218 或 20261225）
adb shell getprop ro.lineage.version         # 24.0-20261218-NIGHTLY-P26 或 24.0-20261225-NIGHTLY-P26
adb shell uname -r                           # 必须是 5.10.198-gd2ef5045bfc1
adb shell getprop ro.boot.slot_suffix        # A/B 设备，如 _b；fastboot flash boot 会自动写入当前槽
```

> ⚠️ 适用于 **lineage-24.0-20261218-nightly-P26-signed.zip** 与 **lineage-24.0-20261225-nightly-P26-signed.zip**。两版使用相同的内核源码提交（`d2ef5045bfc1`）、相同的官方内核配置和完全相同的 vendor 模块，因此 `prebuilt/` 中的内核镜像对两版通用（文件名保留 `20261218` 只是沿用首次构建时的命名）。其它 nightly（如 20261204，或之后内核源码/配置有变更、`uname -r` 不再一致的版本）不能直接混刷，会导致 vendor 模块 vermagic/CRC 不匹配而无法开机。bootloader 必须已解锁（`fastboot getvar unlocked` → `unlocked: yes`）。

### 2. 刷入

```bash
adb reboot bootloader
# 四选一：
fastboot flash boot prebuilt/boot-droidspaces-ksu-nomount-20261218.img   # A. Droidspaces + KernelSU + NoMount（推荐，v1.1）
fastboot flash boot prebuilt/boot-droidspaces-nomount-20261218.img       # B. Droidspaces + NoMount，无 root（v1.1）
fastboot flash boot prebuilt/boot-droidspaces-ksu-20261218.img           # C. Droidspaces + KernelSU，无 NoMount（v1.0）
fastboot flash boot prebuilt/boot-droidspaces-20261218.img               # D. 仅 Droidspaces，无 root、无 NoMount（v1.0）
fastboot reboot
```

首次开机正常需要 30–60 秒；之后 `adb shell uname -r` 应仍为 `5.10.198-gd2ef5045bfc1`。

> 注：要使用 NoMount，请刷 A 或 B 镜像（内核已内置 NoMount 驱动）；NoMount metamodule 需要 KernelSU 环境，所以实际要用 NoMount 模块请选 **A**。
>
> Windows 刷机提示：MTK fastboot 设备（`VID_0E8D&PID_201C`）若 `fastboot devices` 为空，是缺少驱动——用 [Zadig](https://github.com/pbatard/libwdi/releases) 给它装 WinUSB 后，还需把设备 `DeviceInterfaceGUIDs` 改为 `{F72FE0D4-CBCB-407d-8814-9ED673D0DD6B}` 并重启设备（Windows 版 `fastboot.exe` 只枚举该接口 GUID，Linux / macOS 无此问题）。

### 2.1 升级到新的 nightly（如 20261218 → 20261225）

LineageOS 官方 OTA / recovery sideload 只更新系统与 boot 等分区，**不会清 `/data`**；升级后 boot 会变成官方内核，root / NoMount / Droidspaces 暂时失效（`/data/adb` 里的 KernelSU 管理器、模块与数据都保留）。因为 20261225 与 20261218 内核源码、配置、vendor 模块完全一致，升级后直接刷回 v1.1 boot 即可恢复，无需重新编译：

```bash
# 1) 系统内 OTA，或 recovery sideload 官方完整包：
#    adb reboot recovery → Apply update → Apply from ADB
adb sideload lineage-24.0-20261225-nightly-P26-signed.zip
# 2) 重启进入新系统后，刷回自定义内核（会写入当前活动槽位）：
adb reboot bootloader
fastboot flash boot prebuilt/boot-droidspaces-ksu-nomount-20261218.img
fastboot reboot
```

重启后 `uname -r` 仍为 `5.10.198-gd2ef5045bfc1`，KernelSU 管理器显示“工作中”，NoMount 模块自动加载，Droidspaces 恢复，无需重装 APK 或模块。

### 3. KernelSU（刷了 B 镜像后）

1. 安装管理器 APK：[KernelSU_v3.3.2_32767-release.apk](https://github.com/tiann/KernelSU/releases/download/v3.3.2/KernelSU_v3.3.2_32767-release.apk)（必须以 `me.weishu.kernelsu` 包名、v3.3.2 版本安装，否则签名/版本不匹配）。
2. 打开管理器，首页应显示：**工作中** · 版本 `32767-7` · 模式 **LKM** · 内核 `5.10.198-gd2ef5045bfc1`。
   首次打开时管理器会自动把 `ksud` 安装到 `/data/adb/ksud` 和 `/data/adb/ksu/bin/`；建议装完**重启一次**，让 `ksud` 的 `post-fs-data` / `services` / `boot-completed` 开机脚本生效（内核日志可见 `KernelSU: post-fs-data triggered`、`services triggered`）。
3. 给应用授权 root：管理器 → **超级用户**，打开对应应用的开关；应用内执行 `su` 或请求 root 时即可获得。
4. 常见问题：
   - 管理器显示“**未安装**” → 说明当前 boot 不是 `*-ksu-20261218.img`（刷了无 KSU 的镜像或刷回官方 boot 了）。
   - `adb shell su` 提示 `su: inaccessible or not found` → 正常现象，KernelSU 默认只对“超级用户”列表里授权的 UID 开放 `su`，adb shell（uid 2000）默认不在其中；请在手机上的终端类 App 里测试，或在管理器里授权该 App。
   - 开机卡住/循环 → 长按电源重启，进 bootloader 刷回 `prebuilt/boot-droidspaces-20261218.img` 或官方 `boot.img`。

### 4. Droidspaces（刷了 A 或 B 镜像后）

1. 安装 Droidspaces App → 授予 root（在 KernelSU 超级用户里打开 Droidspaces 的开关）→ 按 App 提示安装后端，提示时重启。
2. 创建容器建议（纯命令行编程）：
   - 发行版：仓库里选 **Ubuntu 24.04 LTS - Base**（自带 gcc/clang/cmake/gdb、Python3+pip+venv、git/vim 等；纯最小环境可选 Minimal）
   - 存储：**Sparse image**，12–16 GB（稀疏镜像按实际占用增长，可 Resize；`/data` 是 f2fs，官方建议用镜像）
   - 网络：**NAT**（默认，容器独立 IP + 自动跟随宿主联网）；要从电脑 SSH 进去就加端口转发 `2222:22`
   - Android Storage：开（容器内 `/storage/emulated/0` 可见，方便传文件）
   - 其余（GPU / 硬件访问 / Termux:X11 / Anland / PulseAudio / Volatile / Privileged / SELinux permissive）：全关
   - 内存限制可按需设置（内核有 `CONFIG_MEMCG`）；CPU/进程数限制不可用（见[已知限制](#已知限制)）
3. 进入容器后建普通用户并加 sudo：`adduser dev && usermod -aG sudo dev`，然后从 App 面板终端或 `ssh -p 2222 dev@手机IP` 使用。

### 5. NoMount（需刷含 NoMount 的 KSU 镜像）

1. 确认内核已内置驱动（**不需要**任何 `nomount.ko`）：

   ```bash
   adb shell su -c 'dmesg | grep NoMount'    # 应看到 NoMount: Loaded successfully
   ```

2. 安装 metamodule：下载 [NoMount v2.4.0](https://github.com/maxsteeel/nomount/releases/tag/v2.4.0) 的 `NoMount-v2.4.0-release-875.zip`，在 KernelSU 管理器 → 模块 → 安装，然后重启。安装日志应显示 `[OK] NoMount is built into the kernel.`（脚本用 `nm version` 探测到内置驱动后会跳过 LKM 加载）；若提示 `KERNEL DRIVER NOT DETECTED`，说明当前 boot 不是含 NoMount 的构建。
3. 验证：

   ```bash
   adb shell su -c 'nm version'      # 应输出 24（驱动协议版本 v24）
   adb shell su -c 'nm rule list'    # 查看当前注入规则（metamodule 已自动接管已安装模块）
   ```

4. 可选 CLI 测试（规则只存在内存中，重启即失效）：

   ```bash
   nm rule add /system/etc/hosts /data/local/tmp/hosts.test   # 把测试文件注入到系统路径
   nm rule del /system/etc/hosts
   ```

5. 注意：
   - NoMount 是 **metamodule**，安装后由它接管 KernelSU 的模块挂载（模块文件通过 VFS 注入，不再走 overlay），不要再同时装 meta-overlayfs 等其它 metamodule。
   - 驱动是 `CONFIG_NOMOUNT=y` 内置的，**不要**再加载其它来源的 `nomount.ko`；模块与驱动协议要配套（v2.4.0 模块 ↔ 驱动 v24）。
   - 不带 KSU 的镜像无法通过管理器安装该模块（安装脚本要求 KernelSU/APatch 环境）。
   - 回滚：在 KernelSU 管理器里禁用/卸载 NoMount 模块并重启即可；要彻底去掉内核侧代码，用 `ENABLE_NOMOUNT=0` 重新编译或刷回不含 NoMount 的 boot 镜像。NoMount 不改任何分区、规则只在内存中，重启不残留。
   - **NoMount WebUI 显示“未找到需要挂载的模块”是正常现象**：NoMount 只扫描 `/data/adb/modules/*/` 下的 `system/`、`vendor/`、`product/`、`system_ext/` 等分区目录并自动生成注入规则（`nomount` 自身及 `disable`/`skip_mount`/`remove` 模块会被跳过）。只装了 `nomount` 与 `droidspaces`（后者只有脚本，没有 system 文件）时列表为空；照常通过 KernelSU 管理器安装带 system 文件的模块（hosts 模块、系统精简等）后，重启或热加载即可看到“N 个模块注入中”。也可用 `nm rule add <虚拟路径> <真实路径>` 临时验证（重启失效）。

### 6. 回滚 / 去掉 root

```bash
adb reboot bootloader
fastboot flash boot boot-droidspaces-20261218.img   # 仅去掉 root，保留 Droidspaces 内核（无 NoMount）
# 保留 root 但去掉 NoMount：刷 boot-droidspaces-ksu-20261218.img（v1.0）
# 或刷回官方内核：先用 payload_dumper 从 ROM zip 的 payload.bin 提取 boot.img
fastboot flash boot boot.img
fastboot reboot
```

两个 boot 镜像都不动 `/data`，回滚不会丢数据；KernelSU 的 `/data/adb` 目录保留，重新刷回 KSU 镜像即可恢复。

## 从源码构建

环境要求：Linux x86_64、`git`/`curl`、`make`、`gcc`、`bc`、`bison`、`flex`、`python3`（无 `python` 时脚本会自动建 shim）、`patch`、`diff`、`gzip`、`xz`、`cpio`、`libssl-dev`、`libelf-dev`，以及 aarch64 clang 工具链。实测环境：Ubuntu 20.04（WSL2）+ `clang-12`/`lld-12`（12.0.0，`CLANG_BIN=/usr/lib/llvm-12/bin`），可正常编出与官方同 kernelrelease/vermagic 的内核；正式发布建议使用 Android clang-r416183b（12.0.5）。

> 内存提示：`CONFIG_LTO_CLANG_FULL` 的 `ld.lld` 链接单步虚拟内存峰值约 20 GB（单线程，约 30 分钟），8–16 GB 物理内存的机器需要配置足够 swap（实测 10 GB RAM + 20 GB swap 可完成；仅 9 GB RAM + 10 GB swap 会在链接阶段被 OOM kill）。

```bash
# 1) 编译内核（拉取 LineageOS 源码 @ d2ef5045bfc1 → 打补丁 → 安装 NoMount 驱动 → 合并配置 → Image.gz）
CLANG_BIN=/path/to/clang-r416183b/bin bash scripts/01-build-kernel.sh
#    可选环境变量：
#      ENABLE_KSU_EXPORTS=0  不装 KSU 导出，纯 droidspaces 内核
#      ENABLE_NOMOUNT=0      不内置 NoMount 驱动（默认 1：内置 fs/nomount + CONFIG_NOMOUNT=y）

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
- 构建全程使用 `LLVM=1 LLVM_IAS=1`，与官方内核一致的 `CONFIG_LTO_CLANG_FULL` + `CFI_CLANG_SHADOW`；全量 LTO 链接单步较慢（约 30 分钟，视机器与 swap 而定）。
- `scripts/01` 会在 `$KERNEL_SRC` 里就地安装 `fs/nomount/` 并在 `fs/Kconfig`、`fs/Makefile` 各插入一行（幂等，可重复执行）；日志中应出现 `NoMount driver installed` 与 `== NoMount: CONFIG_NOMOUNT=y`。脚本末尾会校验最终 `.config` 里 `CONFIG_NOMOUNT=y`，缺失则直接报错退出。
- NoMount 不新增导出符号、不改结构体布局；v1.1 已用官方 ROM 提取的模块复跑 `verify-vendor-modules.py`（`unpack_bootimg.py --boot_img vendor_boot.img` 解出的 ramdisk 模块 + `payload-dumper-go -p vendor_dlkm` 解出的 `vendor_dlkm.img` 内模块）确认兼容。

## 仓库结构

```
configs/official-20261218.config      官方 boot.img 内嵌配置（基线）
patches/kernel/                       Droidspaces kABI 补丁 001/002
patches/config/                       Droidspaces 配置片段 + nomount.config + 相对官方配置的 diff
patches/ksu/ksu_exports.c             60 个缺失符号的 EXPORT_SYMBOL shim
patches/ksu/KernelSU-3.3.2-kbuild-lkm.patch   KernelSU Kbuild 的外部模块/版本适配
patches/nomount/                      NoMount v2.4.0 内核驱动源码（Kconfig/Makefile/nomount.c/nomount.h，GPL-2.0）
scripts/00-env.sh … 04-patch-boot-ksu.sh      构建、打包、打补丁脚本
scripts/verify-symvers.py             导出符号 CRC 对比工具
scripts/verify-vendor-modules.py      vendor 模块 CRC / vermagic 校验工具
prebuilt/                             预编译 boot 镜像（v1.0 + v1.1 NoMount）与 kernelsu.ko（SHA256SUMS）
LICENSE                               GPL-2.0（Linux 内核）
```

## 已知限制

- **适配 2026-12-18 / 2026-12-25 / 2027-01-01 三个 nightly**（内核源码提交均为 `d2ef5045bfc1`、官方内核配置一致、`vendor_boot` 的 183 个模块相同；20270101 的 userspace ramdisk 有更新，请使用 `*-20270101.img` 镜像）。如果之后的 nightly 更新了内核源码或配置（`uname -r` 不再为 `5.10.198-gd2ef5045bfc1`），需要修改 `TARGET_COMMIT`、替换 `configs/official-*.config` 并重新构建，不能混刷旧 boot。
- **NoMount 已完成真机验证（启动 / root / 模块注入框架）**：v1.1 镜像已刷入 P26 实测通过（见[验证结果](#验证结果)）；但未做大规模路径重定向回归（如同时注入多个 system 模块、白名单隔离、hide/opaque 目录等场景）。NoMount 官方仍提示其运行在内核 VFS 层存在崩溃风险，建议保留不含 NoMount 的镜像（`boot-droidspaces-ksu-20261218.img`）用于回滚。
- **v1.1 镜像用 clang 12.0.0 编译**（本机无法获取 Android clang-r416183b 完整工具链），与 v1.0 的 r416183b（12.0.5）不同；kernelrelease 仍为 `5.10.198-gd2ef5045bfc1`，已复核 v1.0 `kernelsu.ko` 的 239 个符号 CRC 全部一致、60 个 KSU 导出符号齐全，并用官方 ROM 的 904 个 vendor 模块复跑 `verify-vendor-modules.py`：35,773 处符号引用 0 CRC 不匹配、vermagic 全部一致（仅 `lzo.ko`/`lzo-rle.ko` 因 `modinfo -F vermagic` 解析为空，其 `.modinfo` 段内 vermagic 字符串确认为同一值）。
- NoMount 的 metamodule 安装脚本要求 KernelSU/APatch 环境，因此只有带 KSU 的 boot 镜像能用；且 NoMount 会接管 KSU 的模块挂载（用 VFS 注入替代 overlay）。项目本身警告其运行在内核 VFS 层、存在崩溃风险，建议保留不含 NoMount 的镜像用于回滚。
- Droidspaces 的 `--cpus`、`--pids-limit`、device cgroup 限制不可用（见上表）；容器内再跑 Docker 等嵌套场景可能受限（未验证）。
- 内核 `CONFIG_MODULE_SIG` 关闭、SELinux Enforcing，均与官方一致。
- 未做完整功能回归（相机、通话、指纹等厂商功能），仅验证了开机、KernelSU、Droidspaces 内核要求检查与命名空间能力。
- `kernelsu.ko` 未做 strip（9.7 MB），为 LTO 产物，不影响功能。

## 许可证与致谢

- Linux 内核：GPL-2.0（见 `LICENSE`），上游 [LineageOS/android_kernel_xelex_mt6789](https://github.com/LineageOS/android_kernel_xelex_mt6789)。
- Droidspaces kABI 补丁与配置片段：来自 [Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS)（GPL-3.0；内核补丁本身用于 GPL-2.0 内核）。
- [KernelSU](https://github.com/tiann/KernelSU) v3.3.2（GPL-2.0，内核模块部分）。
- [NoMount](https://github.com/maxsteeel/nomount) v2.4.0：`patches/nomount/` 为其 `kernel/src/`（GPL-2.0）；metamodule 部分为 GPL-3.0，未随本仓库分发。
- `mkbootimg.py` 来自 AOSP/LineageOS（Apache-2.0），未随本仓库分发。

**对应源码声明**：本仓库包含对上游内核的全部修改（补丁、配置、脚本）、KernelSU v3.3.2 的适配补丁以及 NoMount v2.4.0 的内核驱动源码；结合上游仓库对应提交 `d2ef5045bfc199f1b2326b859b4386c243c5533c`、KernelSU `v3.3.2` 与 NoMount `v2.4.0` 即构成预编译产物的完整对应源码。

> 刷机有风险，自行承担。仅用于研究/个人用途，不保证任何明示或暗示的适用性。
