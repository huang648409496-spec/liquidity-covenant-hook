param(
  [string]$PrivateKey = $env:PRIVATE_KEY,
  [string]$DeploymentFile = "deployments\xlayer-latest.json",
  [string]$OutFile = "deployments\xlayer-demo-txs.json"
)

$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$deploymentPath = Join-Path $root $DeploymentFile
$outPath = Join-Path $root $OutFile
$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"

if (-not $PrivateKey) {
  throw "PRIVATE_KEY is required. Use the same burner deployer wallet."
}

if (-not (Test-Path -LiteralPath $deploymentPath)) {
  throw "Deployment file not found: $deploymentPath"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

$deployment = Get-Content -LiteralPath $deploymentPath -Raw | ConvertFrom-Json
$rpcUrl = $deployment.rpcUrl
$deployer = (& $castExe wallet address --private-key $PrivateKey).Trim()
$contracts = $deployment.contracts
$maxApproval = "1000000000000000000000000000000"
$poolId = (& $castExe keccak "LIQUIDITY_COVENANT_DEMO_POOL").Trim()
$createdSig = (& $castExe keccak "CovenantCreated(bytes32,address,bytes32,bytes32,uint128,uint256,uint16)").Trim()

function Invoke-CastSend {
  param(
    [string]$Label,
    [string]$To,
    [string]$Signature,
    [string[]]$CallArgs = @()
  )

  Write-Host "==> $Label"
  $cmd = @("send", $To, $Signature) + $CallArgs + @(
    "--rpc-url", $rpcUrl,
    "--private-key", $PrivateKey,
    "--async"
  )

  $output = & $castExe @cmd 2>&1 | ForEach-Object { $_.ToString() }
  $text = $output | Out-String
  if ($LASTEXITCODE -ne 0) {
    Write-Host $text
    throw "cast send failed: $Label"
  }

  $hashMatch = [regex]::Match($text, "(0x[a-fA-F0-9]{64})")
  if (-not $hashMatch.Success) {
    throw "Could not parse transaction hash for $Label"
  }

  $txHash = $hashMatch.Groups[1].Value
  Write-Host "tx: $txHash"
  [void](Wait-Receipt $txHash)
  Write-Host "confirmed: $txHash"
  return $txHash
}

function Get-CovenantIdFromReceipt {
  param([string]$TxHash)

  $receipt = Wait-Receipt $TxHash
  foreach ($log in $receipt.logs) {
    if ($log.address.ToLowerInvariant() -eq $contracts.LiquidityCovenantHook.ToLowerInvariant()) {
      if ($log.topics[0].ToLowerInvariant() -eq $createdSig.ToLowerInvariant()) {
        return $log.topics[1]
      }
    }
  }

  throw "CovenantCreated event not found in $TxHash"
}

function Wait-Receipt {
  param([string]$TxHash)

  for ($i = 0; $i -lt 40; $i++) {
    $receiptJson = (& $castExe receipt $TxHash --json --rpc-url $rpcUrl 2>$null) | Out-String
    if ($LASTEXITCODE -ne 0 -or -not $receiptJson.Trim()) {
      Start-Sleep -Seconds 3
      continue
    }

    try {
      $receipt = $receiptJson | ConvertFrom-Json
    } catch {
      Start-Sleep -Seconds 3
      continue
    }

    if ($receipt.status -eq "0x1") {
      return $receipt
    }

    if ($receipt.status) {
      throw "Transaction failed: $TxHash"
    }
  }

  throw "Timed out waiting for receipt: $TxHash"
}

$txs = [ordered]@{
  network = $deployment.network
  chainId = $deployment.chainId
  rpcUrl = $rpcUrl
  deployer = $deployer
  poolId = $poolId
  createdAt = (Get-Date).ToUniversalTime().ToString("o")
  transactions = [ordered]@{}
  covenantIds = [ordered]@{}
}

$txs.transactions.approveToken0Vault = Invoke-CastSend -Label "Approve Token0 -> Vault" -To $contracts.Token0 -Signature "approve(address,uint256)" -CallArgs @($contracts.CovenantVault, $maxApproval)
$txs.transactions.approveToken1Vault = Invoke-CastSend -Label "Approve Token1 -> Vault" -To $contracts.Token1 -Signature "approve(address,uint256)" -CallArgs @($contracts.CovenantVault, $maxApproval)
$txs.transactions.setPoolConfig = Invoke-CastSend -Label "Set demo pool config" -To $contracts.LiquidityCovenantHook -Signature "setPoolConfig(bytes32,(bool,uint32,uint32,uint16,uint16,uint16))" -CallArgs @($poolId, "(true,1,250000,100,500,0)")

$txs.transactions.addFlexible = Invoke-CastSend -Label "Add flexible liquidity" -To $contracts.CovenantLiquidityRouter -Signature "addFlexibleLiquidity(bytes32,address,address,uint128,uint256,uint256,bytes32)" -CallArgs @(
  $poolId,
  $contracts.Token0,
  $contracts.Token1,
  "900",
  "90000000000000000000",
  "90000000000000000000",
  (& $castExe keccak "FLEXIBLE_DEMO")
)

$txs.transactions.addBrokenCovenant = Invoke-CastSend -Label "Add long covenant for broken exit" -To $contracts.CovenantLiquidityRouter -Signature "addCommittedLiquidity(bytes32,address,address,uint128,uint256,uint256,uint32,bytes32)" -CallArgs @(
  $poolId,
  $contracts.Token0,
  $contracts.Token1,
  "777",
  "77700000000000000000",
  "77700000000000000000",
  "250000",
  (& $castExe keccak "REAL_BROKEN_DEMO")
)
$brokenCovenantId = Get-CovenantIdFromReceipt $txs.transactions.addBrokenCovenant
$txs.covenantIds.realBrokenExit = $brokenCovenantId

$txs.transactions.breakBrokenCovenant = Invoke-CastSend -Label "Break long covenant immediately" -To $contracts.CovenantLiquidityRouter -Signature "removeLiquidity(bytes32,uint128,uint256,uint256)" -CallArgs @(
  $brokenCovenantId,
  "777",
  "77700000000000000000",
  "77700000000000000000"
)

$txs.transactions.addMatureCovenant = Invoke-CastSend -Label "Add committed liquidity for mature exit" -To $contracts.CovenantLiquidityRouter -Signature "addCommittedLiquidity(bytes32,address,address,uint128,uint256,uint256,uint32,bytes32)" -CallArgs @(
  $poolId,
  $contracts.Token0,
  $contracts.Token1,
  "1000",
  "100000000000000000000",
  "100000000000000000000",
  "1",
  (& $castExe keccak "MATURE_EXIT_DEMO")
)
$matureCovenantId = Get-CovenantIdFromReceipt $txs.transactions.addMatureCovenant
$txs.covenantIds.matureExit = $matureCovenantId

$txs.transactions.completeCovenant = Invoke-CastSend -Label "Complete matured covenant" -To $contracts.CovenantLiquidityRouter -Signature "removeLiquidity(bytes32,uint128,uint256,uint256)" -CallArgs @(
  $matureCovenantId,
  "1000",
  "100000000000000000000",
  "100000000000000000000"
)

$txs | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $outPath -Encoding UTF8
Write-Host "Demo transactions written to $outPath"
