# Zinwa P26 自定义内核（LineageOS 24.0 / Android 17 · Droidspaces + KernelSU）

适用于 **Zinwa P26（MT6789 / Q25）** 的 LineageOS 24.0 nightly（2026-12-18）内核修改版：
在官方内核基础上加入 **Droidspaces 容器所需 kABI 补丁与配置**，并新增 **KernelSU v3.3.2 LKM 的导出符号**，同时保持原有 vendor 模块 ABI 完全兼容。

> **English summary**: Custom Linux 5.10.198 kernel for the Zinwa P26 (MT6789 / Q25) running LineageOS 24.0 / Android 17 (nightly 2026-12-18). It adds the Droidspaces kABI patches and container config (SYSVIPC, POSIX mqueue, IPC/PID/UTS/NET/USER namespaces, NAT/macvlan/veth) and exports the 60 kernel-internal symbols required by the KernelSU v3.3.2 LKM — while keeping the vendor-module ABI untouched (904 vendor modules, 0 CRC mismatches, existing export CRCs unchanged). Prebuilt boot images and `kernelsu.ko` are in `prebuilt/`; everything needed to rebuild from source is in `patches/`, `configs/` and `scripts/`.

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
| ROM | LineageOS 24.0 nightly `20261218`（Android 17，`CP2A.260605.016`） |
| 内核源码 | [LineageOS/android_kernel_xelex_mt6789](https://github.com/LineageOS/android_kernel_xelex_mt6789) @ `d2ef5045bfc199f1b2326b859b4386c243c5533c` |
| 内核版本 | `5.10.198-gd2ef5045bfc1` |
| 工具链 | Android clang `r416183b`（clang 12.0.5），`LLVM=1 LLVM_IAS=1`，`CONFIG_LTO_CLANG_FULL` + `CONFIG_CFI_CLANG` |
| 官方内核配置 | `configs/official-20261218.config`（从官方 `boot.img` 提取，0 差异基准） |

## 版本与 root 说明（先看这里）

**本仓库不改动系统分区，root 完全取决于你刷的是哪个 boot 镜像：**

| 镜像 | 内容 | 带 root？ |
|---|---|---|
| `prebuilt/boot-droidspaces-20261218.img` | Droidspaces 内核（kABI 补丁 + 容器配置）+ 官方原始 ramdisk | ❌ **不带 root** |
| `prebuilt/boot-droidspaces-ksu-20261218.img` | 重新编译的内核（含 KernelSU 所需 60 个导出符号）+ `ksud` 修补过的 ramdisk（内嵌 `ksuinit`、`kernelsu.ko`、`ksu_config`） | ✅ **带 root（KernelSU v3.3.2 LKM）** |
| `prebuilt/kernelsu-3.3.2.ko` | 针对本内核编译的 KernelSU LKM 模块 | 供自行用 `ksud` 打包/升级 |

- 刷了 **`boot-droidspaces-ksu-20261218.img`**：开机时 ramdisk 里的 `ksuinit` 会 `finit_module` 加载 `kernelsu.ko`，KernelSU 管理器首页显示“**工作中**”就表示 root 已生效。`su` 执行、应用授权、模块管理全部由 KernelSU 管理器负责，**内核里没有内置 su 二进制，也不是“全员 root”**。
- 刷了 **`boot-droidspaces-20261218.img`**：只有 Droidspaces 容器所需的 kABI 补丁和内核配置，**没有任何 root**。
- 两个镜像的内核是同一份源码编译的，区别只在“是否带 60 个 KSU 导出符号 + ramdisk 是否换成 KSU 启动器”。想关掉 root 直接刷回不带 ksu 的镜像即可，数据不受影响。

### 版本信息

| 项目 | 版本 / 值 |
|---|---|
| 仓库版本 | **v1.0**（2026-12-25 首次发布） |
| 适配 ROM | LineageOS 24.0 nightly `20261218`（`lineage-24.0-20261218-nightly-P26-signed.zip`）· Android 17 / API 37 · build `CP2A.260605.016` |
| 内核 | `5.10.198-gd2ef5045bfc1` · 源码 `LineageOS/android_kernel_xelex_mt6789` @ `d2ef5045bfc199f1b2326b859b4386c243c5533c` |
| 内核编译 | Android clang `r416183b`（clang 12.0.5）· `LLVM=1 LLVM_IAS=1` · `CONFIG_LTO_CLANG_FULL` + `CONFIG_CFI_CLANG` · `LLVM=1` 链接 |
| KernelSU 管理器 | **v3.3.2（32767-7）**，APK 文件名 `KernelSU_v3.3.2_32767-release.apk` |
| KernelSU 内核驱动 | v3.3.2 **LKM** · `KSU_VERSION=32767` · UAPI 7 · `vermagic 5.10.198-gd2ef5045bfc1 SMP preempt mod_unload modversions aarch64` |
| 打包用 ksud | v3.3.2（`ksud boot-patch`） |
| Droidspaces 兼容 | 内核侧要求已满足：`/proc/sysvipc`、ipc/net/pid/user/uts 命名空间、`unshare -Ur` 均可用；ABI 与官方 904 个 vendor 模块 0 冲突 |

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
| KernelSU | ✅ 管理器显示“工作中 / 32767-7 / LKM”，`ksud` 开机钩子（post-fs-data / services）正常执行；`/data/adb/ksud` 自动安装成功 |
| Droidspaces | ✅ 内核侧能力已验证：`/proc/sysvipc`（msg/sem/shm）、ipc/net/pid/user/uts 命名空间、`unshare -Ur` 可用；`SYSVIPC/NAMESPACES/...` 配置项齐全（容器实际运行以 Droidspaces App 检查为准） |

## 预编译产物

位于 `prebuilt/`：

| 文件 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| `boot-droidspaces-20261218.img` | 22,859,776 B | `7101acaa…941ec8` | Droidspaces 内核 + 官方 ramdisk（**无** KernelSU） |
| `boot-droidspaces-ksu-20261218.img` | 25,604,096 B | `63005b7d…66eb1c` | 带 KernelSU 导出符号的内核 + ksud 修补过的 ramdisk（内嵌 `ksuinit` 和 `kernelsu.ko`） |
| `kernelsu-3.3.2.ko` | 9,683,016 B | `aeac914e…b3cfbd` | 针对本内核编译的 KernelSU v3.3.2 LKM |

完整校验值见 `prebuilt/SHA256SUMS`。

## 使用说明

### 1. 刷机前确认

```bash
adb shell getprop ro.build.display.id        # 应为 CP2A.260605.016（LineageOS 24.0 20261218）
adb shell uname -r                           # 必须是 5.10.198-gd2ef5045bfc1
adb shell getprop ro.boot.slot_suffix        # A/B 设备，如 _b；fastboot flash boot 会自动写入当前槽
```

> ⚠️ 只适用于 **lineage-24.0-20261218-nightly-P26-signed.zip**。其它 nightly（如 20261204 或更新版本）源码提交/官方配置不同，`uname -r` 不一致时刷入会导致 vendor 模块 vermagic/CRC 不匹配而无法开机。bootloader 必须已解锁（`fastboot getvar unlocked` → `unlocked: yes`）。

### 2. 刷入

```bash
adb reboot bootloader
# 二选一：
fastboot flash boot prebuilt/boot-droidspaces-20261218.img       # A. 只要 Droidspaces 能力，无 root
fastboot flash boot prebuilt/boot-droidspaces-ksu-20261218.img   # B. Droidspaces + KernelSU root（推荐）
fastboot reboot
```

首次开机正常需要 30–60 秒；之后 `adb shell uname -r` 应仍为 `5.10.198-gd2ef5045bfc1`。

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

### 5. 回滚 / 去掉 root

```bash
adb reboot bootloader
fastboot flash boot boot-droidspaces-20261218.img   # 仅去掉 root，保留 Droidspaces 内核
# 或刷回官方内核：先用 payload_dumper 从 ROM zip 的 payload.bin 提取 boot.img
fastboot flash boot boot.img
fastboot reboot
```

两个 boot 镜像都不动 `/data`，回滚不会丢数据；KernelSU 的 `/data/adb` 目录保留，重新刷回 KSU 镜像即可恢复。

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
