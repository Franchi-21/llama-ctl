# ==============================================================================
# lib/ui/explanations.fish — Bilingual llama.cpp parameter docs (ES / EN)
# Each entry explains what the parameter does (per official llama.cpp docs)
# and its practical consequences (VRAM, RAM, speed, quality, stability).
# ==============================================================================

function param_brief_explanation --argument-names kind
    if is_en
        switch $kind
            case model
                echo "Selects the main GGUF model file (-m / --model) from ~/.llama/models/ (supports subfolders and multi-part shards). Effect: determines base VRAM/RAM footprint, intelligence, and native token speed; larger models/quants improve quality at the cost of higher VRAM/RAM and lower tok/s."
            case vision
                echo "Attaches a multimodal vision projector (--mmproj) and sets GPU placement (--mmproj-offload / --no-mmproj-offload). Effect: enables image understanding; GPU offload speeds up image encoding at extra VRAM cost, while CPU offload saves VRAM with slower image preprocessing."
            case image_tokens
                echo "Caps the maximum visual tokens encoded per image (--image-max-tokens) on dynamic-resolution vision models. Effect: lower values (512/1024) cut context usage, VRAM spikes, and prefill time, while higher values (2048/auto) preserve fine OCR and UI detail."
            case image_min_tokens
                echo "Sets the minimum visual token floor per image (--image-min-tokens) on dynamic-resolution vision models. Effect: raising it prevents downscaling fine text/diagrams at the cost of higher context usage and slower image prefill; 'auto' follows GGUF metadata."
            case spec_type
                echo "Selects the speculative decoding method (--spec-type) and optional MTP draft file (-md / --model-draft). Effect: can boost generation by +20% to +100% tok/s with identical output distribution; MTP uses extra VRAM/RAM for the draft model, while n-grams use only host RAM or disk."
            case mtp_ngl
                echo "Number of layers of the MTP draft model offloaded to GPU (-ngld / --gpu-layers-draft). Effect: 99 keeps the draft in VRAM (~1.5 GB) for fastest speculation; 0 runs it on CPU, freeing VRAM at the cost of slower draft proposals."
            case mtp_n_max
                echo "Maximum draft tokens proposed per speculative step (--spec-draft-n-max). Effect: higher values speed up predictable code/text, but if acceptance drops, wasted verification cycles reduce net tok/s (2-3 is usually optimal)."
            case mtp_n_min
                echo "Minimum draft tokens required before triggering a target-model verification pass (--spec-draft-n-min). Effect: setting 1-2 skips short low-gain streaks to avoid overhead; 0/auto verifies even single-token proposals."
            case mtp_p_min
                echo "Minimum confidence probability to keep drafting tokens (--spec-draft-p-min, 0.0-1.0). Effect: higher values (0.80-0.85) cut rejected drafts and wasted compute; lower values (0.50-0.65) speculate more aggressively on repetitive patterns."
            case ngram_mode
                echo "Draftless n-gram speculative decoding (--spec-type ngram-mod / ngram-simple / ngram-map-k / ngram-map-k4v / ngram-cache) plus optional static/dynamic caches (-lcs / -lcd). Effect: zero extra VRAM and faster tok/s on repetitive code/edits; RAM modes avoid disk I/O while ngram-cache persists patterns on NVMe."
            case moe_mode
                echo "Offloads Mixture-of-Experts FFN weights to host RAM/CPU (--cpu-moe for all layers, --n-cpu-moe N for first N layers) while keeping attention and KV Cache on GPU. Effect: drastically reduces VRAM usage so huge MoE models fit without OOM, trading peak tok/s for RAM bandwidth and CPU load."
            case moe_cache_mib
                echo "Reserves a GPU VRAM LRU cache in MiB (--moe-cache-mib) for hot CPU-offloaded MoE experts. Effect: speeds up decode by avoiding repeated PCIe/RAM transfers for frequent experts, at the cost of less free VRAM for KV Cache."
            case override_tensor
                echo "Routes specific tensor patterns to CPU or GPU via regex (-ot / --override-tensor, e.g. .ffn_.*_exps.=CPU). Effect: gives fine-grained control over VRAM vs RAM placement when standard --n-gpu-layers or --n-cpu-moe is not enough."
            case ctx
                echo "Sets the total prompt + KV Cache context window in tokens (-c / --ctx-size). Effect: larger context lets you hold longer chats, codebases, and reasoning chains, but increases KV Cache VRAM linearly and can slightly slow attention on very long prompts."
            case ngl
                echo "Number of transformer layers offloaded to GPU VRAM (-ngl / --gpu-layers, 99/all = full GPU). Effect: more GPU layers increase tok/s and prefill speed while consuming more VRAM; lowering it frees VRAM and shifts weights to host RAM (slower decode)."
            case kv_pair
                echo "Sets KV Cache quantization types for Keys and Values (-ctk / --cache-type-k, -ctv / --cache-type-v; requires Flash Attention). Effect: q8_0/q8_0 cuts KV VRAM by ~50% vs f16 with near-zero quality loss; q8_0/q4_0 or q4_0/q4_0 saves even more VRAM with slight perplexity trade-off."
            case flash_attn
                echo "Enables Flash Attention kernels (-fa / --flash-attn on / off / auto). Effect: reduces attention memory bandwidth and VRAM footprint, speeds up long-context prefill/decode, and is required for quantized KV Cache; turn 'off' only to troubleshoot model-specific glitches."
            case swa_full
                echo "Controls whether Sliding Window Attention models keep a full-size KV Cache (--swa-full) or only the rolling window (--no-swa-full). Effect: 'off' saves large amounts of VRAM on long contexts (Gemma, Qwen, Mistral); 'on' uses more VRAM but maximizes prompt cache reuse."
            case kv_offload
                echo "Controls whether the KV Cache resides in GPU VRAM (--kv-offload) or host CPU RAM (--no-kv-offload / -nkvo). Effect: 'on' delivers peak speed; 'off' frees significant VRAM so more model layers fit on GPU, at a noticeable drop in decode and prefill speed."
            case fit
                echo "Enables automatic memory fitting at startup (--fit on / off). Effect: 'on' dynamically trims unset context or GPU layers to prevent VRAM OOM crashes; 'off' enforces your exact manual parameters and fails if VRAM is exceeded."
            case fit_target
                echo "Sets the free VRAM safety margin in MiB reserved by Auto-Fit (--fit-target). Effect: higher margins protect desktop compositors, browsers, and monitors from stuttering or OOM, leaving slightly less VRAM for context or GPU layers."
            case fit_ctx
                echo "Sets the minimum context window floor (--fit-ctx) below which Auto-Fit cannot shrink --ctx-size. Effect: protects usable context length on tight VRAM, which may cause Auto-Fit to offload more layers to RAM instead."
            case load_mode
                echo "Controls how GGUF weights are loaded into memory (-lm: mmap, none, mlock, mmap+mlock, dio). Effect: mmap gives fast startup via OS page cache; mlock pins weights in physical RAM to avoid swap stalls (higher RAM pressure); dio bypasses page cache to keep OS RAM clean."
            case repack
                echo "Controls CPU weight repacking for SIMD/AVX2/AVX-512 layouts (--repack vs --no-repack / -nr). Effect: 'on' improves CPU/MoE inference speed; 'off' reduces extra host RAM allocation (especially with mmap) and speeds up cold model loading."
            case rope_scaling
                echo "Sets RoPE positional scaling method (--rope-scaling: auto / none / linear / yarn) for context extension. Effect: 'yarn' or 'linear' allows coherent generation beyond native training length on supported models, but misconfiguring it on unsupported models degrades output quality."
            case batch_pair
                echo "Sets logical batch size (-b / --batch-size) and physical micro-batch size (-ub / --ubatch-size) for prompt processing. Effect: larger values accelerate long-prompt prefill (lower TTFT), while higher -ub increases peak temporary VRAM compute buffers."
            case threads_pair
                echo "Sets CPU thread counts for token generation (-t / --threads) and prompt/batch processing (-tb / --threads-batch). Effect: matching physical cores optimizes CPU/MoE decode speed; oversubscribing beyond physical cores can hurt latency and desktop responsiveness."
            case poll
                echo "Sets CPU thread busy-wait spin percentage before sleeping (--poll 0-100, default 50). Effect: 100 cuts thread wakeup latency for faster CPU/MoE inference at higher CPU power/heat; 0 lets cores sleep on 100% GPU runs to save energy."
            case prio
                echo "Sets process/thread scheduling priority (--prio -1..3, requires SYS_NICE in Docker). Effect: 'high' (2) reduces tok/s jitter and micro-stutters under multitasking; 'realtime' (3) maximizes priority but can make the desktop unresponsive; '-1' favors background smoothness."
            case cpu_strict
                echo "Enables strict CPU core affinity (--cpu-strict 1). Effect: pins worker threads to fixed cores to prevent OS migrations and improve L2/L3 cache hit rates in CPU/MoE workloads; may slightly increase contention if other heavy apps run simultaneously."
            case parallel
                echo "Sets number of concurrent inference slots (-np / --parallel; >1 enables --kv-unified). Effect: allows serving multiple chats/agents simultaneously from one shared KV pool, but divides available context capacity across active slots and slightly increases compute overhead."
            case cache_reuse
                echo "Minimum common prefix length in tokens to reuse KV states via SWA/cache shifting (--cache-reuse, 0 = off). Effect: strongly cuts TTFT and prefill compute in multi-turn chats and coding agents with shared system prompts, with negligible memory overhead."
            case cache_ram
                echo "Caps host RAM in MiB used to store prompt cache checkpoints (--cache-ram, default 8192; 0 = off, -1 = unlimited). Effect: higher values speed up switching between conversations/agents; lowering it frees host RAM for large CPU-offloaded MoE models."
            case context_shift
                echo "Enables automatic sliding-window truncation when context fills (--context-shift vs --no-context-shift). Effect: 'on' keeps long sessions running indefinitely by dropping oldest tokens (risking silent loss of instructions); 'off' returns an explicit error instead."
            case slot_similarity
                echo "Minimum prompt prefix similarity (0.0-1.0) required to route a request to an already-warm slot (-sps / --slot-prompt-similarity). Effect: improves KV cache hit rate and cuts prefill latency when running multiple parallel slots (-np > 1)."
            case backend_sampling
                echo "Runs token sampling directly on the GPU/backend graph (--backend-sampling / -bs) instead of copying full logits to CPU every token. Effect: reduces PCIe traffic and boosts decode tok/s (especially with multi-slot serving); experimental on some samplers/backends."
            case think
                echo "Controls internal reasoning/chain-of-thought budget (--reasoning / --reasoning-budget). Effect: 'off' gives immediate answers and saves context tokens; 'low'/'medium' cap thinking length for predictable latency; 'high' maximizes reasoning depth at higher token/time cost."
            case reasoning_format
                echo "Selects how reasoning tags are parsed in OpenAI API responses (--reasoning-format: auto / deepseek / deepseek-legacy / none). Effect: 'deepseek' cleanly separates thoughts into message.reasoning_content; 'none' leaves raw <think> tags in content for custom clients."
            case sampling_preset
                echo "Applies a curated bundle of default server sampling parameters (temp, top-p, top-k, min-p, penalties). Effect: 'auto' respects client/WebUI settings; presets quickly tune determinism (coding) vs variety (creative) without editing each sampler manually."
            case temp
                echo "Controls randomness of token sampling (--temp). Effect: lower values (0.0-0.3) make output deterministic and accurate for code/JSON; higher values (0.7-1.0+) increase creativity and diversity at higher risk of hallucinations."
            case top_p
                echo "Nucleus sampling cutoff (--top-p): keeps the smallest set of top tokens whose cumulative probability reaches P. Effect: lower values (0.8-0.9) focus output and reduce nonsense; higher values (0.95-1.0) widen vocabulary diversity."
            case top_k
                echo "Limits candidate sampling pool to the K most probable tokens (--top-k, 0 = disabled). Effect: smaller K (20-40) trims low-probability tail tokens to prevent off-topic drift; higher K or 0 lets top-p/min-p decide dynamically."
            case min_p
                echo "Relative probability floor (--min-p) filtering out tokens below min_p * top_token_prob. Effect: adapts dynamically to model confidence—keeps answers sharp when certain and creative when uncertain, curbing hallucinations better than fixed top-k."
            case repeat_penalty
                echo "Penalizes tokens that already appeared in the recent window (--repeat-penalty, 1.0 = disabled). Effect: values ~1.05-1.15 help break repetition loops; setting it too high (>1.2) can degrade code syntax, JSON, or factual wording."
            case presence_penalty
                echo "Applies a flat additive penalty to any token that already appeared (--presence-penalty, 0.0 = disabled). Effect: encourages introducing new topics and vocabulary; too high can cause the model to avoid necessary repeated identifiers in code."
            case frequency_penalty
                echo "Penalizes tokens proportionally to how many times they already appeared (--frequency-penalty, 0.0 = disabled). Effect: reduces repetitive filler words in long prose; keep at 0.0 for code and structured formats."
            case dry_multiplier
                echo "Strength of the DRY (Don't Repeat Yourself) sequence-aware repetition sampler (--dry-multiplier, 0.0 = disabled, typical 0.5-0.8). Effect: stops recurring phrase loops across long contexts without hurting single-word coherence or code syntax."
            case dynatemp_range
                echo "Dynamic temperature deviation span around base --temp (--dynatemp-range, 0.0 = disabled, typical 0.2-0.5). Effect: lowers temperature when token entropy is low (more factual) and raises it when entropy is high (more expressive)."
            case xtc_prob
                echo "Probability of triggering XTC (Exclude Top Choices) sampling (--xtc-probability, 0.0 = disabled, typical 0.1-0.5). Effect: drops overly predictable top tokens to eliminate clichés in creative writing; keep 0.0 for coding and factual precision."
            case n_predict
                echo "Hard limit on maximum tokens generated per completion (-n / --predict, -1 = unlimited). Effect: caps runaway responses and prevents exhausting context/time; -1 lets the model stop naturally on EOS."
            case jinja
                echo "Enables the Jinja2 chat template engine (--jinja vs --no-jinja). Effect: required for tool/function calling, structured outputs, and modern reasoning templates (Qwen, Gemma, Llama); disabling falls back to legacy hardcoded templates."
            case chat_template
                echo "Overrides the GGUF built-in chat template (--chat-template, 'auto' uses model metadata). Effect: fixes formatting on models with missing or broken metadata; choosing the wrong template breaks prompt boundaries and tool calling."
            case router_mode
                echo "Switches between single-model mode and multi-model Router Mode (--models-preset). Effect: 'true' auto-generates router-presets.ini to load/swap models on demand via API/WebUI, adding brief swap latency when switching models."
            case backend
                echo "Selects the Docker GPU image backend (rocm vs vulkan). Effect: 'rocm' uses AMD HIP for highest tok/s and prefill throughput; 'vulkan' is lighter, portable across GPUs, and often more resilient to driver quirks."
            case hip_graphs
                echo "Toggles ROCm HIP Graphs (GGML_HIP_GRAPHS=1 / 0). Effect: 'on' captures and replays GPU decode graphs, cutting CPU launch overhead (+10% to +25% tok/s); turn 'off' if a specific model/driver hits page faults or stalls."
            case hipblaslt
                echo "Toggles ROCm hipBLASLt GEMM library (ROCBLAS_USE_HIPBLASLT=1 / 0). Effect: 'on' uses optimized AMD matrix kernels to accelerate long-prompt prefill; turn 'off' if an older GPU/driver shows regressions or instability."
            case hsa_sdma
                echo "Controls ROCm HSA SDMA copy engines (HSA_ENABLE_SDMA=1 / 0). Effect: setting 'off' (=0) often reduces PCIe transfer latency and improves stability on RDNA2/RDNA3 GPUs during hybrid GPU+RAM offload."
            case vk_host_mem
                echo "Controls Vulkan host-visible memory preference (GGML_VK_PREFER_HOST_MEMORY=1 / 0). Effect: 'on' prioritizes system RAM over dedicated VRAM, helping iGPUs or huge partially offloaded models avoid VRAM OOM at lower memory bandwidth."
            case vk_coopmat
                echo "Controls Vulkan Cooperative Matrix instructions (GGML_VK_DISABLE_COOPMAT=0 / 1). Effect: 'on'/'auto' accelerates matrix multiplication during prefill; 'off' falls back to standard shaders to fix gibberish output or driver crashes."
            case port
                echo "Local TCP port bound on 127.0.0.1 for llama-server (--port, default 8081). Effect: changes the URL used by WebUI, OpenAI API clients, and the TUI monitor without affecting inference performance."
            case timeout
                echo "Server HTTP read/write timeout in seconds (-to / --timeout, default 600). Effect: higher values prevent premature disconnects during very long prompt prefills or deep reasoning chains; lower values fail stuck requests faster."
            case sleep_idle
                echo "Idle auto-unload timer in seconds (--sleep-idle-seconds, -1 = disabled). Effect: automatically unloads weights and KV Cache from VRAM after N idle seconds to free GPU memory, adding a brief reload delay on the next request."
            case warmup
                echo "Runs a dummy inference pass at startup (--warmup vs --no-warmup). Effect: 'on' pre-initializes GPU shaders/kernels so the first user request has low latency; 'off' speeds up cold container startup on large models."
            case webui
                echo "Serves the built-in llama-server browser UI (--webui vs --no-webui). Effect: 'off' runs a minimal headless OpenAI API server with slightly smaller HTTP surface when you only use IDEs or CLI agents."
            case metrics
                echo "Enables the Prometheus telemetry endpoint GET /metrics (--metrics vs --no-metrics). Effect: required for live tok/s and cache charts in llama-ctl monitor; disabling minimizes HTTP overhead."
            case slots
                echo "Enables the slot inspection endpoint GET /slots (--slots vs --no-slots). Effect: lets the monitor and clients inspect active slots and KV cache state; disabling hides internal slot telemetry."
            case extra_args
                echo "Appends raw custom CLI flags directly to llama-server. Effect: unlocks any upstream llama.cpp option not exposed in tune; invalid or conflicting flags can prevent the container from starting."
            case lang
                echo "Switches llama-ctl interface language between Español (es) and English (en), persisted in ~/.llama/llama-ctl.lang. Effect: UI-only setting; does not affect model output or container config."
            case theme
                echo "Switches the visual TOML palette and bullet glyphs for llama-ctl and fzf (~/.llama/themes/). Effect: UI-only setting; does not affect model performance or container config."
        end
        return 0
    end

    switch $kind
        case model
            echo "Selecciona el archivo GGUF principal (-m / --model) desde ~/.llama/models/ (soporta subcarpetas y shards multi-parte). Efecto: define el consumo base de VRAM/RAM, calidad y velocidad; modelos o cuants más grandes mejoran calidad a costa de más VRAM/RAM y menos tok/s."
        case vision
            echo "Adjunta un proyector multimodal de visión (--mmproj) y define si corre en GPU o CPU (--mmproj-offload / --no-mmproj-offload). Efecto: habilita lectura de imágenes; en GPU procesa imágenes rápido pero ocupa VRAM extra, en CPU ahorra VRAM con preprocesado más lento."
        case image_tokens
            echo "Fija el tope máximo de tokens visuales por imagen (--image-max-tokens) en modelos de visión con resolución dinámica. Efecto: valores bajos (512/1024) reducen uso de contexto, picos de VRAM y tiempo de prefill; valores altos (2048/auto) preservan OCR y detalle fino."
        case image_min_tokens
            echo "Fija el piso mínimo de tokens visuales por imagen (--image-min-tokens) en modelos de visión con resolución dinámica. Efecto: subirlo evita pérdida de detalle en texto chico o capturas a costa de más contexto y prefill más lento; 'auto' usa la metadata GGUF."
        case spec_type
            echo "Define la estrategia de speculative decoding (--spec-type) y el archivo draft MTP opcional (-md / --model-draft). Efecto: puede acelerar la generación entre +20% y +100% tok/s sin cambiar la distribución de salida; MTP consume VRAM/RAM extra y n-grams solo RAM o disco."
        case mtp_ngl
            echo "Cantidad de capas del modelo draft MTP cargadas en GPU (-ngld / --gpu-layers-draft). Efecto: 99 mantiene el draft en VRAM (~1.5 GB) para máxima aceleración; 0 lo corre en CPU liberando VRAM a cambio de propuestas más lentas."
        case mtp_n_max
            echo "Cantidad máxima de tokens borrador propuestos por paso especulativo (--spec-draft-n-max). Efecto: valores altos aceleran código o texto predecible, pero si baja la tasa de aceptación los ciclos de verificación desperdiciados bajan el tok/s neto (2-3 suele ser óptimo)."
        case mtp_n_min
            echo "Mínimo de tokens borrador requeridos para disparar una verificación en el modelo principal (--spec-draft-n-min). Efecto: fijarlo en 1-2 evita overhead verificando rachas demasiado cortas; 0/auto verifica incluso propuestas de 1 token."
        case mtp_p_min
            echo "Probabilidad mínima de confianza para seguir proponiendo tokens borrador (--spec-draft-p-min, 0.0-1.0). Efecto: valores altos (0.80-0.85) reducen rechazos y cómputo desperdiciado; valores bajos (0.50-0.65) especulan más agresivamente en texto repetitivo."
        case ngram_mode
            echo "Speculative decoding por n-grams sin modelo draft (--spec-type ngram-mod / ngram-simple / ngram-map-k / ngram-map-k4v / ngram-cache) y cachés estático/dinámico opcionales (-lcs / -lcd). Efecto: cero VRAM extra y más tok/s en código o ediciones repetitivas; los modos en RAM evitan disco y ngram-cache persiste en NVMe."
        case moe_mode
            echo "Descarga los pesos FFN de expertos MoE a RAM/CPU (--cpu-moe todas las capas, --n-cpu-moe N las primeras N capas) dejando atención y KV Cache en GPU. Efecto: reduce drásticamente el consumo de VRAM para que entren modelos MoE enormes sin OOM, a cambio de depender del ancho de banda de RAM y CPU."
        case moe_cache_mib
            echo "Reserva una caché LRU en VRAM en MiB (--moe-cache-mib) para mantener calientes los expertos MoE más usados en GPU. Efecto: acelera el decode evitando transferencias repetidas por PCIe/RAM, a costa de restar VRAM libre para el KV Cache."
        case override_tensor
            echo "Enruta tensores específicos a CPU o GPU mediante regex (-ot / --override-tensor, ej: .ffn_.*_exps.=CPU). Efecto: permite control quirúrgico de qué tensores van a VRAM vs RAM cuando --n-gpu-layers o --n-cpu-moe no alcanzan."
        case ctx
            echo "Define el tamaño total de la ventana de contexto y KV Cache en tokens (-c / --ctx-size). Efecto: mayor contexto permite chats, repos y razonamientos más largos, pero aumenta el consumo de VRAM del KV Cache de forma lineal y puede frenar ligeramente la atención."
        case ngl
            echo "Cantidad de capas transformer descargadas a la VRAM de la GPU (-ngl / --gpu-layers, 99/all = todas). Efecto: más capas en GPU suben tok/s y velocidad de prefill consumiendo más VRAM; bajarlo libera VRAM y mueve pesos a RAM del sistema (generación más lenta)."
        case kv_pair
            echo "Formato de cuantización del KV Cache para Keys y Values (-ctk / --cache-type-k, -ctv / --cache-type-v; requiere Flash Attention). Efecto: q8_0/q8_0 recorta ~50% de VRAM frente a f16 con pérdida casi nula; q8_0/q4_0 o q4_0/q4_0 ahorran aún más VRAM con leve impacto en perplejidad."
        case flash_attn
            echo "Activa los kernels de Flash Attention (-fa / --flash-attn on / off / auto). Efecto: reduce el uso de ancho de banda y VRAM en atención, acelera contextos largos y habilita KV Cache cuantizado; apagalo solo si un modelo puntual presenta glitches."
        case swa_full
            echo "Controla si los modelos Sliding Window Attention guardan KV Cache completo (--swa-full) o solo la ventana deslizante (--no-swa-full). Efecto: 'off' ahorra muchísima VRAM en contextos largos (Gemma, Qwen, Mistral); 'on' consume más VRAM pero maximiza el reuso de prompt cache."
        case kv_offload
            echo "Define si el KV Cache vive en VRAM de GPU (--kv-offload) o en RAM del host (--no-kv-offload / -nkvo). Efecto: 'on' da máxima velocidad; 'off' libera mucha VRAM para meter más capas del modelo en GPU, a costa de una caída notable en tok/s y prefill."
        case fit
            echo "Activa el ajuste automático de memoria al arrancar (--fit on / off). Efecto: 'on' recorta dinámicamente contexto o capas GPU no fijadas para evitar crashes por OOM de VRAM; 'off' respeta tus valores exactos y falla si excedés la VRAM disponible."
        case fit_target
            echo "Fija el margen de VRAM libre en MiB reservado por Auto-Fit (--fit-target). Efecto: un margen mayor protege el escritorio, navegador y monitores contra tirones u OOM, dejando un poco menos de VRAM para contexto o capas GPU."
        case fit_ctx
            echo "Fija el piso mínimo de contexto (--fit-ctx) por debajo del cual Auto-Fit no puede achicar --ctx-size. Efecto: garantiza una ventana mínima usable con VRAM justa, lo que puede llevar a Auto-Fit a bajar más capas del modelo a RAM."
        case load_mode
            echo "Controla cómo se cargan los pesos GGUF en memoria (-lm: mmap, none, mlock, mmap+mlock, dio). Efecto: mmap acelera el arranque usando la page cache; mlock fija pesos en RAM física sin swap (más presión de RAM); dio saltea la page cache para no ensuciar la RAM del SO."
        case repack
            echo "Controla el reempaquetado de pesos en CPU para AVX2/AVX-512 (--repack vs --no-repack / -nr). Efecto: 'on' mejora la velocidad en capas CPU/MoE; 'off' ahorra RAM extra del host (especialmente con mmap) y acelera la carga inicial del modelo."
        case rope_scaling
            echo "Define el método de escalado posicional RoPE (--rope-scaling: auto / none / linear / yarn) para extender contexto. Efecto: 'yarn' o 'linear' extienden la coherencia más allá del contexto nativo en modelos compatibles; mal configurado degrada la calidad del texto."
        case batch_pair
            echo "Define el lote lógico (-b / --batch-size) y micro-lote físico (-ub / --ubatch-size) del procesado de prompts. Efecto: valores altos aceleran el prefill de prompts largos (menor TTFT), mientras que un -ub más alto incrementa el pico temporal de VRAM."
        case threads_pair
            echo "Cantidad de hilos CPU para generación token a token (-t / --threads) y prefill por lotes (-tb / --threads-batch). Efecto: ajustarlo a los núcleos físicos maximiza velocidad en CPU/MoE; exceder los núcleos físicos suele empeorar la latencia y trabar el escritorio."
        case poll
            echo "Porcentaje de espera activa (busy-wait) de hilos CPU antes de dormir (--poll 0-100, default 50). Efecto: 100 elimina latencia de despertar threads en CPU/MoE a costa de más consumo y calor; 0 deja dormir la CPU en corridas 100% GPU para ahorrar energía."
        case prio
            echo "Prioridad de planificación del proceso/hilos (--prio -1..3, requiere SYS_NICE en Docker). Efecto: 'high' (2) reduce micro-tirones en tok/s al hacer multitasking; 'realtime' (3) da prioridad máxima pero puede trabar el escritorio; '-1' prioriza el sistema."
        case cpu_strict
            echo "Activa afinidad estricta de hilos CPU (--cpu-strict 1). Efecto: fija cada thread a un núcleo concreto evitando migraciones del scheduler y mejorando la caché L2/L3 en CPU/MoE; puede aumentar contención si corrés otras cargas pesadas a la vez."
        case parallel
            echo "Cantidad de slots concurrentes (-np / --parallel; >1 activa --kv-unified). Efecto: permite atender varios chats o agentes en paralelo compartiendo el pool de KV Cache, pero reparte la capacidad de contexto entre slots y suma algo de overhead."
        case cache_reuse
            echo "Longitud mínima de prefijo común en tokens para reutilizar estados KV (--cache-reuse, 0 = off). Efecto: recorta drásticamente el TTFT y el prefill en chats largos y agentes con system prompts repetidos, con costo mínimo de memoria."
        case cache_ram
            echo "Tope de RAM del sistema en MiB para checkpoints del prompt cache (--cache-ram, default 8192; 0 = off, -1 = sin límite). Efecto: valores altos aceleran cambiar entre conversaciones/agentes; bajarlo libera RAM física para modelos MoE grandes en CPU."
        case context_shift
            echo "Habilita el recorte deslizante automático cuando se llena el contexto (--context-shift vs --no-context-shift). Efecto: 'on' permite seguir indefinidamente descartando tokens viejos (riesgo de olvidar instrucciones); 'off' devuelve error explícito al llegar al límite."
        case slot_similarity
            echo "Similitud mínima de prefijo (0.0-1.0) para enrutar un request a un slot caliente (-sps / --slot-prompt-similarity). Efecto: aumenta el acierto de KV Cache y baja la latencia de prefill cuando usás varios slots paralelos (-np > 1)."
        case backend_sampling
            echo "Ejecuta el muestreo de tokens directo en el grafo de la GPU (--backend-sampling / -bs) en vez de copiar logits a CPU en cada token. Efecto: reduce tráfico PCIe y mejora tok/s (sobre todo con varios slots); experimental según sampler/backend."
        case think
            echo "Controla el presupuesto de razonamiento interno / chain-of-thought (--reasoning / --reasoning-budget). Efecto: 'off' responde directo y ahorra tokens de contexto; 'low'/'medium' acotan la latencia; 'high' maximiza profundidad a costa de más tiempo y tokens."
        case reasoning_format
            echo "Define cómo se parsean los bloques de pensamiento en respuestas OpenAI (--reasoning-format: auto / deepseek / deepseek-legacy / none). Efecto: 'deepseek' separa el pensamiento en message.reasoning_content; 'none' deja las etiquetas <think> crudas en content."
        case sampling_preset
            echo "Aplica un combo curado de parámetros de sampling por defecto (temp, top-p, top-k, min-p, penalizaciones). Efecto: 'auto' respeta al cliente/WebUI; los presets ajustan precisión (coding) o variedad (creative) sin tocar cada parámetro a mano."
        case temp
            echo "Controla la aleatoriedad del muestreo (--temp). Efecto: valores bajos (0.0-0.3) vuelven la salida determinista y precisa para código/JSON; valores altos (0.7-1.0+) suman creatividad a costa de mayor riesgo de alucinaciones."
        case top_p
            echo "Corte de Nucleus Sampling (--top-p): conserva el conjunto mínimo de tokens cuya probabilidad acumulada alcanza P. Efecto: valores bajos (0.8-0.9) enfocan la respuesta y reducen ruido; valores altos (0.95-1.0) amplían el vocabulario."
        case top_k
            echo "Limita los candidatos de muestreo a los K tokens más probables (--top-k, 0 = desactivado). Efecto: un K bajo (20-40) recorta la cola de baja probabilidad evitando desvíos; K alto o 0 delega el filtrado a top-p/min-p."
        case min_p
            echo "Umbral relativo de probabilidad (--min-p) que descarta tokens por debajo de min_p * prob_máxima. Efecto: se adapta a la confianza del modelo—mantiene precisión cuando está seguro y variedad cuando duda, frenando alucinaciones mejor que top-k fijo."
        case repeat_penalty
            echo "Penaliza tokens que ya aparecieron en la ventana reciente (--repeat-penalty, 1.0 = desactivado). Efecto: valores de ~1.05-1.15 cortan bucles repetitivos; subirlo demasiado (>1.2) puede romper sintaxis de código, JSON o términos técnicos."
        case presence_penalty
            echo "Aplica una penalización fija a cualquier token que ya haya aparecido (--presence-penalty, 0.0 = desactivado). Efecto: fomenta nuevos temas y vocabulario; valores altos pueden hacer que evite nombres de variables repetidos en código."
        case frequency_penalty
            echo "Penaliza tokens en proporción a cuántas veces ya aparecieron (--frequency-penalty, 0.0 = desactivado). Efecto: reduce muletillas en textos largos; conviene dejarlo en 0.0 para código y salidas estructuradas."
        case dry_multiplier
            echo "Intensidad del sampler DRY — Don't Repeat Yourself (--dry-multiplier, 0.0 = off, típico 0.5-0.8). Efecto: penaliza secuencias repetidas en contextos largos cortando bucles de frases sin degradar la coherencia ni la sintaxis."
        case dynatemp_range
            echo "Rango de variación dinámica alrededor de --temp según entropía (--dynatemp-range, 0.0 = off, típico 0.2-0.5). Efecto: baja la temperatura cuando el modelo está seguro (más preciso) y la sube cuando hay varias opciones válidas (más expresivo)."
        case xtc_prob
            echo "Probabilidad de activar XTC — Exclude Top Choices (--xtc-probability, 0.0 = off, típico 0.1-0.5). Efecto: descarta temporalmente los tokens más previsibles para eliminar clichés en narrativa; dejalo en 0.0 para código y tareas factuales."
        case n_predict
            echo "Tope duro de tokens generados por respuesta (-n / --predict, -1 = sin límite). Efecto: frena respuestas interminables y protege el consumo de contexto y tiempo; -1 deja que el modelo corte naturalmente con EOS."
        case jinja
            echo "Activa el motor de templates Jinja2 (--jinja vs --no-jinja). Efecto: indispensable para tool/function calling, salidas estructuradas y templates modernos con thinking (Qwen, Gemma, Llama); desactivarlo usa el parser clásico heredado."
        case chat_template
            echo "Sobrescribe el chat template embebido en el GGUF (--chat-template, 'auto' usa la metadata). Efecto: corrige modelos con metadata rota o faltante; elegir un template incorrecto arruina los delimitadores de turno y el tool calling."
        case router_mode
            echo "Alterna entre modo modelo único y Router multi-modelo (--models-preset). Efecto: 'true' genera router-presets.ini para cargar e intercambiar modelos bajo demanda desde la API/WebUI, sumando una breve pausa al cambiar de modelo."
        case backend
            echo "Elige el backend GPU de la imagen Docker (rocm vs vulkan). Efecto: 'rocm' usa HIP en GPUs AMD para máximo tok/s y prefill; 'vulkan' es más liviano, portable y suele tolerar mejor variaciones de drivers."
        case hip_graphs
            echo "Activa o desactiva ROCm HIP Graphs (GGML_HIP_GRAPHS=1 / 0). Efecto: 'on' captura y reproduce grafos de kernels en GPU bajando overhead de CPU (+10% a +25% tok/s); apagalo si un modelo o driver puntual sufre cuelgues o page faults."
        case hipblaslt
            echo "Activa o desactiva la librería GEMM hipBLASLt en ROCm (ROCBLAS_USE_HIPBLASLT=1 / 0). Efecto: 'on' usa kernels matriciales optimizados en AMD que aceleran el prefill de prompts largos; apagalo si hay regresiones en tu GPU/driver."
        case hsa_sdma
            echo "Controla los motores de copia SDMA en ROCm (HSA_ENABLE_SDMA=1 / 0). Efecto: ponerlo en 'off' (=0) suele bajar la latencia PCIe y mejorar la estabilidad en GPUs RDNA2/RDNA3 con offload híbrido GPU+RAM."
        case vk_host_mem
            echo "Prioriza memoria visible del host en Vulkan (GGML_VK_PREFER_HOST_MEMORY=1 / 0). Efecto: 'on' asigna buffers en RAM del sistema antes que VRAM dedicada, evitando OOM en iGPUs o modelos grandes con offload parcial a costa de menor ancho de banda."
        case vk_coopmat
            echo "Controla instrucciones Cooperative Matrix en Vulkan (GGML_VK_DISABLE_COOPMAT=0 / 1). Efecto: 'on'/'auto' acelera multiplicaciones matriciales en prefill; 'off' fuerza shaders estándar como fallback ante texto corrupto o crashes de driver."
        case port
            echo "Puerto TCP local en 127.0.0.1 para llama-server (--port, default 8081). Efecto: cambia la URL de la WebUI, la API OpenAI y el monitor TUI sin impacto en el rendimiento de inferencia."
        case timeout
            echo "Timeout de lectura/escritura HTTP del servidor en segundos (-to / --timeout, default 600). Efecto: valores altos evitan cortes en prefills muy largos o razonamientos profundos; valores bajos liberan antes requests colgados."
        case sleep_idle
            echo "Temporizador de descarga por inactividad en segundos (--sleep-idle-seconds, -1 = desactivado). Efecto: libera automáticamente VRAM descargando pesos y KV Cache tras N segundos sin uso, sumando una breve recarga en el próximo request."
        case warmup
            echo "Ejecuta una pasada de calentamiento al iniciar (--warmup vs --no-warmup). Efecto: 'on' pre-inicializa shaders/kernels GPU para que el primer request sea rápido; 'off' acelera el arranque en frío en modelos grandes."
        case webui
            echo "Sirve la interfaz web integrada de llama-server (--webui vs --no-webui). Efecto: 'off' deja un servidor headless solo con API OpenAI y menor superficie HTTP si trabajás únicamente desde IDEs o agentes."
        case metrics
            echo "Habilita el endpoint Prometheus GET /metrics (--metrics vs --no-metrics). Efecto: necesario para los gráficos en vivo de tok/s y caché en llama-ctl monitor; desactivarlo reduce al mínimo la superficie HTTP."
        case slots
            echo "Habilita el endpoint de inspección GET /slots (--slots vs --no-slots). Efecto: permite monitorear slots activos y estado del KV Cache; desactivarlo oculta la telemetría interna de slots."
        case extra_args
            echo "Agrega flags CLI crudos directo al comando de llama-server. Efecto: habilita cualquier parámetro nuevo de llama.cpp fuera del menú tune; un flag inválido o en conflicto puede impedir que arranque el contenedor."
        case lang
            echo "Cambia el idioma de la interfaz de llama-ctl entre Español (es) e English (en), guardado en ~/.llama/llama-ctl.lang. Efecto: solo afecta al CLI; no modifica el modelo ni el contenedor."
        case theme
            echo "Cambia la paleta TOML y los puntitos/viñetas visuales de llama-ctl y fzf (~/.llama/themes/). Efecto: solo afecta a la interfaz; no modifica el rendimiento ni el contenedor."
    end
end
