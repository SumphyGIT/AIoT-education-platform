$b = @{username="admin";password="123456"} | ConvertTo-Json
$r = Invoke-RestMethod "http://localhost:4000/api/auth/login" -Method Post -Body $b -ContentType "application/json"
$h = @{Authorization="Bearer $($r.data.token)"}

"=== Admin key-status ==="
$s = Invoke-RestMethod "http://localhost:4000/api/ai/key-status" -Headers $h
"s=$($s.success) hasKey=$($s.data.hasKey) masked=$($s.data.maskedKey)"

"=== Student1 key-status ==="
$b2 = @{username="student1";password="123456"} | ConvertTo-Json
$r2 = Invoke-RestMethod "http://localhost:4000/api/auth/login" -Method Post -Body $b2 -ContentType "application/json"
$h2 = @{Authorization="Bearer $($r2.data.token)"}
$s2 = Invoke-RestMethod "http://localhost:4000/api/ai/key-status" -Headers $h2
"s=$($s2.success) hasKey=$($s2.data.hasKey)"
