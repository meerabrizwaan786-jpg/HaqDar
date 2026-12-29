@echo off
setlocal
title HaqDar - Make Link
if not exist "%~dp0app\web\index.html" goto nosetup
cd /d "%~dp0app"
echo Preparing the website. The first time is slow. Please wait...
call dart tool/after_create.dart
if errorlevel 1 goto fail
call flutter build web --release
if errorlevel 1 goto fail
if not exist "build\web\index.html" goto fail
if exist "%~dp0WEBSITE" rmdir /s /q "%~dp0WEBSITE"
xcopy /e /i /q /y "build\web" "%~dp0WEBSITE" >nul
if errorlevel 1 goto fail
echo.
echo Ready. Drag the folder named WEBSITE onto the page that opens now.
start "" "https://app.netlify.com/drop"
explorer /select,"%~dp0WEBSITE"
pause
exit /b 0

:nosetup
echo Put this file beside START.bat, and run START.bat once first.
pause
exit /b 1

:fail
echo.
echo Something went wrong. Take a screenshot of this window and send it.
pause
exit /b 1
