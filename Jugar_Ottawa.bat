@echo off
rem Ottawa (centro / Parliament Hill), caminando con bodycam. Tab cambia a carro o drone.
cd /d "%~dp0game"
echo Preparando assets (solo tarda la primera vez)...
"%~dp0tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import >nul 2>&1
start "" "%~dp0tools\godot\Godot_v4.7.2-stable_win64.exe" --path . -- --level=city --city=ottawa --rig=walker
