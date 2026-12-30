@echo off
setlocal
cd /d "%~dp0"
if not exist host.txt (
  echo Enter SSH destination such as user@example.org
  powershell.exe -NoProfile -Command "$h=Read-Host 'SSH destination'; if($h -cmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*$'){Set-Content -Encoding ASCII -Path host.txt -Value $h}"
)
if not exist host.txt exit /b 1
set "target="
for /f "delims=" %%i in ('findstr /r /x "[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*" host.txt') do set "target=%%i"
if not defined target exit /b 1
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File player.ps1 | ssh -T -o ExitOnForwardFailure=yes -o ServerAliveInterval=20 -o ServerAliveCountMax=3 -L 127.0.0.1:17896:127.0.0.1:17896 "%target%" "python3 -u sneep-obs/server.py"
pause
