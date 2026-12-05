<#
.SYNOPSIS
  ys-pojia 宿主解封 / 回封脚本（Windows）。

.DESCRIPTION
  DSH Desktop 把源码封在 resources\app.asar 里，插件把补丁写到了解包目录
  resources\app 下，但 Electron 仍然从 app.asar 加载，所以补丁不生效。

  本脚本做的事：
    解封：等 DSH 完全退出 -> app.asar 改名为 app.asar.bak -> 重启 DSH
          重启后 Electron 落到 resources\app，补丁生效。
    回封（-Revert）：等 DSH 退出 -> app.asar.bak 改回 app.asar -> 重启 DSH

  必须先在插件面板「补丁」页点过【应用】，resources\app 存在才有意义。

.PARAMETER Revert
  回滚：把 app.asar.bak 改回 app.asar（补丁失效，回到官方包）。

.PARAMETER NoRestart
  只做换名，不自动启动 DSH。

.PARAMETER Root
  DSH 安装根目录，默认 D:\Program\DeepSeek Harness。换机器/换盘时用。

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\unseal-host.ps1

.EXAMPLE
  # 回滚
  powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\unseal-host.ps1 -Revert

.NOTES
  DSH 自动更新会把 app.asar 装回来，更新后需要重跑一次本脚本。
#>
[CmdletBinding()]
param(
    [switch]$Revert,
    [switch]$NoRestart,
    [string]$Root = 'D:\Program\DeepSeek Harness'
)

$ErrorActionPreference = 'Stop'

$res     = Join-Path $Root 'resources'
$asar    = Join-Path $res  'app.asar'
$bak     = Join-Path $res  'app.asar.bak'
$appDir  = Join-Path $res  'app'
$exe     = Join-Path $Root 'DeepSeek Harness.exe'
$procName = 'DeepSeek Harness'

function Assert-Path([string]$p, [string]$what) {
    if (-not (Test-Path -LiteralPath $p)) { throw "缺少$what：$p" }
}

function Stop-UntilExited {
    Write-Host '[1/4] 等待 DSH 完全退出（托盘右键 -> 退出，不是关窗口）…'
    $waited = 0
    while (Get-Process -Name $procName -ErrorAction SilentlyContinue) {
        Start-Sleep -Milliseconds 500
        $waited += 500
        if ($waited -ge 600000) {
            throw '等了 10 分钟进程还在。请手动退出 DSH 后重跑本脚本。'
        }
    }
    # 退出后文件句柄释放有延迟
    Start-Sleep -Seconds 2
    Write-Host '      进程已全部退出。'
}

function Show-State {
    Write-Host '[3/4] 当前状态：'
    "      app.asar           : {0}" -f (Test-Path -LiteralPath $asar)      | Write-Host
    "      app.asar.bak       : {0}" -f (Test-Path -LiteralPath $bak)       | Write-Host
    "      resources\app      : {0}" -f (Test-Path -LiteralPath $appDir)    | Write-Host
}

function Restart-Dsh {
    if ($NoRestart) {
        Write-Host '[4/4] -NoRestart 已指定，跳过启动。'
        return
    }
    if (-not (Test-Path -LiteralPath $exe)) { throw "找不到可执行文件：$exe" }
    Write-Host '[4/4] 启动 DSH…'
    Start-Process -FilePath $exe
    Write-Host ''
    Write-Host '完成。等 10 秒后用这条确认实际加载路径：'
    Write-Host '  Get-CimInstance Win32_Process -Filter "Name=''DeepSeek Harness.exe''" | Where-Object { $_.CommandLine -match ''dsh'' } | Select-Object -ExpandProperty CommandLine'
    Write-Host '期望：resources\app\dsh\…        不期望：resources\app.asar\dsh\…'
}

Assert-Path $Root '安装目录'
Assert-Path $res  'resources 目录'

if ($Revert) {
    Write-Host '=== 回封：恢复官方 app.asar ==='
    Stop-UntilExited
    if (Test-Path -LiteralPath $asar) {
        Write-Host '      app.asar 已存在，无需回封（可能本来就没解封）。'
    } elseif (Test-Path -LiteralPath $bak) {
        Move-Item -LiteralPath $bak -Destination $asar -Force
        Write-Host '      已还原：app.asar.bak -> app.asar'
        Write-Host '      提示：resources\app 目录保留不删，官方包优先加载，不影响使用。'
    } else {
        throw '既没有 app.asar 也没有 app.asar.bak，状态异常，停止。'
    }
    Show-State
    Restart-Dsh
    return
}

Write-Host '=== 解封：让 Electron 从 resources\app 加载 ==='
Assert-Path $appDir '解包目录（先在插件面板点一次「应用」）'

Stop-UntilExited

if (Test-Path -LiteralPath $asar) {
    if (Test-Path -LiteralPath $bak) {
        Write-Host '      发现旧 .bak，先删除（以当前 asar 为准）。'
        Remove-Item -LiteralPath $bak -Force
    }
    Rename-Item -LiteralPath $asar -NewName 'app.asar.bak'
    Write-Host '      已改名：app.asar -> app.asar.bak'
} elseif (Test-Path -LiteralPath $bak) {
    Write-Host '      app.asar 已不在、.bak 存在 —— 说明已经解封过，跳过改名。'
} else {
    throw '既没有 app.asar 也没有 app.asar.bak，状态异常，停止。'
}

Show-State
Restart-Dsh
