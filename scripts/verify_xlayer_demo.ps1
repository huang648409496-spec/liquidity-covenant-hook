param(
  [string]$DeploymentFile = "deployments\xlayer-latest.json",
  [string]$DemoFile = "deployments\xlayer-demo-txs.json"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$deploymentPath = Join-Path $root $DeploymentFile
$demoPath = Join-Path $root $DemoFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not (Test-Path -LiteralPath $deploymentPath)) {
  throw "Deployment file not found: $deploymentPath"
}

if (-not (Test-Path -LiteralPath $demoPath)) {
  throw "Demo file not found: $demoPath"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

$deployment = Get-Content -LiteralPath $deploymentPath -Raw | ConvertFrom-Json
$demo = Get-Content -LiteralPath $demoPath -Raw | ConvertFrom-Json
$rpcUrl = $deployment.rpcUrl
$hook = $deployment.contracts.LiquidityCovenantHook.ToLowerInvariant()
$router = $deployment.contracts.CovenantLiquidityRouter.ToLowerInvariant()
$vault = $deployment.contracts.CovenantVault.ToLowerInvariant()

$eventSigs = @{
  CovenantCreated = (& $castExe keccak "CovenantCreated(bytes32,address,bytes32,bytes32,uint128,uint256,uint16)").Trim().ToLowerInvariant()
  CovenantBroken = (& $castExe keccak "CovenantBroken(bytes32,address,bytes32,uint128,uint256,uint256,uint256)").Trim().ToLowerInvariant()
  CovenantCompleted = (& $castExe keccak "CovenantCompleted(bytes32,address,bytes32,uint128,uint256)").Trim().ToLowerInvariant()
  VaultFunded = (& $castExe keccak "CovenantVaultFunded(bytes32,address,address,address,uint256,uint256)").Trim().ToLowerInvariant()
  RouterAdded = (& $castExe keccak "DemoLiquidityAdded(bytes32,address,bytes32,bool)").Trim().ToLowerInvariant()
  RouterRemoved = (& $castExe keccak "DemoLiquidityRemoved(bytes32,address,uint256,uint256)").Trim().ToLowerInvariant()
}

function Get-Receipt {
  param([string]$TxHash)
  $receiptJson = (& $castExe receipt $TxHash --json --rpc-url $rpcUrl) | Out-String
  return $receiptJson | ConvertFrom-Json
}

function Test-Event {
  param(
    $Receipt,
    [string]$Address,
    [string]$Topic
  )

  foreach ($log in $Receipt.logs) {
    if ($log.address.ToLowerInvariant() -eq $Address -and $log.topics[0].ToLowerInvariant() -eq $Topic) {
      return $true
    }
  }

  return $false
}

$checks = @(
  @{ Name = "addBrokenCovenant"; Tx = $demo.transactions.addBrokenCovenant; Address = $hook; Topic = $eventSigs.CovenantCreated; Event = "CovenantCreated" },
  @{ Name = "breakBrokenCovenant"; Tx = $demo.transactions.breakBrokenCovenant; Address = $hook; Topic = $eventSigs.CovenantBroken; Event = "CovenantBroken" },
  @{ Name = "breakBrokenCovenantVault"; Tx = $demo.transactions.breakBrokenCovenant; Address = $vault; Topic = $eventSigs.VaultFunded; Event = "CovenantVaultFunded" },
  @{ Name = "addMatureCovenant"; Tx = $demo.transactions.addMatureCovenant; Address = $hook; Topic = $eventSigs.CovenantCreated; Event = "CovenantCreated" },
  @{ Name = "completeCovenant"; Tx = $demo.transactions.completeCovenant; Address = $hook; Topic = $eventSigs.CovenantCompleted; Event = "CovenantCompleted" },
  @{ Name = "completeCovenantRouter"; Tx = $demo.transactions.completeCovenant; Address = $router; Topic = $eventSigs.RouterRemoved; Event = "DemoLiquidityRemoved" }
)

$results = @()
foreach ($check in $checks) {
  $receipt = Get-Receipt $check.Tx
  if ($receipt.status -ne "0x1") {
    throw "$($check.Name) failed: $($check.Tx)"
  }

  if (-not (Test-Event -Receipt $receipt -Address $check.Address -Topic $check.Topic)) {
    throw "$($check.Name) missing event $($check.Event)"
  }

  $results += [PSCustomObject]@{
    Step = $check.Name
    Event = $check.Event
    TxHash = $check.Tx
    Status = "ok"
  }
}

$results | Format-Table -AutoSize
