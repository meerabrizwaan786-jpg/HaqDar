@echo off
setlocal
title HaqDar
cd /d "%~dp0app"

where flutter >nul 2>nul
if errorlevel 1 goto noflutter

if exist "web\index.html" if exist "android\app\src\main\AndroidManifest.xml" goto ready
echo First time setup. Please wait and keep the internet on...
call flutter create . --project-name transparent_welfare --org com.transparentwelfare --platforms android,web
if errorlevel 1 goto fail
call flutter pub get
if errorlevel 1 goto fail

:ready
call dart tool/after_create.dart
if errorlevel 1 goto fail

:menu
set "MODE="
set "NAME=Demo data"
if exist "%~dp0firebase_ready.txt" set "MODE=--dart-define=BACKEND=firebase"
if exist "%~dp0firebase_ready.txt" set "NAME=Firebase"
echo.
echo ==============================
echo    HAQDAR  (%NAME%)
echo ==============================
echo   1 = Open in Chrome (web)
echo   2 = Run on connected phone
echo   3 = Make APK
echo   4 = Connect online Firebase (needs a bank card)
echo   5 = Exit
echo.
set "pick="
set /p "pick=Type a number and press Enter: "
if "%pick%"=="1" goto web
if "%pick%"=="2" goto phone
if "%pick%"=="3" goto apk
if "%pick%"=="4" goto firebase
if "%pick%"=="5" exit /b 0
goto menu

:web
call flutter run -d chrome %MODE%
if errorlevel 1 goto fail
goto menu

:phone
call flutter run %MODE%
if errorlevel 1 goto fail
goto menu

:apk
echo Making the APK. The first time is slow. Please do not close this window.
call flutter build apk --release %MODE%
if errorlevel 1 goto fail
copy /y "build\app\outputs\flutter-apk\app-release.apk" "%~dp0HaqDar.apk" >nul
if errorlevel 1 goto fail
echo.
echo APK is ready: HaqDar.apk
explorer /select,"%~dp0HaqDar.apk"
goto menu

:firebase
call "%~dp0CONNECT_ONLINE.bat"
goto menu

:noflutter
echo Flutter was not found on this computer.
echo Install it from https://docs.flutter.dev/get-started and run START.bat again.
pause
exit /b 1

:fail
echo.
echo Something went wrong. Take a screenshot of this window and send it.
pause
exit /b 1
