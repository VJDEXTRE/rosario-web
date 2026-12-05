@echo off
setlocal
set "ROSARIO_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
where pwsh.exe >nul 2>&1 && set "ROSARIO_PS=pwsh.exe"
"%ROSARIO_PS%" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0iniciar.ps1" %*
set "CODIGO=%ERRORLEVEL%"
if not "%CODIGO%"=="0" pause
exit /b %CODIGO%
