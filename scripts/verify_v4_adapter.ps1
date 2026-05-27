param(
  [string]$AdapterFile = "deployments\xlayer-v4-adapter.json"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$adapterPath = Join-Path $root $AdapterFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"
$expectedFlags = 0x0500

if (-not (Test-Path -LiteralPath $adapterPath)) {
  throw "Adapter file not found: $adapterPath"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

function Get-Flags {
  param([string]$Address)
  $low16 = [Convert]::ToInt32($Address.Substring($Address.Length - 4), 16)
  return ($low16 -band 0x3fff)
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
    Value = $Actual
    Result = "ok"
  }
}

function Assert-Receipt {
  param(
    [string]$TxHash,
    [string]$RpcUrl
  )

  if (-not $TxHash -or $TxHash -eq "") {
    return $null
  }

  $receiptJson = (& $castExe receipt $TxHash --json --rpc-url $RpcUrl) | Out-String
  $receipt = $receiptJson | ConvertFrom-Json
  if ($receipt.status -ne "0x1") {
    throw "Transaction failed: $TxHash"
  }

  [PSCustomObject]@{
    Check = "Deploy tx"
    Value = $TxHash
    Result = "ok"
  }
}

$adapter = Get-Content -LiteralPath $adapterPath -Raw | ConvertFrom-Json
$rpcUrl = $adapter.rpcUrl
$results = @()

$results += Assert-Code "CREATE2 deployer" $adapter.create2Deployer $rpcUrl
$results += Assert-Code "PoolManager" $adapter.poolManager $rpcUrl
$results += Assert-Code "Covenant core" $adapter.covenantCore $rpcUrl
$results += Assert-Code "V4 adapter" $adapter.v4Adapter $rpcUrl
$deployReceipt = Assert-Receipt $adapter.deployTx $rpcUrl
if ($deployReceipt) {
  $results += $deployReceipt
}

$flags = Get-Flags $adapter.v4Adapter
if ($flags -ne $expectedFlags) {
  throw ("Hook flags mismatch. Expected 0x{0:x4}, got 0x{1:x4}" -f $expectedFlags, $flags)
}

$poolManager = (& $castExe call $adapter.v4Adapter "poolManager()(address)" --rpc-url $rpcUrl).Trim()
$core = (& $castExe call $adapter.v4Adapter "covenantCore()(address)" --rpc-url $rpcUrl).Trim()

$results += Assert-Equal "Adapter poolManager" $poolManager $adapter.poolManager
$results += Assert-Equal "Adapter covenantCore" $core $adapter.covenantCore
$results += [PSCustomObject]@{
  Check = "Hook flags"
  Value = ("0x{0:x4}" -f $flags)
  Result = "ok"
}

if ($adapter.authorizedCore) {
  $router = (& $castExe call $adapter.covenantCore "router()(address)" --rpc-url $rpcUrl).Trim()
  $results += Assert-Equal "Core router" $router $adapter.v4Adapter
}

$results | Format-Table -AutoSize
