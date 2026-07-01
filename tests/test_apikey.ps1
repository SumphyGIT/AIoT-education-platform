try {
    $apiKey = $env:AI_AGENT_API_KEY
    if (-not $apiKey) { $apiKey = "changeme" }
    $r = Invoke-RestMethod "http://localhost:8080/api/devices" -Headers @{"Authorization"="Bearer $apiKey"} -TimeoutSec 5
    "APIKey OK: $($r.data.Count) devices"
} catch {
    "APIKey FAIL: " + $_.Exception.Message
}

try {
    $r2 = Invoke-RestMethod "http://localhost:5000/api/agent/mqtt_publish" -Method Post -Body '{"topic":"test","payload":{}}' -ContentType "application/json" -TimeoutSec 5
    "MQTT publish: $($r2.success)"
} catch {
    "MQTT FAIL: " + $_.Exception.Message
}
