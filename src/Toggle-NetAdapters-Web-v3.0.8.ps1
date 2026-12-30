#requires -Version 5.1
<#
.SYNOPSIS
    Local web page that lists every physical WLAN / Ethernet adapter and
    toggles any single adapter independently.
.NOTES
    Build with ps2exe -requireAdmin so double-click requests UAC.
    Run this .ps1 directly with -NoBrowser for testing.
#>
[CmdletBinding()]
param(
    [int]$Port = 8765,
    [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'

function Test-DeviceDisabledById {
    param([string]$PnpId)
    # 设备管理器层面被禁用时 ProblemCode = 22（Status = Error）。
    if (-not $PnpId) { return $false }
    $dev = Get-PnpDevice -InstanceId $PnpId -ErrorAction SilentlyContinue
    if ($dev -and $dev.Status -eq 'Error') {
        $code = (Get-PnpDeviceProperty -InstanceId $PnpId -KeyName 'DEVPKEY_Device_ProblemCode' -ErrorAction SilentlyContinue).Data
        if ($code -eq 22) { return $true }
    }
    return $false
}

function Test-ProtocolDisabled {
    param([string]$Name)
    # 协议层异常：TCP/IPv4 (ms_tcpip) 或 TCP/IPv6 (ms_tcpip6) 任一绑定关闭即视为协议未就绪。
    # 历史原因：v3.0.6 曾用 Disable-NetAdapterBinding 单独关闭这两个绑定，禁用中途若只关掉一个，
    # 旧判定「两个都关才算禁用」会漏判，导致页面显示已连接、无法触发恢复；属性页勾选也保存不住。
    $bindings = @(Get-NetAdapterBinding -Name $Name -ComponentID 'ms_tcpip','ms_tcpip6' -ErrorAction SilentlyContinue)
    if ($bindings.Count -eq 0) { return $false }
    return (@($bindings | Where-Object { -not $_.Enabled }).Count -gt 0)
}

function Test-AdapterOff {
    param([object]$Adapter)
    # 与 Windows「设置 → 网络和 Internet → 高级网络设置 → 网络适配器」的按钮语义对齐：
    # 管理状态 Down / Disabled，或 TCP/IPv4+IPv6 任一绑定关闭，均视为「已禁用」（设置页显示「启用」按钮）。
    if ($Adapter.AdminStatus -eq 'Down' -or $Adapter.Status -eq 'Disabled') { return $true }
    return [bool]$Adapter.ProtocolDisabled
}

function Invoke-SetInterfaceAdmin {
    param(
        [string]$Name,
        [ValidateSet('enabled', 'disabled')][string]$State
    )
    # 与设置页「网络适配器」的「禁用/启用」按钮同款底层入口：Netman (INetConnection::Disable/Enable)，
    # 经 netsh interface set interface 调用；不走 Disable-NetAdapter 的 CIM 设备级禁用路径。
    $out = & netsh interface set interface "name=$Name" "admin=$State" 2>&1
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        # netsh 中文报错在 PowerShell 捕获时可能乱码，统一给明确提示
        throw ("netsh interface set interface admin=$State 失败（退出码 $exitCode）。请确认已以管理员身份运行，且网卡名称正确。")
    }
    return ($out -join ' ')
}

function Get-TargetAdapters {
    # 穷举全部物理网卡（排除虚拟适配器、内核调试器与蓝牙 PAN）
    # 关键：不再按 Status -ne 'Not Present' 过滤。Windows 更新/驱动重新枚举后，
    # 网卡（尤其 USB 有线）可能短暂处于 Not Present，但仍是真实物理设备，
    # 过滤掉会导致它既不显示也无法翻转恢复。全部列出，由用户决定操作。
    $all = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object {
        $_.InterfaceDescription -notmatch 'Bluetooth'
    })
    return $all
}

function Get-AdapterInfo {
    param([string]$Name, [int]$Interface = 0)
    $all = @(Get-TargetAdapters)
    if ($Interface -gt 0) { $all = @($all | Where-Object { $_.InterfaceIndex -eq $Interface }) }
    elseif ($Name) { $all = @($all | Where-Object { $_.Name -eq $Name }) }
    $list = @()
    foreach ($adapter in $all) {
        $ipAddresses = @(Get-NetIPAddress -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -notlike '169.254.*' } |
            Select-Object -ExpandProperty IPAddress)
        $ipText = if ($ipAddresses.Count -gt 0) { $ipAddresses -join ', ' } else { '无 IPv4 地址' }
        $pnpId = $adapter.PnPDeviceID
        $deviceDisabled = Test-DeviceDisabledById -PnpId $pnpId
        $protocolDisabled = Test-ProtocolDisabled -Name $adapter.Name
        $list += [PSCustomObject]@{
            Name              = $adapter.Name
            Status            = $adapter.Status
            AdminStatus       = [string]$adapter.AdminStatus
            Interface         = $adapter.InterfaceIndex
            IPAddress         = $ipText
            PnpId             = $pnpId
            DeviceDisabled    = $deviceDisabled
            ProtocolDisabled  = $protocolDisabled
            AdapterOff        = (Test-AdapterOff -Adapter @{ Status = $adapter.Status; AdminStatus = $adapter.AdminStatus; ProtocolDisabled = $protocolDisabled })
        }
    }
    return $list
}

function Get-WirelessInterfaceGuids {
    # 动态获取当前设备上由 WLAN 服务管理的无线网卡 GUID（纯 ASCII，跨语言/跨设备通用）。
    # 完全不依赖网卡名称，因此不含任何本机专属的网卡名。
    $guids = @()
    $lines = @(netsh wlan show interfaces 2>$null)
    foreach ($line in $lines) {
        if ($line -match '^\s*GUID\s*:\s*([0-9a-fA-F\-]+)') {
            $guids += $matches[1].Trim().ToLower().Trim('{', '}')
        }
    }
    return $guids
}

function Test-IsWirelessAdapter {
    param([object]$Adapter)
    # 用无线网卡 GUID 与 PnP/接口描述交叉判断，不依赖网卡名称关键字。
    try {
        $wifiGuids = @(Get-WirelessInterfaceGuids)
        if ($wifiGuids.Count -gt 0) {
            $ifGuid = ''
            $cim = Get-CimInstance Win32_NetworkAdapter -EA SilentlyContinue | Where-Object { $_.InterfaceIndex -eq $Adapter.Interface } | Select-Object -First 1
            if ($cim -and $cim.GUID) { $ifGuid = $cim.GUID.Trim().ToLower().Trim('{', '}') }
            if ($ifGuid -and ($wifiGuids -contains $ifGuid)) { return $true }
        }
    }
    catch { }
    # 兜底：用硬件描述判断（Wi-Fi / Wireless / 802.11 是所有无线网卡驱动的通用描述），仍不涉及网卡名称。
    return ($Adapter.PnpId -match 'Wireless|Wi-?Fi|802\.11')
}

function Get-SavedWifiSsids {
    # 读取本机已保存的 Wi-Fi 配置（直接解析 XML，避免 netsh 在提权进程下的中文编码问题）
    $result = @()
    $dir = Join-Path $env:ProgramData 'Microsoft\Wlansvc\Profiles\Interfaces'
    $xmls = @(Get-ChildItem $dir -Recurse -Filter '*.xml' -ErrorAction SilentlyContinue)
    foreach ($f in $xmls) {
        try {
            [xml]$x = Get-Content $f.FullName -Raw -ErrorAction Stop
            $ssid = $x.WLANProfile.SSIDConfig.SSID.name
            $mode = $x.WLANProfile.connectionMode
            if ($ssid) {
                $result += [PSCustomObject]@{ SSID = $ssid; Auto = ($mode -eq 'auto') }
            }
        }
        catch { }
    }
    return $result
}

function Connect-Wifi {
    param([string]$InterfaceName)
    # 启用无线网卡后主动关联 Wi-Fi：扫描可见网络（顺序约等于信号从强到弱），
    # 取与已保存配置的交集，优先“自动连接”的配置，逐个尝试直到连上。
    try {
        $lines = @(netsh wlan show networks interface="$InterfaceName" 2>$null)
        $visible = @()
        foreach ($line in $lines) {
            if ($line -match '^\s*SSID\s+\d+\s*:\s*(.+?)\s*$') {
                $v = $matches[1]
                if ($v) { $visible += $v }
            }
        }
        if ($visible.Count -eq 0) { return '未发现可见 Wi-Fi' }
        $saved = @(Get-SavedWifiSsids)
        $candidates = @()
        foreach ($v in $visible) {
            $m = @($saved | Where-Object { $_.SSID -eq $v } | Select-Object -First 1)
            if ($m.Count -gt 0) {
                $candidates += [PSCustomObject]@{ SSID = $v; Auto = $m[0].Auto }
            }
        }
        if ($candidates.Count -eq 0) { return '可见网络无已保存配置' }
        $ordered = @($candidates | Sort-Object -Property @{ Expression = { if ($_.Auto) { 0 } else { 1 } } })
        foreach ($c in $ordered) {
            $out = netsh wlan connect name="$($c.SSID)" interface="$InterfaceName" 2>&1
            Start-Sleep -Seconds 3
            $wa = Get-NetAdapter -Name $InterfaceName -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($wa -and $wa.Status -eq 'Up') { return "已连接 $($c.SSID)" }
        }
        return '连接尝试均失败'
    }
    catch {
        return "连接异常: $($_.Exception.Message)"
    }
}

function Invoke-Toggle {
    param([string]$Name, [int]$Interface = 0)
    $adapters = @(Get-AdapterInfo -Name $Name -Interface $Interface)
    if ($adapters.Count -eq 0) {
        $label = if ($Name) { $Name } elseif ($Interface -gt 0) { "接口$Interface" } else { '(未指定)' }
        return @([PSCustomObject]@{ Name = $label; Action = '未找到'; Status = 'NotFound'; Error = '网卡不存在或已移除' })
    }
    $results = @()
    foreach ($adapter in $adapters) {
        try {
            if ($adapter.DeviceDisabled) {
                $results += [PSCustomObject]@{
                    Name   = $adapter.Name
                    Action = '需手动启用'
                    Status = '设备已禁用'
                    Error  = '该网卡处于设备管理器层面的禁用状态，请先在设备管理器中手动启用后再使用本开关'
                }
                continue
            }
            # 与 Windows 设置页「网络适配器」的「禁用/启用」按钮同款底层入口：
            # Netman (INetConnection) via netsh interface set interface ... admin=disabled|enabled
            $off = [bool]$adapter.AdapterOff
            if ($off) {
                # 关键修复：v3.0.6 协议层禁用遗留的绑定不会因 netsh admin=enabled 自动恢复
                # （当 AdminStatus 已是 Up 时 netsh 幂等返回，TCP/IPv4+IPv6 绑定仍为关闭，
                #  导致属性页勾选后无法保存）。启用时先显式恢复协议绑定，再走设置页同款入口。
                $bindings = @(Get-NetAdapterBinding -Name $adapter.Name -ComponentID 'ms_tcpip','ms_tcpip6' -ErrorAction SilentlyContinue)
                $repairNote = ''
                if (@($bindings | Where-Object { -not $_.Enabled }).Count -gt 0) {
                    Enable-NetAdapterBinding -Name $adapter.Name -ComponentID 'ms_tcpip','ms_tcpip6' -ErrorAction Stop
                    $repairNote = '已恢复 TCP/IPv4+IPv6 绑定'
                }
                Invoke-SetInterfaceAdmin -Name $adapter.Name -State 'enabled' | Out-Null
                $action = if ($repairNote) { "启用 / $repairNote" } else { '启用' }
            }
            else {
                Invoke-SetInterfaceAdmin -Name $adapter.Name -State 'disabled' | Out-Null
                $action = '禁用'
            }
            # 轮询等待管理状态真正翻转，最多 15 秒
            $deadline = (Get-Date).AddSeconds(15)
            $nowOff = $off
            $now = $null
            do {
                $now = Get-NetAdapter -InterfaceIndex $adapter.Interface -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($now) {
                    $nowOff = Test-AdapterOff -Adapter @{
                        Status           = $now.Status
                        AdminStatus      = $now.AdminStatus
                        ProtocolDisabled = (Test-ProtocolDisabled -Name $adapter.Name)
                    }
                }
                if ($nowOff -ne $off) { break }
                Start-Sleep -Milliseconds 300
            } while ((Get-Date) -lt $deadline)
            # 若是无线网卡且本次操作为「启用」，主动触发 Wi-Fi 关联
            $wifiNote = ''
            $isWireless = Test-IsWirelessAdapter -Adapter $adapter
            if ($isWireless -and $off -and (-not $nowOff) -and $now -and ($now.Status -eq 'Up' -or $now.Status -eq 'Disconnected')) {
                $wifiNote = Connect-Wifi -InterfaceName $adapter.Name
                $now = Get-NetAdapter -InterfaceIndex $adapter.Interface -ErrorAction SilentlyContinue | Select-Object -First 1
            }
            $results += [PSCustomObject]@{
                Name   = $adapter.Name
                Action = if ($wifiNote) { "$action / $wifiNote" } else { $action }
                Status = if ($nowOff) { '已禁用' } elseif ($now) { $now.Status } else { '未知' }
                Error  = ''
            }
        }
        catch {
            $results += [PSCustomObject]@{
                Name   = $adapter.Name
                Action = '失败'
                Status = $adapter.Status
                Error  = $_.Exception.Message
            }
        }
    }
    return $results
}

function Send-Response {
    param(
        [object]$Context,
        [int]$Code = 200,
        [string]$ContentType = 'text/plain; charset=utf-8',
        [string]$Body
    )
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
    $Context.Response.StatusCode = $Code
    $Context.Response.ContentType = $ContentType
    $Context.Response.Headers.Add('Cache-Control', 'no-store, no-cache, must-revalidate, max-age=0')
    $Context.Response.Headers.Add('Pragma', 'no-cache')
    $Context.Response.ContentLength64 = $bytes.Length
    $Context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Context.Response.Close()
}

$Html = @'
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>网卡状态 - 全部物理网卡</title>
<style>
  body { font-family: "Segoe UI", "Microsoft YaHei", sans-serif; background: #f5f7fa; color: #1f2933; margin: 0; padding: 32px; }
  .wrap { max-width: 980px; margin: 0 auto; }
  h1 { font-size: 24px; margin: 0 0 6px; }
  .sub { color: #6b7280; font-size: 13px; margin: 0 0 12px; }
  .mode { display: inline-block; padding: 8px 16px; border-radius: 999px; font-size: 15px; font-weight: 600; margin: 0 0 20px; }
  .mode.external { background: #e6f4ea; color: #0a7d32; }
  .mode.error { background: #fdecea; color: #c62828; }
  .cards { display: flex; gap: 16px; flex-wrap: wrap; }
  .card { flex: 1 1 260px; max-width: 300px; background: #fff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 18px; box-shadow: 0 2px 8px rgba(0,0,0,.04); display: flex; flex-direction: column; }
  .card h2 { font-size: 17px; margin: 0 0 10px; word-break: break-all; }
  .status { font-size: 26px; font-weight: 600; margin: 0 0 6px; }
  .status.up { color: #0a7d32; }
  .status.disabled { color: #6b7280; }
  .status.down { color: #b26a00; }
  .status.notfound { color: #c62828; }
  .detail { color: #6b7280; font-size: 12px; margin: 0 0 4px; word-break: break-all; }
  button { margin-top: auto; background: #2563eb; color: #fff; border: 0; border-radius: 8px; padding: 10px 16px; font-size: 15px; cursor: pointer; }
  button:hover { background: #1d4ed8; }
  button:disabled { background: #9ca3af; cursor: default; }
  #refreshBtn { margin-top: 22px; background: #eef2f7; color: #1f2933; }
  #refreshBtn:hover { background: #e2e8f0; }
  #msg { color: #6b7280; font-size: 14px; min-height: 20px; margin-top: 12px; }
  .selabel { font-size: 17px; font-weight: 600; cursor: pointer; display: flex; align-items: center; gap: 6px; }
  .selabel input { width: 16px; height: 16px; cursor: pointer; }
  .selbar { display: flex; gap: 12px; align-items: center; margin: 0 0 18px; }
  #flipSelectedBtn { margin: 0; }
</style>
</head>
<body>
<div class="wrap">
  <h1>网络适配器状态</h1>
  <p class="sub">自动列出本机全部物理网卡。启用/禁用与 Windows「设置 → 网络和 Internet → 高级网络设置」页面同款机制（Netman 接口），非设备管理器层面的物理禁用；启用时会自动修复历史协议层禁用遗留的 TCP/IPv4+IPv6 绑定异常。可勾选后批量翻转，也可点卡片按钮单独翻转。</p>
  <div class="mode" id="mode">正在读取...</div>
  <div class="cards" id="cards"></div>
  <div class="selbar">
    <button id="flipSelectedBtn">翻转选中的网卡</button>
    <button id="refreshBtn">刷新状态</button>
  </div>
  <div id="msg"></div>
</div>
<script>
function fmt(a) {
  if (a.AdapterOff) return { text: "已禁用", cls: "disabled" };
  var s = a.Status;
  if (s === "Up") return { text: "已连接", cls: "up" };
  if (s === "Disabled") return { text: "已禁用", cls: "disabled" };
  if (s === "Down") return { text: "已断开", cls: "down" };
  if (s === "Disconnected") return { text: "未插网线 / 未连接", cls: "down" };
  if (s === "Not Present") return { text: "设备已禁用", cls: "notfound" };
  if (s === "NotFound") return { text: "未找到", cls: "notfound" };
  return { text: s, cls: "down" };
}
function esc(s) {
  return String(s).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;");
}
var selState = {}; // 保存每个网卡 checkbox 的勾选状态；翻转后刷新不改动用户的选择
function render(list) {
  // 替换 DOM 前抓取当前勾选状态，保证刷新后按原样还原（默认值为 true 仅对新网卡生效）
  var cur = document.querySelectorAll("input.sel");
  for (var q = 0; q < cur.length; q++) { selState[cur[q].getAttribute("data-iface")] = cur[q].checked; }
  var html = "";
  for (var i = 0; i < list.length; i++) {
    var a = list[i];
    var f = fmt(a);
    // 已有状态则沿用（保留用户勾选），首次出现才默认选中（默认值为 true、非 null）
    var checkedAttr = (selState[a.Interface] === undefined || selState[a.Interface]) ? ' checked' : '';
    html += '<div class="card">' +
            '<h2><label class="selabel"><input type="checkbox" class="sel" value="' + a.Interface + '" data-iface="' + a.Interface + '" data-name="' + esc(a.Name) + '"' + checkedAttr + '> ' + esc(a.Name) + '</label></h2>' +
            '<p class="status ' + f.cls + '">' + esc(f.text) + '</p>' +
            '<p class="detail">管理状态: ' + esc(a.AdminStatus || "未知") + '</p>' +
            '<p class="detail">协议绑定: ' + (a.ProtocolDisabled ? "TCP/IPv4+IPv6 存在未启用项（启用时自动修复）" : "TCP/IPv4+IPv6 已启用") + '</p>' +
            '<p class="detail">设备状态: ' + esc(a.Status) + '</p>' +
            '<p class="detail">IP 地址: ' + esc(a.IPAddress || "无") + '</p>' +
            '<p class="detail">接口索引: ' + esc(a.Interface) + '</p>' +
            '<button class="flip" data-iface="' + a.Interface + '" data-name="' + esc(a.Name) + '">' + (a.AdapterOff ? '启用此网卡' : '禁用此网卡') + '</button>' +
            '</div>';
  }
  if (!list.length) html = '<p class="detail">未找到任何物理网卡</p>';
  document.getElementById("cards").innerHTML = html;
  var flips = document.querySelectorAll("button.flip");
  for (var k = 0; k < flips.length; k++) {
    flips[k].onclick = function () { flipOne(this.getAttribute("data-iface"), this.getAttribute("data-name"), this); };
  }
  var upNames = [];
  for (var m = 0; m < list.length; m++) { if (list[m].Status === "Up" && !list[m].AdapterOff) upNames.push(list[m].Name); }
  var modeEl = document.getElementById("mode");
  modeEl.textContent = "当前已连接: " + (upNames.length ? upNames.join("、") : "无");
  modeEl.className = "mode " + (upNames.length ? "external" : "error");
}
function getStatus() {
  return fetch("/api/status?t=" + Date.now(), { cache: "no-store" }).then(function (r) {
    if (!r.ok) throw new Error("HTTP " + r.status);
    return r.json();
  });
}
async function loadStatus() {
  try {
    var data = await getStatus();
    render(data.adapters);
    return true;
  } catch (e) {
    document.getElementById("msg").textContent = "读取状态失败: " + e;
    return false;
  }
}
async function flipOne(iface, name, btn) {
  btn.disabled = true;
  document.getElementById("msg").textContent = "正在翻转 " + name + "，请稍候...";
  try {
    var r = await fetch("/api/toggle?iface=" + encodeURIComponent(iface) + "&t=" + Date.now(), { method: "POST", cache: "no-store" });
    if (!r.ok) throw new Error("HTTP " + r.status);
    var data = await r.json();
    var parts = [];
    for (var i = 0; i < data.results.length; i++) {
      var x = data.results[i];
      parts.push(x.Name + ": " + x.Action + " (" + x.Status + ")" + (x.Error ? " 错误: " + x.Error : ""));
    }
    document.getElementById("msg").textContent = "翻转结果: " + parts.join("; ");
    await loadStatus();
  } catch (e) {
    document.getElementById("msg").textContent = "翻转失败: " + e;
  } finally {
    btn.disabled = false;
  }
}
async function flipSelected() {
  var boxes = document.querySelectorAll("input.sel:checked");
  var btn = document.getElementById("flipSelectedBtn");
  if (!boxes || boxes.length === 0) {
    document.getElementById("msg").textContent = "未选中任何网卡";
    return;
  }
  btn.disabled = true;
  var parts = [];
  for (var i = 0; i < boxes.length; i++) {
    var iface = boxes[i].getAttribute("data-iface");
    var name = boxes[i].getAttribute("data-name");
    document.getElementById("msg").textContent = "正在翻转 " + name + " (" + (i + 1) + "/" + boxes.length + ")，请稍候...";
    try {
      var r = await fetch("/api/toggle?iface=" + encodeURIComponent(iface) + "&t=" + Date.now(), { method: "POST", cache: "no-store" });
      if (!r.ok) throw new Error("HTTP " + r.status);
      var data = await r.json();
      for (var j = 0; j < data.results.length; j++) {
        var x = data.results[j];
        parts.push(x.Name + ": " + x.Action + " (" + x.Status + ")" + (x.Error ? " 错误: " + x.Error : ""));
      }
    } catch (e) {
      parts.push(name + ": 翻转失败 " + e);
    }
  }
  var resultText = "翻转结果: " + parts.join("; ") + " — ";
  var seconds = 7;
  document.getElementById("msg").textContent = resultText + seconds + " 秒后自动刷新...";
  var countdown = setInterval(function () {
    seconds--;
    if (seconds <= 0) {
      clearInterval(countdown);
      document.getElementById("msg").textContent = resultText + "正在刷新...";
      loadStatus();
      btn.disabled = false;
    } else {
      document.getElementById("msg").textContent = resultText + seconds + " 秒后自动刷新...";
    }
  }, 1000);
}
document.getElementById("flipSelectedBtn").onclick = function () { flipSelected(); };
document.getElementById("refreshBtn").onclick = function () { loadStatus(); };
loadStatus();
</script>
</body>
</html>
'@

$listener = $null
$chosenPort = $null
foreach ($candidate in $Port..($Port + 5)) {
    $candidateListener = [System.Net.HttpListener]::new()
    $candidateListener.Prefixes.Add("http://127.0.0.1:$candidate/")
    try {
        $candidateListener.Start()
        $listener = $candidateListener
        $chosenPort = $candidate
        break
    }
    catch {
        $candidateListener.Close()
    }
}

if (-not $listener) {
    Write-Error ("端口 {0}-{1} 均无法绑定，请关闭占用这些端口的程序后重试。" -f $Port, ($Port + 5))
    exit 1
}

$url = "http://127.0.0.1:$chosenPort/"

if (-not $NoBrowser) {
    try { Start-Process $url } catch { }
}

Write-Host ("服务已启动: {0} (关闭此窗口即停止服务)" -f $url)

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $path = $context.Request.Url.AbsolutePath
        $method = $context.Request.HttpMethod

        try {
            if ($path -eq '/' -and $method -eq 'GET') {
                Send-Response -Context $context -ContentType 'text/html; charset=utf-8' -Body $Html
            }
            elseif ($path -eq '/api/status' -and $method -eq 'GET') {
                $data = @{ adapters = @(Get-AdapterInfo) } | ConvertTo-Json -Depth 5 -Compress
                Send-Response -Context $context -ContentType 'application/json; charset=utf-8' -Body $data
            }
            elseif ($path -eq '/api/toggle' -and $method -eq 'POST') {
                # 优先用纯数字 InterfaceIndex 定位，彻底避开中文网卡名在 URL 参数中的编码问题
                $ifaceRaw = $context.Request.QueryString['iface']
                $iface = 0
                if ($ifaceRaw -and [int]::TryParse($ifaceRaw, [ref]$iface)) {
                    $data = @{ results = @(Invoke-Toggle -Interface $iface) } | ConvertTo-Json -Depth 5 -Compress
                }
                else {
                    $data = @{ results = @(Invoke-Toggle) } | ConvertTo-Json -Depth 5 -Compress
                }
                Send-Response -Context $context -ContentType 'application/json; charset=utf-8' -Body $data
            }
            elseif ($path -eq '/favicon.ico') {
                Send-Response -Context $context -Code 204 -Body ''
            }
            else {
                Send-Response -Context $context -Code 404 -Body 'Not found'
            }
        }
        catch {
            try { Send-Response -Context $context -Code 500 -Body $_.Exception.Message } catch { }
        }
    }
}
finally {
    $listener.Stop()
    $listener.Close()
}
