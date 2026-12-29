@echo off
setlocal
title HaqDar - Free Firebase
cd /d "%~dp0"
set "PROJ=demo-transparent-welfare"
set "READY=http://127.0.0.1:5001/%PROJ%/asia-south1/paymentReturn"

where npm >nul 2>nul
if errorlevel 1 goto nonode
if not exist "app\web\index.html" goto nosetup

rem Android Studio already contains Java, so it is used when it is there.
if exist "%ProgramFiles%\Android\Android Studio\jbr\bin\java.exe" set "JAVA_HOME=%ProgramFiles%\Android\Android Studio\jbr"
if defined JAVA_HOME set "PATH=%JAVA_HOME%\bin;%PATH%"
where java >nul 2>nul
if errorlevel 1 goto nojava

where firebase.cmd >nul 2>nul
if not errorlevel 1 goto haveTools
echo Installing Firebase tools, only the first time...
call npm install -g firebase-tools
if errorlevel 1 goto fail
:haveTools

if exist "functions\node_modules\firebase-admin" goto haveBackend
echo Preparing the backend, only the first time...
cd functions
call npm install
if errorlevel 1 goto fail
cd ..
:haveBackend

cd app
call dart tool/after_create.dart
if errorlevel 1 goto fail
cd ..

curl -s -f -o nul "%READY%"
if not errorlevel 1 goto menu
echo Starting Firebase in a second window. Keep that window open.
set "IMPORT="
if exist "emulator-data\firebase-export-metadata.json" set "IMPORT=--import emulator-data"
start "TW Firebase" cmd /k firebase.cmd emulators:start --project %PROJ% %IMPORT%

set /a TRIES=0
:wait
set /a TRIES+=1
if %TRIES% gtr 150 goto slow
timeout /t 2 /nobreak >nul
curl -s -f -o nul "%READY%"
if errorlevel 1 goto wait
curl -s -f -o nul "http://127.0.0.1:4000"
if errorlevel 1 goto wait

if defined IMPORT goto menu
echo Adding sample accounts and data...
cd functions
call npm run seed
if errorlevel 1 goto fail
cd ..
call :save

:menu
echo.
echo ==============================
echo    HAQDAR  (Free Firebase)
echo ==============================
echo   1 = Open in Chrome (web)
echo   2 = Run on connected phone (same Wi-Fi)
echo   3 = Show the database
echo   4 = Save and close
echo   5 = Add Claude AI key
echo.
echo   Login: donor@demo.com, org@demo.com, admin@demo.com
echo   Password: Demo@123
echo.
set "pick="
set /p "pick=Type a number and press Enter: "
if "%pick%"=="1" goto web
if "%pick%"=="2" goto phone
if "%pick%"=="3" goto data
if "%pick%"=="4" goto finish
if "%pick%"=="5" goto key
goto menu

:web
cd app
call flutter run -d chrome --dart-define=BACKEND=emulator
cd ..
call :save
goto menu

:phone
set "IP="
for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1).IPv4Address.IPAddress"`) do set "IP=%%i"
if "%IP%"=="" goto noip
echo If Windows asks about the firewall, choose Allow.
cd app
call flutter run --dart-define=BACKEND=emulator --dart-define=EMULATOR_HOST=%IP%
cd ..
call :save
goto menu

:data
start "" "http://127.0.0.1:4000/firestore"
goto menu

:key
cd functions
call npm run key --silent
if errorlevel 1 goto keyback
echo Now choose 4, then open FREE_FIREBASE.bat again to switch Claude on.
:keyback
cd ..
goto menu

:finish
call :save
taskkill /fi "WINDOWTITLE eq TW Firebase*" /t /f >nul 2>nul
exit /b 0

:save
echo Saving your data...
call firebase.cmd emulators:export emulator-data --project %PROJ% --force
if errorlevel 1 echo WARNING: the data could not be saved.
exit /b 0

:noip
echo Connect this computer to Wi-Fi first.
goto menu

:nonode
echo Node.js was not found. Install the LTS version from https://nodejs.org and try again.
pause
exit /b 1

:nojava
echo Java was not found. Install Android Studio, or Java 21 from https://adoptium.net and try again.
pause
exit /b 1

:nosetup
echo Run START.bat once first, so that the setup is complete.
pause
exit /b 1

:slow
echo Firebase did not start in time. Send a screenshot of the window named TW Firebase.
pause
exit /b 1

:fail
echo.
echo Something went wrong. Take a screenshot of this window and send it.
pause
exit /b 1
