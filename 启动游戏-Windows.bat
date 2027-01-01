@echo off
chcp 65001 >nul
echo ============================================================
echo   锈躯荒原 · 启动程序
echo ============================================================
echo.
where godot >nul 2>&1
if %errorlevel% equ 0 (
    echo [INFO] 找到系统已安装的 Godot，使用它启动...
    godot --path "%~dp0" --audio-driver Dummy 2>nul || godot --path "%~dp0"
) else if exist "%~dp0godot.exe" (
    echo [INFO] 使用自带的 godot.exe 启动...
    "%~dp0godot.exe" --path "%~dp0"
) else (
    echo [ERROR] 未找到 Godot 4.6 引擎。
    echo.
    echo 请前往 https://godotengine.org/download 下载 Godot 4.6 标准版，
    echo 将 godot.exe 放在本文件夹，或将 Godot 加入 PATH 后重新运行本脚本。
    echo.
    pause
)
