@echo off
title IoT Platform - Stop All Services
echo ========================================
echo   Stopping IoT Platform Services...
echo ========================================
echo.

echo [1] Stopping AI Agent (5001)...
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":5001" ^| findstr "LISTENING"') do taskkill /F /PID %%a >nul 2>&1
echo   AI Agent: stopped

echo [2] Stopping SpringBoot (8080)...
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":8080" ^| findstr "LISTENING"') do taskkill /F /PID %%a >nul 2>&1
echo   SpringBoot: stopped

echo [3] Stopping Flask Agent (5000)...
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":5000" ^| findstr "LISTENING"') do taskkill /F /PID %%a >nul 2>&1
echo   Flask Agent: stopped

echo [4] Stopping Nginx (4000)...
taskkill /F /IM nginx.exe >nul 2>&1
echo   Nginx: stopped

echo [5] Stopping MySQL (3307)...
E:\A_application\mysql-8.0\bin\mysqladmin.exe -uroot -p%MYSQL_PASSWORD% --port=3307 shutdown >nul 2>&1
if %errorlevel% equ 0 (
    echo   MySQL: stopped
) else (
    taskkill /F /IM mysqld.exe >nul 2>&1
    echo   MySQL: force stopped
)

echo.
echo ========================================
echo   All services stopped.
echo ========================================
pause
