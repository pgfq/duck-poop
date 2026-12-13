@echo off
REM duck-poop Windows 启动脚本（脚本所在目录即项目根）
REM 优先用同目录的 Godot exe，找不到则尝试 PATH 里的 godot
setlocal
cd /d "%~dp0"

if exist "Godot_v4.7.2-stable_win64.exe" (
  start "" "%~dp0Godot_v4.7.2-stable_win64.exe" --path "%~dp0"
  goto :eof
)

where godot >nul 2>nul
if %errorlevel%==0 (
  start "" godot --path "%~dp0"
  goto :eof
)

echo 未找到 Godot 4.7。
echo 请把 Windows 版 Godot exe 放到本文件夹，或安装 Godot 并加入 PATH。
echo 下载地址：https://godotengine.org/download/windows/
pause
