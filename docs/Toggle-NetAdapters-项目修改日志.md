# Toggle-NetAdapters-Web 项目修改日志

> 项目目录：`C:\Users\lukel\Documents\GitHub\networkmanager\`（GitHub 本地仓库；2026-12-31 按类型建立子目录：`src/` 存 .ps1、`bin/` 存 .exe、`dist/` 存 .zip、`docs/` 存本文档、`tools/` 存 .py，README.md 保留在根目录。下文文件描述中的裸文件名均为迁移前的原始文件名，现按类型归入对应子目录。）
> 历史目录：`C:\Users\lukel\WorkBuddy\NICtoggle\`
> 记录时间：2026-12-10
> 迁移记录：原项目文件位于 `C:\Users\lukel\Desktop\`，2026-12-10 全部迁移至本目录（`C:\Users\lukel\WorkBuddy\NICtoggle\`）。下文各文件描述中的路径均为迁移前的原始位置。VS Code 安装包 `VSCodeSetup-x64-1.149.0.exe` 为通用软件、非本项目文件，未随项目迁移，已于 2026-12-10 从桌面删除。
> 项目性质：.ps1 脚本 + ps2exe 打包的 UAC 提权 exe，用于本机网页化翻转网卡（WLAN / 以太网）状态。

---

## 一、项目概述

原始程序 `Toggle-NetAdapters-Web-v1.0.2.exe` 是一个用 **ps2exe** 打包的 .NET exe，内嵌 PowerShell + HTML 脚本，双击弹 UAC 提权后用 `HttpListener` 在 `127.0.0.1` 起本地网页，列出两张固定网卡并提供翻转按钮。

本项目围绕它持续迭代，历经多次功能修复与通用化改造，最终形成 v3.0.2（穷举全部物理网卡、勾选批量翻转、状态保持、跨设备通用）。

---

## 二、文件总览

| 文件 | 大小(字节) | 类型 | 说明 |
|---|---:|---|---|
| `Toggle-NetAdapters-Web-v1.0.2.exe` | 38400 | exe | **原始程序**，整个过程未改动，作对照基准 |
| `Toggle-NetAdapters-Web-v1.0.2.ps1` | 13811 | 脚本 | 从原 exe 提取并修正后的脚本（两网卡版） |
| `Toggle-NetAdapters-Web-v1.0.3.ps1` | 13696 | 脚本 | 中间产物（WLAN + 以太网 2 双网卡版脚本） |
| `Toggle-NetAdapters-Web-v1.0.2-eth2.exe` | 39424 | exe | "以太网 2" 修改版（重编译最终版） |
| `Toggle-NetAdapters-Web-v1.0.2-eth2-old.exe` | 39424 | exe | 回滚备份（被占用进程遗留的旧版） |
| `Toggle-NetAdapters-Web-v2.0.0.ps1` / `.exe` | 12873 / 38400 | 脚本+exe | 全网卡穷举 + 单卡独立翻转 |
| `Toggle-NetAdapters-Web-v2.0.1.ps1` / `.exe` | 15954 / 41472 | 脚本+exe | 翻转启用 WLAN 后自动连 Wi-Fi |
| `Toggle-NetAdapters-Web-v2.0.2.ps1` / `.exe` | 16403 / 41984 | 脚本+exe | 改用数字接口索引，修复中文名网卡无法翻转 |
| `Toggle-NetAdapters-Web-v3.0.0.ps1` / `.exe` | 17726 / 43008 | 脚本+exe | 通用版：移除所有本机专属信息 |
| `Toggle-NetAdapters-Web-v3.0.1.ps1` / `.exe` | 19720 / 45056 | 脚本+exe | 每张卡 checkbox + 批量翻转按钮 + 延迟 10s 刷新 |
| `Toggle-NetAdapters-Web-v3.0.2.ps1` / `.exe` | 20339 / 45568 | 脚本+exe | 翻转时保留 checkbox 勾选状态 |
| `Enable-WLAN.ps1` / `Enable-WLAN.exe` | 2096 / 27648 | 脚本+exe | 独立提权工具：一键恢复 WLAN |
| `VSCodeSetup-x64-1.149.0.exe` | 283017784 | 安装包 | VS Code 官方安装包（winget 下载，签名有效） |
| `patch_eth2.py`（工作区根目录） | 1497 | 脚本 | 早期二进制补丁脚本（已弃用，改用 ps2exe 重编译） |

> 所有历史版本 exe 的 SHA256 前缀在各次迭代中均校验为未变动，新版本一律新建文件、不覆盖旧文件。

---

## 三、逐文件修改日志

### 3.1 `Toggle-NetAdapters-Web-v1.0.2.exe`（原始基准）
- 原始 exe，未做任何修改。ps2exe 打包，内嵌资源从文件偏移 `7748`、长度字段在偏移 `7744`（含 UTF-8 BOM）。
- 全程作为对照基准与重新生成时的源文件。

### 3.2 `Toggle-NetAdapters-Web-v1.0.2.ps1`
从原 exe 内嵌资源提取的脚本，之后逐项修正：
- 提取：13690 字节 / 340 行，语法 0 错误（最终文件因后续修正增至 13811 字节）。
- 网卡名三处 `以太网` → `以太网 2`（系统真实名称为带空格的 `以太网 2`）。
- `$AdapterNames = @('WLAN', '以太网 2')`；JS 判断 `Name === "以太网 2"`；显示文字同步。
- `fmt()` 增补 `Disconnected → 未插网线`，并限定仅 `name === "以太网 2"` 时生效（避免误伤 WLAN）。

### 3.3 `Toggle-NetAdapters-Web-v1.0.3.ps1`
- 中间产物，双网卡版脚本（`$AdapterNames = @('WLAN', '以太网 2')`）。
- 之后功能继续演进到 v2.x/v3.x，此文件保留未动。

### 3.4 `Toggle-NetAdapters-Web-v1.0.2-eth2.exe` 与 `-old.exe`
早期通过**二进制补丁**直接改 exe（后整体弃用此方式）：
- 初次补丁将三处"以太网"改为"以太网2"，同步修正资源长度、CLI 元数据 RVA、`.text` 虚拟大小。
- 修复首次补丁导致 `.rsrc` 段错位 3 字节的问题（manifest 的 `requireAdministrator` 失效→无 UAC、无浏览器）：改为仅在 `.text` 段内插入等量填充、`.rsrc` 逐字节不变。
- 浏览器启动曾误改为 explorer 中转 / 三重回退，导致原版本能开浏览器而修改版不能；最终确认原版 `try { Start-Process $url } catch { }` 在本机可用，**回退浏览器代码为字节级原样**。
- 最终改为：从修正后的 `.ps1` 用 ps2exe **干净重编译**生成，`-requireAdmin` 保留 UAC。
- `-old.exe` 是覆盖时因进程占用而 `Rename-Item` 留下的回滚备份，保留。

### 3.5 `Toggle-NetAdapters-Web-v2.0.0.ps1` / `.exe`
- 需求：以 eth2 版为基础，穷举本机全部网卡，每张卡单独翻转，不改原 eth2.exe。
- 新增 `Get-TargetAdapters`：`Get-NetAdapter -Physical` 穷举物理网卡（排除虚拟适配器/蓝牙/内核调试器/Not Present）。
- `Get-AdapterInfo` / `Invoke-Toggle` 加 `[string]$Name` 参数实现单卡定位；`/api/toggle` 读 `QueryString['name']`。
- HTML 每张卡一个"翻转此网卡"按钮；状态条改"当前已连接: X、Y"。
- 实测本机列出 3 张：以太网(idx14)、WLAN(idx13)、以太网 2(idx10)。

### 3.6 `Toggle-NetAdapters-Web-v2.0.1.ps1` / `.exe`
- 需求：翻转启用 WLAN 后不会自动连 Wi-Fi。
- 根因：设备级禁用（ProblemCode 22）恢复后 WLANSvc 不主动关联（autoconfig 已启用）。
- 新增 `Get-SavedWifiSsids`（解析 `$env:ProgramData\Microsoft\Wlansvc\Profiles\Interfaces` 下 XML 拿 SSID + connectionMode，避开 netsh 中文编码）+ `Connect-Wifi`（扫描可见网络，与已保存配置取交集，auto 优先，逐个 `netsh wlan connect`）。
- `Invoke-Toggle` 中仅当无线网卡且本次为"启用"操作后调用。

### 3.7 `Toggle-NetAdapters-Web-v2.0.2.ps1` / `.exe`
- 需求：全部有线网卡未翻转（WLAN 能翻）。
- 根因：前端把网卡名 `encodeURIComponent` 后放 URL 参数，提权 ps2exe 进程中 `QueryString['name']` 解中文名不可靠 → 匹配不到网卡。
- 修复：网卡标识全部改用**纯数字 InterfaceIndex**——按钮 `data-iface`、fetch `/api/toggle?iface=数字`、后端 `[int]::TryParse` 后 `Invoke-Toggle -Interface`。
- 实测 iface 10/13/14 分别精确对应 以太网2 / WLAN / 以太网。

### 3.8 `Toggle-NetAdapters-Web-v3.0.0.ps1` / `.exe`
- 需求：脚本能在其他设备运行，不含本机网卡独有信息。
- 改动 1：无线判断不再用名称关键字（原含本机网卡名 `WLAN`），改为 `Get-WirelessInterfaceGuids`（netsh 提取无线 GUID，纯 ASCII）+ `Test-IsWirelessAdapter`（CIM GUID 或 PnPId 硬件描述判断，均不涉及网卡名）。
- 改动 2：硬编码 `C:\ProgramData\...` 改为 `Join-Path $env:ProgramData ...`。
- 验证：exe 内不含 `以太网 2`、机器名、具体 GUID、厂商等任何本机信息；全部网卡名/SSID/GUID 运行时动态获取。

### 3.9 `Toggle-NetAdapters-Web-v3.0.1.ps1` / `.exe`
- 需求：每张网卡加 checkbox（不可为 null、默认 true）、新增"翻转选中的网卡"按钮、翻转后延迟 10s 刷新。
- 改动全在 HTML/JS：
  - `render()` 每张卡 h2 内加 `<input type="checkbox" class="sel" value="iface" data-iface=... data-name=... checked>`。
  - 新增 `#flipSelectedBtn` 与 `flipSelected()`：`querySelectorAll("input.sel:checked")` 逐个 POST `/api/toggle?iface=...`，完成后 `setTimeout(loadStatus, 10000)` 并恢复按钮。
- 后端未改（复用单卡 toggle API）。

### 3.10 `Toggle-NetAdapters-Web-v3.0.2.ps1` / `.exe`
- 需求：翻转网卡时不要动任何一个 checkbox 的值。
- 根因：`render()` 每次刷新重建卡片且 checkbox 写死 `checked`，翻转后 `loadStatus→render` 把用户勾选重置为默认全选。
- 修复：加全局 `selState = {}`，`render()` 开头先 `querySelectorAll("input.sel")` 抓取当前勾选状态存入；生成 HTML 时用
  `checkedAttr = (selState[iface] === undefined || selState[iface]) ? ' checked' : ''` 按状态还原（仅首次出现的新网卡默认勾选）。
- 语法 0 错误、程序集有效，所有旧版本 sha 不变。

### 3.11 `Toggle-NetAdapters-Web-v3.0.3.ps1` / `.exe`
- 需求：批量翻转后的自动刷新延迟从 10 秒改为 7 秒，且延迟时间改为倒数显示。
- 修改：基于 v3.0.2 复制，只改 `flipSelected()` 尾部——把固定文字 + `setTimeout(..., 10000)` 换成
  `seconds = 7` 加 `setInterval(..., 1000)` 倒计时，msg 每秒刷新为「N 秒后自动刷新...」，归零时
  `clearInterval` → `loadStatus()` → 恢复按钮，中间显示「正在刷新...」。
- 其余逻辑（checkbox 状态保持、单卡翻转、Wi-Fi 重连、通用网卡识别）与 v3.0.2 完全一致。
- 语法 0 错误；`Toggle-NetAdapters-Web-v3.0.3.exe` 已用 ps2exe 重编译（46,080 字节，`-requireAdmin`）。

### 3.12 `Toggle-NetAdapters-Web-v3.0.4.ps1` / `.exe`
- 问题：用户反馈 v3.0.3 只枚举出 WLAN，怀疑与 Windows 更新有关。
- 诊断：本机 `Get-NetAdapter -Physical` 显示以太网 2（Realtek USB GbE）状态为 `Not Present`，PnP 设备一度为 Error/ProblemCode 22（设备级禁用），随后被系统重新枚举恢复为 OK。而 v3.0.2~v3.0.3 的 `Get-TargetAdapters` 有 `Status -ne 'Not Present'` 过滤条件，把该网卡直接剔除，所以页面只剩 WLAN。枚举逻辑本身未被 v3.0.3 改动。
- 修复：去掉 `Status -ne 'Not Present'` 一刀切过滤，`Get-TargetAdapters` 只排除蓝牙 PAN，全部物理网卡都列出。新增 `Test-DeviceDisabledById` 统一 ProblemCode 22 判断（`Get-AdapterInfo` 也改用它），使设备级禁用的网卡仍能正确标记、供翻转恢复。
- 验证：实测 `/api/status` 返回三张卡——以太网(14, Disconnected)、WLAN(13, Up)、以太网 2(10, Up)；语法 0 错误。
- `Toggle-NetAdapters-Web-v3.0.4.exe` 用 ps2exe 重编译（46,592 字节，`-requireAdmin`）。

### 3.13 `Toggle-NetAdapters-Web-v3.0.5.ps1` / `.exe`
- 问题：v3.0.4 使用 `Enable-PnpDevice` 恢复 ProblemCode 22 设备级禁用的网卡，在本机报「常规故障」，未能启用；用户要求不做设备级禁用/启用，方法退回 v1.0.2。
- 修改：基于 v3.0.4，`Invoke-Toggle` 移除 `Enable-PnpDevice` 分支，统一为纯网卡层：
  `Get-NetAdapter -InterfaceIndex $adapter.Interface` + `Enable-NetAdapter -InputObject` / `Disable-NetAdapter -InputObject`；
  Wi-Fi 重连条件同步去掉 `'启用设备'`。`Test-DeviceDisabledById` 仅保留于状态字段 `DeviceDisabled`，不参与翻转。
- 验证：非管理员会话实测 `POST /api/toggle?iface=14` 返回「拒绝访问。」（来自 `Enable-NetAdapter`），确认已不再调用 `Enable-PnpDevice`；语法 0 错误。
- `Toggle-NetAdapters-Web-v3.0.5.exe` 用 ps2exe 重编译（46,080 字节，`-requireAdmin`）。

### 3.14 `Toggle-NetAdapters-Web-v3.0.6.ps1` / `.exe`
- 问题：用户实测发现 v3.0.5 退回 v1.0.2 的 `Disable-NetAdapter` 后，禁用仍是物理/设备级禁用（ProblemCode 22、托盘网络功能消失）。确认 `Disable-NetAdapter` 在 Windows 底层本就通过 PnP 禁用设备，与 v1.0.2 是同一机制，无法避免物理禁用；用户已手动启用网卡，并选择协议层软开关方案。
- 修改（基于 v3.0.5）：
  - 新增 `Test-ProtocolDisabled`：以 `Get-NetAdapterBinding -ComponentID 'ms_tcpip','ms_tcpip6'` 检查 IPv4/IPv6 绑定是否均关闭，作为「已禁用」判定。
  - `Get-AdapterInfo` 新增 `ProtocolDisabled` 字段；`Invoke-Toggle` 改调用 `Disable-NetAdapterBinding` / `Enable-NetAdapterBinding` 开关这两个组件，轮询等待协议状态翻转（最长 15 秒）；不再调用任何 `Disable-NetAdapter` / `Enable-NetAdapter` / PnP 设备级命令。
  - 若网卡已是 ProblemCode 22 设备级禁用，返回「需手动启用」提示，不做协议层操作；无线恢复协议后仍触发 `Connect-Wifi` 自动重连。
  - 页面：状态显示「已禁用（协议层）」，新增「协议绑定」行，卡片按钮按状态在「禁用此网卡 / 启用此网卡」间切换；顶部「当前已连接」排除协议已禁用的网卡。其余（checkbox 保持、7 秒倒数刷新、数字索引、UAC/浏览器）不变。
- 验证：语法 0 错误；`Disable/Enable-NetAdapterBinding -WhatIf` 参数正确；`/api/status` 三张物理网卡均返回 `ProtocolDisabled=False`；exe 内嵌脚本与 `requireAdministrator` 清单核对通过（48,128 字节）。

### 3.15 `Toggle-NetAdapters-Web-v3.0.7.ps1` / `.exe`
- 需求：用户给出「设置 → 网络和 Internet → 高级网络设置 → 网络适配器」截图（WLAN 显示「启用」按钮即已禁用），要求改为调用设置页同款底层 API，而非协议层绑定直改。
- 关键对照：截图时实测三张卡 `PnP=OK`、`ProblemCode=0`、`AdminStatus=Up`，仅 WLAN 的 `ms_tcpip`/`ms_tcpip6` 绑定为 False——即设置页「已禁用」状态与「管理状态 Down / 协议绑定均关」对应，且不是设备级物理禁用。
- 修改（基于 v3.0.6）：
  - 新增 `Invoke-SetInterfaceAdmin`：调用 `netsh interface set interface "name=<名称>" admin=disabled|enabled`（Netman `INetConnection::Disable/Enable`，与设置页/「网络连接」禁用按钮同源），不再直接调用 `Enable/Disable-NetAdapterBinding`；仍不调用 `Disable-NetAdapter`、PnP 命令。
  - 新增 `Test-AdapterOff`：以 `AdminStatus=Down` / `Status=Disabled` 或 IPv4+IPv6 绑定均关闭作为「已禁用」判定；`Get-AdapterInfo` 增加 `AdminStatus`、`AdapterOff` 字段。
  - `Invoke-Toggle` 改为按 `AdapterOff` 决定传 `enabled`/`disabled`，轮询等待状态翻转（最长 15 秒），无线从禁用恢复后仍自动重连 Wi-Fi；对 ProblemCode 22 设备级禁用仍提示手动启用。
  - 页面：状态显示「已禁用」、新增「管理状态」行、按钮按 `AdapterOff` 在「禁用/启用此网卡」间切换；checkbox 保持、7 秒倒数刷新不变。
  - 修复 netsh 中文报错在 PowerShell 捕获时乱码的问题：失败时统一给出明确中文提示。
- 验证：语法 0 错误；`/api/status` 返回 WLAN `AdapterOff=True`（与截图设置页「启用」按钮一致）、其余两张 `False`；非管理员会话调用 `/api/toggle?iface=13` 返回 netsh 提权失败提示，确认调用路径；exe 49,664 字节、内嵌脚本与 `requireAdministrator` 清单核对通过。

### 3.16 `Toggle-NetAdapters-Web-v3.0.8.ps1` / `.exe`（当前最新版）
- 需求：用户反馈 v3.0.6 协议层禁用的 bug 导致 TCP/IPv4+IPv6 协议无法恢复、网卡属性页里协议 checkbox 选中后无法保存，附「以太网 2 属性」截图。
- 诊断：当前三张物理网卡 PnP=`OK` / ProblemCode=0，`ms_tcpip` / `ms_tcpip6` 均为 True（协议已恢复，与截图一致）。但发现 v3.0.7 的实际漏洞：v3.0.6 遗留状态是 `AdminStatus=Up` + 协议绑定关闭，`Test-AdapterOff` 判为「已禁用」，而启用分支只调 `netsh admin=enabled`——当 `AdminStatus` 已是 Up 时 netsh 幂等返回、不会恢复协议绑定，导致反复"启用"无效、属性页勾选保存不住。
- 修改（基于 v3.0.7）：
  - `Test-ProtocolDisabled` 由「IPv4+IPv6 均关闭」改为「任一关闭」，避免只关掉一个协议时漏判、无法触发恢复。
  - `Invoke-Toggle` 启用分支新增协议绑定修复：检查 `ms_tcpip`/`ms_tcpip6`，若存在未启用项则先 `Enable-NetAdapterBinding` 恢复，再调用 `Invoke-SetInterfaceAdmin -State enabled`；动作文案附带「已恢复 TCP/IPv4+IPv6 绑定」。
  - `Get-AdapterInfo` 中 `AdminStatus` 显式转 `[string]`，修复枚举被 JSON 序列化为数字 `1` 导致页面显示「管理状态: 1」的问题。
  - 页面文案更新：说明启用时自动修复历史协议绑定；协议行在异常时提示「存在未启用项（启用时自动修复）」。
- 验证：语法 0 错误；`/api/status` 三张卡 `ProtocolDisabled=False`、`AdapterOff=False`、`AdminStatus=Up`；exe 50,688 字节，内嵌脚本关键函数与 `requireAdministrator` 清单核对通过。README 与版本演进图同步更新。

### 3.17 `Enable-WLAN.ps1` / `Enable-WLAN.exe`
- 背景：翻转操作把 WLAN 弄成设备级禁用（ProblemCode 22），`netsh wlan` 报"系统上没有无线接口"，托盘 WLAN 功能消失；工具会话非管理员无法提权恢复。
- 内容：独立提权脚本，双击弹 UAC，按设备级禁用（`Enable-PnpDevice`）/ 普通禁用（`Enable-NetAdapter`）分别处理，只操作 WLAN 不动以太网。
- `Enable-WLAN.exe` 为其 ps2exe 打包版（`-requireAdmin`）。

### 3.18 `VSCodeSetup-x64-1.149.0.exe`
- 需求：本机安装 VS Code。
- winget 自动安装因会话无管理员权限失败（`--scope machine` 需提权），改为把已下载的安装包复制到桌面手动双击安装。数字签名验证有效。

### 3.19 `patch_eth2.py`（工作区根目录）
- 早期用于二进制补丁生成 eth2 版 exe 的 Python 脚本（定位"以太网"字节、插入" 2"、修正资源长度/RVA/虚拟大小）。
- 后期已弃用该方式，改为直接编辑 `.ps1` 再用 ps2exe 重编译；此脚本保留作历史参考。

---

## 四、关键经验与踩坑记录

1. **打包方式**：放弃二进制补丁，统一用 ps2exe 从 `.ps1` 重编译。ps2exe 模块手动安装到 `C:\Users\lukel\Documents\WindowsPowerShell\Modules\ps2exe\1.0.18\`（curl 下载 nupkg + Unblock-File + Import-Module）。
2. **打包参数**：`Invoke-ps2exe -inputFile <ps1> -outputFile <exe> -requireAdmin -title <...> -version <...>`（参数名是 `version`，不是 `productVersion`）；会生成 `*.exe.win32manifest` 副产物，可删。
3. **覆盖 exe 的坑**：ps2exe 覆盖已存在 exe 会触发 safe-delete 拦截 → 先输出到新文件名再复制；目标 exe 被已提权进程占用时无法 Stop-Process → `Rename-Item` 改名释放路径。
4. **网卡标识**：前端→后端一律用 InterfaceIndex（数字），不要用中文名走 URL query（提权进程解中文不可靠）；JSON body 里的中文名正常。
5. **浏览器启动**：原版 `try { Start-Process $url } catch { }` 在本机可用，任何"改进"（explorer 中转、三重回退）反而破坏它——保持原样。
6. **代理干扰**：本机 `HTTP_PROXY/HTTPS_PROXY=http://127.0.0.1:63296` 会干扰访问 `127.0.0.1:8765`，排查须用 `curl --noproxy '*'`。
7. **端口探测**：8765 监听显示 PID=4（http.sys）是 HttpListener 正常表现，不要用 PID 判断是否运行，用 curl 探测；端口被占用时程序自动试 8766~8770。
8. **设备级禁用**：ProblemCode 22 必须管理员权限的 `Enable-PnpDevice`，普通会话无解。
9. **编码**：`.ps1` 需 UTF-8 BOM 才能在 PowerShell 5.1 正确显示中文；netsh 输出在工具会话有中文乱码，但 SSID（ASCII）可正常解析。
10. **checkbox 状态保持**：刷新重建 DOM 会丢失勾选，需全局状态表在 render 前后保存/还原。

---

## 五、版本演进速览

```
v1.0.2 (原始)
  └─ 提取 ps1、网卡名改"以太网 2"、补 Disconnected 显示  →  v1.0.3.ps1 / eth2.exe
      └─ 穷举全部物理网卡 + 单卡独立翻转 (数字索引)  →  v2.0.0
          └─ WLAN 启用后自动连 Wi-Fi  →  v2.0.1
              └─ 修复中文名网卡无法翻转  →  v2.0.2
                  └─ 移除本机专属信息、跨设备通用  →  v3.0.0
                      └─ checkbox + 批量翻转 + 延迟刷新  →  v3.0.1
                          └─ 翻转时保留 checkbox 勾选  →  v3.0.2
                              └─ 刷新延迟 10s→7s 且改为倒数显示  →  v3.0.3
                                  └─ 不再过滤 Not Present 网卡，修复只显示 WLAN  →  v3.0.4
                                      └─ 启用/禁用退回 v1.0.2 纯网卡层方法  →  v3.0.5
                                          └─ 协议层软开关（TCP/IP 绑定），彻底避免物理禁用  →  v3.0.6
                                              └─ 设置页同款 Netman 接口（netsh admin=disabled|enabled）  →  v3.0.7
                                                  └─ 启用时自动修复历史协议绑定异常  →  v3.0.8 (当前)
```
