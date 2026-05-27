param(
  [string]$PrivateKey = $env:PRIVATE_KEY,
  [string]$RpcUrl = $(if ($env:XLAYER_RPC_URL) { $env:XLAYER_RPC_URL } else { "https://rpc.xlayer.tech" }),
  [string]$OutFile = "deployments\xlayer-latest.json"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$contractsDir = Join-Path $root "contracts"
$outPath = Join-Path $root $OutFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$forgeExe = Join-Path $foundryBin "forge.exe"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not (($env:Path -split ";") -contains $foundryBin)) {
  $env:Path = "$env:Path;$foundryBin"
}

if (-not (Test-Path -LiteralPath $forgeExe)) {
  throw "forge.exe not found at $forgeExe"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

if (-not $PrivateKey) {
  throw "PRIVATE_KEY is required. Use a burner deployer wallet only."
}

function Invoke-ForgeCreate {
  param(
    [string]$Contract,
    [string[]]$ConstructorArgs = @()
  )

  $args = @(
    "create",
    "--broadcast",
    "--rpc-url", $RpcUrl,
    "--private-key", $PrivateKey,
    $Contract
  )

  if ($ConstructorArgs.Count -gt 0) {
    $args += "--constructor-args"
    $args += $ConstructorArgs
  }

  Push-Location $contractsDir
  try {
    $output = & $forgeExe @args 2>&1 | ForEach-Object { $_.ToString() }
    $text = $output | Out-String
    Write-Host $text
    if ($LASTEXITCODE -ne 0) {
      throw "forge create failed for $Contract"
    }

    $match = [regex]::Match($text, "Deployed to:\s*(0x[a-fA-F0-9]{40})")
    if (-not $match.Success) {
      throw "Could not parse deployed address for $Contract"
    }

    return $match.Groups[1].Value
  } finally {
    Pop-Location
  }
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

Write-Host "Deploying from $deployer"
Write-Host "Balance: $balanceOkb OKB"

$vault = Invoke-ForgeCreate "src/CovenantVault.sol:CovenantVault" @($deployer)
$hook = Invoke-ForgeCreate "src/LiquidityCovenantHook.sol:LiquidityCovenantHook" @($vault, $deployer)
$router = Invoke-ForgeCreate "src/routers/CovenantLiquidityRouter.sol:CovenantLiquidityRouter" @($hook)
$token0 = Invoke-ForgeCreate "src/MockERC20.sol:MockERC20" @("Covenant Alpha", "COVA", "18")
$token1 = Invoke-ForgeCreate "src/MockERC20.sol:MockERC20" @("Covenant Beta", "COVB", "18")

Invoke-CastSend -To $vault -Signature "setHook(address)" -CallArgs @($hook)
Invoke-CastSend -To $hook -Signature "setRouter(address)" -CallArgs @($router)
Invoke-CastSend -To $token0 -Signature "mint(address,uint256)" -CallArgs @($deployer, "1000000000000000000000000")
Invoke-CastSend -To $token1 -Signature "mint(address,uint256)" -CallArgs @($deployer, "1000000000000000000000000")

$deployment = [ordered]@{
  network = "X Layer"
  chainId = 196
  rpcUrl = $RpcUrl
  deployer = $deployer
  deployedAt = (Get-Date).ToUniversalTime().ToString("o")
  contracts = [ordered]@{
    CovenantVault = $vault
    LiquidityCovenantHook = $hook
    CovenantLiquidityRouter = $router
    Token0 = $token0
    Token1 = $token1
  }
}

$deployment | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $outPath -Encoding UTF8
Write-Host "Deployment written to $outPath"
