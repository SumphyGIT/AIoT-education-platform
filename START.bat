@echo off
title IoT Platform Launcher
echo ========================================
echo   IoT Education Platform - Launcher
echo ========================================
echo.

set MYSQL_HOME=E:\A_application\mysql-8.0
set PROJECT=E:\AIoT_platform

:: [1/6] MySQL
echo [1/6] Starting MySQL 8.0 (3307)...
cd /d %MYSQL_HOME%
netstat -ano | findstr ":3307" | findstr "LISTENING" >nul
if %errorlevel% equ 0 (
    echo   MySQL: port 3307 already listening
) else (
    start "" /B bin\mysqld.exe --defaults-file=%MYSQL_HOME%\my.ini
    echo   MySQL: launched (warming up in background)
)
cd /d %PROJECT%
echo.

:: [2/6] Mosquitto
echo [2/6] Starting Mosquitto MQTT (1883)...
sc query mosquitto | find "RUNNING" >nul
if %errorlevel% neq 0 (sc start mosquitto >nul 2>&1)
echo   Mosquitto: OK
echo.

:: [3/6] Nginx
echo [3/6] Starting Nginx (4000)...
taskkill /F /IM nginx.exe >nul 2>&1
timeout /t 1 /nobreak >nul
start "" /B %PROJECT%\nginx-1.26.2\nginx.exe -p %PROJECT%\nginx-1.26.2
timeout /t 2 /nobreak >nul
echo   Nginx: launched
echo.

:: [4/6] Flask
echo [4/6] Starting Flask Agent (5000)...
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":5000" ^| findstr "LISTENING"') do taskkill /F /PID %%a >nul 2>&1
start "" /B cmd /c "set MYSQL_HOST=127.0.0.1&&set MYSQL_PORT=3307&&cd /d %PROJECT%\agent_engine&&python app.py > %PROJECT%\logs\flask.log 2>&1"
echo   Flask: launched
echo.

:: [5/6] SpringBoot
echo [5/6] Starting SpringBoot (8080)...
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":8080" ^| findstr "LISTENING"') do taskkill /F /PID %%a >nul 2>&1
timeout /t 2 /nobreak >nul
cd /d %PROJECT%
mkdir logs 2>nul
start "" /B cmd /c "java -jar backend\iot-platform\target\iot-platform-1.0.0.jar --spring.config.location=file:%PROJECT%\application.yml > logs\springboot.log 2>&1"
echo   SpringBoot: launched (check logs\springboot.log if fails)
echo.

:: [6/6] AI Agent
echo [6/6] Starting AI Agent (5001)...
if exist "%PROJECT%\ai-agent\.env" (
    start "" /B cmd /c "cd /d %PROJECT%\ai-agent && python ai_agent.py > %PROJECT%\logs\ai_agent.log 2>&1"
    echo   AI Agent: launched
) else (
    echo   AI Agent: .env missing, skip
)
echo.

echo ========================================
echo   Waiting 5s for services to start...
echo   Then opening http://127.0.0.1:4000
echo ========================================
timeout /t 5 /nobreak >nul
start http://127.0.0.1:4000
exit
