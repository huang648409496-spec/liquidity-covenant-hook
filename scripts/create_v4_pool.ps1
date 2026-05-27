param(
  [string]$PrivateKey = $env:PRIVATE_KEY,
  [string]$DeploymentFile = "deployments\xlayer-latest.json",
  [string]$V4File = "deployments\xlayer-mainnet.json",
  [string]$AdapterFile = "deployments\xlayer-v4-adapter.json",
  [string]$OutFile = "deployments\xlayer-v4-pool.json",
  [uint32]$Fee = 3000,
  [int]$TickSpacing = 60,
  [string]$SqrtPriceX96 = "79228162514264337593543950336"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$deploymentPath = Join-Path $root $DeploymentFile
$v4Path = Join-Path $root $V4File
$adapterPath = Join-Path $root $AdapterFile
$outPath = Join-Path $root $OutFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not $PrivateKey) {
  throw "PRIVATE_KEY is required. Use a burner deployer wallet only."
}

if (Test-Path -LiteralPath $outPath) {
  throw "V4 pool file already exists: $outPath. Use scripts\verify_v4_pool.ps1 to verify it."
}

foreach ($path in @($deploymentPath, $v4Path, $adapterPath)) {
  if (-not (Test-Path -LiteralPath $path)) {
    throw "Required file not found: $path"
  }
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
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

function Assert-Code {
  param(
    [string]$Name,
    [string]$Address,
    [string]$RpcUrl
  )

  $code = (& $castExe code $Address --rpc-url $RpcUrl).Trim()
  if (-not $code -or $code -eq "0x") {
    throw "$Name has no code at $Address"
  }
}

function Sort-Addresses {
  param(
    [string]$A,
    [string]$B
  )

  $aClean = $A.ToLowerInvariant()
  $bClean = $B.ToLowerInvariant()
  if ([string]::CompareOrdinal($aClean, $bClean) -lt 0) {
    return @($A, $B)
  }
  return @($B, $A)
}

$deployment = Get-Content -LiteralPath $deploymentPath -Raw | ConvertFrom-Json
$v4 = Get-Content -LiteralPath $v4Path -Raw | ConvertFrom-Json
$adapter = Get-Content -LiteralPath $adapterPath -Raw | ConvertFrom-Json

$rpcUrl = $deployment.rpcUrl
$poolManager = $v4.contracts.PoolManager
$stateView = $v4.contracts.StateView
$hook = $adapter.v4Adapter
$tokens = Sort-Addresses $deployment.contracts.Token0 $deployment.contracts.Token1
$currency0 = $tokens[0]
$currency1 = $tokens[1]

Assert-Code "PoolManager" $poolManager $rpcUrl
Assert-Code "StateView" $stateView $rpcUrl
Assert-Code "V4 adapter" $hook $rpcUrl
Assert-Code "Token currency0" $currency0 $rpcUrl
Assert-Code "Token currency1" $currency1 $rpcUrl

$deployer = (& $castExe wallet address --private-key $PrivateKey).Trim()
Write-Host "Creating V4 pool from $deployer"
Write-Host "PoolManager: $poolManager"
Write-Host "Currency0:   $currency0"
Write-Host "Currency1:   $currency1"
Write-Host "Fee:         $Fee"
Write-Host "TickSpacing: $TickSpacing"
Write-Host "Hook:        $hook"

$poolKey = "($currency0,$currency1,$Fee,$TickSpacing,$hook)"
$sendOutput = & $castExe send $poolManager "initialize((address,address,uint24,int24,address),uint160)" $poolKey $SqrtPriceX96 --rpc-url $rpcUrl --private-key $PrivateKey 2>&1 | ForEach-Object { $_.ToString() }
$sendText = $sendOutput | Out-String
Write-Host $sendText
if ($LASTEXITCODE -ne 0) {
  throw "PoolManager.initialize failed"
}

$initializeTx = Get-CastTransactionHash $sendText
$receipt = Wait-Receipt $initializeTx $rpcUrl
$initializeSig = (& $castExe keccak "Initialize(bytes32,address,address,uint24,int24,address,uint160,int24)").Trim().ToLowerInvariant()
$poolId = ""

foreach ($log in $receipt.logs) {
  if ($log.address.ToLowerInvariant() -eq $poolManager.ToLowerInvariant() -and $log.topics[0].ToLowerInvariant() -eq $initializeSig) {
    $poolId = $log.topics[1]
    break
  }
}

if (-not $poolId) {
  throw "PoolManager Initialize event not found in $initializeTx"
}

$slot0 = (& $castExe call $stateView "getSlot0(bytes32)(uint160,int24,uint24,uint24)" $poolId --rpc-url $rpcUrl).Trim()

$result = [ordered]@{
  network = $deployment.network
  chainId = $deployment.chainId
  rpcUrl = $rpcUrl
  deployer = $deployer
  createdAt = (Get-Date).ToUniversalTime().ToString("o")
  poolManager = $poolManager
  stateView = $stateView
  currency0 = $currency0
  currency1 = $currency1
  fee = $Fee
  tickSpacing = $TickSpacing
  hook = $hook
  sqrtPriceX96 = $SqrtPriceX96
  poolId = $poolId
  initializeTx = $initializeTx
  slot0 = $slot0
}

$result | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $outPath -Encoding UTF8
Write-Host "V4 pool deployment written to $outPath"
