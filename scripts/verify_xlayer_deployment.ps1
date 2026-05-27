param(
  [string]$DeploymentFile = "deployments\xlayer-latest.json",
  [string]$AdapterFile = "deployments\xlayer-v4-adapter.json"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$deploymentPath = Join-Path $root $DeploymentFile
$adapterPath = Join-Path $root $AdapterFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not (Test-Path -LiteralPath $deploymentPath)) {
  throw "Deployment file not found: $deploymentPath"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

$deployment = Get-Content -LiteralPath $deploymentPath -Raw | ConvertFrom-Json
$rpcUrl = $deployment.rpcUrl
$deployer = $deployment.deployer
$contracts = $deployment.contracts
$expectedRouter = $contracts.CovenantLiquidityRouter

if (Test-Path -LiteralPath $adapterPath) {
  $adapter = Get-Content -LiteralPath $adapterPath -Raw | ConvertFrom-Json
  if ($adapter.authorizedCore -and $adapter.v4Adapter) {
    $expectedRouter = $adapter.v4Adapter
  }
}

function Assert-Code {
  param(
    [string]$Name,
    [string]$Address
  )

  $code = (& $castExe code $Address --rpc-url $rpcUrl).Trim()
  if (-not $code -or $code -eq "0x") {
    throw "$Name has no contract code at $Address"
  }

  [PSCustomObject]@{
    Check = "$Name code"
    Address = $Address
    Result = "ok"
    Bytes = [math]::Floor(($code.Length - 2) / 2)
  }
}

function Assert-Equal {
  param(
    [string]$Check,
    [string]$Actual,
    [string]$Expected
  )

  if ($Actual.ToLowerInvariant() -ne $Expected.ToLowerInvariant()) {
    throw "$Check mismatch. Expected $Expected, got $Actual"
  }

  [PSCustomObject]@{
    Check = $Check
    Address = $Actual
    Result = "ok"
    Bytes = ""
  }
}

function Convert-CastUint {
  param([string]$Value)

  $clean = ($Value -split "\s+")[0].Trim()
  if ($clean.StartsWith("0x")) {
    $hex = $clean.Substring(2)
    if (-not $hex) {
      return [System.Numerics.BigInteger]::Zero
    }
    return [System.Numerics.BigInteger]::Parse("0$hex", [System.Globalization.NumberStyles]::HexNumber)
  }

  return [System.Numerics.BigInteger]::Parse($clean)
}

$results = @()
$results += Assert-Code "CovenantVault" $contracts.CovenantVault
$results += Assert-Code "LiquidityCovenantHook" $contracts.LiquidityCovenantHook
$results += Assert-Code "CovenantLiquidityRouter" $contracts.CovenantLiquidityRouter
$results += Assert-Code "Token0" $contracts.Token0
$results += Assert-Code "Token1" $contracts.Token1

$vaultHook = (& $castExe call $contracts.CovenantVault "hook()(address)" --rpc-url $rpcUrl).Trim()
$hookRouter = (& $castExe call $contracts.LiquidityCovenantHook "router()(address)" --rpc-url $rpcUrl).Trim()
$vaultOwner = (& $castExe call $contracts.CovenantVault "owner()(address)" --rpc-url $rpcUrl).Trim()
$hookOwner = (& $castExe call $contracts.LiquidityCovenantHook "owner()(address)" --rpc-url $rpcUrl).Trim()
$token0Balance = (& $castExe call $contracts.Token0 "balanceOf(address)(uint256)" $deployer --rpc-url $rpcUrl).Trim()
$token1Balance = (& $castExe call $contracts.Token1 "balanceOf(address)(uint256)" $deployer --rpc-url $rpcUrl).Trim()

$results += Assert-Equal "Vault hook" $vaultHook $contracts.LiquidityCovenantHook
$results += Assert-Equal "Hook router" $hookRouter $expectedRouter
$results += Assert-Equal "Vault owner" $vaultOwner $deployer
$results += Assert-Equal "Hook owner" $hookOwner $deployer

$token0BalanceInt = Convert-CastUint $token0Balance
$token1BalanceInt = Convert-CastUint $token1Balance

if ($token0BalanceInt -le 0) {
  throw "Token0 deployer balance is zero"
}

if ($token1BalanceInt -le 0) {
  throw "Token1 deployer balance is zero"
}

$results += [PSCustomObject]@{
  Check = "Token0 deployer balance"
  Address = $contracts.Token0
  Result = $token0BalanceInt.ToString()
  Bytes = ""
}

$results += [PSCustomObject]@{
  Check = "Token1 deployer balance"
  Address = $contracts.Token1
  Result = $token1BalanceInt.ToString()
  Bytes = ""
}

$results | Format-Table -AutoSize
