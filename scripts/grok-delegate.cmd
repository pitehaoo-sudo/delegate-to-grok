@echo off
setlocal
set "DELEGATE_SCRIPT=%USERPROFILE%\.codex\skills\delegate-to-grok\scripts\grok-delegate.ps1"
if not exist "%DELEGATE_SCRIPT%" (
  echo delegate-to-grok skill is not installed at "%DELEGATE_SCRIPT%". 1>&2
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%DELEGATE_SCRIPT%" %*
exit /b %ERRORLEVEL%
