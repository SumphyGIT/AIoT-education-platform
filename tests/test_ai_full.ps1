$b = @{username="admin";password="123456"} | ConvertTo-Json
$r = Invoke-RestMethod "http://localhost:4000/api/auth/login" -Method Post -Body $b -ContentType "application/json"
$h = @{Authorization="Bearer $($r.data.token)"; "Content-Type"="application/json"}

$body = @{message="你好"} | ConvertTo-Json
$resp = Invoke-RestMethod "http://localhost:4000/api/ai/chat" -Method Post -Body $body -Headers $h -TimeoutSec 60
$json = $resp | ConvertTo-Json -Depth 3 -Compress
$json.Substring(0, [Math]::Min(500, $json.Length))
