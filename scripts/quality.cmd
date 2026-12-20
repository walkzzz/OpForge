@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0quality.ps1" %*
exit /b %ERRORLEVEL%
