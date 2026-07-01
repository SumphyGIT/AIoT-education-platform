# IoT Education Platform — Quick Start

> Root: `E:\AIoT_platform` | All services run on Windows

---

## One-click Launch

```
Double-click:  E:\AIoT_platform\START.bat
```

Opens all 6 services and launches browser at `http://127.0.0.1:4000`.

## One-click Stop

```
Double-click:  E:\AIoT_platform\STOP.bat
```

## Service Map

| Service | Port | Command |
|---------|------|---------|
| MySQL 8.0 | 3307 | auto (START.bat) |
| Mosquitto | 1883 | Windows service |
| Nginx | 4000 | auto (START.bat) |
| Flask Agent | 5000 | auto (START.bat) |
| SpringBoot | 8080 | auto (START.bat) |
| AI Agent | 5001 | auto (START.bat) |

## Login

```
http://127.0.0.1:4000
admin / 123456    (has AI Lab access)
student1 / 123456
```

## Quick Health Check

```bash
curl -s http://localhost:5000/api/agent/status      # Flask Agent
curl -s http://localhost:5001/api/health             # AI Agent
curl -s http://localhost:8080/actuator/health        # SpringBoot
"E:\A_application\mysql-8.0\bin\mysql.exe" -uroot -p%MYSQL_PASSWORD% --port=3307 -e "SELECT 1"
```

## Common Issues

| # | Symptom | Fix |
|---|---------|-----|
| 1 | Login fails: Connection Refused | Wait 15s for SpringBoot to start |
| 2 | Devices all show "online" | Normal — Flask Agent resets on startup, ESP32 heartbeat restores |
| 3 | AI Lab returns error | Ensure AI Agent .env exists with valid API key |
| 4 | Port conflict | Run STOP.bat then START.bat |
| 5 | ESP32 reads all 0 | Check DHT11 GND connection on breadboard |

## Project Structure

```
E:\AIoT_platform\
├── START.bat                ← One-click start
├── STOP.bat                 ← One-click stop
├── application.yml          ← SpringBoot config
├── nginx-1.26.2\            ← Nginx (:4000)
├── agent_engine\            ← Flask Agent (:5000)
├── ai-agent\                ← AI Agent (:5001)
├── backend\                 ← SpringBoot (:8080)
├── frontend\flutter_web\    ← Flutter Web (served by Nginx)
├── hardware\                ← ESP32 firmware
├── backup\                  ← DB dump
└── logs\                    ← Runtime logs
```
