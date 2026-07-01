$ErrorActionPreference = "Continue"
$body = '{"username":"student1","password":"123456"}'
try {
    $r = Invoke-WebRequest -Uri "http://localhost:4000/api/auth/login" -Method POST -Body $body -ContentType "application/json" -TimeoutSec 10 -UseBasicParsing
    $d = $r.Content | ConvertFrom-Json
    $token = $d.data.token
    Write-Host "Login OK"
    
    $h = @{"Authorization"="Bearer $token"}
    $s = Invoke-WebRequest -Uri "http://localhost:4000/api/agent/status" -Headers $h -TimeoutSec 10 -UseBasicParsing
    $sd = $s.Content | ConvertFrom-Json
    Write-Host "Agent OK: mqtt=$($sd.mqtt_connected), uptime=$($sd.uptime_seconds)s, points=$($sd.total_data_points)"
    
    # 测试仪表板数据
    $dash = Invoke-WebRequest -Uri "http://localhost:4000/api/dashboard" -Headers $h -TimeoutSec 10 -UseBasicParsing
    Write-Host "Dashboard: $($dash.StatusCode)"
    
    Write-Host "`n=== ALL PASS ==="
} catch {
    Write-Host "FAIL: $($_.Exception.Message)"
}
