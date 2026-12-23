# Loyal 6GB (`TQ1_0`) on AMD APUs with Vulkan (Windows 11)

Model card and download in Hugging Face : https://huggingface.co/LoyalAI/loyal-6gb

Build scripts, patches, and launch configuration for running `loyal-6gb.gguf` (`GGML_TYPE_TQ1_0` ternary weights with `explicit-post` Hadamard transforms) on AMD APUs via `llama.cpp`'s Vulkan backend on Windows 11.

Tested configuration:
- **GPU:** AMD Radeon 880M (RDNA 3.5 / `gfx1150`, AMD proprietary Vulkan driver, Wave64 / `subgroup_size = 64`)
- **Memory:** 32 GB unified system RAM (`20365 MiB` Vulkan heap, `19347 MiB` free)
- **Model:** `loyal-6gb.gguf` (~6.16 GB, `TQ1_0`)

## Repository layout

```text
loyal-6b-amd-vulkan/
  .gitignore
  README.md
  runtime/
    llama-cpp-base-commit.txt      # Pinned ggml-org/llama.cpp commit
    llama-cpp-explicit-post.patch  # explicit-post Hadamard mode + CUDA TQ1_0 kernels
    llama-cpp-vulkan-amd.patch     # Coalesced Wave64 mul_mat_vec_tq1_0.comp optimization
  scripts/
    build-amd-vulkan.ps1           # Clone, checkout, patch, configure, and build Release
    run-loyal-amd-vulkan.ps1       # Launch llama-server.exe with tested AMD APU defaults
```

Note: upstream `llama.cpp` at commit `1f1e6cb26a478c772d8d1c1d456f62ecd1a3be6c` already includes functional Vulkan `TQ1_0` shaders (`dequant_tq1_0.comp`, `mul_mat_vec_tq1_0.comp`, `mul_mm`, `get_rows`). `runtime/llama-cpp-vulkan-amd.patch` replaces `mul_mat_vec_tq1_0.comp` with a coalesced 32-lane implementation tuned for Wave64 and low register pressure.

Model weights (`.gguf`) are not stored in this repository.

## 1. Windows 11 prerequisites

1. **Git for Windows**
   ```powershell
   winget install --id Git.Git -e
   ```
2. **CMake** (3.24+ recommended)
   ```powershell
   winget install --id Kitware.CMake -e
   ```
3. **Visual Studio 2022 C++ Build Tools** with the **Desktop development with C++** workload:
   ```powershell
   winget install --id Microsoft.VisualStudio.2022.BuildTools -e --override "--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended --passive"
   ```
4. **LunarG Vulkan SDK** (provides `glslc`, Vulkan headers, and loader):
   Install from https://vulkan.lunarg.com/sdk/home#windows and open a new PowerShell window so `VULKAN_SDK` and `glslc` are available on `PATH`.
5. **AMD Software: Adrenalin Edition** driver (up to date for Vulkan 1.3 / `VK_KHR_cooperative_matrix`).

Verify the toolchain:

```powershell
git --version
cmake --version
glslc --version
```

## 2. Quick start (automated scripts)

```powershell
# Clone llama.cpp into .\llama.cpp, checkout base commit, apply both patches, and build Release
.\scripts\build-amd-vulkan.ps1 -BuildTests

# Run llama-server.exe (64K context, f16 KV cache)
.\scripts\run-loyal-amd-vulkan.ps1 -ModelPath C:\path\to\loyal-6gb.gguf

# Or 128K context with q8_0 KV cache quantization
.\scripts\run-loyal-amd-vulkan.ps1 -ModelPath C:\path\to\loyal-6gb.gguf -CtxSize 131072 -Q8Kv
```

Place `loyal-6gb.gguf` at `.\models\loyal-6gb.gguf` if you want to omit `-ModelPath`.

## 3. Manual step-by-step build

### Clone and checkout the base commit

```powershell
$baseCommit = (Get-Content .\runtime\llama-cpp-base-commit.txt -Raw).Trim()
git clone https://github.com/ggml-org/llama.cpp.git .\llama.cpp
Push-Location .\llama.cpp
git checkout $baseCommit
```

### Apply both patches

```powershell
git apply --check ..\runtime\llama-cpp-explicit-post.patch
git apply ..\runtime\llama-cpp-explicit-post.patch

git apply --check ..\runtime\llama-cpp-vulkan-amd.patch
git apply ..\runtime\llama-cpp-vulkan-amd.patch
```

### Configure and build (`Release`)

```powershell
cmake -B build -G "Visual Studio 17 2022" -A x64 -DGGML_VULKAN=ON
cmake --build build --config Release --target llama-server test-backend-ops --parallel
```

Confirm Vulkan detects your AMD APU:

```powershell
.\build\bin\Release\llama-server.exe --list-devices
```

Expected output on Radeon 880M:

```text
Available devices:
  Vulkan0: AMD Radeon(TM) Graphics (20365 MiB, 19347 MiB free)
```

## 4. Launch commands (`llama-server.exe`)

### 64K context (`f16` KV cache)

```powershell
.\llama.cpp\build\bin\Release\llama-server.exe `
  --model .\models\loyal-6gb.gguf `
  --alias loyal `
  --device Vulkan0 `
  --parallel 1 `
  --ctx-size 65536 `
  --gpu-layers 99 `
  --flash-attn on `
  --jinja `
  --reasoning-format deepseek `
  --temp 1.0 `
  --top-p 0.95 `
  --top-k 20 `
  --min-p 0 `
  --presence-penalty 1.5 `
  --host 127.0.0.1 `
  --port 8080
```

### 128K context (`q8_0` KV cache)

```powershell
.\llama.cpp\build\bin\Release\llama-server.exe `
  --model .\models\loyal-6gb.gguf `
  --alias loyal `
  --device Vulkan0 `
  --parallel 1 `
  --ctx-size 131072 `
  --cache-type-k q8_0 `
  --cache-type-v q8_0 `
  --gpu-layers 99 `
  --flash-attn on `
  --jinja `
  --reasoning-format deepseek `
  --temp 1.0 `
  --top-p 0.95 `
  --top-k 20 `
  --min-p 0 `
  --presence-penalty 1.5 `
  --host 127.0.0.1 `
  --port 8080
```

Tips:
- `--parallel 1` dedicates the full KV cache budget to a single slot.
- On 32 GB unified RAM APUs, `--ctx-size 262144` with default `f16` KV cache may exceed available VRAM; use `65536` or `131072` with `q8_0` KV cache instead.
- Add `--verbose` temporarily to confirm in startup logs that `TQ1_0` tensors are offloaded to `Vulkan0`.

## 5. Verification and benchmarks (AMD Radeon 880M)

Run the Vulkan backend tests:

```powershell
.\llama.cpp\build\bin\Release\test-backend-ops.exe test -b Vulkan0 -o MUL_MAT -p "type_a=tq1_0"
.\llama.cpp\build\bin\Release\test-backend-ops.exe test -b Vulkan0 -o MUL_MAT_ID -p "type_a=tq1_0"
.\llama.cpp\build\bin\Release\test-backend-ops.exe perf -b Vulkan0 -o MUL_MAT -p "type_a=tq1_0"
```

### Verification results

- Patch apply check on clean commit `1f1e6cb26a478c772d8d1c1d456f62ecd1a3be6c`: both patches apply cleanly with exit code `0` and no conflicts.
- `MUL_MAT` (`type_a=tq1_0`): **13/13 passed** on `Vulkan0`.
- `MUL_MAT_ID` (`type_a=tq1_0`): **5/5 passed** on `Vulkan0`.

### Performance

- End-to-end generation (`loyal-6gb.gguf`, Radeon 880M, `Vulkan0`): **~16.35 tk/s**.
- Kernel microbenchmark (`MUL_MAT(type_a=tq1_0, type_b=f32, m=4096, k=14336)`, 12.39 MB weight matrix):

| `n` | Baseline us/run | Baseline GFLOPS | Optimized us/run | Optimized GFLOPS | Speedup |
|---:|---:|---:|---:|---:|---:|
| 1 | 822.67 | 142.76 | 647.39 | 181.41 | 1.27x |
| 2 | 2211.46 | 106.21 | 1209.32 | 194.23 | 1.83x |
| 3 | 3794.01 | 92.86 | 1425.29 | 247.19 | 2.66x |
| 4 | 4829.35 | 97.27 | 1240.17 - 1647.37 | 285.16 - 378.79 | 2.93x - 3.89x |
| 5 | 2092.08 | 280.68 | 2077.34 - 2181.72 | 269.15 - 282.67 | ~1.0x (clock-limited) |
| 8 | 4225.04 | 222.37 | 2674.33 - 3228.64 | 291.00 - 351.31 | 1.31x - 1.58x |

On `n=1`, `tq1_0` reaches **181.41 GFLOPS** (~19.1 GB/s effective weight bandwidth), within ~9% of `tq2_0` (593.99 us / 197.71 GFLOPS) despite base-3 packing overhead.

### Shader optimization summary (`mul_mat_vec_tq1_0.comp`)

- **32-lane coalesced mapping:** For `BLOCK_SIZE >= 32`, each group of 32 lanes decodes one 256-element block (8 elements per lane, zero idle lanes on `qh`). On RDNA 3.5 Wave64, one wave processes 2 blocks in parallel (`it_id = tid >> 5`, `it_size = BLOCK_SIZE >> 5`) and reduces via `subgroupAdd`.
- **Portable subgroup fallback:** A compile-time `BLOCK_SIZE < 32` branch preserves correctness on smaller subgroups (e.g., Intel Xe 16-wide) with zero runtime cost on Wave32/Wave64 GPUs.
- **Adaptive activation reuse:** For `NUM_COLS <= 2`, activations (`yv`) and row sums (`ysum`) stay in registers across `NUM_ROWS`. For `NUM_COLS > 2`, weights are decoded once per row and activations stream from L1/L2 per column to avoid Wave64 register spilling.
- **Lower decode overhead:** Reuses `q1` (`qs[32 + lane]`) for element `224 + lane` when `lane < 16`, replaces `* 3` with shift-add `((q << 1u) + q) >> 8u`, evaluates all 8 trits in parallel, factors out `-ysum`, and unrolls `NUM_ROWS` so `temp` remains in registers.
