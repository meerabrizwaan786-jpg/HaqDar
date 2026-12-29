@echo off
setlocal
title HaqDar - Firebase
cd /d "%~dp0"

where npm >nul 2>nul
if errorlevel 1 goto nonode
if not exist "app\web\index.html" goto nosetup

echo Use a NEW Firebase project made only for this app.
echo Find its Project ID in Firebase console, Project settings.
echo.
set "PID="
set /p "PID=Type your Firebase Project ID: "
if "%PID%"=="" goto fail

echo.
echo [1/5] Installing Firebase tools...
call npm install -g firebase-tools
if errorlevel 1 goto fail
call dart pub global activate flutterfire_cli
if errorlevel 1 goto fail

echo [2/5] Log in with your Google account in the browser...
call firebase.cmd login
if errorlevel 1 goto fail

echo [3/5] Connecting the app...
cd app
call dart pub global run flutterfire_cli:flutterfire configure --project=%PID% --platforms=android,web --android-package-name=com.transparentwelfare.transparent_welfare --yes
if errorlevel 1 goto fail
cd ..

echo [4/5] Preparing the backend...
cd functions
call npm install
if errorlevel 1 goto fail
cd ..

echo [5/5] Uploading the backend. Please wait...
call firebase.cmd deploy --only firestore,storage,functions --project %PID% --force
if errorlevel 1 goto deployfail

echo %PID%> firebase_ready.txt
echo.
echo Firebase is connected. The app will now use your real database.
pause
exit /b 0

:nonode
echo Node.js was not found. Install the LTS version from https://nodejs.org and try again.
pause
exit /b 1

:nosetup
echo Run START.bat once first, so that the setup is complete.
pause
exit /b 1

:deployfail
echo.
echo The upload failed. In a new project this can happen the first time.
echo Wait 5 minutes and try again. If it fails again, send a screenshot of this window.
pause
exit /b 1

:fail
echo.
echo Something went wrong. Take a screenshot of this window and send it.
pause
exit /b 1
