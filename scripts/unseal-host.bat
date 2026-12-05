@echo off
chcp 936 >nul
setlocal EnableExtensions EnableDelayedExpansion
title ys-pojia 宿主解封工具

rem ============================================================
rem  ys-pojia 宿主解封 / 回封（Windows 批处理）
rem
rem  用法：
rem    unseal-host.bat            解封：等 DSH 退出 -^> app.asar 改名 .bak -^> 重启
rem    unseal-host.bat revert     回封：app.asar.bak 改回 app.asar -^> 重启
rem    unseal-host.bat status     只看状态，不改文件
rem
rem  前提：先在插件面板「补丁」页点过【应用】，resources\app 存在。
rem  注意：DSH 自动更新会把 app.asar 装回来，更新后需要重跑一次。
rem ============================================================

set "ROOT=D:\Program\DeepSeek Harness"
set "RES=%ROOT%\resources"
set "ASAR=%RES%\app.asar"
set "BAK=%RES%\app.asar.bak"
set "APPDIR=%RES%\app"
set "EXE=%ROOT%\DeepSeek Harness.exe"
set "MODE=%~1"
if "%MODE%"=="" set "MODE=unseal"

if /I "%MODE%"=="status" goto status
if /I "%MODE%"=="revert" goto elevate
if /I "%MODE%"=="unseal" goto elevate
echo [错误] 未知参数：%MODE%
echo        可用：unseal / revert / status
exit /b 2

:elevate
fltmc >nul 2>&1
if not errorlevel 1 goto main
echo [提示] 需要管理员权限，正在提权……
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -ArgumentList '%MODE%' -Verb RunAs"
exit /b

:main
cls
if /I "%MODE%"=="revert" (
    echo ==========================================
    echo   回封：恢复官方 app.asar
    echo ==========================================
) else (
    echo ==========================================
    echo   解封：让 Electron 从 resources\app 加载
    echo ==========================================
)
echo.

if not exist "%ROOT%" goto err_root
if not exist "%RES%" goto err_res
if /I "%MODE%"=="revert" goto check_ok
if not exist "%APPDIR%" goto err_appdir

:check_ok
echo [1/4] 等待 DSH 完全退出（托盘右键 -^> 退出，不是关窗口）……
call :wait_exit
if errorlevel 1 goto fail
echo       进程已全部退出。
echo.

if /I "%MODE%"=="revert" goto do_revert
goto do_unseal

:do_unseal
echo [2/4] 改名 app.asar -^> app.asar.bak
if exist "%ASAR%" goto unseal_has_asar
if exist "%BAK%" goto unseal_already
echo [错误] 既没有 app.asar 也没有 app.asar.bak，状态异常，停止。
goto fail

:unseal_already
echo       app.asar 已不在、.bak 存在 —— 之前已解封，跳过改名。
goto verify

:unseal_has_asar
if not exist "%BAK%" goto unseal_rename
echo       发现旧 .bak，先删除（以当前 asar 为准）。
del /F /Q "%BAK%" >nul 2>&1
if exist "%BAK%" goto err_bak_locked

:unseal_rename
move /Y "%ASAR%" "%BAK%" >nul 2>&1
if errorlevel 1 goto err_rename
echo       已改名：app.asar -^> app.asar.bak
goto verify

:do_revert
echo [2/4] 还原 app.asar.bak -^> app.asar
if not exist "%ASAR%" goto revert_go
echo       app.asar 已存在，无需回封（可能本来就没解封）。
goto verify

:revert_go
if not exist "%BAK%" goto revert_none
move /Y "%BAK%" "%ASAR%" >nul 2>&1
if errorlevel 1 goto err_rename
echo       已还原：app.asar.bak -^> app.asar
echo       提示：resources\app 目录保留不删，官方包优先加载，不影响使用。
goto verify

:revert_none
echo [错误] 既没有 app.asar 也没有 app.asar.bak，状态异常，停止。
goto fail

:verify
echo.
echo [3/4] 当前状态：
call :show_state
echo.

echo [4/4] 启动 DSH……
if not exist "%EXE%" goto err_exe
start "" "%EXE%"
echo.
echo ==========================================
echo   完成。等 10 秒后在 PowerShell 里确认加载路径：
echo.
echo   Get-CimInstance Win32_Process -Filter "Name='DeepSeek Harness.exe'" ^| Where-Object { $_.CommandLine -match 'dsh' } ^| Select-Object -ExpandProperty CommandLine
echo.
if /I "%MODE%"=="revert" (
    echo   期望：resources\app.asar\dsh\...
) else (
    echo   期望：resources\app\dsh\...   而不是 app.asar\dsh
)
echo ==========================================
echo.
pause
exit /b 0

:status
cls
echo ==========================================
echo   ys-pojia 宿主状态
echo ==========================================
echo.
call :show_state
echo.
tasklist /FI "IMAGENAME eq DeepSeek Harness.exe" 2>nul | find /I "DeepSeek Harness.exe" >nul
if errorlevel 1 (
    echo DSH 进程：无 —— 已退出，可以直接运行解封
) else (
    echo DSH 进程：有 —— 先完全退出 DSH 再解封
)
echo.
echo 判定「解封已生效」的三条：
echo   app.asar        不存在
echo   app.asar.bak    存在
echo   resources\app   存在
echo.
pause
exit /b 0

:show_state
if exist "%ASAR%"   (echo       app.asar          : 存在) else (echo       app.asar          : 不存在)
if exist "%BAK%"    (echo       app.asar.bak      : 存在) else (echo       app.asar.bak      : 不存在)
if exist "%APPDIR%" (echo       resources\app     : 存在) else (echo       resources\app     : 不存在)
exit /b 0

:wait_exit
set /a _waited=0
:wait_loop
tasklist /FI "IMAGENAME eq DeepSeek Harness.exe" 2>nul | find /I "DeepSeek Harness.exe" >nul
if errorlevel 1 goto wait_done
set /a _waited+=2
if !_waited! GEQ 600 goto err_timeout
timeout /t 2 /nobreak >nul
goto wait_loop
:wait_done
timeout /t 2 /nobreak >nul
exit /b 0

:err_root
echo [错误] 找不到安装目录：%ROOT%
goto fail
:err_res
echo [错误] 找不到 resources 目录：%RES%
goto fail
:err_appdir
echo [错误] 找不到解包目录：%APPDIR%
echo        先在插件面板「补丁」页点一次【应用】把包解开，再运行本脚本。
goto fail
:err_exe
echo [错误] 找不到可执行文件：%EXE%
goto fail
:err_bak_locked
echo [错误] 旧备份删不掉，可能被占用。确认 DSH 已全退后重试。
goto fail
:err_rename
echo [错误] 改名失败 —— 文件仍被占用。
echo        请确认托盘已退出、任务管理器里没有 DeepSeek Harness 进程，再重跑。
goto fail
:err_timeout
echo [错误] 等了 10 分钟进程还在。手动退出 DSH 后重跑本脚本。
goto fail

:fail
echo.
echo 脚本已停止，未做任何进一步改动。
echo.
pause
exit /b 1
