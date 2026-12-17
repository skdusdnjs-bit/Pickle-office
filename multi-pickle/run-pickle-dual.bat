@echo off
setlocal EnableExtensions
chcp 65001 >nul 2>&1
cd /d "%~dp0"

set "PS1=%~dp0pickle-dual-launcher.ps1"

echo.
echo  ============================================================
echo   Pickle dual launcher  (run-pickle-dual.bat)
echo  ============================================================
echo.

if not exist "%PS1%" goto :nops1

where powershell >nul 2>&1
if errorlevel 1 goto :nops

set "EXTRA="
set "ARG1=%~1"
if /i "%ARG1%"=="setup" set "EXTRA=-Reconfigure"
if /i "%ARG1%"=="reconfigure" set "EXTRA=-Reconfigure"
if /i "%ARG1%"=="list" set "EXTRA=-List"
if /i "%ARG1%"=="2" set "EXTRA=-Split 2"
if /i "%ARG1%"=="3" set "EXTRA=-Split 3"
if /i "%ARG1%"=="4" set "EXTRA=-Split 4"

powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %EXTRA%
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" (
  echo.
  echo  ------------------------------------------------------------
  echo   The launcher stopped with code %RC%.
  echo   Messages are above. Press any key to close this window.
  echo  ------------------------------------------------------------
  pause >nul
)

exit /b %RC%

:nops1
echo  [ERROR] pickle-dual-launcher.ps1 was not found in this folder.
echo.
echo   This .bat file and pickle-dual-launcher.ps1 must sit in the
echo   same folder. Download both files again:
echo   https://skdusdnjs-bit.github.io/Pickle-office/multi-pickle/
echo.
echo   Or download the zip (both files inside) and unzip it.
echo.
pause
exit /b 1

:nops
echo  [ERROR] Windows PowerShell was not found on this PC.
echo.
echo   Windows PowerShell is built into Windows. If it is missing,
echo   open Settings ^> System ^> Optional features and add it.
echo.
pause
exit /b 1
