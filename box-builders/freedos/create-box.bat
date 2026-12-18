@echo off
setlocal
cd /d "%~dp0"

where.exe vagrant >nul 2>nul
if errorlevel 1 (
    echo ERROR: Vagrant is not installed or is not on PATH.
    exit /b 1
)

set "VBOX_DIR=%ProgramFiles%\Oracle\VirtualBox"
if not exist "%VBOX_DIR%\VBoxManage.exe" (
    echo ERROR: VirtualBox was not found at "%VBOX_DIR%".
    exit /b 1
)
set "PATH=%PATH%;%VBOX_DIR%"

if not exist "output" mkdir "output"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "build-box.ps1"
if errorlevel 1 (
    echo ERROR: Failed to build the FreeDOS box.
    exit /b 1
)

vagrant box add --force --name freedos-virtualbox "output\freedos-virtualbox.box"
if errorlevel 1 (
    echo ERROR: The box was built but could not be registered with Vagrant.
    exit /b 1
)

echo.
echo Box built and registered as freedos-virtualbox.
echo Start it with: vagrant up --provider virtualbox
exit /b 0
