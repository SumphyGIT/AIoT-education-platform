$ErrorActionPreference = "Stop"
try {
    $r = Invoke-WebRequest -Uri "http://localhost:4000/api/agent/status" -TimeoutSec 10 -UseBasicParsing
    Write-Host "OK: $($r.StatusCode)"
    Write-Host $r.Content.Substring(0, [Math]::Min(200, $r.Content.Length))
} catch {
    Write-Host "FAIL: $($_.Exception.Message)"
}
