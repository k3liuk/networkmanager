# networkmanager

基于 PowerShell + 本地 Web 页面的 Windows 网络适配器管理小工具。

双击运行即以管理员权限在本机启动一个本地网页，列出**全部物理网卡**（WLAN / 以太网），支持单卡翻转、勾选批量翻转，并在恢复无线网卡后自动重连 Wi‑Fi。启用/禁用采用与 Windows「设置 → 网络和 Internet → 高级网络设置 → 网络适配器」页面**同款的 Netman 接口**（`netsh interface set interface ... admin=disabled|enabled`），不做设备管理器层面的物理禁用，系统托盘网络功能不会消失；启用时还会自动修复历史协议层禁用遗留的 TCP/IPv4+IPv6 绑定异常。最初为绕过 Windows 系统托盘/设备管理器反复开关网卡的麻烦而做，历经多轮迭代，v3.x 已完全通用化，不含任何本机专属的网卡名或 GUID。

---

## 功能特性

- **自动穷举全部物理网卡**：通过 `Get-NetAdapter -Physical` 枚举，自动排除虚拟适配器和蓝牙 PAN；不写死网卡名称，跨设备通用。
- **单卡 / 批量翻转**：每张卡片有独立「禁用此网卡 / 启用此网卡」按钮（随状态切换）；也可用 checkbox 勾选多张卡后点「翻转选中的网卡」批量操作。
- **勾选状态保持**：翻转触发的自动刷新不会重置用户的勾选；checkbox 默认选中且从不为 null。
- **倒计时自动刷新**：批量翻转后按 7 秒倒数自动刷新页面状态。
- **Wi‑Fi 自动重连**：无线网卡恢复协议后，扫描可见网络并与已保存的 Wi‑Fi 配置取交集，优先「自动连接」配置逐个尝试关联。
- **设置页同款禁用（不物理禁用）**：通过 `netsh interface set interface ... admin=disabled|enabled` 调用 Netman 接口，与 Windows「设置 → 高级网络设置 → 网络适配器」的「禁用/启用」按钮同源；不调用 `Disable-NetAdapter`、`Disable-PnpDevice`、`pnputil`，不会造成设备级物理禁用（ProblemCode 22）与托盘网络功能消失（v3.0.7 起）。
- **状态与设置页对齐**：以管理状态 `AdminStatus=Down` / `Status=Disabled` 或 IPv4+IPv6 协议绑定任一关闭作为「已禁用」判定，与设置页按钮显示的「启用/禁用」一致；页面同时展示管理状态、协议绑定与设备状态。
- **历史协议异常自动修复**：启用网卡时，若检测到 TCP/IPv4 / IPv6 绑定存在未启用项（v3.0.6 协议层禁用遗留），会先显式 `Enable-NetAdapterBinding` 恢复再执行 Netman 启用，避免「协议无法恢复、属性页勾选后保存不住」（v3.0.8 修复）。
- **健壮的状态识别**：即使网卡因 Windows 更新/驱动重枚举短暂处于 `Not Present` 也会照常列出，不会凭空消失（v3.0.4 修复）。
- **UAC 提权**：exe 带 `requireAdministrator` 清单，双击即弹 UAC。

---

## 环境要求

- Windows 10 / 11（PowerShell 5.1+）
- 管理员权限（调用 Netman 接口与修复协议绑定所需，exe 会自动请求 UAC 提权）
- 无需安装额外软件；`.exe` 为自包含打包版

---

## 使用方法

### 推荐：直接运行 exe

双击 **`bin/Toggle-NetAdapters-Web-v3.0.8.exe`**（最新版），弹出 UAC 后确认，程序会在默认浏览器打开本地管理页面，并打印服务地址（关闭黑窗口即停止服务）。

### 运行源码脚本

```powershell
powershell -ExecutionPolicy Bypass -File .\src\Toggle-NetAdapters-Web-v3.0.8.ps1
```

可选参数：

| 参数 | 说明 |
|---|---|
| `-Port <int>` | 起始端口，默认 `8765`；被占用时自动依次尝试 `8766`～`8770` |
| `-NoBrowser` | 不自动打开浏览器（调试用） |

### 页面操作

1. 页面显示每张物理网卡的管理状态、协议绑定状态、设备状态、IP 地址、接口索引。
2. 点卡片上的 **「禁用此网卡」/「启用此网卡」** 单独切换；或勾选若干卡片后点 **「翻转选中的网卡」** 批量翻转。
3. 批量翻转后显示 7 秒倒计时并自动刷新；也可随时点 **「刷新状态」**。
4. 顶部绿色/红色标签汇总当前已连接的网卡。

### 恢复 WLAN 的独立工具

若 WLAN 被设备级禁用导致托盘无线功能消失，可单独运行 `bin/Enable-WLAN.exe`（提权后仅恢复 WLAN，不动以太网）。

---

## 目录结构

```
networkmanager/
├── README.md          # 项目入口文档
├── src/               # PowerShell 源码（.ps1）
├── bin/               # ps2exe 打包的可执行程序（.exe）
├── dist/              # 发布压缩包（.zip）
├── docs/              # 项目文档（.md）
└── tools/             # 辅助工具脚本（.py）
```

## 文件说明

| 文件 | 说明 |
|---|---|
| `src/Toggle-NetAdapters-Web-v3.0.8.ps1` / `bin/...v3.0.8.exe` | **当前最新版**：设置页同款 Netman 开关 + 启用时自动修复历史协议绑定异常、`AdminStatus` 文本化显示 |
| `src/Toggle-NetAdapters-Web-v3.0.7.ps1` / `bin/...v3.0.7.exe` | 改用设置页同款 Netman 接口禁用/启用，不物理禁用设备 |
| `src/Toggle-NetAdapters-Web-v3.0.6.ps1` / `bin/...v3.0.6.exe` | 协议层软开关（TCP/IPv4+IPv6 绑定），有绑定无法恢复的遗留问题，已由 v3.0.8 修复 |
| `src/Toggle-NetAdapters-Web-v3.0.5.ps1` / `bin/...v3.0.5.exe` | 启用/禁用退回 v1.0.2 纯网卡层方法（但 `Disable-NetAdapter` 仍会触发设备级禁用） |
| `src/Toggle-NetAdapters-Web-v3.0.4.ps1` / `bin/...v3.0.4.exe` | 不再过滤 `Not Present` 物理网卡，修复 Windows 更新后只显示 WLAN |
| `docs/Toggle-NetAdapters-项目修改日志.md` | 逐文件、逐版本的完整修改记录与踩坑经验 |
| `src/Enable-WLAN.ps1` / `bin/Enable-WLAN.exe` | 独立提权工具：一键恢复被设备级禁用的 WLAN |
| `src|bin/Toggle-NetAdapters-Web-v3.0.0`～`v3.0.3` | v3 系列演进版本（通用化 → checkbox/批量 → 勾选保持 → 7 秒倒数刷新） |
| `src|bin/Toggle-NetAdapters-Web-v2.0.0`～`v2.0.2` | v2 系列（全网卡穷举、Wi‑Fi 重连、数字接口索引） |
| `src/Toggle-NetAdapters-Web-v1.0.2.ps1`、`bin/...-eth2.exe` 等 | v1 原始程序及"以太网 2"改造版，作历史对照 |
| `dist/Toggle-NetAdapters-Web-v3.0.2.zip`、`v3.0.3.zip` | 历史发布包（含对应版本 ps1 + exe） |
| `tools/patch_eth2.py` | 早期二进制补丁脚本（已弃用，改用 ps2exe 重编译） |

> 所有历史版本均保留、新版本一律另存为新文件，不覆盖旧文件。

---

## 实现原理

- **打包**：`.exe` 由 [ps2exe](https://github.com/MScholtes/PS2EXE) 从 `.ps1` 编译，内嵌脚本资源并带管理员提权清单。
- **服务**：`HttpListener` 监听 `127.0.0.1`，提供 `/`、`/api/status`、`/api/toggle`（POST）三个端点；前端原生 HTML + JS 通过 `fetch` 交互。
- **网卡标识**：前后端统一使用数字 `InterfaceIndex` 定位网卡，规避中文网卡名在 URL 参数中编码不稳定的问题。
- **翻转（设置页同款 Netman 接口）**：用 `netsh interface set interface "name=<名称>" admin=disabled|enabled` 调用 Netman 的 `INetConnection::Disable/Enable`，与 Windows 设置页「网络适配器」按钮同源；以 `AdminStatus=Down` / `Status=Disabled` 或 IPv4+IPv6 任一绑定关闭作为已禁用判定，轮询等待状态真正翻转。启用分支会先检查 `ms_tcpip` / `ms_tcpip6` 绑定，若存在未启用项则 `Enable-NetAdapterBinding` 修复后再调 Netman 启用（解决 v3.0.6 协议层禁用遗留：`AdminStatus=Up` 时 `netsh admin=enabled` 幂等返回、不会恢复协议绑定的问题）。不调用 `Disable-NetAdapter`、`Enable-PnpDevice`、`Disable-PnpDevice`、`pnputil`，因此不会进入 ProblemCode 22、托盘网络功能不受影响。若某张卡已在设备管理器层面被禁用（ProblemCode 22），页面会提示手动启用。
- **无线判断**：通过 `netsh wlan show interfaces` 取无线网卡 GUID 交叉比对，不依赖网卡名称关键字。

### 从源码重新打包

```powershell
Import-Module ps2exe
ps2exe -inputFile .\src\Toggle-NetAdapters-Web-v3.0.8.ps1 `
       -outputFile .\bin\Toggle-NetAdapters-Web-v3.0.8.exe `
       -requireAdmin -title "Toggle NetAdapters v3.0.8" -version "3.0.8.0"
```

---

## 版本演进

```
v1.0.2 原始程序（ps2exe，两张固定网卡）
  └─ 提取 ps1、适配"以太网 2"、补 Disconnected 显示
      └─ v2.0.0 穷举全部物理网卡 + 单卡独立翻转（数字接口索引）
          └─ v2.0.1 启用 WLAN 后自动连 Wi-Fi
              └─ v2.0.2 修复中文名网卡无法翻转
                  └─ v3.0.0 移除本机专属信息，跨设备通用
                      └─ v3.0.1 checkbox + 批量翻转 + 延迟刷新
                          └─ v3.0.2 翻转时保留 checkbox 勾选
                              └─ v3.0.3 刷新延迟 10s→7s 并改为倒数显示
                                  └─ v3.0.4 不再过滤 Not Present 网卡，修复只显示 WLAN
                                      └─ v3.0.5 启用/禁用退回 v1.0.2 纯网卡层方法，移除设备级操作
                                          └─ v3.0.6 改用协议层软开关（TCP/IP 绑定），彻底避免物理禁用
                                              └─ v3.0.7 改用设置页同款 Netman 接口（netsh admin=disabled|enabled）
                                                  └─ v3.0.8 启用时自动修复历史协议绑定异常、AdminStatus 文本化（当前）
```

---

## 常见问题

- **双击后没反应 / 不弹浏览器**：确认已通过 UAC 提权；若 `127.0.0.1` 被系统代理拦截，可检查 `HTTP_PROXY` / `HTTPS_PROXY` 环境变量。
- **端口被占用**：程序会自动尝试 `8766`～`8770`，以黑窗口打印的地址为准。
- **为什么禁用后设备管理器里仍是「已启用」**：这是 v3.0.7 起的设计。它调用与「设置 → 高级网络设置 → 网络适配器」同款的 Netman 接口来禁用逻辑连接，不做设备管理器层面的物理禁用，避免 ProblemCode 22 与托盘网络功能消失；如需物理禁用请到设备管理器操作。
- **属性页里 TCP/IPv4/IPv6 勾选后无法保存、协议无法恢复**：这是 v3.0.6 协议层禁用遗留的问题；请用 **v3.0.8** 点对应网卡的「启用此网卡」，它会先恢复 `ms_tcpip`/`ms_tcpip6` 绑定再启用接口。
- **某张网卡显示「设备已禁用」但开关无效**：属设备级禁用（ProblemCode 22，通常是之前用 `Disable-NetAdapter` 造成的），协议层开关无法恢复；请在设备管理器中手动启用，或运行独立的 `bin/Enable-WLAN.exe`（仅针对 WLAN）。
- **Windows 更新后只看到一张网卡**：请升级到 v3.0.4 及以上，它不再过滤 `Not Present` 状态的物理网卡。

---

> 本工具仅用于管理你自己设备上的网络适配器，运行时需要管理员权限，请自行评估使用风险。
