param(
  [switch]$SkipHistoricalDemo
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")

function Invoke-Check {
  param(
    [string]$Name,
    [string]$Script,
    [string[]]$Args = @()
  )

  Write-Host ""
  Write-Host "==> $Name"
  $scriptPath = Join-Path $root $Script
  if (-not (Test-Path -LiteralPath $scriptPath)) {
    throw "Missing check script: $scriptPath"
  }

  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $scriptPath @Args
  if ($LASTEXITCODE -ne 0) {
    throw "$Name failed"
  }
}

Invoke-Check -Name "X Layer deployment" -Script "scripts\verify_xlayer_deployment.ps1"
Invoke-Check -Name "V4 adapter authorization" -Script "scripts\verify_v4_adapter.ps1"

$poolFile = Join-Path $root "deployments\xlayer-v4-pool.json"
if (Test-Path -LiteralPath $poolFile) {
  Invoke-Check -Name "V4 pool initialization" -Script "scripts\verify_v4_pool.ps1"
}

if (-not $SkipHistoricalDemo) {
  Invoke-Check -Name "Historical covenant demo events" -Script "scripts\verify_xlayer_demo.ps1"
}

Write-Host ""
Write-Host "DEMO HEALTHCHECK OK"
