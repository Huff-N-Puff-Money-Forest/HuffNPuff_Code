@echo off
setlocal
cd /d "%~dp0"
dart run tool/hnp_cli.dart
set EXIT_CODE=%ERRORLEVEL%
if not "%EXIT_CODE%"=="0" pause
exit /b %EXIT_CODE%
