#requires -Version 5.1
<#
.SYNOPSIS
    重新启用 WLAN 无线网卡（解除设备级禁用），恢复系统托盘 WLAN 功能。
    只操作 WLAN，不影响以太网 / 以太网 2。
.NOTES
    必须以管理员身份运行（设备级禁用 Enable-PnpDevice 需要提权）。
#>
$ErrorActionPreference = 'Stop'

$a = Get-NetAdapter -Name 'WLAN' -IncludeHidden -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $a) {
    Write-Host "未找到 WLAN 网卡。"
    Read-Host "按回车退出"
    exit 1
}

Write-Host ("WLAN 当前状态: Status={0} AdminStatus={1}" -f $a.Status, $a.AdminStatus)

$pnpId = $a.PnPDeviceID
$dev = Get-PnpDevice -InstanceId $pnpId -ErrorAction SilentlyContinue
$code = $null
if ($pnpId) {
    $code = (Get-PnpDeviceProperty -InstanceId $pnpId -KeyName 'DEVPKEY_Device_ProblemCode' -ErrorAction SilentlyContinue).Data
}
Write-Host ("PnP 状态: {0}  ProblemCode: {1}" -f $dev.Status, $code)

# 设备级禁用（错误代码 22）需要在 PnP 设备层面启用
if ($dev -and $dev.Status -eq 'Error' -and $code -eq 22) {
    Write-Host "检测到设备级禁用，正在启用设备..."
    Enable-PnpDevice -InstanceId $pnpId -Confirm:$false -ErrorAction Stop
}
# 普通禁用则在网卡层面启用
elseif ($a.Status -eq 'Disabled' -or $a.AdminStatus -eq 'Down') {
    Write-Host "检测到网卡已禁用，正在启用网卡..."
    Enable-NetAdapter -InputObject $a -Confirm:$false -ErrorAction Stop
}
else {
    Write-Host "WLAN 已处于启用状态，无需操作。"
}

Start-Sleep -Seconds 2
$after = Get-NetAdapter -Name 'WLAN' -IncludeHidden -ErrorAction SilentlyContinue | Select-Object -First 1
Write-Host ("启用后状态: Status={0} AdminStatus={1}" -f $after.Status, $after.AdminStatus)

# 确认无线接口已被系统识别
$netsh = netsh wlan show interfaces 2>&1 | Out-String
if ($netsh -match 'SSID|状态|SSID') {
    Write-Host "系统托盘 WLAN 功能应已恢复。"
} else {
    Write-Host "提示：WLAN 已启用，但如托盘仍无 WLAN，可稍等或重启资源管理器。"
}

Read-Host "按回车退出"
