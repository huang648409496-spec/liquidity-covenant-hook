param(
  [string]$Address = "",
  [string]$PrivateKey = $env:PRIVATE_KEY,
  [string]$RpcUrl = $(if ($env:XLAYER_RPC_URL) { $env:XLAYER_RPC_URL } else { "https://rpc.xlayer.tech" })
)

$ErrorActionPreference = "Stop"

$foundryBin = "C:\Users\cable\.foundry\bin"
$castExe = Join-Path $foundryBin "cast.exe"
if (-not (($env:Path -split ";") -contains $foundryBin)) {
  $env:Path = "$env:Path;$foundryBin"
}

if (-not (Test-Path -LiteralPath $castExe)) {
  throw "cast.exe not found at $castExe"
}

if (-not $Address) {
  if (-not $PrivateKey) {
    throw "Provide -Address or set PRIVATE_KEY."
  }
  $Address = (& $castExe wallet address --private-key $PrivateKey).Trim()
}

$balanceWei = (& $castExe balance $Address --rpc-url $RpcUrl).Trim()
$balanceEth = (& $castExe to-unit $balanceWei ether).Trim()

[PSCustomObject]@{
  Network = "X Layer"
  RpcUrl = $RpcUrl
  Address = $Address
  BalanceOKB = $balanceEth
}
