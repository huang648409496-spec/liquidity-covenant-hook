param(
  [string]$PrivateKey = $env:PRIVATE_KEY,
  [string]$DeploymentFile = "deployments\xlayer-latest.json",
  [string]$V4File = "deployments\xlayer-mainnet.json",
  [string]$OutFile = "deployments\xlayer-v4-adapter.json",
  [switch]$AuthorizeCore
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$contractsDir = Join-Path $root "contracts"
$deploymentPath = Join-Path $root $DeploymentFile
$v4Path = Join-Path $root $V4File
$outPath = Join-Path $root $OutFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$forgeExe = Join-Path $foundryBin "forge.exe"
$castExe = Join-Path $foundryBin "cast.exe"
$create2Deployer = "0x4e59b44847b379578588920cA78FbF26c0B4956C"
$expectedFlags = 0x0500

if (-not $PrivateKey) {
  throw "PRIVATE_KEY is required. Use a burner deployer wallet only."
}

if (-not (Test-Path -LiteralPath $forgeExe)) {
  throw "forge.exe not found at $forgeExe"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

if (-not (Test-Path -LiteralPath $deploymentPath)) {
  throw "Deployment file not found: $deploymentPath"
}

if (-not (Test-Path -LiteralPath $v4Path)) {
  throw "V4 deployment file not found: $v4Path"
}

if (Test-Path -LiteralPath $outPath) {
  throw "Adapter deployment file already exists: $outPath. Use scripts\verify_v4_adapter.ps1 to verify it or scripts\authorize_v4_adapter.ps1 to authorize it."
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
  return $code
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

function Get-Flags {
  param([string]$Address)
  $low16 = [Convert]::ToInt32($Address.Substring($Address.Length - 4), 16)
  return ($low16 -band 0x3fff)
}

$deployment = Get-Content -LiteralPath $deploymentPath -Raw | ConvertFrom-Json
$v4 = Get-Content -LiteralPath $v4Path -Raw | ConvertFrom-Json
$rpcUrl = $deployment.rpcUrl
$poolManager = $v4.contracts.PoolManager
$covenantCore = $deployment.contracts.LiquidityCovenantHook

Assert-Code "CREATE2 deployer" $create2Deployer $rpcUrl | Out-Null
Assert-Code "PoolManager" $poolManager $rpcUrl | Out-Null
Assert-Code "LiquidityCovenantHook core" $covenantCore $rpcUrl | Out-Null

$deployer = (& $castExe wallet address --private-key $PrivateKey).Trim()
$balanceWei = (& $castExe balance $deployer --rpc-url $rpcUrl).Trim()
$balanceOkb = (& $castExe to-unit $balanceWei ether).Trim()

Write-Host "Deploying V4 adapter from $deployer"
Write-Host "Balance: $balanceOkb OKB"
Write-Host "PoolManager: $poolManager"
Write-Host "Covenant core: $covenantCore"

$env:POOL_MANAGER = $poolManager
$env:COVENANT_CORE = $covenantCore

Push-Location $contractsDir
try {
  $output = & $forgeExe script "script/DeployV4Adapter.s.sol:DeployV4AdapterScript" `
    --rpc-url $rpcUrl `
    --private-key $PrivateKey `
    --broadcast `
    --slow 2>&1 | ForEach-Object { $_.ToString() }
} finally {
  Pop-Location
}

$text = $output | Out-String
Write-Host $text
if ($LASTEXITCODE -ne 0) {
  throw "forge script failed for DeployV4AdapterScript"
}

$adapterMatch = [regex]::Match($text, "Expected V4 adapter:\s*(0x[a-fA-F0-9]{40})")
if (-not $adapterMatch.Success) {
  throw "Could not parse expected V4 adapter address"
}
$adapter = $adapterMatch.Groups[1].Value

$saltMatch = [regex]::Match($text, "Salt:\s*(?:\r?\n\s*)?(0x[a-fA-F0-9]{64})")
$salt = if ($saltMatch.Success) { $saltMatch.Groups[1].Value } else { "" }
$broadcastRun = Join-Path $contractsDir ("broadcast\DeployV4Adapter.s.sol\{0}\run-latest.json" -f $deployment.chainId)
$deployTx = ""
if (Test-Path -LiteralPath $broadcastRun) {
  $broadcast = Get-Content -LiteralPath $broadcastRun -Raw | ConvertFrom-Json
  if ($broadcast.transactions.Count -gt 0) {
    $deployTx = $broadcast.transactions[0].hash
  }
}

Assert-Code "LiquidityCovenantV4Hook adapter" $adapter $rpcUrl | Out-Null
$flags = Get-Flags $adapter
if ($flags -ne $expectedFlags) {
  throw ("V4 adapter has wrong hook flags. Expected 0x{0:x4}, got 0x{1:x4}" -f $expectedFlags, $flags)
}

$routerBefore = (& $castExe call $covenantCore "router()(address)" --rpc-url $rpcUrl).Trim()
$authorizeTx = ""
if ($AuthorizeCore) {
  Write-Host "Authorizing V4 adapter as covenant core router"
  $sendOutput = & $castExe send $covenantCore "setRouter(address)" $adapter --rpc-url $rpcUrl --private-key $PrivateKey 2>&1 | ForEach-Object { $_.ToString() }
  $sendText = $sendOutput | Out-String
  Write-Host $sendText
  if ($LASTEXITCODE -ne 0) {
    throw "setRouter(adapter) failed"
  }
  $authorizeTx = Get-CastTransactionHash $sendText
  [void](Wait-Receipt $authorizeTx $rpcUrl)
}
$routerAfter = (& $castExe call $covenantCore "router()(address)" --rpc-url $rpcUrl).Trim()

$result = [ordered]@{
  network = $deployment.network
  chainId = $deployment.chainId
  rpcUrl = $rpcUrl
  deployer = $deployer
  deployedAt = (Get-Date).ToUniversalTime().ToString("o")
  create2Deployer = $create2Deployer
  poolManager = $poolManager
  covenantCore = $covenantCore
  v4Adapter = $adapter
  hookFlags = ("0x{0:x4}" -f $flags)
  salt = $salt
  deployTx = $deployTx
  authorizedCore = [bool]$AuthorizeCore
  routerBefore = $routerBefore
  routerAfter = $routerAfter
  authorizeTx = $authorizeTx
}

$result | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $outPath -Encoding UTF8
Write-Host "V4 adapter deployment written to $outPath"
