@echo off
rem Miami Brickell en drone FPV. Tab cambia a persona o carro.
cd /d "%~dp0game"
echo Preparando assets (solo tarda la primera vez)...
"%~dp0tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import >nul 2>&1
start "" "%~dp0tools\godot\Godot_v4.7.2-stable_win64.exe" --path . -- --level=city --city=miami --rig=drone
