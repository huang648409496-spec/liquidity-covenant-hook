param(
  [string]$PrivateKey = $env:PRIVATE_KEY,
  [string]$RpcUrl = $(if ($env:XLAYER_RPC_URL) { $env:XLAYER_RPC_URL } else { "https://rpc.xlayer.tech" }),
  [string]$OutFile = "deployments\xlayer-latest.json",
  [string]$Vault = "0xe075498FF594A0a2d677be7C7e5d6a2f47AED497",
  [string]$Hook = "0xdB874164F7938b7315D888618700Cd9F8ECb34c5",
  [string]$Router = "0x51b2c0F8171111862a36dA14fc4928838fa17056",
  [string]$Token0 = "0x32695F3c3155Cfb31AdB9C736a73fe8B87eCFC99",
  [string]$Token1 = "0xe48f31f68Ec4d6c1BB83E24fe9F354B7D205E80D"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$outPath = Join-Path $root $OutFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

if (-not $PrivateKey) {
  throw "PRIVATE_KEY is required. Use the same burner deployer wallet."
}

function Invoke-CastSend {
  param(
    [string]$To,
    [string]$Signature,
    [string[]]$CallArgs = @()
  )

  $cmd = @(
    "send",
    $To,
    $Signature
  ) + $CallArgs + @(
    "--rpc-url", $RpcUrl,
    "--private-key", $PrivateKey
  )

  $output = & $castExe @cmd 2>&1 | ForEach-Object { $_.ToString() }
  $text = $output | Out-String
  Write-Host $text
  if ($LASTEXITCODE -ne 0) {
    throw "cast send failed: $Signature"
  }
}

$deployer = (& $castExe wallet address --private-key $PrivateKey).Trim()
$balanceWei = (& $castExe balance $deployer --rpc-url $RpcUrl).Trim()
$balanceOkb = (& $castExe to-unit $balanceWei ether).Trim()

Write-Host "Resuming deployment from $deployer"
Write-Host "Balance: $balanceOkb OKB"
Write-Host "Vault:  $Vault"
Write-Host "Hook:   $Hook"
Write-Host "Router: $Router"
Write-Host "Token0: $Token0"
Write-Host "Token1: $Token1"

Invoke-CastSend -To $Vault -Signature "setHook(address)" -CallArgs @($Hook)
Invoke-CastSend -To $Hook -Signature "setRouter(address)" -CallArgs @($Router)
Invoke-CastSend -To $Token0 -Signature "mint(address,uint256)" -CallArgs @($deployer, "1000000000000000000000000")
Invoke-CastSend -To $Token1 -Signature "mint(address,uint256)" -CallArgs @($deployer, "1000000000000000000000000")

$deployment = [ordered]@{
  network = "X Layer"
  chainId = 196
  rpcUrl = $RpcUrl
  deployer = $deployer
  deployedAt = (Get-Date).ToUniversalTime().ToString("o")
  contracts = [ordered]@{
    CovenantVault = $Vault
    LiquidityCovenantHook = $Hook
    CovenantLiquidityRouter = $Router
    Token0 = $Token0
    Token1 = $Token1
  }
}

$deployment | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $outPath -Encoding UTF8
Write-Host "Deployment written to $outPath"
