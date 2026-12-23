param(
    [string]$LlamaDir = (Join-Path (Split-Path -Parent $PSScriptRoot) "llama.cpp"),
    [string]$ModelPath = (Join-Path (Split-Path -Parent $PSScriptRoot) "models\loyal-6gb.gguf"),
    [int]$CtxSize = 65536,
    [switch]$Q8Kv,
    [string]$BindHost = "127.0.0.1",
    [int]$Port = 8080,
    [string]$Device = "Vulkan0",
    [switch]$Verbose
)

$ErrorActionPreference = "Stop"

$ServerExe = Join-Path $LlamaDir "build\bin\Release\llama-server.exe"
if (-not (Test-Path $ServerExe)) {
    throw "llama-server.exe not found at $ServerExe. Run scripts\build-amd-vulkan.ps1 first."
}
if (-not (Test-Path $ModelPath)) {
    throw "Model file not found at $ModelPath. Pass -ModelPath or place the file at models\loyal-6gb.gguf."
}

$argsList = @(
    "--model", $ModelPath,
    "--alias", "loyal",
    "--device", $Device,
    "--parallel", "1",
    "--ctx-size", "$CtxSize",
    "--gpu-layers", "99",
    "--flash-attn", "on",
    "--jinja",
    "--reasoning-format", "deepseek",
    "--temp", "1.0",
    "--top-p", "0.95",
    "--top-k", "20",
    "--min-p", "0",
    "--presence-penalty", "1.5",
    "--host", $BindHost,
    "--port", "$Port"
)

if ($Q8Kv) {
    $argsList += @("--cache-type-k", "q8_0", "--cache-type-v", "q8_0")
}
if ($Verbose) {
    $argsList += "--verbose"
}

Write-Host "Starting: $ServerExe $($argsList -join ' ')"
& $ServerExe @argsList
