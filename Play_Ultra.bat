@echo off
rem Super Smash Ottawa on a strong GPU (Vulkan, ultra; Arkesh's Play.bat uses OpenGL for his Intel Arc).
cd /d "%~dp0game"
echo Preparing assets (slow only the first time / after a git pull)...
"%~dp0tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import >nul 2>&1
start "" "%~dp0tools\godot\Godot_v4.7.2-stable_win64.exe" --path .
