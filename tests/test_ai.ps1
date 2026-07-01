# 用 admin 登录，发一条消息测试 AI 对话
$b = @{username="admin";password="123456"} | ConvertTo-Json
$r = Invoke-RestMethod "http://localhost:4000/api/auth/login" -Method Post -Body $b -ContentType "application/json"
$h = @{Authorization="Bearer $($r.data.token)"; "Content-Type"="application/json"}

$body = @{message="查看所有设备状态"} | ConvertTo-Json
$resp = Invoke-RestMethod "http://localhost:4000/api/ai/chat" -Method Post -Body $body -Headers $h -TimeoutSec 30
"s=$($resp.success)"
if ($resp.success) {
    "reply=$($resp.data.reply.Substring(0, [Math]::Min(200, $resp.data.reply.Length)))"
    "timeMs=$($resp.data.responseTimeMs)"
    "toolCalls=$($resp.data.toolCalls.Count)"
}
