param(
  [string]$PrivateKey = $env:PRIVATE_KEY,
  [string]$AdapterFile = "deployments\xlayer-v4-adapter.json"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$adapterPath = Join-Path $root $AdapterFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not $PrivateKey) {
  throw "PRIVATE_KEY is required. Use the covenant core owner wallet."
}

if (-not (Test-Path -LiteralPath $adapterPath)) {
  throw "Adapter file not found: $adapterPath"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

function Wait-Receipt {
  param(
    [string]$TxHash,
    [string]$RpcUrl
  )

  for ($i = 0; $i -lt 40; $i++) {
    $receiptJson = (& $castExe receipt $TxHash --json --rpc-url $RpcUrl 2>$null) | Out-String
    if ($LASTEXITCODE -ne 0 -or -not $receiptJson.Trim()) {
      Start-Sleep -Seconds 3
      continue
    }

    $receipt = $receiptJson | ConvertFrom-Json
    if ($receipt.status -eq "0x1") {
      return $receipt
    }

    if ($receipt.status) {
      throw "Transaction failed: $TxHash"
    }
  }

  throw "Timed out waiting for receipt: $TxHash"
}

function Get-CastTransactionHash {
  param([string]$Text)

  $hashMatch = [regex]::Match($Text, "transactionHash\s+(0x[a-fA-F0-9]{64})")
  if ($hashMatch.Success) {
    return $hashMatch.Groups[1].Value
  }

  $hashMatch = [regex]::Match($Text, '"transactionHash"\s*:\s*"(0x[a-fA-F0-9]{64})"')
  if ($hashMatch.Success) {
    return $hashMatch.Groups[1].Value
  }

  throw "Could not parse transactionHash from cast output"
}

$adapter = Get-Content -LiteralPath $adapterPath -Raw | ConvertFrom-Json
$rpcUrl = $adapter.rpcUrl
$owner = (& $castExe call $adapter.covenantCore "owner()(address)" --rpc-url $rpcUrl).Trim()
$signer = (& $castExe wallet address --private-key $PrivateKey).Trim()

if ($owner.ToLowerInvariant() -ne $signer.ToLowerInvariant()) {
  throw "Signer is not covenant core owner. Owner: $owner Signer: $signer"
}

$routerBefore = (& $castExe call $adapter.covenantCore "router()(address)" --rpc-url $rpcUrl).Trim()
if ($routerBefore.ToLowerInvariant() -eq $adapter.v4Adapter.ToLowerInvariant()) {
  Write-Host "V4 adapter is already authorized as covenant core router."
  $adapter.authorizedCore = $true
  $adapter.routerBefore = $routerBefore
  $adapter.routerAfter = $routerBefore
  $adapter | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $adapterPath -Encoding UTF8
  return
}

Write-Host "Authorizing V4 adapter as covenant core router"
Write-Host "Core:    $($adapter.covenantCore)"
Write-Host "Adapter: $($adapter.v4Adapter)"
Write-Host "Before:  $routerBefore"

$sendOutput = & $castExe send $adapter.covenantCore "setRouter(address)" $adapter.v4Adapter --rpc-url $rpcUrl --private-key $PrivateKey 2>&1 | ForEach-Object { $_.ToString() }
$sendText = $sendOutput | Out-String
Write-Host $sendText
if ($LASTEXITCODE -ne 0) {
  throw "setRouter(adapter) failed"
}

$authorizeTx = Get-CastTransactionHash $sendText
[void](Wait-Receipt $authorizeTx $rpcUrl)
$routerAfter = (& $castExe call $adapter.covenantCore "router()(address)" --rpc-url $rpcUrl).Trim()

if ($routerAfter.ToLowerInvariant() -ne $adapter.v4Adapter.ToLowerInvariant()) {
  throw "Router authorization mismatch. Expected $($adapter.v4Adapter), got $routerAfter"
}

$adapter.authorizedCore = $true
$adapter.routerBefore = $routerBefore
$adapter.routerAfter = $routerAfter
$adapter.authorizeTx = $authorizeTx
$adapter | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $adapterPath -Encoding UTF8

Write-Host "V4 adapter authorized. Updated $adapterPath"
