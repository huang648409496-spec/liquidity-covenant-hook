param(
  [string]$PoolFile = "deployments\xlayer-v4-pool.json"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$poolPath = Join-Path $root $PoolFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not (Test-Path -LiteralPath $poolPath)) {
  throw "Pool file not found: $poolPath"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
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

  [PSCustomObject]@{
    Check = "$Name code"
    Value = $Address
    Result = "ok"
  }
}

function Assert-Receipt {
  param(
    [string]$TxHash,
    [string]$RpcUrl
  )

  $receiptJson = (& $castExe receipt $TxHash --json --rpc-url $RpcUrl) | Out-String
  $receipt = $receiptJson | ConvertFrom-Json
  if ($receipt.status -ne "0x1") {
    throw "Transaction failed: $TxHash"
  }

  return $receipt
}

$pool = Get-Content -LiteralPath $poolPath -Raw | ConvertFrom-Json
$rpcUrl = $pool.rpcUrl
$results = @()

$results += Assert-Code "PoolManager" $pool.poolManager $rpcUrl
$results += Assert-Code "StateView" $pool.stateView $rpcUrl
$results += Assert-Code "Hook" $pool.hook $rpcUrl
$results += Assert-Code "Currency0" $pool.currency0 $rpcUrl
$results += Assert-Code "Currency1" $pool.currency1 $rpcUrl

$receipt = Assert-Receipt $pool.initializeTx $rpcUrl
$initializeSig = (& $castExe keccak "Initialize(bytes32,address,address,uint24,int24,address,uint160,int24)").Trim().ToLowerInvariant()
$foundInitialize = $false
foreach ($log in $receipt.logs) {
  if ($log.address.ToLowerInvariant() -eq $pool.poolManager.ToLowerInvariant() -and $log.topics[0].ToLowerInvariant() -eq $initializeSig -and $log.topics[1].ToLowerInvariant() -eq $pool.poolId.ToLowerInvariant()) {
    $foundInitialize = $true
    break
  }
}

if (-not $foundInitialize) {
  throw "PoolManager Initialize event not found for poolId $($pool.poolId)"
}

$slot0 = (& $castExe call $pool.stateView "getSlot0(bytes32)(uint160,int24,uint24,uint24)" $pool.poolId --rpc-url $rpcUrl).Trim()
if (-not $slot0 -or $slot0 -eq "0x") {
  throw "StateView getSlot0 returned empty data"
}

$results += [PSCustomObject]@{
  Check = "Initialize tx"
  Value = $pool.initializeTx
  Result = "ok"
}
$results += [PSCustomObject]@{
  Check = "Pool ID"
  Value = $pool.poolId
  Result = "ok"
}
$results += [PSCustomObject]@{
  Check = "Slot0"
  Value = $slot0
  Result = "ok"
}

$results | Format-Table -AutoSize
