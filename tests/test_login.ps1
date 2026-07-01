$ErrorActionPreference = "Continue"

# 用 student1 试试
$loginBody = '{"username":"student1","password":"123456"}'
try {
    $loginResp = Invoke-WebRequest -Uri "http://localhost:4000/api/auth/login" -Method POST -Body $loginBody -ContentType "application/json" -TimeoutSec 10 -UseBasicParsing
    Write-Host "Login Status: $($loginResp.StatusCode)"
    Write-Host "Content: $($loginResp.Content)"
    
    $loginData = $loginResp.Content | ConvertFrom-Json
    Write-Host "success: $($loginData.success)"
    if ($loginData.data) {
        Write-Host "has token: $($null -ne $loginData.data.token)"
        Write-Host "has user: $($loginData.data.user -ne $null)"
    }
    if ($loginData.message) {
        Write-Host "message: $($loginData.message)"
    }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)"
}
