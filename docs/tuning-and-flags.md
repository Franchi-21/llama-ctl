# Tuning in `llama-ctl tune` and TUI Monitor

## GGUF Detection & Speculative Decoding

- **Multi-part shards:** automatically groups `*-00001-of-NNNNN.gguf` files, validates that no shard is missing, and computes total disk size.
- **Automatic `--n-cpu-moe` cap:** inspects `block_count` and `expert_count` from the binary GGUF header to generate proportional presets without exceeding the model's real layer count.
- **N-grams:** supports `ngram-mod` and `ngram-simple` (100% RAM), `ngram-map-k`, `ngram-map-k4v`, and `ngram-cache` (persistent in `<LLAMA_DIR>/ngram-cache/*.bin`, default `~/.llama/ngram-cache/`, via `-lcs` / `-lcd`).

## Categories in `llama-ctl tune` (`Ctrl+F` searches all)

Every parameter in `tune` (and `Ctrl+F` quick search) displays official `llama.cpp` behavior along with its practical impact (VRAM, RAM, `tok/s`, prefill, quality, and stability) in both English and Spanish.

| Category | Managed `llama-server` Parameters |
| :--- | :--- |
| **1. Model, Vision & MoE** | Router Mode (`--models-preset`), GGUF Model, Vision (`--mmproj`, GPU offload, `--image-max-tokens`, `--image-min-tokens`), MTP Draft (`--spec-type`, `-ngld`, `n-max`, `n-min`, `p-min`), N-grams / NVMe Cache, MoE Offload (`--cpu-moe`, `--n-cpu-moe`, `--moe-cache-mib`, `-ot`) |
| **2. VRAM, Context & Memory** | Context (`-c`), GPU Layers (`-ngl`), KV Cache K/V (`-ctk`/`-ctv`), Flash Attention (`-fa`), SWA Full KV (`--swa-full`), KV GPU Offload (`-nkvo`), Auto-Fit (`--fit`, `--fit-target`, `--fit-ctx`), Load Mode (`-lm`), Weight Repack (`--no-repack`), RoPE Scaling (`--rope-scaling`) |
| **3. Performance & Prompt Cache** | Batch/Ubatch (`-b`/`-ub`), Threads (`-t`/`-tb`), CPU Poll (`--poll`), CPU Priority (`--prio`), CPU Strict Pin (`--cpu-strict`), Parallel Slots (`-np` + `--kv-unified`), Cache Reuse (`--cache-reuse`), Cache RAM (`--cache-ram`), Context Shift (`--context-shift`), Slot Similarity (`-sps`), Backend Sampling (`--backend-sampling`) |
| **4. Reasoning, Sampling & Templates** | Thinking (`--reasoning` / `--reasoning-budget`), Reasoning Format (`--reasoning-format`), Sampling Presets, Temperature, Top-P, Top-K, Min-P, Repeat Penalty, Presence Penalty, Frequency Penalty (`--frequency-penalty`), DRY Multiplier (`--dry-multiplier`), Dynatemp Range (`--dynatemp-range`), XTC Probability (`--xtc-probability`), Max Predict (`-n`), Jinja (`--jinja`), Chat Template |
| **5. Server, Network & Idle** | Backend (`rocm\|vulkan`), GPU Tuning (`GGML_HIP_GRAPHS`, `ROCBLAS_USE_HIPBLASLT`, `HSA_ENABLE_SDMA`, `GGML_VK_PREFER_HOST_MEMORY`, `GGML_VK_DISABLE_COOPMAT`), Port, HTTP Timeout, Sleep Idle (`--sleep-idle-seconds`), Startup Warmup (`--no-warmup`), Built-in WebUI (`--no-webui`), `/metrics` & `/slots` endpoints, Extra CLI Args, Language & TOML Theme |

## TUI Monitor (`llm_metrics.py`)

Launches automatically when starting `IA-Local` in an interactive terminal (pass `--no-monitor` to skip), or manually with `metrics` / `llama-ctl monitor`. Navigate with keys `1`–`6`, mouse, and `p`/`r`/`b`/`s`/`q`. Click a column header (or focus a table, move to the column, and press `s`) to sort ascending → descending → original order; tables show `▲`/`▼` on the active sort column and preserve scroll position while updating.

1. **Overview:** active model, sensors, live `tok/s` chart, and active slots.
2. **Charts:** `plotext` curves for `gen/prompt tok/s`, moving average, GPU/VRAM/CPU %, temperature/power, and `tok/s/W` efficiency.
3. **HW & VRAM/RAM/CPU:** per-core CPU load, AMD/NVIDIA sensors, named LLM buffer breakdown (VRAM vs RAM), and processes using VRAM/GTT (`fdinfo` / `nvidia-smi`).
4. **Slots & KV:** global KV Cache bar, `/slots` table, and Prometheus metrics.
5. **Logs:** live colorized `docker logs -f IA-Local` stream.
6. **Config & Bench:** GGUF metadata, active config, and live HTTP micro-benchmark (key `b` or `llama-ctl bench`).
