# ==============================================================================
# lib/ui/tune.fish — Tune menu, submenus, and global quick search (ES / EN)
# ==============================================================================

function tune_dispatch_param --argument-names key
    resolve_effective_values
    switch "$key"
        case router
            select_preset_interactive "router_mode" (t "Modo de servidor (Single vs Router)" "Server Mode (Single vs Router)") "$STARTLLM_BULLET Mode ❯ " "$EFFECTIVE_ROUTER" "false" "false" "false|true" \
                "false|"(t "Modelo único — carga el modelo GGUF seleccionado" "Single model — loads the selected GGUF model") \
                "true|"(t "Router multi-modelo — genera router-presets.ini para cambiar modelos al vuelo" "Multi-model Router — generates router-presets.ini to swap models on demand")
            if test $status -eq 0
                set -g REQUESTED_ROUTER "$INTERACTIVE_RESULT"
            end
        case model
            select_model_interactive
        case vision
            select_vision_interactive "$EFFECTIVE_MODEL"
        case vtokens
            select_vision_tokens_interactive
            if test -n "$EFFECTIVE_MMPROJ"
                read -P (t "$STARTLLM_BULLET ¿Cargar mmproj en VRAM de la GPU? [s/n, actual=$EFFECTIVE_MMPROJ_OFFLOAD]: " "$STARTLLM_BULLET Load mmproj into GPU VRAM? [y/n, current=$EFFECTIVE_MMPROJ_OFFLOAD]: ") mo_ans
                if string match -qi 'n*' -- "$mo_ans"
                    set -g REQUESTED_MMPROJ_OFFLOAD "off"
                else if string match -qi -r '^(s|y)' -- "$mo_ans"
                    set -g REQUESTED_MMPROJ_OFFLOAD "on"
                end
            end
        case vtokens_min
            select_preset_interactive "image_min_tokens" (t "Mínimo de tokens por imagen (--image-min-tokens)" "Minimum Tokens per Image (--image-min-tokens)") "$STARTLLM_BULLET Img Min ❯ " "$EFFECTIVE_IMAGE_MIN_TOKENS" "auto" "auto" (t "auto o entero positivo" "auto or positive integer") \
                "auto|"(t "Default del modelo — metadata GGUF nativa" "Model default — native GGUF metadata") \
                "128|"(t "Bajo (128) — imágenes chicas más rápidas y menos contexto" "Low (128) — faster small images, lower context cost") \
                "256|"(t "Equilibrado (256) — buen piso para capturas y diagramas" "Balanced (256) — solid floor for screenshots & diagrams") \
                "512|"(t "Alto (512) — preserva texto chico y OCR fino" "High (512) — preserves small text & fine OCR") \
                "1024|"(t "Máximo (1024) — máximo detalle visual (más VRAM/contexto)" "Maximum (1024) — peak visual detail (higher VRAM/context)")
            if test $status -eq 0; set -g REQUESTED_IMAGE_MIN_TOKENS "$INTERACTIVE_RESULT"; end
        case mtp
            select_mtp_interactive "$EFFECTIVE_MODEL"
        case mtptuning
            tune_submenu_mtp_tuning
        case ngld
            select_mtp_ngl_interactive
        case nmax
            select_mtp_n_max_interactive
        case nmin
            select_mtp_n_min_interactive
        case pmin
            select_mtp_p_min_interactive
        case ngram
            select_ngram_interactive
        case moe
            select_moe_interactive
        case moecache
            select_moe_cache_interactive
        case ot
            prompt_custom_value "override_tensor" "$EFFECTIVE_OVERRIDE_TENSOR" (t "$STARTLLM_BULLET Override tensor (-ot, 'none' para limpiar)" "$STARTLLM_BULLET Override tensor (-ot, 'none' to clear)") ".ffn_.*_exps.=CPU"
            if test $status -eq 0
                if test -z "$INTERACTIVE_RESULT"
                    set -g REQUESTED_OVERRIDE_TENSOR "__CLEAR__"
                else
                    set -g REQUESTED_OVERRIDE_TENSOR "$INTERACTIVE_RESULT"
                end
            end
        case ctx
            select_ctx_interactive
        case ngl
            select_ngl_interactive
        case kv
            select_kv_interactive
        case fa
            select_flash_attn_interactive
        case swafull
            select_swa_full_interactive
        case kvoffload
            select_kv_offload_interactive
        case fit
            select_preset_interactive "fit" "Auto-Fit (--fit on|off)" "$STARTLLM_BULLET Auto-Fit ❯ " "$EFFECTIVE_FIT" "on" "on" "on|off" \
                "on|"(t "Activado — ajusta límites no fijados automáticamente para evitar OOM" "Enabled — auto-adjusts unset limits to fit safely in VRAM") \
                "off|"(t "Desactivado — respeta estrictamente tus parámetros manuales" "Disabled — strictly respects manual settings")
            if test $status -eq 0
                set -g REQUESTED_FIT "$INTERACTIVE_RESULT"
            end
        case fittarget
            select_fit_interactive
        case fitctx
            select_fit_ctx_interactive
        case loadmode
            select_load_mode_interactive
        case repack
            select_preset_interactive "repack" (t "Weight Repacking CPU (--no-repack si 'off')" "CPU Weight Repacking (--no-repack when 'off')") "$STARTLLM_BULLET Repack ❯ " "$EFFECTIVE_REPACK" "on" "on" "on|off" \
                "on|"(t "Activado (default) — optimiza pesos para AVX2/AVX-512 en CPU/MoE" "Enabled (default) — optimizes weights for AVX2/AVX-512 CPU/MoE") \
                "off|"(t "Desactivado (--no-repack) — ahorra RAM y carga más rápido" "Disabled (--no-repack) — saves host RAM and loads faster")
            if test $status -eq 0; set -g REQUESTED_REPACK "$INTERACTIVE_RESULT"; end
        case rope
            select_preset_interactive "rope_scaling" (t "Escalado de contexto RoPE (--rope-scaling)" "RoPE Context Scaling (--rope-scaling)") "$STARTLLM_BULLET RoPE ❯ " "$EFFECTIVE_ROPE_SCALING" "auto" "auto" "auto|none|linear|yarn" \
                "auto|"(t "Default de la metadata del modelo GGUF" "GGUF model metadata default") \
                "none|"(t "Sin escalado RoPE" "No RoPE scaling") \
                "linear|"(t "Escalado lineal clásico" "Classic linear scaling") \
                "yarn|"(t "YaRN — extensión de contexto largo con alta coherencia" "YaRN — long-context extension with high coherence")
            if test $status -eq 0; set -g REQUESTED_ROPE_SCALING "$INTERACTIVE_RESULT"; end
        case batch
            select_batch_interactive
        case threads
            select_threads_interactive
        case poll
            select_poll_interactive
        case prio
            select_prio_interactive
        case cpustrict
            select_preset_interactive "cpu_strict" (t "Afinidad estricta CPU (--cpu-strict)" "Strict CPU Affinity (--cpu-strict)") "$STARTLLM_BULLET CPU Strict ❯ " "$EFFECTIVE_CPU_STRICT" "off" "off" "on|off" \
                "off|"(t "Desactivado — deja que el scheduler de Linux balancee hilos" "Disabled — lets Linux scheduler balance threads") \
                "on|"(t "Activado (--cpu-strict 1) — fija cada hilo a un core (mejor L2/L3)" "Enabled (--cpu-strict 1) — pins each thread to a core (better L2/L3)")
            if test $status -eq 0
                set -g REQUESTED_CPU_STRICT "$INTERACTIVE_RESULT"
            end
        case parallel
            select_parallel_interactive
        case creuse
            select_cache_reuse_interactive
        case cram
            select_cache_ram_interactive
        case cshift
            select_preset_interactive "context_shift" "Context Shift (--context-shift)" "$STARTLLM_BULLET Context Shift ❯ " "$EFFECTIVE_CONTEXT_SHIFT" "off" "off" "on|off" \
                "off|"(t "Desactivado (recomendado) — avisa con error en vez de olvidar el system prompt" "Disabled (recommended) — errors instead of silently dropping system prompt") \
                "on|"(t "Activado — ventana deslizante infinita descartando tokens viejos" "Enabled — sliding window dropping oldest tokens")
            if test $status -eq 0
                set -g REQUESTED_CONTEXT_SHIFT "$INTERACTIVE_RESULT"
            end
        case sps
            prompt_custom_value "slot_similarity" "$EFFECTIVE_SLOT_SIMILARITY" (t "$STARTLLM_BULLET Slot prompt similarity (0.0..1.0 o auto)" "$STARTLLM_BULLET Slot prompt similarity (0.0..1.0 or auto)") "auto, 0.10, 0.50"
            if test $status -eq 0
                set -g REQUESTED_SLOT_SIMILARITY "$INTERACTIVE_RESULT"
            end
        case think
            select_think_interactive
        case rfmt
            select_preset_interactive "reasoning_format" (t "Formato de razonamiento (--reasoning-format)" "Reasoning Format (--reasoning-format)") "$STARTLLM_BULLET Format ❯ " "$EFFECTIVE_REASONING_FORMAT" "auto" "auto" "auto|deepseek|deepseek-legacy|none" \
                "auto|"(t "Default del template/modelo" "Model/template default") \
                "deepseek|"(t "Extrae <think> al campo message.reasoning_content" "Extracts <think> into message.reasoning_content field") \
                "deepseek-legacy|"(t "Mantiene <think> en content y también llena reasoning_content" "Keeps <think> in content and also populates reasoning_content") \
                "none|"(t "Sin parseo — deja el texto crudo en content" "Unparsed — leaves raw thought text in content")
            if test $status -eq 0; set -g REQUESTED_REASONING_FORMAT "$INTERACTIVE_RESULT"; end
        case preset
            select_sampling_preset_interactive
        case temp
            prompt_custom_value "temp" "$EFFECTIVE_TEMP" (t "$STARTLLM_BULLET Temperature ('auto' o float)" "$STARTLLM_BULLET Temperature ('auto' or float)") "auto, 0.2, 0.6, 0.8"
            if test $status -eq 0; set -g REQUESTED_TEMP "$INTERACTIVE_RESULT"; end
        case topp
            prompt_custom_value "top_p" "$EFFECTIVE_TOP_P" (t "$STARTLLM_BULLET Top-P ('auto' o float)" "$STARTLLM_BULLET Top-P ('auto' or float)") "auto, 0.9, 0.95"
            if test $status -eq 0; set -g REQUESTED_TOP_P "$INTERACTIVE_RESULT"; end
        case topk
            prompt_custom_value "top_k" "$EFFECTIVE_TOP_K" (t "$STARTLLM_BULLET Top-K ('auto' o int)" "$STARTLLM_BULLET Top-K ('auto' or int)") "auto, 20, 40"
            if test $status -eq 0; set -g REQUESTED_TOP_K "$INTERACTIVE_RESULT"; end
        case minp
            prompt_custom_value "min_p" "$EFFECTIVE_MIN_P" (t "$STARTLLM_BULLET Min-P ('auto' o float)" "$STARTLLM_BULLET Min-P ('auto' or float)") "auto, 0.0, 0.05"
            if test $status -eq 0; set -g REQUESTED_MIN_P "$INTERACTIVE_RESULT"; end
        case reppen
            prompt_custom_value "repeat_penalty" "$EFFECTIVE_REPEAT_PENALTY" (t "$STARTLLM_BULLET Repeat Penalty ('auto' o float)" "$STARTLLM_BULLET Repeat Penalty ('auto' or float)") "auto, 1.0, 1.1"
            if test $status -eq 0; set -g REQUESTED_REPEAT_PENALTY "$INTERACTIVE_RESULT"; end
        case prespen
            prompt_custom_value "presence_penalty" "$EFFECTIVE_PRESENCE_PENALTY" (t "$STARTLLM_BULLET Presence Penalty ('auto' o float)" "$STARTLLM_BULLET Presence Penalty ('auto' or float)") "auto, 0.0, 0.3"
            if test $status -eq 0; set -g REQUESTED_PRESENCE_PENALTY "$INTERACTIVE_RESULT"; end
        case freqpen
            select_preset_interactive "frequency_penalty" (t "Penalización por frecuencia (--frequency-penalty)" "Frequency Penalty (--frequency-penalty)") "$STARTLLM_BULLET FreqPen ❯ " "$EFFECTIVE_FREQUENCY_PENALTY" "auto" "auto" (t "auto o float (ej: 0.0, 0.2)" "auto or float (e.g. 0.0, 0.2)") \
                "auto|"(t "Default del cliente/servidor (sin forzar)" "Client/server default (not forced)") \
                "0.0|"(t "Desactivado (0.0) — ideal para código y JSON estricto" "Disabled (0.0) — ideal for code & strict JSON") \
                "0.1|"(t "Suave (0.1) — reduce muletillas leves en chat" "Mild (0.1) — curbs light word repetition in chat") \
                "0.2|"(t "Moderado (0.2) — redacción larga más variada" "Moderate (0.2) — more varied long-form writing") \
                "0.5|"(t "Fuerte (0.5) — penaliza fuerte palabras repetidas" "Strong (0.5) — strongly penalizes repeated words")
            if test $status -eq 0; set -g REQUESTED_FREQUENCY_PENALTY "$INTERACTIVE_RESULT"; end
        case dry
            select_preset_interactive "dry_multiplier" (t "Muestreo DRY anti-repetición (--dry-multiplier)" "DRY Anti-Repetition Sampling (--dry-multiplier)") "$STARTLLM_BULLET DRY ❯ " "$EFFECTIVE_DRY_MULTIPLIER" "auto" "auto" (t "auto o float (0.0=off, típico 0.5-0.8)" "auto or float (0.0=off, typical 0.5-0.8)") \
                "auto|"(t "Default de llama-server (0.0 / desactivado)" "llama-server default (0.0 / disabled)") \
                "0.0|"(t "Desactivado (0.0) — sin filtro DRY" "Disabled (0.0) — no DRY filter") \
                "0.5|"(t "Suave (0.5) — corta bucles en chats largos sin tocar código" "Mild (0.5) — stops loops in long chats safely") \
                "0.8|"(t "Recomendado creativo (0.8) — estándar comunitario DRY" "Creative sweet spot (0.8) — community DRY standard") \
                "1.0|"(t "Agresivo (1.0) — máxima prevención de frases repetidas" "Aggressive (1.0) — maximum phrase-loop prevention")
            if test $status -eq 0; set -g REQUESTED_DRY_MULTIPLIER "$INTERACTIVE_RESULT"; end
        case dynatemp
            select_preset_interactive "dynatemp_range" (t "Temperatura dinámica por entropía (--dynatemp-range)" "Entropy-Based Dynamic Temp (--dynatemp-range)") "$STARTLLM_BULLET Dynatemp ❯ " "$EFFECTIVE_DYNATEMP_RANGE" "auto" "auto" (t "auto o float (0.0=off, típico 0.2-0.5)" "auto or float (0.0=off, typical 0.2-0.5)") \
                "auto|"(t "Default de llama-server (0.0 / temperatura fija)" "llama-server default (0.0 / fixed temperature)") \
                "0.0|"(t "Desactivado (0.0) — usa temperatura estática" "Disabled (0.0) — static temperature") \
                "0.2|"(t "Sutil (±0.2) — variación moderada en chat/técnico" "Subtle (±0.2) — mild adaptation for chat/tech") \
                "0.4|"(t "Equilibrado (±0.4) — preciso cuando sabe, creativo cuando duda" "Balanced (±0.4) — precise when sure, creative when uncertain") \
                "0.6|"(t "Amplio (±0.6) — alta expresividad en escritura creativa" "Wide (±0.6) — high expressiveness for creative writing")
            if test $status -eq 0; set -g REQUESTED_DYNATEMP_RANGE "$INTERACTIVE_RESULT"; end
        case xtc
            select_preset_interactive "xtc_prob" (t "Muestreo XTC anti-cliché (--xtc-probability)" "XTC Anti-Cliché Sampling (--xtc-probability)") "$STARTLLM_BULLET XTC ❯ " "$EFFECTIVE_XTC_PROB" "auto" "auto" (t "auto o float 0.0..1.0 (típico 0.1-0.5)" "auto or float 0.0..1.0 (typical 0.1-0.5)") \
                "auto|"(t "Default de llama-server (0.0 / desactivado)" "llama-server default (0.0 / disabled)") \
                "0.0|"(t "Desactivado (0.0) — recomendado para código y tareas precisas" "Disabled (0.0) — recommended for code & factual tasks") \
                "0.1|"(t "Suave (0.1) — toque sutil de variedad en chat" "Mild (0.1) — subtle variety boost in chat") \
                "0.25|"(t "Moderado (0.25) — evita frases cliché en narrativa" "Moderate (0.25) — avoids cliché phrasing in prose") \
                "0.5|"(t "Alto (0.5) — máxima originalidad creativa (evitar en código)" "High (0.5) — maximum creative variety (avoid for code)")
            if test $status -eq 0; set -g REQUESTED_XTC_PROB "$INTERACTIVE_RESULT"; end
        case bksamp
            select_preset_interactive "backend_sampling" (t "Backend Sampling en GPU (--backend-sampling)" "GPU Backend Sampling (--backend-sampling)") "$STARTLLM_BULLET Backend Samp ❯ " "$EFFECTIVE_BACKEND_SAMPLING" "auto" "auto" "auto|on|off" \
                "auto|"(t "Default de llama-server (sampling en CPU)" "llama-server default (CPU sampling)") \
                "on|"(t "Activado (--backend-sampling) — muestreo directo en GPU, menos tráfico PCIe" "Enabled (--backend-sampling) — runs sampling on GPU, less PCIe overhead") \
                "off|"(t "Desactivado — fallback clásico en CPU" "Disabled — classic CPU sampling fallback")
            if test $status -eq 0; set -g REQUESTED_BACKEND_SAMPLING "$INTERACTIVE_RESULT"; end
        case warmup
            select_preset_interactive "warmup" (t "Warmup al iniciar (--no-warmup si 'off')" "Startup Warmup (--no-warmup when 'off')") "$STARTLLM_BULLET Warmup ❯ " "$EFFECTIVE_WARMUP" "on" "on" "on|off" \
                "on|"(t "Activado (default) — pre-inicializa kernels GPU al cargar el modelo" "Enabled (default) — pre-initializes GPU kernels on load") \
                "off|"(t "Desactivado (--no-warmup) — arranque en frío más rápido en modelos grandes" "Disabled (--no-warmup) — faster cold start on large models")
            if test $status -eq 0; set -g REQUESTED_WARMUP "$INTERACTIVE_RESULT"; end
        case webui
            select_preset_interactive "webui" (t "WebUI integrada (--no-webui si 'off')" "Built-in WebUI (--no-webui when 'off')") "$STARTLLM_BULLET WebUI ❯ " "$EFFECTIVE_WEBUI" "on" "on" "on|off" \
                "on|"(t "Activada (default) — interfaz web en http://127.0.0.1:$EFFECTIVE_PORT" "Enabled (default) — web UI at http://127.0.0.1:$EFFECTIVE_PORT") \
                "off|"(t "Desactivada (--no-webui) — solo API OpenAI headless" "Disabled (--no-webui) — headless OpenAI API only")
            if test $status -eq 0; set -g REQUESTED_WEBUI "$INTERACTIVE_RESULT"; end
        case npred
            prompt_custom_value "n_predict" "$EFFECTIVE_N_PREDICT" (t "$STARTLLM_BULLET Max tokens por respuesta (-1 = sin límite)" "$STARTLLM_BULLET Max tokens per reply (-1 = unlimited)") "-1, 2048, 8192"
            if test $status -eq 0; set -g REQUESTED_N_PREDICT "$INTERACTIVE_RESULT"; end
        case jinja
            select_preset_interactive "jinja" (t "Motor de templates Jinja (--jinja)" "Jinja Template Engine (--jinja)") "$STARTLLM_BULLET Jinja ❯ " "$EFFECTIVE_JINJA" "on" "on" "on|off" \
                "on|"(t "Activado (recomendado) — tool calling, thinking y formatos modernos" "Enabled (recommended) — tool calling, thinking, and modern formats") \
                "off|"(t "Desactivado — parser clásico heredado" "Disabled — legacy classic parser")
            if test $status -eq 0; set -g REQUESTED_JINJA "$INTERACTIVE_RESULT"; end
        case chattmpl
            prompt_custom_value "chat_template" "$EFFECTIVE_CHAT_TEMPLATE" (t "$STARTLLM_BULLET Chat template ('auto' para metadata del GGUF)" "$STARTLLM_BULLET Chat template ('auto' for GGUF metadata)") "auto, chatml, gemma, llama3"
            if test $status -eq 0
                if test -z "$INTERACTIVE_RESULT"
                    set -g REQUESTED_CHAT_TEMPLATE "__CLEAR__"
                else
                    set -g REQUESTED_CHAT_TEMPLATE "$INTERACTIVE_RESULT"
                end
            end
        case backend
            select_backend_interactive
        case hipgraphs
            select_preset_interactive "hip_graphs" "ROCm HIP Graphs (GGML_HIP_GRAPHS)" "$STARTLLM_BULLET HIP Graphs ❯ " "$EFFECTIVE_HIP_GRAPHS" "on" "auto" "auto|on|off" \
                "on|"(t "Activado (GGML_HIP_GRAPHS=1) — +10-25% tok/s típico en decode ROCm" "Enabled (GGML_HIP_GRAPHS=1) — typical +10-25% decode tok/s on ROCm") \
                "auto|"(t "Default de la imagen llama.cpp" "llama.cpp image default") \
                "off|"(t "Desactivado (GGML_HIP_GRAPHS=0) — fallback si hay glitches" "Disabled (GGML_HIP_GRAPHS=0) — fallback for driver/model glitches")
            if test $status -eq 0; set -g REQUESTED_HIP_GRAPHS "$INTERACTIVE_RESULT"; end
        case hipblaslt
            select_preset_interactive "hipblaslt" "ROCm hipBLASLt (ROCBLAS_USE_HIPBLASLT)" "$STARTLLM_BULLET hipBLASLt ❯ " "$EFFECTIVE_HIPBLASLT" "auto" "auto" "auto|on|off" \
                "on|"(t "Activado (ROCBLAS_USE_HIPBLASLT=1) — acelera GEMM/prefill en AMD" "Enabled (ROCBLAS_USE_HIPBLASLT=1) — speeds up GEMM/prefill on AMD") \
                "auto|"(t "Default de ROCm" "ROCm default") \
                "off|"(t "Desactivado (ROCBLAS_USE_HIPBLASLT=0)" "Disabled (ROCBLAS_USE_HIPBLASLT=0)")
            if test $status -eq 0; set -g REQUESTED_HIPBLASLT "$INTERACTIVE_RESULT"; end
        case hsasdma
            select_preset_interactive "hsa_sdma" "ROCm HSA SDMA (HSA_ENABLE_SDMA)" "$STARTLLM_BULLET HSA SDMA ❯ " "$EFFECTIVE_HSA_SDMA" "auto" "auto" "auto|on|off" \
                "auto|"(t "Default de ROCm" "ROCm default") \
                "off|"(t "Desactivado (HSA_ENABLE_SDMA=0) — menor latencia PCIe en RDNA2/3" "Disabled (HSA_ENABLE_SDMA=0) — lower PCIe latency on RDNA2/3") \
                "on|"(t "Activado (HSA_ENABLE_SDMA=1)" "Enabled (HSA_ENABLE_SDMA=1)")
            if test $status -eq 0; set -g REQUESTED_HSA_SDMA "$INTERACTIVE_RESULT"; end
        case vkhost
            select_preset_interactive "vk_host_mem" "Vulkan Prefer Host Memory (GGML_VK_PREFER_HOST_MEMORY)" "$STARTLLM_BULLET VK Host Mem ❯ " "$EFFECTIVE_VK_HOST_MEM" "auto" "auto" "auto|on|off" \
                "auto|"(t "Default de Vulkan" "Vulkan default") \
                "on|"(t "Activado (GGML_VK_PREFER_HOST_MEMORY=1) — útil en offload híbrido" "Enabled (GGML_VK_PREFER_HOST_MEMORY=1) — useful for hybrid offload") \
                "off|"(t "Desactivado (GGML_VK_PREFER_HOST_MEMORY=0)" "Disabled (GGML_VK_PREFER_HOST_MEMORY=0)")
            if test $status -eq 0; set -g REQUESTED_VK_HOST_MEM "$INTERACTIVE_RESULT"; end
        case vkcoop
            select_preset_interactive "vk_coopmat" "Vulkan Cooperative Matrix (GGML_VK_DISABLE_COOPMAT)" "$STARTLLM_BULLET VK CoopMat ❯ " "$EFFECTIVE_VK_COOPMAT" "auto" "auto" "auto|on|off" \
                "auto|"(t "Default de Vulkan (habilitado si la GPU lo soporta)" "Vulkan default (enabled when supported by GPU)") \
                "on|"(t "Forzar habilitado (GGML_VK_DISABLE_COOPMAT=0)" "Force enabled (GGML_VK_DISABLE_COOPMAT=0)") \
                "off|"(t "Desactivar (GGML_VK_DISABLE_COOPMAT=1) — fallback de estabilidad" "Disable (GGML_VK_DISABLE_COOPMAT=1) — stability fallback")
            if test $status -eq 0; set -g REQUESTED_VK_COOPMAT "$INTERACTIVE_RESULT"; end
        case port
            prompt_custom_value "port" "$EFFECTIVE_PORT" (t "$STARTLLM_BULLET Puerto local" "$STARTLLM_BULLET Local port") "8081, 8080"
            if test $status -eq 0; set -g REQUESTED_PORT "$INTERACTIVE_RESULT"; end
        case timeout
            prompt_custom_value "timeout" "$EFFECTIVE_TIMEOUT" (t "$STARTLLM_BULLET Timeout en segundos" "$STARTLLM_BULLET HTTP timeout in seconds") "600, 1200, 3600"
            if test $status -eq 0; set -g REQUESTED_TIMEOUT "$INTERACTIVE_RESULT"; end
        case idle
            select_sleep_idle_interactive
        case metrics
            select_preset_interactive "metrics" (t "Endpoint Prometheus /metrics (--metrics)" "Prometheus /metrics Endpoint (--metrics)") "$STARTLLM_BULLET Metrics ❯ " "$EFFECTIVE_METRICS" "on" "on" "on|off" \
                "on|"(t "Activado (recomendado) — expone GET /metrics para el monitor" "Enabled (recommended) — exposes GET /metrics for monitor") \
                "off|"(t "Desactivado — superficie HTTP mínima" "Disabled — minimal HTTP surface")
            if test $status -eq 0; set -g REQUESTED_METRICS "$INTERACTIVE_RESULT"; end
        case slots
            select_preset_interactive "slots" (t "Endpoint de monitoreo /slots (--slots)" "Slot Inspection Endpoint /slots (--slots)") "$STARTLLM_BULLET Slots ❯ " "$EFFECTIVE_SLOTS" "on" "on" "on|off" \
                "on|"(t "Activado — expone estado de slots y caché en GET /slots" "Enabled — exposes slot status & cache stats at GET /slots") \
                "off|"(t "Desactivado — oculta el endpoint de slots" "Disabled — hides slot inspection endpoint")
            if test $status -eq 0; set -g REQUESTED_SLOTS "$INTERACTIVE_RESULT"; end
        case extra
            prompt_custom_value "extra_args" "$EFFECTIVE_EXTRA_ARGS" (t "$STARTLLM_BULLET Extra args para llama-server ('none' para limpiar)" "$STARTLLM_BULLET Extra args for llama-server ('none' to clear)") "--swa-full --perf"
            if test $status -eq 0
                if test -z "$INTERACTIVE_RESULT"
                    set -g REQUESTED_EXTRA_ARGS "__CLEAR__"
                else
                    set -g REQUESTED_EXTRA_ARGS "$INTERACTIVE_RESULT"
                end
            end
        case lang
            select_lang_interactive
        case theme
            select_theme_interactive
    end
end

function tune_quick_search --argument-names standalone_mode initial_query
    set -l first_iter true
    while true
        resolve_effective_values
        compute_model_recommendations "$EFFECTIVE_MODEL" "$EFFECTIVE_MMPROJ"
        set -l disp_m (model_display_name "$EFFECTIVE_MODEL")
        set -l vis_lbl (test -n "$EFFECTIVE_MMPROJ"; and echo "$EFFECTIVE_MMPROJ"; or echo (t "ninguna" "none"))
        set -l mtp_lbl (test -n "$EFFECTIVE_MTP"; and echo "$EFFECTIVE_MTP"; or echo (t "ninguno" "none"))
        set -l ngram_lbl (string match -q 'ngram-*' -- "$EFFECTIVE_SPEC_TYPE"; and echo "$EFFECTIVE_SPEC_TYPE"; or echo "off")
        set -l moe_lbl "off"
        if test "$EFFECTIVE_CPU_MOE" = "on"
            set moe_lbl "cpu-moe"
        else if test "$EFFECTIVE_N_CPU_MOE" -gt 0
            set moe_lbl "n-cpu-moe=$EFFECTIVE_N_CPU_MOE"
        end
        set -l ot_lbl (test -n "$EFFECTIVE_OVERRIDE_TENSOR"; and echo "$EFFECTIVE_OVERRIDE_TENSOR"; or echo (t "ninguno" "none"))
        set -l tmpl_lbl (test -n "$EFFECTIVE_CHAT_TEMPLATE"; and echo "$EFFECTIVE_CHAT_TEMPLATE"; or echo "auto")
        set -l idle_lbl (test "$EFFECTIVE_SLEEP_IDLE" = "-1"; and echo "off"; or echo "$EFFECTIVE_SLEEP_IDLE""s")
        set -l extra_lbl (test -n "$EFFECTIVE_EXTRA_ARGS"; and echo "$EFFECTIVE_EXTRA_ARGS"; or echo (t "ninguno" "none"))

        set -l c_mod "$MAGENTA""["(t "Modelo" "Model")"]""$RESET"
        set -l c_vrm "$CYAN""[VRAM]  ""$RESET"
        set -l c_prf "$YELLOW""[Perf]  ""$RESET"
        set -l c_gen "$GREEN""[Gen]   ""$RESET"
        set -l c_srv "$BLUE""[Server]""$RESET"
        set -l b_dot "$STARTLLM_BULLET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l items
        if test "$standalone_mode" = "true"
            set items $items \
                "apply|$GREEN$BOLD$b_sec "(t "Aplicar y arrancar/recrear contenedor" "Apply and start/recreate container")"$RESET|$b_sec "(t "Aplica todos los cambios y levanta/recrea $CONTAINER_NAME." "Applies all changes and starts/recreates $CONTAINER_NAME.") \
                "open_tune|$CYAN$b_sec "(t "Abrir menú tune completo por categorías" "Open full categorized tune menu")"$RESET|$b_sec "(t "Abre el menú principal de llama-ctl tune organizado en 5 categorías." "Opens the main llama-ctl tune menu organized into 5 categories.")
        else
            set items $items \
                "back|$MUTED$b_sub "(t "Volver al menú anterior" "Back to previous menu")"$RESET|$b_sub "(t "Regresa al menú anterior conservando los cambios realizados." "Returns to the previous menu keeping your changes.")
        end

        set items $items \
            "router|$c_mod $MAGENTA$b_dot$RESET "(t "Modo Router            " "Router Mode            ")(ui_val "$EFFECTIVE_ROUTER")"  $MUTED--models-preset router single$RESET|$b_dot "(param_brief_explanation "router_mode") \
            "model|$c_mod $MAGENTA$b_dot$RESET "(t "Modelo LLM             " "LLM Model              ")(ui_val "$disp_m")"  $MUTED--model -m$RESET|$b_dot "(param_brief_explanation "model") \
            "vision|$c_mod $MAGENTA$b_dot$RESET "(t "Visión (mmproj)        " "Vision (mmproj)        ")(ui_val "$vis_lbl")"  $MUTED--vision -v --mmproj-offload$RESET|$b_dot "(param_brief_explanation "vision") \
            "vtokens|$c_mod $MAGENTA$b_dot$RESET Img Max Tokens         "(ui_val "$EFFECTIVE_IMAGE_MAX_TOKENS")"  $MUTED--image-max-tokens$RESET|$b_dot "(param_brief_explanation "image_tokens") \
            "vtokens_min|$c_mod $MAGENTA$b_dot$RESET Img Min Tokens         "(ui_val "$EFFECTIVE_IMAGE_MIN_TOKENS")"  $MUTED--image-min-tokens$RESET|$b_dot "(param_brief_explanation "image_min_tokens") \
            "mtp|$c_mod $MAGENTA$b_dot$RESET MTP Draft              "(ui_val "$mtp_lbl")"  $MUTED--mtp -md --spec-type$RESET|$b_dot "(param_brief_explanation "spec_type") \
            "ngld|$c_mod $MAGENTA$b_dot$RESET "(t "MTP Capas GPU          " "MTP GPU Layers         ")(ui_val "$EFFECTIVE_MTP_NGL")"  $MUTED--mtp-ngl -ngld$RESET|$b_dot "(param_brief_explanation "mtp_ngl") \
            "nmax|$c_mod $MAGENTA$b_dot$RESET "(t "MTP Tokens Máx         " "MTP Max Tokens         ")(ui_val "$EFFECTIVE_MTP_N_MAX")"  $MUTED--mtp-n-max$RESET|$b_dot "(param_brief_explanation "mtp_n_max") \
            "nmin|$c_mod $MAGENTA$b_dot$RESET "(t "MTP Tokens Mín         " "MTP Min Tokens         ")(ui_val "$EFFECTIVE_MTP_N_MIN")"  $MUTED--mtp-n-min$RESET|$b_dot "(param_brief_explanation "mtp_n_min") \
            "pmin|$c_mod $MAGENTA$b_dot$RESET "(t "MTP Confianza Mín      " "MTP Min Confidence     ")(ui_val "$EFFECTIVE_MTP_P_MIN")"  $MUTED--mtp-p-min$RESET|$b_dot "(param_brief_explanation "mtp_p_min") \
            "ngram|$c_mod $MAGENTA$b_dot$RESET N-grams / Cache        "(ui_val "$ngram_lbl")"  $MUTED--spec-type ngram -lcs -lcd$RESET|$b_dot "(param_brief_explanation "ngram_mode") \
            "moe|$c_mod $MAGENTA$b_dot$RESET MoE Offload            "(ui_val "$moe_lbl")"  $MUTED--cpu-moe --n-cpu-moe -ncmoe$RESET|$b_dot "(param_brief_explanation "moe_mode") \
            "moecache|$c_mod $MAGENTA$b_dot$RESET MoE GPU Cache          "(ui_val "$EFFECTIVE_MOE_CACHE_MIB MiB")"  $MUTED--moe-cache-mib$RESET|$b_dot "(param_brief_explanation "moe_cache_mib") \
            "ot|$c_mod $MAGENTA$b_dot$RESET Override Tensor        "(ui_val "$ot_lbl")"  $MUTED--override-tensor -ot$RESET|$b_dot "(param_brief_explanation "override_tensor") \
            "ctx|$c_vrm $CYAN$b_dot$RESET "(t "Contexto               " "Context Window         ")(ui_val "$EFFECTIVE_CTX_SIZE")"  $MUTED--ctx -c (rec:$REC_CTX)$RESET|$b_dot "(param_brief_explanation "ctx") \
            "ngl|$c_vrm $CYAN$b_dot$RESET "(t "Capas GPU              " "GPU Layers             ")(ui_val "$EFFECTIVE_NGL")"  $MUTED--ngl -g (rec:$REC_NGL)$RESET|$b_dot "(param_brief_explanation "ngl") \
            "kv|$c_vrm $CYAN$b_dot$RESET KV Cache (K/V)         "(ui_val "$EFFECTIVE_KV_K/$EFFECTIVE_KV_V")"  $MUTED--cache-type-k -ctk -ctv$RESET|$b_dot "(param_brief_explanation "kv_pair") \
            "fa|$c_vrm $CYAN$b_dot$RESET Flash Attention        "(ui_val "$EFFECTIVE_FLASH_ATTN")"  $MUTED--flash-attn -fa$RESET|$b_dot "(param_brief_explanation "flash_attn") \
            "swafull|$c_vrm $CYAN$b_dot$RESET SWA Full KV            "(ui_val "$EFFECTIVE_SWA_FULL")"  $MUTED--swa-full --no-swa-full$RESET|$b_dot "(param_brief_explanation "swa_full") \
            "kvoffload|$c_vrm $CYAN$b_dot$RESET KV GPU Offload         "(ui_val "$EFFECTIVE_KV_OFFLOAD")"  $MUTED--kv-offload --no-kv-offload -nkvo$RESET|$b_dot "(param_brief_explanation "kv_offload") \
            "fit|$c_vrm $CYAN$b_dot$RESET Auto-Fit               "(ui_val "$EFFECTIVE_FIT")"  $MUTED--fit$RESET|$b_dot "(param_brief_explanation "fit") \
            "fittarget|$c_vrm $CYAN$b_dot$RESET Fit Target (MiB)       "(ui_val "$EFFECTIVE_FIT_TARGET MiB")"  $MUTED--fit-target$RESET|$b_dot "(param_brief_explanation "fit_target") \
            "fitctx|$c_vrm $CYAN$b_dot$RESET Fit Min Ctx            "(ui_val "$EFFECTIVE_FIT_CTX")"  $MUTED--fit-ctx$RESET|$b_dot "(param_brief_explanation "fit_ctx") \
            "loadmode|$c_vrm $CYAN$b_dot$RESET Load Mode              "(ui_val "$EFFECTIVE_LOAD_MODE")"  $MUTED--load-mode -lm mmap mlock dio$RESET|$b_dot "(param_brief_explanation "load_mode") \
            "repack|$c_vrm $CYAN$b_dot$RESET CPU Weight Repack      "(ui_val "$EFFECTIVE_REPACK")"  $MUTED--no-repack -nr avx$RESET|$b_dot "(param_brief_explanation "repack") \
            "rope|$c_vrm $CYAN$b_dot$RESET RoPE Scaling           "(ui_val "$EFFECTIVE_ROPE_SCALING")"  $MUTED--rope-scaling yarn linear$RESET|$b_dot "(param_brief_explanation "rope_scaling") \
            "batch|$c_prf $YELLOW$b_dot$RESET Batch / Ubatch         "(ui_val "$EFFECTIVE_BATCH/$EFFECTIVE_UBATCH")"  $MUTED--batch -b --ubatch -ub$RESET|$b_dot "(param_brief_explanation "batch_pair") \
            "threads|$c_prf $YELLOW$b_dot$RESET Threads (gen/batch)    "(ui_val "$EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH")"  $MUTED--threads -t -tb$RESET|$b_dot "(param_brief_explanation "threads_pair") \
            "poll|$c_prf $YELLOW$b_dot$RESET CPU Poll               "(ui_val "$EFFECTIVE_POLL")"  $MUTED--poll spin-wait$RESET|$b_dot "(param_brief_explanation "poll") \
            "prio|$c_prf $YELLOW$b_dot$RESET "(t "Prioridad CPU          " "CPU Priority           ")(ui_val "$EFFECTIVE_PRIO")"  $MUTED--prio high realtime$RESET|$b_dot "(param_brief_explanation "prio") \
            "cpustrict|$c_prf $YELLOW$b_dot$RESET CPU Strict Pin         "(ui_val "$EFFECTIVE_CPU_STRICT")"  $MUTED--cpu-strict$RESET|$b_dot "(param_brief_explanation "cpu_strict") \
            "parallel|$c_prf $YELLOW$b_dot$RESET "(t "Slots paralelos        " "Parallel Slots         ")(ui_val "$EFFECTIVE_PARALLEL")"  $MUTED--parallel -np kv-unified$RESET|$b_dot "(param_brief_explanation "parallel") \
            "creuse|$c_prf $YELLOW$b_dot$RESET Cache Reuse            "(ui_val "$EFFECTIVE_CACHE_REUSE tok")"  $MUTED--cache-reuse$RESET|$b_dot "(param_brief_explanation "cache_reuse") \
            "cram|$c_prf $YELLOW$b_dot$RESET Cache RAM              "(ui_val "$EFFECTIVE_CACHE_RAM MiB")"  $MUTED--cache-ram$RESET|$b_dot "(param_brief_explanation "cache_ram") \
            "cshift|$c_prf $YELLOW$b_dot$RESET Context Shift          "(ui_val "$EFFECTIVE_CONTEXT_SHIFT")"  $MUTED--context-shift$RESET|$b_dot "(param_brief_explanation "context_shift") \
            "sps|$c_prf $YELLOW$b_dot$RESET Slot Similarity        "(ui_val "$EFFECTIVE_SLOT_SIMILARITY")"  $MUTED--slot-prompt-similarity -sps$RESET|$b_dot "(param_brief_explanation "slot_similarity") \
            "bksamp|$c_prf $YELLOW$b_dot$RESET Backend Sampling       "(ui_val "$EFFECTIVE_BACKEND_SAMPLING")"  $MUTED--backend-sampling -bs gpu$RESET|$b_dot "(param_brief_explanation "backend_sampling") \
            "think|$c_gen $GREEN$b_dot$RESET "(t "Pensamiento            " "Thinking / Reasoning   ")(ui_val "$EFFECTIVE_THINK")"  $MUTED--think -th reasoning$RESET|$b_dot "(param_brief_explanation "think") \
            "rfmt|$c_gen $GREEN$b_dot$RESET Reasoning Format       "(ui_val "$EFFECTIVE_REASONING_FORMAT")"  $MUTED--reasoning-format deepseek$RESET|$b_dot "(param_brief_explanation "reasoning_format") \
            "preset|$c_gen $GREEN$b_dot$RESET Preset Sampling        "(ui_val "T=$EFFECTIVE_TEMP/P=$EFFECTIVE_TOP_P")"  $MUTED--sampling coding balanced creative$RESET|$b_dot "(param_brief_explanation "sampling_preset") \
            "temp|$c_gen $GREEN$b_dot$RESET Temperature            "(ui_val "$EFFECTIVE_TEMP")"  $MUTED--temp --temperature$RESET|$b_dot "(param_brief_explanation "temp") \
            "topp|$c_gen $GREEN$b_dot$RESET Top-P                  "(ui_val "$EFFECTIVE_TOP_P")"  $MUTED--top-p$RESET|$b_dot "(param_brief_explanation "top_p") \
            "topk|$c_gen $GREEN$b_dot$RESET Top-K                  "(ui_val "$EFFECTIVE_TOP_K")"  $MUTED--top-k$RESET|$b_dot "(param_brief_explanation "top_k") \
            "minp|$c_gen $GREEN$b_dot$RESET Min-P                  "(ui_val "$EFFECTIVE_MIN_P")"  $MUTED--min-p$RESET|$b_dot "(param_brief_explanation "min_p") \
            "reppen|$c_gen $GREEN$b_dot$RESET Repeat Penalty         "(ui_val "$EFFECTIVE_REPEAT_PENALTY")"  $MUTED--repeat-penalty$RESET|$b_dot "(param_brief_explanation "repeat_penalty") \
            "prespen|$c_gen $GREEN$b_dot$RESET Presence Penalty       "(ui_val "$EFFECTIVE_PRESENCE_PENALTY")"  $MUTED--presence-penalty$RESET|$b_dot "(param_brief_explanation "presence_penalty") \
            "freqpen|$c_gen $GREEN$b_dot$RESET Frequency Penalty      "(ui_val "$EFFECTIVE_FREQUENCY_PENALTY")"  $MUTED--frequency-penalty$RESET|$b_dot "(param_brief_explanation "frequency_penalty") \
            "dry|$c_gen $GREEN$b_dot$RESET DRY Multiplier         "(ui_val "$EFFECTIVE_DRY_MULTIPLIER")"  $MUTED--dry-multiplier repetition$RESET|$b_dot "(param_brief_explanation "dry_multiplier") \
            "dynatemp|$c_gen $GREEN$b_dot$RESET Dynamic Temp Range     "(ui_val "$EFFECTIVE_DYNATEMP_RANGE")"  $MUTED--dynatemp-range entropy$RESET|$b_dot "(param_brief_explanation "dynatemp_range") \
            "xtc|$c_gen $GREEN$b_dot$RESET XTC Probability        "(ui_val "$EFFECTIVE_XTC_PROB")"  $MUTED--xtc-probability$RESET|$b_dot "(param_brief_explanation "xtc_prob") \
            "npred|$c_gen $GREEN$b_dot$RESET Max Predict (-n)       "(ui_val "$EFFECTIVE_N_PREDICT")"  $MUTED--n-predict -n$RESET|$b_dot "(param_brief_explanation "n_predict") \
            "jinja|$c_gen $GREEN$b_dot$RESET Jinja Templates        "(ui_val "$EFFECTIVE_JINJA")"  $MUTED--jinja --no-jinja$RESET|$b_dot "(param_brief_explanation "jinja") \
            "chattmpl|$c_gen $GREEN$b_dot$RESET Chat Template          "(ui_val "$tmpl_lbl")"  $MUTED--chat-template$RESET|$b_dot "(param_brief_explanation "chat_template") \
            "backend|$c_srv $BLUE$b_dot$RESET "(t "Backend Docker         " "Docker Backend         ")(ui_val "$EFFECTIVE_BACKEND")"  $MUTED--backend -B rocm vulkan$RESET|$b_dot "(param_brief_explanation "backend") \
            "hipgraphs|$c_srv $BLUE$b_dot$RESET ROCm HIP Graphs        "(ui_val "$EFFECTIVE_HIP_GRAPHS")"  $MUTED--hip-graphs GGML_HIP_GRAPHS$RESET|$b_dot "(param_brief_explanation "hip_graphs") \
            "hipblaslt|$c_srv $BLUE$b_dot$RESET ROCm hipBLASLt         "(ui_val "$EFFECTIVE_HIPBLASLT")"  $MUTED--hipblaslt ROCBLAS_USE_HIPBLASLT$RESET|$b_dot "(param_brief_explanation "hipblaslt") \
            "hsasdma|$c_srv $BLUE$b_dot$RESET ROCm HSA SDMA          "(ui_val "$EFFECTIVE_HSA_SDMA")"  $MUTED--hsa-sdma HSA_ENABLE_SDMA$RESET|$b_dot "(param_brief_explanation "hsa_sdma") \
            "vkhost|$c_srv $BLUE$b_dot$RESET Vulkan Host Mem        "(ui_val "$EFFECTIVE_VK_HOST_MEM")"  $MUTED--vk-host-mem GGML_VK_PREFER_HOST_MEMORY$RESET|$b_dot "(param_brief_explanation "vk_host_mem") \
            "vkcoop|$c_srv $BLUE$b_dot$RESET Vulkan CoopMat         "(ui_val "$EFFECTIVE_VK_COOPMAT")"  $MUTED--vk-coopmat GGML_VK_DISABLE_COOPMAT$RESET|$b_dot "(param_brief_explanation "vk_coopmat") \
            "port|$c_srv $BLUE$b_dot$RESET "(t "Puerto local           " "Local Port             ")(ui_val "$EFFECTIVE_PORT")"  $MUTED--port -p$RESET|$b_dot "(param_brief_explanation "port") \
            "timeout|$c_srv $BLUE$b_dot$RESET Timeout HTTP           "(ui_val "$EFFECTIVE_TIMEOUT s")"  $MUTED--timeout$RESET|$b_dot "(param_brief_explanation "timeout") \
            "idle|$c_srv $BLUE$b_dot$RESET Sleep Idle             "(ui_val "$idle_lbl")"  $MUTED--sleep-idle-seconds$RESET|$b_dot "(param_brief_explanation "sleep_idle") \
            "warmup|$c_srv $BLUE$b_dot$RESET Startup Warmup         "(ui_val "$EFFECTIVE_WARMUP")"  $MUTED--no-warmup cold start$RESET|$b_dot "(param_brief_explanation "warmup") \
            "webui|$c_srv $BLUE$b_dot$RESET Built-in WebUI         "(ui_val "$EFFECTIVE_WEBUI")"  $MUTED--no-webui headless$RESET|$b_dot "(param_brief_explanation "webui") \
            "metrics|$c_srv $BLUE$b_dot$RESET Endpoint /metrics      "(ui_val "$EFFECTIVE_METRICS")"  $MUTED--metrics --no-metrics$RESET|$b_dot "(param_brief_explanation "metrics") \
            "slots|$c_srv $BLUE$b_dot$RESET Endpoint /slots        "(ui_val "$EFFECTIVE_SLOTS")"  $MUTED--slots --no-slots$RESET|$b_dot "(param_brief_explanation "slots") \
            "extra|$c_srv $BLUE$b_dot$RESET Extra CLI Args         "(ui_val "$extra_lbl")"  $MUTED--extra-args$RESET|$b_dot "(param_brief_explanation "extra_args") \
            "lang|$c_srv $BLUE$b_dot$RESET "(t "Idioma / Language      " "Language / Idioma      ")(ui_val "$STARTLLM_LANG")"  $MUTED--lang es en idioma english español$RESET|$b_dot "(param_brief_explanation "lang") \
            "theme|$c_srv $BLUE$b_dot$RESET "(t "Tema visual            " "Visual Theme           ")(ui_val "$STARTLLM_THEME")"  $MUTED--theme toml color palette$RESET|$b_dot "(param_brief_explanation "theme")

        set -l prev_bind "$STARTLLM_QUICK_SEARCH_BIND"
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test "$first_iter" = "true" -a -n "$initial_query"
            set -g STARTLLM_FZF_QUERY "$initial_query"
        else
            set -g STARTLLM_FZF_QUERY ""
        end
        set first_iter false

        run_fzf_menu (t "$b_sec Búsqueda rápida de parámetros — $disp_m" "$b_sec Quick parameter search — $disp_m") (t "$b_sec Buscar ❯ " "$b_sec Search ❯ ") $items
        set -l rc $status
        set -g STARTLLM_FZF_QUERY ""
        set -g STARTLLM_QUICK_SEARCH_BIND "$prev_bind"

        if test $rc -ne 0
            if test "$standalone_mode" = "true"
                return 1
            end
            return 0
        end

        switch "$INTERACTIVE_RESULT"
            case back apply
                return 0
            case open_tune
                run_tune_menu
                return $status
            case '*'
                tune_dispatch_param "$INTERACTIVE_RESULT"
        end
    end
end

function tune_submenu_mtp_tuning
    while true
        resolve_effective_values
        set -l mtp_name (test -n "$EFFECTIVE_MTP"; and echo "$EFFECTIVE_MTP"; or echo (t "sin draft MTP" "no MTP draft"))
        set -l b_dot "$MAGENTA$STARTLLM_BULLET$RESET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l items \
            "back|$MUTED$b_sub "(t "Volver a Modelo / MoE" "Back to Model / MoE")"$RESET|$b_sub "(t "Vuelve al submenú anterior." "Returns to the previous submenu.") \
            "ngld|$b_dot "(t "Capas GPU del MTP (-ngld):       " "MTP GPU Layers (-ngld):          ")(ui_val "$EFFECTIVE_MTP_NGL")"|$STARTLLM_BULLET "(param_brief_explanation "mtp_ngl") \
            "nmax|$b_dot "(t "Tokens máx por paso (n-max):     " "Max Draft Tokens/Step (n-max):   ")(ui_val "$EFFECTIVE_MTP_N_MAX")"|$STARTLLM_BULLET "(param_brief_explanation "mtp_n_max") \
            "nmin|$b_dot "(t "Tokens mín por paso (n-min):     " "Min Draft Tokens/Step (n-min):   ")(ui_val "$EFFECTIVE_MTP_N_MIN")"|$STARTLLM_BULLET "(param_brief_explanation "mtp_n_min") \
            "pmin|$b_dot "(t "Confianza mínima (p-min):        " "Min Confidence (p-min):          ")(ui_val "$EFFECTIVE_MTP_P_MIN")"|$STARTLLM_BULLET "(param_brief_explanation "mtp_p_min")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec Tuning fino del MTP — $mtp_name" "$b_sec MTP Fine-Tuning — $mtp_name") "$b_sec MTP Tuning ❯ " $items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0; or test "$INTERACTIVE_RESULT" = "back"
            return 0
        end
        if test "$INTERACTIVE_RESULT" = "__QUICK_SEARCH__"
            tune_quick_search false ""
            continue
        end
        tune_dispatch_param "$INTERACTIVE_RESULT"
    end
end

function tune_submenu_model_moe
    while true
        resolve_effective_values
        compute_model_recommendations "$EFFECTIVE_MODEL" "$EFFECTIVE_MMPROJ"
        set -l disp_m (model_display_name "$EFFECTIVE_MODEL")
        set -l vis_lbl (test -n "$EFFECTIVE_MMPROJ"; and echo "$EFFECTIVE_MMPROJ"; or echo (t "ninguna" "none"))
        set -l mtp_lbl (test -n "$EFFECTIVE_MTP"; and echo "$EFFECTIVE_MTP (ngld:$EFFECTIVE_MTP_NGL, n:$EFFECTIVE_MTP_N_MAX)"; or echo (t "ninguno" "none")" (spec:$EFFECTIVE_SPEC_TYPE)")
        set -l ngram_lbl "off"
        if string match -q 'ngram-*' -- "$EFFECTIVE_SPEC_TYPE"
            set ngram_lbl "$EFFECTIVE_SPEC_TYPE"
            if test -n "$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
                set ngram_lbl "$ngram_lbl · lcd:$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
            end
            if test -n "$EFFECTIVE_NGRAM_CACHE_STATIC"
                set ngram_lbl "$ngram_lbl · lcs:$EFFECTIVE_NGRAM_CACHE_STATIC"
            end
        end
        set -l moe_lbl "off"
        if test "$EFFECTIVE_CPU_MOE" = "on"
            set moe_lbl (t "cpu-moe (todos en CPU)" "cpu-moe (all on CPU)")
        else if test "$EFFECTIVE_N_CPU_MOE" -gt 0
            set moe_lbl "n-cpu-moe=$EFFECTIVE_N_CPU_MOE"
        end
        set -l ot_lbl (test -n "$EFFECTIVE_OVERRIDE_TENSOR"; and echo "$EFFECTIVE_OVERRIDE_TENSOR"; or echo (t "ninguno" "none"))
        set -l b_dot "$MAGENTA$STARTLLM_BULLET$RESET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l items \
            "back|$MUTED$b_sub "(t "Volver al menú principal" "Back to main menu")"$RESET|$b_sub "(t "Vuelve a la pantalla principal de tune." "Returns to the main tune screen.") \
            "router|$b_dot "(t "Modo Router:       " "Router Mode:       ")(ui_val "$EFFECTIVE_ROUTER")"|$STARTLLM_BULLET "(param_brief_explanation "router_mode") \
            "model|$b_dot "(t "Modelo LLM:        " "LLM Model:         ")(ui_val "$disp_m")" $MUTED""["(format_model_badge "$EFFECTIVE_MODEL")"]$RESET|$STARTLLM_BULLET "(param_brief_explanation "model") \
            "vision|$b_dot "(t "Visión (mmproj):   " "Vision (mmproj):   ")(ui_val "$vis_lbl")" $MUTED(GPU:$EFFECTIVE_MMPROJ_OFFLOAD)$RESET|$STARTLLM_BULLET "(param_brief_explanation "vision") \
            "vtokens|$b_dot Img Max Tokens:    "(ui_val "$EFFECTIVE_IMAGE_MAX_TOKENS")"  $MUTED(rec: $REC_IMAGE_MAX_TOKENS)$RESET|$STARTLLM_BULLET "(param_brief_explanation "image_tokens") \
            "vtokens_min|$b_dot Img Min Tokens:    "(ui_val "$EFFECTIVE_IMAGE_MIN_TOKENS")"|$STARTLLM_BULLET "(param_brief_explanation "image_min_tokens") \
            "mtp|$b_dot MTP / Speculative: "(ui_val "$mtp_lbl")"|$STARTLLM_BULLET "(param_brief_explanation "spec_type") \
            "mtptuning|$b_dot MTP NGL / n-max / p-min: $CYAN""ngld=$EFFECTIVE_MTP_NGL · n=$EFFECTIVE_MTP_N_MIN..$EFFECTIVE_MTP_N_MAX · p-min=$EFFECTIVE_MTP_P_MIN""$RESET|$STARTLLM_BULLET "(t "Submenú de ajuste fino para draft MTP (-ngld, --spec-draft-n-max, --spec-draft-n-min, --spec-draft-p-min). Efecto: balancea VRAM del draft frente a tasa de aceptación y ganancia real de tok/s." "Fine-tuning submenu for MTP draft (-ngld, --spec-draft-n-max, --spec-draft-n-min, --spec-draft-p-min). Effect: balances draft VRAM against acceptance rate and net tok/s speedup.") \
            "ngram|$b_dot N-grams / Cache:   "(ui_val "$ngram_lbl")"|$STARTLLM_BULLET "(param_brief_explanation "ngram_mode") \
            "moe|$b_dot MoE Offload:       "(ui_val "$moe_lbl")"  $MUTED(rec: cpu-moe=$REC_CPU_MOE)$RESET|$STARTLLM_BULLET "(param_brief_explanation "moe_mode") \
            "moecache|$b_dot MoE GPU Cache:     "(ui_val "$EFFECTIVE_MOE_CACHE_MIB MiB")"|$STARTLLM_BULLET "(param_brief_explanation "moe_cache_mib") \
            "ot|$b_dot Override Tensor:   "(ui_val "$ot_lbl")"|$STARTLLM_BULLET "(param_brief_explanation "override_tensor")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec 1. Modelo, Visión y MoE — $disp_m" "$b_sec 1. Model, Vision & MoE — $disp_m") (t "$b_sec Modelo/MoE ❯ " "$b_sec Model/MoE ❯ ") $items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0; or test "$INTERACTIVE_RESULT" = "back"
            return 0
        end
        if test "$INTERACTIVE_RESULT" = "__QUICK_SEARCH__"
            tune_quick_search false ""
            continue
        end
        tune_dispatch_param "$INTERACTIVE_RESULT"
    end
end

function tune_submenu_vram_mem
    while true
        resolve_effective_values
        compute_model_recommendations "$EFFECTIVE_MODEL" "$EFFECTIVE_MMPROJ"
        set -l b_dot "$CYAN$STARTLLM_BULLET$RESET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l items \
            "back|$MUTED$b_sub "(t "Volver al menú principal" "Back to main menu")"$RESET|$b_sub "(t "Vuelve a la pantalla principal de tune." "Returns to the main tune screen.") \
            "ctx|$b_dot "(t "Contexto:          " "Context:           ")(ui_val "$EFFECTIVE_CTX_SIZE")"  $MUTED(rec: $REC_CTX)$RESET|$STARTLLM_BULLET "(param_brief_explanation "ctx") \
            "ngl|$b_dot "(t "Capas GPU:         " "GPU Layers:        ")(ui_val "$EFFECTIVE_NGL")"  $MUTED(rec: $REC_NGL)$RESET|$STARTLLM_BULLET "(param_brief_explanation "ngl") \
            "kv|$b_dot KV Cache (K/V):    "(ui_val "$EFFECTIVE_KV_K / $EFFECTIVE_KV_V")"  $MUTED(rec: $REC_KV_K/$REC_KV_V)$RESET|$STARTLLM_BULLET "(param_brief_explanation "kv_pair") \
            "fa|$b_dot Flash Attention:   "(ui_val "$EFFECTIVE_FLASH_ATTN")"  $MUTED(rec: $REC_FLASH_ATTN)$RESET|$STARTLLM_BULLET "(param_brief_explanation "flash_attn") \
            "swafull|$b_dot SWA Full KV:       "(ui_val "$EFFECTIVE_SWA_FULL")"|$STARTLLM_BULLET "(param_brief_explanation "swa_full") \
            "kvoffload|$b_dot KV GPU Offload:    "(ui_val "$EFFECTIVE_KV_OFFLOAD")"|$STARTLLM_BULLET "(param_brief_explanation "kv_offload") \
            "fit|$b_dot Auto-Fit:          "(ui_val "$EFFECTIVE_FIT")"  $MUTED("(t "margen" "margin")": $EFFECTIVE_FIT_TARGET MiB, min_ctx: $EFFECTIVE_FIT_CTX)$RESET|$STARTLLM_BULLET "(param_brief_explanation "fit") \
            "fittarget|$b_dot Fit Target (MiB):  "(ui_val "$EFFECTIVE_FIT_TARGET")"  $MUTED(rec: $REC_FIT_TARGET)$RESET|$STARTLLM_BULLET "(param_brief_explanation "fit_target") \
            "fitctx|$b_dot Fit Min Ctx:       "(ui_val "$EFFECTIVE_FIT_CTX")"  $MUTED(rec: $REC_FIT_CTX)$RESET|$STARTLLM_BULLET "(param_brief_explanation "fit_ctx") \
            "loadmode|$b_dot Load Mode:         "(ui_val "$EFFECTIVE_LOAD_MODE")"  $MUTED(rec: $REC_LOAD_MODE)$RESET|$STARTLLM_BULLET "(param_brief_explanation "load_mode") \
            "repack|$b_dot Weight Repack:     "(ui_val "$EFFECTIVE_REPACK")"|$STARTLLM_BULLET "(param_brief_explanation "repack") \
            "rope|$b_dot RoPE Scaling:      "(ui_val "$EFFECTIVE_ROPE_SCALING")"|$STARTLLM_BULLET "(param_brief_explanation "rope_scaling")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec 2. VRAM, Contexto y Memoria (~$GPU_VRAM_TOTAL_GB GB VRAM)" "$b_sec 2. VRAM, Context & Memory (~$GPU_VRAM_TOTAL_GB GB VRAM)") "$b_sec VRAM/Mem ❯ " $items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0; or test "$INTERACTIVE_RESULT" = "back"
            return 0
        end
        if test "$INTERACTIVE_RESULT" = "__QUICK_SEARCH__"
            tune_quick_search false ""
            continue
        end
        tune_dispatch_param "$INTERACTIVE_RESULT"
    end
end

function tune_submenu_perf_cache
    while true
        resolve_effective_values
        compute_model_recommendations "$EFFECTIVE_MODEL" "$EFFECTIVE_MMPROJ"
        set -l b_dot "$YELLOW$STARTLLM_BULLET$RESET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l items \
            "back|$MUTED$b_sub "(t "Volver al menú principal" "Back to main menu")"$RESET|$b_sub "(t "Vuelve a la pantalla principal de tune." "Returns to the main tune screen.") \
            "batch|$b_dot Batch / Ubatch:    "(ui_val "$EFFECTIVE_BATCH / $EFFECTIVE_UBATCH")"  $MUTED(rec: $REC_BATCH/$REC_UBATCH)$RESET|$STARTLLM_BULLET "(param_brief_explanation "batch_pair") \
            "threads|$b_dot Threads (gen/bat): "(ui_val "$EFFECTIVE_THREADS / $EFFECTIVE_THREADS_BATCH")"  $MUTED(rec: $REC_THREADS/$REC_THREADS_BATCH)$RESET|$STARTLLM_BULLET "(param_brief_explanation "threads_pair") \
            "poll|$b_dot CPU Poll:          "(ui_val "$EFFECTIVE_POLL")"|$STARTLLM_BULLET "(param_brief_explanation "poll") \
            "prio|$b_dot "(t "Prioridad CPU:     " "CPU Priority:      ")(ui_val "$EFFECTIVE_PRIO")"|$STARTLLM_BULLET "(param_brief_explanation "prio") \
            "cpustrict|$b_dot CPU Strict Pin:    "(ui_val "$EFFECTIVE_CPU_STRICT")"|$STARTLLM_BULLET "(param_brief_explanation "cpu_strict") \
            "parallel|$b_dot "(t "Slots paralelos:   " "Parallel Slots:    ")(ui_val "$EFFECTIVE_PARALLEL")"  $MUTED(rec: $REC_PARALLEL)$RESET|$STARTLLM_BULLET "(param_brief_explanation "parallel") \
            "creuse|$b_dot Cache Reuse:       "(ui_val "$EFFECTIVE_CACHE_REUSE tok")"  $MUTED(rec: $REC_CACHE_REUSE)$RESET|$STARTLLM_BULLET "(param_brief_explanation "cache_reuse") \
            "cram|$b_dot Cache RAM:         "(ui_val "$EFFECTIVE_CACHE_RAM MiB")"|$STARTLLM_BULLET "(param_brief_explanation "cache_ram") \
            "cshift|$b_dot Context Shift:     "(ui_val "$EFFECTIVE_CONTEXT_SHIFT")"|$STARTLLM_BULLET "(param_brief_explanation "context_shift") \
            "sps|$b_dot Slot Similarity:   "(ui_val "$EFFECTIVE_SLOT_SIMILARITY")"|$STARTLLM_BULLET "(param_brief_explanation "slot_similarity") \
            "bksamp|$b_dot Backend Sampling:  "(ui_val "$EFFECTIVE_BACKEND_SAMPLING")"|$STARTLLM_BULLET "(param_brief_explanation "backend_sampling")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec 3. Rendimiento y Prompt Cache" "$b_sec 3. Performance & Prompt Cache") "$b_sec Perf/Cache ❯ " $items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0; or test "$INTERACTIVE_RESULT" = "back"
            return 0
        end
        if test "$INTERACTIVE_RESULT" = "__QUICK_SEARCH__"
            tune_quick_search false ""
            continue
        end
        tune_dispatch_param "$INTERACTIVE_RESULT"
    end
end

function tune_submenu_gen_sampling
    while true
        resolve_effective_values
        set -l tmpl_lbl (test -n "$EFFECTIVE_CHAT_TEMPLATE"; and echo "$EFFECTIVE_CHAT_TEMPLATE"; or echo (t "auto (metadata GGUF)" "auto (GGUF metadata)"))
        set -l b_dot "$GREEN$STARTLLM_BULLET$RESET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l items \
            "back|$MUTED$b_sub "(t "Volver al menú principal" "Back to main menu")"$RESET|$b_sub "(t "Vuelve a la pantalla principal de tune." "Returns to the main tune screen.") \
            "think|$b_dot "(t "Pensamiento:       " "Thinking:          ")(ui_val "$EFFECTIVE_THINK")"|$STARTLLM_BULLET "(param_brief_explanation "think") \
            "rfmt|$b_dot Reasoning Format:  "(ui_val "$EFFECTIVE_REASONING_FORMAT")"|$STARTLLM_BULLET "(param_brief_explanation "reasoning_format") \
            "preset|$b_dot Preset Sampling:   $CYAN""temp=$EFFECTIVE_TEMP · top_p=$EFFECTIVE_TOP_P · top_k=$EFFECTIVE_TOP_K · min_p=$EFFECTIVE_MIN_P""$RESET|$STARTLLM_BULLET "(param_brief_explanation "sampling_preset") \
            "temp|$b_dot Temperature:       "(ui_val "$EFFECTIVE_TEMP")"|$STARTLLM_BULLET "(param_brief_explanation "temp") \
            "topp|$b_dot Top-P:             "(ui_val "$EFFECTIVE_TOP_P")"|$STARTLLM_BULLET "(param_brief_explanation "top_p") \
            "topk|$b_dot Top-K:             "(ui_val "$EFFECTIVE_TOP_K")"|$STARTLLM_BULLET "(param_brief_explanation "top_k") \
            "minp|$b_dot Min-P:             "(ui_val "$EFFECTIVE_MIN_P")"|$STARTLLM_BULLET "(param_brief_explanation "min_p") \
            "reppen|$b_dot Repeat Penalty:    "(ui_val "$EFFECTIVE_REPEAT_PENALTY")"|$STARTLLM_BULLET "(param_brief_explanation "repeat_penalty") \
            "prespen|$b_dot Presence Penalty:  "(ui_val "$EFFECTIVE_PRESENCE_PENALTY")"|$STARTLLM_BULLET "(param_brief_explanation "presence_penalty") \
            "freqpen|$b_dot Frequency Penalty: "(ui_val "$EFFECTIVE_FREQUENCY_PENALTY")"|$STARTLLM_BULLET "(param_brief_explanation "frequency_penalty") \
            "dry|$b_dot DRY Multiplier:    "(ui_val "$EFFECTIVE_DRY_MULTIPLIER")"|$STARTLLM_BULLET "(param_brief_explanation "dry_multiplier") \
            "dynatemp|$b_dot Dynatemp Range:    "(ui_val "$EFFECTIVE_DYNATEMP_RANGE")"|$STARTLLM_BULLET "(param_brief_explanation "dynatemp_range") \
            "xtc|$b_dot XTC Probability:   "(ui_val "$EFFECTIVE_XTC_PROB")"|$STARTLLM_BULLET "(param_brief_explanation "xtc_prob") \
            "npred|$b_dot Max Predict (-n):  "(ui_val "$EFFECTIVE_N_PREDICT")"|$STARTLLM_BULLET "(param_brief_explanation "n_predict") \
            "jinja|$b_dot Jinja Templates:   "(ui_val "$EFFECTIVE_JINJA")"|$STARTLLM_BULLET "(param_brief_explanation "jinja") \
            "chattmpl|$b_dot Chat Template:     "(ui_val "$tmpl_lbl")"|$STARTLLM_BULLET "(param_brief_explanation "chat_template")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec 4. Pensamiento, Sampling y Templates" "$b_sec 4. Reasoning, Sampling & Templates") "$b_sec Sampling/Gen ❯ " $items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0; or test "$INTERACTIVE_RESULT" = "back"
            return 0
        end
        if test "$INTERACTIVE_RESULT" = "__QUICK_SEARCH__"
            tune_quick_search false ""
            continue
        end
        tune_dispatch_param "$INTERACTIVE_RESULT"
    end
end

function tune_submenu_server_idle
    while true
        resolve_effective_values
        set -l idle_lbl (test "$EFFECTIVE_SLEEP_IDLE" = "-1"; and echo "off"; or echo "$EFFECTIVE_SLEEP_IDLE s")
        set -l extra_lbl (test -n "$EFFECTIVE_EXTRA_ARGS"; and echo "$EFFECTIVE_EXTRA_ARGS"; or echo (t "ninguno" "none"))
        set -l b_dot "$BLUE$STARTLLM_BULLET$RESET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l items \
            "back|$MUTED$b_sub "(t "Volver al menú principal" "Back to main menu")"$RESET|$b_sub "(t "Vuelve a la pantalla principal de tune." "Returns to the main tune screen.") \
            "backend|$b_dot "(t "Backend Docker:    " "Docker Backend:    ")(ui_val "$EFFECTIVE_BACKEND")"|$STARTLLM_BULLET "(param_brief_explanation "backend") \
            "hipgraphs|$b_dot ROCm HIP Graphs:   "(ui_val "$EFFECTIVE_HIP_GRAPHS")"|$STARTLLM_BULLET "(param_brief_explanation "hip_graphs") \
            "hipblaslt|$b_dot ROCm hipBLASLt:    "(ui_val "$EFFECTIVE_HIPBLASLT")"|$STARTLLM_BULLET "(param_brief_explanation "hipblaslt") \
            "hsasdma|$b_dot ROCm HSA SDMA:     "(ui_val "$EFFECTIVE_HSA_SDMA")"|$STARTLLM_BULLET "(param_brief_explanation "hsa_sdma") \
            "vkhost|$b_dot Vulkan Host Mem:   "(ui_val "$EFFECTIVE_VK_HOST_MEM")"|$STARTLLM_BULLET "(param_brief_explanation "vk_host_mem") \
            "vkcoop|$b_dot Vulkan CoopMat:    "(ui_val "$EFFECTIVE_VK_COOPMAT")"|$STARTLLM_BULLET "(param_brief_explanation "vk_coopmat") \
            "port|$b_dot "(t "Puerto local:      " "Local Port:        ")(ui_val "$EFFECTIVE_PORT")"|$STARTLLM_BULLET "(param_brief_explanation "port") \
            "timeout|$b_dot Timeout HTTP:      "(ui_val "$EFFECTIVE_TIMEOUT s")"|$STARTLLM_BULLET "(param_brief_explanation "timeout") \
            "idle|$b_dot Sleep Idle:        "(ui_val "$idle_lbl")"|$STARTLLM_BULLET "(param_brief_explanation "sleep_idle") \
            "warmup|$b_dot Startup Warmup:    "(ui_val "$EFFECTIVE_WARMUP")"|$STARTLLM_BULLET "(param_brief_explanation "warmup") \
            "webui|$b_dot Built-in WebUI:    "(ui_val "$EFFECTIVE_WEBUI")"|$STARTLLM_BULLET "(param_brief_explanation "webui") \
            "metrics|$b_dot Endpoint /metrics: "(ui_val "$EFFECTIVE_METRICS")"|$STARTLLM_BULLET "(param_brief_explanation "metrics") \
            "slots|$b_dot Endpoint /slots:   "(ui_val "$EFFECTIVE_SLOTS")"|$STARTLLM_BULLET "(param_brief_explanation "slots") \
            "extra|$b_dot Extra CLI Args:    "(ui_val "$extra_lbl")"|$STARTLLM_BULLET "(param_brief_explanation "extra_args") \
            "lang|$b_dot "(t "Idioma / Language: " "Language / Idioma: ")(ui_val "$STARTLLM_LANG")"|$STARTLLM_BULLET "(param_brief_explanation "lang") \
            "theme|$b_dot "(t "Tema visual:       " "Visual Theme:      ")(ui_val "$STARTLLM_THEME")"|$STARTLLM_BULLET "(param_brief_explanation "theme")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec 5. Servidor, Red e Idle" "$b_sec 5. Server, Network & Idle") (t "$b_sec Servidor ❯ " "$b_sec Server ❯ ") $items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0; or test "$INTERACTIVE_RESULT" = "back"
            return 0
        end
        if test "$INTERACTIVE_RESULT" = "__QUICK_SEARCH__"
            tune_quick_search false ""
            continue
        end
        tune_dispatch_param "$INTERACTIVE_RESULT"
    end
end

function run_tune_menu
    while true
        resolve_effective_values
        compute_model_recommendations "$EFFECTIVE_MODEL" "$EFFECTIVE_MMPROJ"
        set -l disp_m (model_display_name "$EFFECTIVE_MODEL")
        set -l badge_m (format_model_badge "$EFFECTIVE_MODEL")

        set -l moe_short "off"
        if test "$EFFECTIVE_CPU_MOE" = "on"
            set moe_short "cpu-moe"
        else if test "$EFFECTIVE_N_CPU_MOE" -gt 0
            set moe_short "n-cpu-moe=$EFFECTIVE_N_CPU_MOE"
        end
        set -l vis_short (test -n "$EFFECTIVE_MMPROJ"; and echo "on"; or echo "off")
        set -l mtp_short (test -n "$EFFECTIVE_MTP"; and echo "on"; or echo "off")
        set -l idle_short (test "$EFFECTIVE_SLEEP_IDLE" = "-1"; and echo "off"; or echo "$EFFECTIVE_SLEEP_IDLE"s)
        set -l samp_short "auto"
        if test "$EFFECTIVE_TEMP" != "auto" -o "$EFFECTIVE_TOP_P" != "auto" -o "$EFFECTIVE_TOP_K" != "auto" -o "$EFFECTIVE_MIN_P" != "auto"
            set samp_short "T=$EFFECTIVE_TEMP/P=$EFFECTIVE_TOP_P/K=$EFFECTIVE_TOP_K"
        end

        set -l b_dot "$STARTLLM_BULLET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"

        set -l menu_items \
            "apply|$GREEN$BOLD$b_sec "(t "Aplicar y arrancar/recrear contenedor con estos valores" "Apply and start/recreate container with these settings")"$RESET|$b_sec "(t "Aplicar configuración y levantar $CONTAINER_NAME\\n\\n$b_dot Valida shards y estima VRAM (~$GPU_VRAM_TOTAL_GB GB).\\n$b_dot Si cambió algo, recrea el contenedor; si no, lo arranca." "Apply configuration and start $CONTAINER_NAME\\n\\n$b_dot Validates shards and estimates VRAM (~$GPU_VRAM_TOTAL_GB GB).\\n$b_dot Recreates the container if anything changed; otherwise starts it.") \
            "quick_search|$CYAN$BOLD$b_sec "(t "Buscar cualquier parámetro" "Search any parameter")"$RESET $MUTED("(t "búsqueda rápida global · Ctrl+F" "global quick search · Ctrl+F")")$RESET|$b_sec "(t "Búsqueda rápida en las 5 categorías a la vez por nombre o flag CLI." "Quick search across all 5 categories by name or CLI flag.") \
            "prof_save|$BLUE$b_dot "(t "Guardar esta configuración como perfil con nombre" "Save this configuration as a named profile")"$RESET|$b_dot "(t "Guarda todos los parámetros activos en ~/.llama/profiles/<nombre>.toml." "Saves all active settings to ~/.llama/profiles/<name>.toml.") \
            "prof_load|$BLUE$b_dot "(t "Cargar un perfil guardado" "Load a saved profile")"$RESET|$b_dot "(t "Reemplaza los parámetros actuales por un perfil guardado en ~/.llama/profiles/." "Replaces current settings with a saved profile from ~/.llama/profiles/.") \
            "rec|$YELLOW$b_dot "(t "Cargar perfil recomendado para $disp_m" "Load recommended profile for $disp_m")"$RESET $MUTED($REC_TIER_LABEL)$RESET|$b_dot "(t "Perfil auto-ajustado para $disp_m [$badge_m]\\n\\n$b_sub Contexto: $REC_CTX · NGL: $REC_NGL · MoE: $REC_CPU_MOE\\n$b_sub Batch: $REC_BATCH/$REC_UBATCH · KV: $REC_KV_K/$REC_KV_V · Threads: $REC_THREADS/$REC_THREADS_BATCH" "Hardware-tuned profile for $disp_m [$badge_m]\\n\\n$b_sub Context: $REC_CTX · NGL: $REC_NGL · MoE: $REC_CPU_MOE\\n$b_sub Batch: $REC_BATCH/$REC_UBATCH · KV: $REC_KV_K/$REC_KV_V · Threads: $REC_THREADS/$REC_THREADS_BATCH") \
            "speed_guide|$MAGENTA$b_dot "(t "Guía de velocidad: qué acelera escritura (tok/s) y razonamiento" "Speed guide: what boosts decode (tok/s) and reasoning")"$RESET|$b_dot "(t "Parámetros con mayor impacto en tok/s y TTFT\\n\\n$b_sub [Cat 5] ROCm HIP Graphs (+10-25% tok/s) · hipBLASLt (prefill) · --no-hsa-sdma\\n$b_sub [Cat 1] MTP / N-grams (+20-100% tok/s) · -ncmoe N + --moe-cache-mib\\n$b_sub [Cat 2] Flash Attn + KV q8_0/q8_0 + --no-swa-full\\n$b_sub [Cat 3] -t (cores físicos) · --poll 100 · --prio high · --cache-reuse 256\\n$b_sub [Cat 4] --think low / medium / off" "Highest-impact settings for tok/s & TTFT\\n\\n$b_sub [Cat 5] ROCm HIP Graphs (+10-25% tok/s) · hipBLASLt (prefill) · --no-hsa-sdma\\n$b_sub [Cat 1] MTP / N-grams (+20-100% tok/s) · -ncmoe N + --moe-cache-mib\\n$b_sub [Cat 2] Flash Attn + KV q8_0/q8_0 + --no-swa-full\\n$b_sub [Cat 3] -t (physical cores) · --poll 100 · --prio high · --cache-reuse 256\\n$b_sub [Cat 4] --think low / medium / off") \
            "cat_model|$MAGENTA$b_sec$RESET $BOLD"(t "1. Modelo, Visión, MoE, MTP y N-grams" "1. Model, Vision, MoE, MTP & N-grams")"$RESET $MUTED""[$disp_m · vis:$vis_short · moe:$moe_short · mtp:$mtp_short]$RESET|$b_sec 1. "(t "Modelo, Visión, MoE, MTP y N-grams" "Model, Vision, MoE, MTP & N-grams")"\\n\\n$b_sub Model: $EFFECTIVE_MODEL [$badge_m]\\n$b_sub Vision: "(test -n "$EFFECTIVE_MMPROJ"; and echo "$EFFECTIVE_MMPROJ (GPU:$EFFECTIVE_MMPROJ_OFFLOAD)"; or echo (t "solo texto" "text only"))"\\n$b_sub Speculative: "(test -n "$EFFECTIVE_MTP"; and echo "$EFFECTIVE_MTP (ngld:$EFFECTIVE_MTP_NGL, n:$EFFECTIVE_MTP_N_MAX)"; or echo "$EFFECTIVE_SPEC_TYPE")"\\n$b_sub MoE: $moe_short · cache=$EFFECTIVE_MOE_CACHE_MIB MiB" \
            "cat_vram|$CYAN$b_sec$RESET $BOLD"(t "2. VRAM, Contexto y Memoria          " "2. VRAM, Context & Memory            ")"$RESET $MUTED""[ctx:$EFFECTIVE_CTX_SIZE · ngl:$EFFECTIVE_NGL · kv:$EFFECTIVE_KV_K/$EFFECTIVE_KV_V · lm:$EFFECTIVE_LOAD_MODE]$RESET|$b_sec 2. "(t "VRAM, Contexto y Memoria" "VRAM, Context & Memory")"\\n\\n$b_sub Context: $EFFECTIVE_CTX_SIZE (rec: $REC_CTX) · NGL: $EFFECTIVE_NGL\\n$b_sub KV: $EFFECTIVE_KV_K/$EFFECTIVE_KV_V · FA: $EFFECTIVE_FLASH_ATTN · SWA: $EFFECTIVE_SWA_FULL\\n$b_sub Fit: $EFFECTIVE_FIT ($EFFECTIVE_FIT_TARGET MiB, min $EFFECTIVE_FIT_CTX) · Load: $EFFECTIVE_LOAD_MODE" \
            "cat_perf|$YELLOW$b_sec$RESET $BOLD"(t "3. Rendimiento y Prompt Cache        " "3. Performance & Prompt Cache        ")"$RESET $MUTED""[b:$EFFECTIVE_BATCH/$EFFECTIVE_UBATCH · t:$EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH · np:$EFFECTIVE_PARALLEL · reuse:$EFFECTIVE_CACHE_REUSE]$RESET|$b_sec 3. "(t "Rendimiento y Prompt Cache" "Performance & Prompt Cache")"\\n\\n$b_sub Batch/Ubatch: $EFFECTIVE_BATCH/$EFFECTIVE_UBATCH · Threads: $EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH\\n$b_sub Poll: $EFFECTIVE_POLL · Prio: $EFFECTIVE_PRIO · Strict: $EFFECTIVE_CPU_STRICT · Parallel: $EFFECTIVE_PARALLEL\\n$b_sub Cache Reuse: $EFFECTIVE_CACHE_REUSE tok · Cache RAM: $EFFECTIVE_CACHE_RAM MiB" \
            "cat_gen|$GREEN$b_sec$RESET $BOLD"(t "4. Pensamiento, Sampling y Templates " "4. Reasoning, Sampling & Templates   ")"$RESET $MUTED""[think:$EFFECTIVE_THINK · samp:$samp_short · jinja:$EFFECTIVE_JINJA]$RESET|$b_sec 4. "(t "Pensamiento, Sampling y Templates" "Reasoning, Sampling & Templates")"\\n\\n$b_sub Think: $EFFECTIVE_THINK · Sampling: T=$EFFECTIVE_TEMP P=$EFFECTIVE_TOP_P K=$EFFECTIVE_TOP_K minP=$EFFECTIVE_MIN_P\\n$b_sub Jinja: $EFFECTIVE_JINJA · Template: "(test -n "$EFFECTIVE_CHAT_TEMPLATE"; and echo "$EFFECTIVE_CHAT_TEMPLATE"; or echo "auto") \
            "cat_srv|$BLUE$b_sec$RESET $BOLD"(t "5. Servidor, Red e Idle              " "5. Server, Network & Idle            ")"$RESET $MUTED""[bk:$EFFECTIVE_BACKEND · :$EFFECTIVE_PORT · idle:$idle_short · lang:$STARTLLM_LANG]$RESET|$b_sec 5. "(t "Servidor, Red e Idle" "Server, Network & Idle")"\\n\\n$b_sub Backend: $EFFECTIVE_BACKEND · Port: 127.0.0.1:$EFFECTIVE_PORT · Idle: $idle_short\\n$b_sub Endpoints: /metrics=$EFFECTIVE_METRICS · /slots=$EFFECTIVE_SLOTS · Lang: "(lang_display_name "$STARTLLM_LANG") \
            "lang|$CYAN$b_dot "(t "Idioma / Language" "Language / Idioma")": $BOLD"(lang_display_name "$STARTLLM_LANG")"$RESET|$b_dot "(param_brief_explanation "lang") \
            "theme|$MAGENTA$b_dot "(t "Tema visual" "Visual Theme")": $BOLD$STARTLLM_THEME$RESET|$b_dot "(param_brief_explanation "theme") \
            "cancel|$RED$b_sub "(t "Salir sin aplicar" "Exit without applying")"$RESET|$b_sub "(t "Cierra el menú tune sin modificar el contenedor ni guardar cambios." "Closes the tune menu without modifying the container or saving changes.")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec Tuning completo — $disp_m [$badge_m]" "$b_sec Full Tuning — $disp_m [$badge_m]") "$b_sec Tune ❯ " $menu_items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0
            return 1
        end
        switch "$INTERACTIVE_RESULT"
            case apply
                return 0
            case quick_search __QUICK_SEARCH__
                tune_quick_search false ""
            case lang
                select_lang_interactive
            case theme
                select_theme_interactive
            case prof_save
                read -P (t "$STARTLLM_BULLET Nombre del perfil a guardar: " "$STARTLLM_BULLET Profile name to save: ") p_name
                if test $status -eq 0 -a -n "$p_name"
                    read -P (t "$STARTLLM_SUB_BULLET Descripción opcional (Enter para omitir): " "$STARTLLM_SUB_BULLET Optional description (Enter to skip): ") p_desc
                    set -l prev_has_desc "$HAS_PROFILE_DESC"
                    if test -n "$p_desc"
                        set -g HAS_PROFILE_DESC true
                    end
                    save_named_profile "$p_name" "$p_desc"
                    set -g HAS_PROFILE_DESC "$prev_has_desc"
                end
            case prof_load
                if select_profile_interactive (t "$STARTLLM_SECTION_BULLET Cargar perfil en tune" "$STARTLLM_SECTION_BULLET Load profile into tune") (t "$STARTLLM_BULLET Perfil ❯ " "$STARTLLM_BULLET Profile ❯ ")
                    apply_profile_to_requested "$INTERACTIVE_RESULT" true
                    echo "$GREEN$STARTLLM_BULLET "(t "Perfil '$BOLD$INTERACTIVE_RESULT$RESET$GREEN' cargado en tune." "Profile '$BOLD$INTERACTIVE_RESULT$RESET$GREEN' loaded into tune.")"$RESET"
                end
            case rec
                apply_recommended_profile_vars "$EFFECTIVE_MMPROJ"
                echo "$GREEN$STARTLLM_BULLET "(t "Cargados los valores recomendados para $BOLD$disp_m$RESET$GREEN ($REC_TIER_LABEL)." "Loaded recommended settings for $BOLD$disp_m$RESET$GREEN ($REC_TIER_LABEL).")"$RESET"
            case speed_guide
                ui_banner (t "$STARTLLM_SECTION_BULLET Guía rápida de velocidad" "$STARTLLM_SECTION_BULLET Quick Speed Guide") (t "Qué acelera escritura (tok/s) y razonamiento (TTFT)" "What boosts decode (tok/s) and reasoning (TTFT)")
                echo "  $STARTLLM_BULLET $CYAN""[Cat 5]""$RESET --hip-graphs on (+10-25% tok/s ROCm) · --hipblaslt on (prefill) · --no-hsa-sdma (hybrid MoE)"
                echo "  $STARTLLM_BULLET $CYAN""[Cat 1]""$RESET --mtp / --spec-type ngram-mod (+20-100% tok/s) · -ncmoe N + --moe-cache-mib"
                echo "  $STARTLLM_BULLET $CYAN""[Cat 2]""$RESET -fa on -ctk q8_0 -ctv q8_0 --no-swa-full"
                echo "  $STARTLLM_BULLET $CYAN""[Cat 3]""$RESET -t (physical cores) · --poll 100 · --prio high · --cpu-strict · --cache-reuse 256"
                echo "  $STARTLLM_BULLET $CYAN""[Cat 4]""$RESET --think low / medium / off"
                echo ""
                echo "  $STARTLLM_SUB_BULLET "(t "Medí el impacto real con:" "Measure real impact with:")" $BOLD$CYAN""llama-ctl bench""$RESET"
                echo ""
                read -P "$MUTED "(t "Presioná Enter para volver al menú tune..." "Press Enter to return to tune menu...")"$RESET" _pause_sg
            case cat_model
                tune_submenu_model_moe
            case cat_vram
                tune_submenu_vram_mem
            case cat_perf
                tune_submenu_perf_cache
            case cat_gen
                tune_submenu_gen_sampling
            case cat_srv
                tune_submenu_server_idle
            case cancel
                echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se tocó nada." "Cancelled. Nothing changed.")"$RESET"
                return 1
        end
    end
end
