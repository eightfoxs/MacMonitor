# MacMonitor

<p align="left">
  <a href="README.md">English</a> | <strong>简体中文</strong>
</p>

<p align="left">
  <img alt="Platform" src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple">
  <img alt="Arch" src="https://img.shields.io/badge/Apple%20Silicon-M1%20%7C%20M2%20%7C%20M3%20%7C%20M4%2B-d4a24c">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white">
  <img alt="Dependencies" src="https://img.shields.io/badge/零第三方依赖-Zero-38a169">
  <img alt="License" src="https://img.shields.io/badge/License-GPL--3.0-blue">
</p>

轻量、原生的 macOS 系统状态监控与风扇控制工具，面向 **Apple Silicon（M1 / M2 / M3 / M4+）**，使用纯 Swift / SwiftUI + AppKit + IOKit 构建，**零第三方依赖**。

---

## 核心功能

- **实时仪表盘**：健康度综合评分与动态光球、CPU 总占用与每核柱状图（区分性能核 / 能效核）、GPU 占用、内存占用与压力状态、CPU / GPU 温度与整机功耗、磁盘空间与实时读写速率、网络上传/下载对称波形、风扇实时转速。
- **菜单栏常驻与小面板**：自定义在菜单栏显示的指标，关闭主窗口后自动隐藏 Dock 图标并暂停高开销的进程采样；点击菜单栏图标可弹出轻量小面板，支持快捷切换风扇模式。
- **风扇转速控制**：支持 **自动 / 均衡 / 强劲 / 全速 / 自定义（30%–100%）** 五种模式，采用「升温即时响应、降温缓慢回落 + 3°C 回差」策略，低温时交还系统停转静音。
- **一键释放文件缓存**：内存卡片支持手动触发 `/usr/sbin/purge` 释放非活跃文件缓存。
- **进程分组管理**：自动合并同一 App 的多进程，支持按名称 / 内存 / CPU / 功耗 / PID 排序、实时搜索、右侧可拖动滚动条快速浏览、以及弹窗确认退出或强制退出。
- **外观与卡片高度自定义**：支持「跟随系统 / 浅色（暖米玻璃）/ 深色（暖棕琥珀）」三档外观实时切换；可在设置中自由拖拽卡片排序、开关任意监控卡片、调整刷新频率（1s / 2s / 3s / 5s）与开机自启。

---

## 系统要求

- **芯片**：Apple Silicon（M1 / M2 / M3 / M4 系列及更新机型）
- **系统**：macOS 14.0（Sonoma）及更高版本
- **无风扇机型（如 MacBook Air）**：所有监控与内存清理功能均可正常使用，风扇卡片自动显示「无风扇」。

---

## 安装与编译

### 1. 直接下载安装包（`.dmg`）

1. 前往 [Releases](https://github.com/eightfoxs/MacMonitor/releases) 下载最新的 `MacMonitor-v*-arm64.dmg`，双击打开后将 `MacMonitor.app` 拖入右侧的 **Applications（应用程序）** 文件夹。
2. **首次打开若提示「已损坏，无法打开」或「无法验证开发者」**：
   对于未经过 Apple Developer 签名与公证的开源构建版本，请在「终端」运行一次以下命令移除隔离属性后再打开：
   ```bash
   xattr -cr /Applications/MacMonitor.app
   ```
3. 如果需要使用**风扇手动控制**或**内存缓存清理**，点击界面中的「启用」（或前往「设置 › 风扇」点击「安装…」），输入管理员密码安装系统助手即可。

### 2. 从源码自行编译

仓库同时支持一键脚本打包（不依赖 Xcode 工程）和 SwiftPM 编译测试：

```bash
# 仅编译到 build/MacMonitor.app（默认 ad-hoc 签名）
./build.sh

# 编译并直接运行
./build.sh run

# 编译并安装到 /Applications 后启动（开机自启建议先安装到应用程序目录）
./build.sh install

# 编译并打包为可拖拽安装的 DMG（build/MacMonitor-v*-arm64.dmg）
./build.sh dmg
```

如需使用自己的 Apple Developer ID 证书签名：

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./build.sh
```

使用 Swift Package Manager 编译与运行单元测试：

```bash
swift build
swift test
```

重新生成应用图标（纯 CoreGraphics 绘制，不依赖外部工具）：

```bash
swift Scripts/generate_icon.swift
```

---

## 项目结构

```text
Sources/
├── Shared/          # AppleSMC IOKit 封装与 XPC 协议定义（MacMonitorShared）
├── FanHelper/       # root 权限 LaunchDaemon（SMC 风扇控制、五重安全兜底、purge）
└── MacMonitor/
    ├── Model/       # 设置持久化、后台 MetricsCollector / MetricsStore、风扇策略与安装器
    ├── Sensors/     # CPU、GPU、内存、磁盘、网络、IOReport 功耗、SMC 动态温度与进程采集器
    └── UI/          # 仪表盘卡片、轻量 Path 图表、进程列表、菜单栏面板与设置页
Tests/
└── MacMonitorTests/ # 单元测试（SMC 80 字节 ABI 布局、温控曲线、健康分、格式化、功耗单位）
```

---

## 安全与隐私说明

所有监控功能均以普通用户权限**纯本地运行**，不联网、无统计上报、无任何第三方 SDK。

仅在用户主动启用**风扇转速调节**或**调用 `/usr/sbin/purge` 清理文件缓存**时，才会通过管理员密码安装轻量后台助手（`com.macmonitor.MacMonitor.FanHelper`）到 `/Library/PrivilegedHelperTools`：

- **最小化权限接口**：助手通过 XPC 仅暴露 4 个固定接口（`version`、`setSpeed`、`restoreAutomatic`、`purgeMemory` 含冷却限流），不暴露任意 SMC 写入或任意命令执行。
- **安装防篡改校验**：安装脚本在 root 权限下落地并校验助手二进制的 SHA-256 哈希，不依赖用户可写的临时 plist 文件，防范提权窗口期的 TOCTOU 替换风险。
- **五重风扇安全兜底**：出现以下任意情况时，助手都会立即将风扇交还 macOS 系统自动控制：
  1. App 正常退出或异常崩溃导致连接断开；
  2. 超过 30 秒未收到 App 指令（看门狗超时）；
  3. 系统即将进入睡眠；
  4. 收到卸载或关机信号（`SIGTERM` / `SIGINT`）；
  5. 助手启动时检测到上次异常退出残留的手动模式或 `Ftst` 状态。
- **随时一键卸载**：在「设置 › 风扇」点击「卸载…」，即可完全移除系统助手与 LaunchDaemon 配置。

详细安全模型与漏洞反馈方式见 [SECURITY.md](SECURITY.md)。

---

## 致谢

MacMonitor 全部源码为独立编写且零第三方依赖，在底层 macOS 硬件协议与系统机制探索中参考了以下优秀开源项目与社区研究：

- [exelban/stats](https://github.com/exelban/stats) 与 [SMCKit](https://github.com/beltex/SMCKit) —— AppleSMC 内核 `SMCKeyData_t` 结构体布局与键命名规范
- [macos-smc-fan](https://github.com/agoodkind/macos-smc-fan) 与 FanBar —— Apple Silicon 手动风扇控制解锁流程（`Ftst` / `F{n}Md` / `F{n}Tg`）
- [macmon](https://github.com/vladkens/macmon) —— 基于 `libIOReport` `Energy Model` 通道免 root 获取功耗数据的方式
- [smcFanControl](https://github.com/hholtmann/smcFanControl) —— 自编译场景下通过 `launchd` 安装特权助手的思路

---

## 参与贡献

欢迎提交 Issue、PR 以及在 M3 / M4 / M5 等 Apple Silicon 机型上的传感器与风扇兼容反馈！详情请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 开源协议

本项目基于 [GNU General Public License v3.0 (GPL-3.0)](LICENSE) 开源。
