#requires -Version 5.1
<#
.SYNOPSIS
    Local web page to show and toggle two network adapters.

.NOTES
    Use ps2exe with -requireAdmin to build an EXE that requests UAC on double-click.
    Run this .ps1 directly with -NoBrowser for testing.
#>
[CmdletBinding()]
param(
    [int]$Port = 8765,
    [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'

$AdapterNames = @('WLAN', '以太网 2')

function Get-AdapterInfo {
    $all = @(Get-NetAdapter)
    $list = @()
    foreach ($name in $AdapterNames) {
        $adapter = $all | Where-Object { $_.Name -eq $name } | Select-Object -First 1
        if ($adapter) {
            # 取该网卡上处于 Preferred/Valid 状态的 IPv4 地址（排除 169.254 自动地址）
            $ipAddresses = @(Get-NetIPAddress -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                Where-Object { $_.IPAddress -notlike '169.254.*' } |
                Select-Object -ExpandProperty IPAddress)
            $ipText = if ($ipAddresses.Count -gt 0) { $ipAddresses -join ', ' } else { '无 IPv4 地址' }
            $pnpId = $adapter.PnPDeviceID
            $deviceDisabled = $false
            if ($pnpId) {
                $dev = Get-PnpDevice -InstanceId $pnpId -ErrorAction SilentlyContinue
                if ($dev -and $dev.Status -eq 'Error') {
                    $code = (Get-PnpDeviceProperty -InstanceId $pnpId -KeyName 'DEVPKEY_Device_ProblemCode' -ErrorAction SilentlyContinue).Data
                    if ($code -eq 22) { $deviceDisabled = $true }
                }
            }
            $list += [PSCustomObject]@{
                Name           = $adapter.Name
                Status         = $adapter.Status
                Interface      = $adapter.InterfaceIndex
                IPAddress      = $ipText
                PnpId          = $pnpId
                DeviceDisabled = $deviceDisabled
            }
        }
        else {
            $list += [PSCustomObject]@{
                Name           = $name
                Status         = 'NotFound'
                Interface      = $null
                IPAddress      = '无'
                PnpId          = $null
                DeviceDisabled = $false
            }
        }
    }
    return $list
}

function Invoke-Toggle {
    $results = @()
    foreach ($adapter in (Get-AdapterInfo)) {
        if ($adapter.Status -eq 'NotFound') {
            $results += [PSCustomObject]@{ Name = $adapter.Name; Action = '未找到'; Status = 'NotFound'; Error = '' }
            continue
        }
        try {
            $original = $adapter.Status
            if ($adapter.DeviceDisabled -and $adapter.PnpId) {
                # 设备管理器层面被禁用（错误代码 22）：普通 Enable-NetAdapter 无效，需在设备层面启用
                Enable-PnpDevice -InstanceId $adapter.PnpId -Confirm:$false -ErrorAction Stop
                $action = '启用设备'
            }
            else {
                $adapterObject = Get-NetAdapter -InterfaceIndex $adapter.Interface -ErrorAction Stop
                if ($original -eq 'Disabled') {
                    Enable-NetAdapter -InputObject $adapterObject -Confirm:$false -ErrorAction Stop
                    $action = '启用'
                }
                else {
                    Disable-NetAdapter -InputObject $adapterObject -Confirm:$false -ErrorAction Stop
                    $action = '禁用'
                }
            }
            # 轮询等待状态真正发生变化，最多 15 秒；启用无线设备可能需要更久
            $deadline = (Get-Date).AddSeconds(15)
            $now = $null
            do {
                $now = Get-NetAdapter -Name $adapter.Name -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($now -and $now.Status -ne $original) { break }
                Start-Sleep -Milliseconds 300
            } while ((Get-Date) -lt $deadline)
            $results += [PSCustomObject]@{
                Name   = $adapter.Name
                Action = $action
                Status = if ($now) { $now.Status } else { '未知' }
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
<title>网卡状态</title>
<style>
  body { font-family: "Segoe UI", "Microsoft YaHei", sans-serif; background: #f5f7fa; color: #1f2933; margin: 0; padding: 32px; }
  .wrap { max-width: 720px; margin: 0 auto; }
  h1 { font-size: 24px; margin: 0 0 12px; }
  .mode { display: inline-block; padding: 8px 16px; border-radius: 999px; font-size: 16px; font-weight: 600; margin: 0 0 20px; }
  .mode.external { background: #e6f4ea; color: #0a7d32; }
  .mode.internal { background: #e8f0fe; color: #1d4ed8; }
  .mode.error { background: #fdecea; color: #c62828; }
  .cards { display: flex; gap: 16px; flex-wrap: wrap; }
  .card { flex: 1 1 300px; background: #fff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 20px; box-shadow: 0 2px 8px rgba(0,0,0,.04); }
  .card h2 { font-size: 18px; margin: 0 0 12px; }
  .status { font-size: 28px; font-weight: 600; margin: 0 0 6px; }
  .status.up { color: #0a7d32; }
  .status.disabled { color: #6b7280; }
  .status.down { color: #b26a00; }
  .status.notfound { color: #c62828; }
  .detail { color: #6b7280; font-size: 13px; margin: 0; }
  button { margin-top: 24px; background: #2563eb; color: #fff; border: 0; border-radius: 8px; padding: 12px 20px; font-size: 16px; cursor: pointer; }
  button:hover { background: #1d4ed8; }
  button:disabled { background: #9ca3af; cursor: default; }
  #msg { color: #6b7280; font-size: 14px; min-height: 20px; margin-top: 12px; }
</style>
</head>
<body>
<div class="wrap">
  <h1>网络适配器状态</h1>
  <div class="mode" id="mode">正在读取...</div>
  <div class="cards" id="cards"></div>
  <button id="toggleBtn">翻转两个网卡并刷新</button>
  <div id="msg"></div>
</div>
<script>
function fmt(s, name) {
  if (s === "Up") return { text: "已连接", cls: "up" };
  if (s === "Disabled") return { text: "已禁用", cls: "disabled" };
  if (s === "Down") return { text: "已断开", cls: "down" };
  if (s === "Disconnected" && name === "以太网 2") return { text: "未插网线", cls: "down" };
  if (s === "Not Present") return { text: "设备已禁用", cls: "notfound" };
  if (s === "NotFound") return { text: "未找到", cls: "notfound" };
  return { text: s, cls: "down" };
}
function render(list) {
  var html = "";
  for (var i = 0; i < list.length; i++) {
    var a = list[i];
    var f = fmt(a.Status, a.Name);
    html += "<div class=\"card\"><h2>" + a.Name + "</h2>" +
            "<p class=\"status " + f.cls + "\">" + f.text + "</p>" +
            "<p class=\"detail\">原始状态: " + a.Status + "</p>" +
            "<p class=\"detail\">IP 地址: " + (a.IPAddress || "无") + "</p></div>";
  }
  document.getElementById("cards").innerHTML = html;

  var wlanUp = false, ethUp = false, wlanIp = "", ethIp = "";
  for (var j = 0; j < list.length; j++) {
    if (list[j].Name === "WLAN") { wlanUp = (list[j].Status === "Up"); wlanIp = list[j].IPAddress || "无"; }
    if (list[j].Name === "以太网 2") { ethUp = (list[j].Status === "Up"); ethIp = list[j].IPAddress || "无"; }
  }
  var mode, cls, connectedIp = "";
  if (wlanUp && !ethUp) { mode = "外网"; cls = "external"; connectedIp = wlanIp; }
  else if (ethUp && !wlanUp) { mode = "内网"; cls = "internal"; connectedIp = ethIp; }
  else { mode = "错误"; cls = "error"; }
  var modeEl = document.getElementById("mode");
  var ipText = connectedIp ? "  已连接 IP: " + connectedIp : "";
  modeEl.textContent = "当前网络: " + mode + "  (WLAN " + (wlanUp ? "已连接" : "未连接") + ", 以太网 2 " + (ethUp ? "已连接" : "未连接") + ")" + ipText;
  modeEl.className = "mode " + cls;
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
    return data.adapters;
  } catch (e) {
    document.getElementById("msg").textContent = "读取状态失败: " + e;
    return null;
  }
}
async function runCountdown() {
  var msgEl = document.getElementById("msg");
  var state = JSON.parse(sessionStorage.getItem("refreshState"));
  var count = state.count;
  for (var s = 5; s >= 1; s--) {
    msgEl.textContent = s + " 秒后刷新（已刷新 " + count + "/2 次）";
    await new Promise(function (resolve) { setTimeout(resolve, 1000); });
  }
  count++;
  sessionStorage.setItem("refreshState", JSON.stringify({ count: count, active: true }));
  location.href = location.pathname + "?t=" + Date.now();
}
function initRefreshCycle() {
  var raw = sessionStorage.getItem("refreshState");
  if (!raw) return false;
  var state;
  try { state = JSON.parse(raw); } catch (e) { sessionStorage.removeItem("refreshState"); return false; }
  if (!state.active) return false;
  if (state.count >= 2) {
    sessionStorage.removeItem("refreshState");
    var last = sessionStorage.getItem("toggleResult");
    sessionStorage.removeItem("toggleResult");
    document.getElementById("msg").textContent = "翻转完成，已刷新 2 次" + (last ? "。" + last : "");
    return true;
  }
  runCountdown();
  return true;
}
document.getElementById("toggleBtn").onclick = async function () {
  var btn = this;
  btn.disabled = true;
  document.getElementById("msg").textContent = "正在翻转网卡，请稍候...";
  try {
    var r = await fetch("/api/toggle?t=" + Date.now(), { method: "POST", cache: "no-store" });
    if (!r.ok) throw new Error("HTTP " + r.status);
    var data = await r.json();
    var parts = [];
    for (var i = 0; i < data.results.length; i++) {
      var x = data.results[i];
      parts.push(x.Name + ": " + x.Action + " (" + x.Status + ")" + (x.Error ? " 错误: " + x.Error : ""));
    }
    sessionStorage.setItem("toggleResult", "已翻转: " + parts.join("; "));
    sessionStorage.setItem("refreshState", JSON.stringify({ count: 0, active: true }));
    runCountdown();
  } catch (e) {
    document.getElementById("msg").textContent = "翻转失败: " + e;
    btn.disabled = false;
  }
};
loadStatus();
initRefreshCycle();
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
                $data = @{ results = @(Invoke-Toggle) } | ConvertTo-Json -Depth 5 -Compress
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
