param(
    [string]$LlamaDir = (Join-Path (Split-Path -Parent $PSScriptRoot) "llama.cpp"),
    [switch]$SkipClone,
    [switch]$BuildTests
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$RuntimeDir = Join-Path $RepoRoot "runtime"
$BaseCommitFile = Join-Path $RuntimeDir "llama-cpp-base-commit.txt"
$ExplicitPostPatch = Join-Path $RuntimeDir "llama-cpp-explicit-post.patch"
$VulkanAmdPatch = Join-Path $RuntimeDir "llama-cpp-vulkan-amd.patch"

foreach ($f in @($BaseCommitFile, $ExplicitPostPatch, $VulkanAmdPatch)) {
    if (-not (Test-Path $f)) {
        throw "Required file not found: $f"
    }
}

$BaseCommit = (Get-Content $BaseCommitFile -Raw).Trim()

if (-not $SkipClone -and -not (Test-Path $LlamaDir)) {
    Write-Host "Cloning ggml-org/llama.cpp into $LlamaDir ..."
    git clone https://github.com/ggml-org/llama.cpp.git $LlamaDir
    if ($LASTEXITCODE -ne 0) { throw "git clone failed" }
}

Push-Location $LlamaDir
try {
    Write-Host "Checking out base commit $BaseCommit ..."
    git checkout $BaseCommit
    if ($LASTEXITCODE -ne 0) { throw "git checkout failed" }

    Write-Host "Checking and applying llama-cpp-explicit-post.patch ..."
    git apply --check $ExplicitPostPatch
    if ($LASTEXITCODE -ne 0) { throw "llama-cpp-explicit-post.patch failed --check" }
    git apply $ExplicitPostPatch
    if ($LASTEXITCODE -ne 0) { throw "llama-cpp-explicit-post.patch failed to apply" }

    Write-Host "Checking and applying llama-cpp-vulkan-amd.patch ..."
    git apply --check $VulkanAmdPatch
    if ($LASTEXITCODE -ne 0) { throw "llama-cpp-vulkan-amd.patch failed --check" }
    git apply $VulkanAmdPatch
    if ($LASTEXITCODE -ne 0) { throw "llama-cpp-vulkan-amd.patch failed to apply" }

    Write-Host "Configuring CMake (Visual Studio 17 2022, x64, GGML_VULKAN=ON) ..."
    cmake -B build -G "Visual Studio 17 2022" -A x64 -DGGML_VULKAN=ON
    if ($LASTEXITCODE -ne 0) { throw "CMake configure failed" }

    $targets = @("llama-server")
    if ($BuildTests) {
        $targets += "test-backend-ops"
    }

    Write-Host "Building Release targets: $($targets -join ', ') ..."
    cmake --build build --config Release --target $targets --parallel
    if ($LASTEXITCODE -ne 0) { throw "CMake build failed" }

    Write-Host "Build complete. Verifying Vulkan device detection:"
    & .\build\bin\Release\llama-server.exe --list-devices
}
finally {
    Pop-Location
}
