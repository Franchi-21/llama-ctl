set COMPOSE_FILE "$SCRIPT_DIR/docker-compose.yml"
set OVERRIDE_FILE "$SCRIPT_DIR/docker-compose.override.yml"
set ROUTER_PRESET_FILE "$SCRIPT_DIR/router-presets.ini"
set STATE_FILE "$SCRIPT_DIR/.last_state.toml"
set CONTAINER_NAME "IA-Local"
set LEGACY_CONTAINER_NAME "gemma-4-12b-vulkan"

set LLAMA_BASE_DIR "$HOME/.llama"
if set -q LLAMA_DIR; and test -n "$LLAMA_DIR"
    set LLAMA_BASE_DIR (string replace -r '^~' "$HOME" -- "$LLAMA_DIR")
else if test -f "$SCRIPT_DIR/.env"
    set -l env_ldir (string match -r '^LLAMA_DIR=(.*)$' < "$SCRIPT_DIR/.env" | tail -n 1 | string trim -c ' "\'')
    if test -n "$env_ldir"
        set LLAMA_BASE_DIR (string replace -r '^~' "$HOME" -- "$env_ldir")
    end
end
set LLAMA_BASE_DIR (string replace -r '/+$' '' -- "$LLAMA_BASE_DIR")

set MODEL_DIR "$LLAMA_BASE_DIR/models"
if set -q MODELS_DIR; and test -n "$MODELS_DIR"
    set MODEL_DIR (string replace -r '^~' "$HOME" -- "$MODELS_DIR")
else if test -f "$SCRIPT_DIR/.env"
    set -l env_mdir (string match -r '^MODELS_DIR=(.*)$' < "$SCRIPT_DIR/.env" | tail -n 1 | string trim -c ' "\'')
    if test -n "$env_mdir"
        set MODEL_DIR (string replace -r '^~' "$HOME" -- "$env_mdir")
    end
end
set VISION_DIR "$MODEL_DIR/vision_models"
set MTP_DIR "$MODEL_DIR/mtps"
set PROFILES_DIR "$LLAMA_BASE_DIR/profiles"
set NGRAM_CACHE_DIR "$LLAMA_BASE_DIR/ngram-cache"
if test -f "$SCRIPT_DIR/.env"
    set -l env_ndir (string match -r '^NGRAM_CACHE_DIR=(.*)$' < "$SCRIPT_DIR/.env" | tail -n 1 | string trim -c ' "\'')
    if test -n "$env_ndir"
        set NGRAM_CACHE_DIR (string replace -r '^~' "$HOME" -- "$env_ndir")
    end
end
set DEFAULT_MODEL_FILE "Qwen3.5-4B-Q6_K.gguf"
set DEFAULT_MMPROJ_FILE ""
set DEFAULT_MMPROJ_OFFLOAD "on"
set DEFAULT_MTP_FILE ""
set DEFAULT_SPEC_TYPE "none"
set DEFAULT_MTP_NGL 99
set DEFAULT_MTP_N_MAX 2
set DEFAULT_MTP_N_MIN "auto"
set DEFAULT_MTP_P_MIN "auto"
set DEFAULT_NGRAM_N "auto"
set DEFAULT_NGRAM_M "auto"
set DEFAULT_NGRAM_MIN_HITS "auto"
set DEFAULT_NGRAM_CACHE_STATIC ""
set DEFAULT_NGRAM_CACHE_DYNAMIC ""
set DEFAULT_BACKEND "rocm"
set DEFAULT_ROUTER_MODE "false"
set DEFAULT_PORT 8081

set DEFAULT_CTX_SIZE 131072
set DEFAULT_NGL 99
set DEFAULT_THINK "off"
set DEFAULT_REASONING_FORMAT "auto"
set DEFAULT_CPU_MOE "off"
set DEFAULT_N_CPU_MOE 0
set DEFAULT_MOE_CACHE_MIB 0
set DEFAULT_OVERRIDE_TENSOR ""
set DEFAULT_BATCH_SIZE 2048
set DEFAULT_UBATCH_SIZE 512
set DEFAULT_THREADS 6
set DEFAULT_THREADS_BATCH 8
set DEFAULT_POLL "auto"
set DEFAULT_PRIO "auto"
set DEFAULT_CPU_STRICT "off"
set DEFAULT_PARALLEL 1
set DEFAULT_KV_K "q8_0"
set DEFAULT_KV_V "q8_0"
set DEFAULT_FLASH_ATTN "on"
set DEFAULT_SWA_FULL "auto"
set DEFAULT_KV_OFFLOAD "on"
set DEFAULT_FIT "on"
set DEFAULT_FIT_TARGET 1024
set DEFAULT_FIT_CTX 4096
set DEFAULT_LOAD_MODE "auto"
set DEFAULT_REPACK "on"
set DEFAULT_ROPE_SCALING "auto"
set DEFAULT_CACHE_REUSE 256
set DEFAULT_CACHE_RAM 8192
set DEFAULT_CONTEXT_SHIFT "off"
set DEFAULT_SLOT_SIMILARITY "auto"
set DEFAULT_TEMP "auto"
set DEFAULT_TOP_P "auto"
set DEFAULT_TOP_K "auto"
set DEFAULT_MIN_P "auto"
set DEFAULT_REPEAT_PENALTY "auto"
set DEFAULT_PRESENCE_PENALTY "auto"
set DEFAULT_FREQUENCY_PENALTY "auto"
set DEFAULT_DRY_MULTIPLIER "auto"
set DEFAULT_XTC_PROB "auto"
set DEFAULT_DYNATEMP_RANGE "auto"
set DEFAULT_BACKEND_SAMPLING "auto"
set DEFAULT_WARMUP "on"
set DEFAULT_WEBUI "on"
set DEFAULT_N_PREDICT -1
set DEFAULT_JINJA "on"
set DEFAULT_CHAT_TEMPLATE ""
set DEFAULT_IMAGE_MAX_TOKENS "auto"
set DEFAULT_IMAGE_MIN_TOKENS "auto"
set DEFAULT_TIMEOUT 600
set DEFAULT_SLEEP_IDLE -1
set DEFAULT_METRICS "on"
set DEFAULT_SLOTS "on"
set DEFAULT_EXTRA_ARGS ""
set DEFAULT_CORS_ORIGINS "localhost"
set DEFAULT_HSA_OVERRIDE_GFX_VERSION "10.3.0"
set DEFAULT_HIP_GRAPHS "auto"
set DEFAULT_HIPBLASLT "auto"
set DEFAULT_HSA_SDMA "auto"
set DEFAULT_VK_HOST_MEM "auto"
set DEFAULT_VK_COOPMAT "auto"

function detect_gpu_vram_gb
    if set -q GPU_VRAM_GB; and string match -qr '^[0-9]+(\.[0-9]+)?$' -- "$GPU_VRAM_GB"
        echo "$GPU_VRAM_GB"
        return 0
    end
    for f in /sys/class/drm/card*/device/mem_info_vram_total
        if test -r "$f"
            set -l bytes (string trim -- (cat "$f" 2>/dev/null))
            if string match -qr '^[0-9]+$' -- "$bytes"; and test "$bytes" -gt 1073741824
                math -s 1 "$bytes / 1073741824"
                return 0
            end
        end
    end
    if command -q nvidia-smi
        set -l mib (nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | head -n 1 | string trim)
        if string match -qr '^[0-9]+$' -- "$mib"; and test "$mib" -gt 0
            math -s 1 "$mib / 1024"
            return 0
        end
    end
    echo "12.0"
end
set GPU_VRAM_TOTAL_GB (detect_gpu_vram_gb)

set DOCKER_CMD docker
set DOCKER_NEEDS_SUDO false

set ENV_CTX_SIZE ""
if set -q CTX_SIZE; and test -n "$CTX_SIZE"
    set ENV_CTX_SIZE "$CTX_SIZE"
end
set ENV_NGL ""
if set -q N_GPU_LAYERS; and test -n "$N_GPU_LAYERS"
    set ENV_NGL "$N_GPU_LAYERS"
else if set -q NGL; and test -n "$NGL"
    set ENV_NGL "$NGL"
end
set ENV_THINK ""
if set -q THINK_MODE
    set ENV_THINK "$THINK_MODE"
else if set -q THINK
    set ENV_THINK "$THINK"
end
set ENV_BACKEND ""
if set -q BACKEND; and test -n "$BACKEND"
    set ENV_BACKEND "$BACKEND"
end

set LAST_MODEL_FILE ""
set LAST_MMPROJ_FILE ""
set LAST_MMPROJ_OFFLOAD ""
set LAST_MTP_FILE ""
set LAST_SPEC_TYPE ""
set LAST_MTP_NGL ""
set LAST_MTP_N_MAX ""
set LAST_MTP_N_MIN ""
set LAST_MTP_P_MIN ""
set LAST_NGRAM_N ""
set LAST_NGRAM_M ""
set LAST_NGRAM_MIN_HITS ""
set LAST_NGRAM_CACHE_STATIC ""
set LAST_NGRAM_CACHE_DYNAMIC ""
set LAST_CTX_SIZE ""
set LAST_NGL ""
set LAST_THINK ""
set LAST_REASONING_FORMAT ""
set LAST_CPU_MOE ""
set LAST_N_CPU_MOE ""
set LAST_MOE_CACHE_MIB ""
set LAST_OVERRIDE_TENSOR ""
set LAST_BACKEND ""
set LAST_ROUTER_MODE ""
set LAST_BATCH ""
set LAST_UBATCH ""
set LAST_THREADS ""
set LAST_THREADS_BATCH ""
set LAST_POLL ""
set LAST_PRIO ""
set LAST_CPU_STRICT ""
set LAST_PARALLEL ""
set LAST_KV_K ""
set LAST_KV_V ""
set LAST_FLASH_ATTN ""
set LAST_SWA_FULL ""
set LAST_KV_OFFLOAD ""
set LAST_FIT ""
set LAST_FIT_TARGET ""
set LAST_FIT_CTX ""
set LAST_LOAD_MODE ""
set LAST_REPACK ""
set LAST_ROPE_SCALING ""
set LAST_CACHE_REUSE ""
set LAST_CACHE_RAM ""
set LAST_CONTEXT_SHIFT ""
set LAST_SLOT_SIMILARITY ""
set LAST_TEMP ""
set LAST_TOP_P ""
set LAST_TOP_K ""
set LAST_MIN_P ""
set LAST_REPEAT_PENALTY ""
set LAST_PRESENCE_PENALTY ""
set LAST_FREQUENCY_PENALTY ""
set LAST_DRY_MULTIPLIER ""
set LAST_XTC_PROB ""
set LAST_DYNATEMP_RANGE ""
set LAST_BACKEND_SAMPLING ""
set LAST_WARMUP ""
set LAST_WEBUI ""
set LAST_N_PREDICT ""
set LAST_JINJA ""
set LAST_CHAT_TEMPLATE ""
set LAST_IMAGE_MAX_TOKENS ""
set LAST_IMAGE_MIN_TOKENS ""
set LAST_PORT ""
set LAST_TIMEOUT ""
set LAST_SLEEP_IDLE ""
set LAST_METRICS ""
set LAST_SLOTS ""
set LAST_EXTRA_ARGS ""
set LAST_HIP_GRAPHS ""
set LAST_HIPBLASLT ""
set LAST_HSA_SDMA ""
set LAST_VK_HOST_MEM ""
set LAST_VK_COOPMAT ""

set EFFECTIVE_MODEL ""
set EFFECTIVE_MMPROJ ""
set EFFECTIVE_MMPROJ_OFFLOAD ""
set EFFECTIVE_MTP ""
set EFFECTIVE_SPEC_TYPE ""
set EFFECTIVE_MTP_NGL ""
set EFFECTIVE_MTP_N_MAX ""
set EFFECTIVE_MTP_N_MIN ""
set EFFECTIVE_MTP_P_MIN ""
set EFFECTIVE_NGRAM_N ""
set EFFECTIVE_NGRAM_M ""
set EFFECTIVE_NGRAM_MIN_HITS ""
set EFFECTIVE_NGRAM_CACHE_STATIC ""
set EFFECTIVE_NGRAM_CACHE_DYNAMIC ""
set EFFECTIVE_CTX_SIZE ""
set EFFECTIVE_NGL ""
set EFFECTIVE_THINK ""
set EFFECTIVE_REASONING_FORMAT ""
set EFFECTIVE_CPU_MOE ""
set EFFECTIVE_N_CPU_MOE ""
set EFFECTIVE_MOE_CACHE_MIB ""
set EFFECTIVE_OVERRIDE_TENSOR ""
set EFFECTIVE_BACKEND ""
set EFFECTIVE_ROUTER ""
set EFFECTIVE_BATCH ""
set EFFECTIVE_UBATCH ""
set EFFECTIVE_THREADS ""
set EFFECTIVE_THREADS_BATCH ""
set EFFECTIVE_POLL ""
set EFFECTIVE_PRIO ""
set EFFECTIVE_CPU_STRICT ""
set EFFECTIVE_PARALLEL ""
set EFFECTIVE_KV_K ""
set EFFECTIVE_KV_V ""
set EFFECTIVE_FLASH_ATTN ""
set EFFECTIVE_SWA_FULL ""
set EFFECTIVE_KV_OFFLOAD ""
set EFFECTIVE_FIT ""
set EFFECTIVE_FIT_TARGET ""
set EFFECTIVE_FIT_CTX ""
set EFFECTIVE_LOAD_MODE ""
set EFFECTIVE_REPACK ""
set EFFECTIVE_ROPE_SCALING ""
set EFFECTIVE_CACHE_REUSE ""
set EFFECTIVE_CACHE_RAM ""
set EFFECTIVE_CONTEXT_SHIFT ""
set EFFECTIVE_SLOT_SIMILARITY ""
set EFFECTIVE_TEMP ""
set EFFECTIVE_TOP_P ""
set EFFECTIVE_TOP_K ""
set EFFECTIVE_MIN_P ""
set EFFECTIVE_REPEAT_PENALTY ""
set EFFECTIVE_PRESENCE_PENALTY ""
set EFFECTIVE_FREQUENCY_PENALTY ""
set EFFECTIVE_DRY_MULTIPLIER ""
set EFFECTIVE_XTC_PROB ""
set EFFECTIVE_DYNATEMP_RANGE ""
set EFFECTIVE_BACKEND_SAMPLING ""
set EFFECTIVE_WARMUP ""
set EFFECTIVE_WEBUI ""
set EFFECTIVE_N_PREDICT ""
set EFFECTIVE_JINJA ""
set EFFECTIVE_CHAT_TEMPLATE ""
set EFFECTIVE_IMAGE_MAX_TOKENS ""
set EFFECTIVE_IMAGE_MIN_TOKENS ""
set EFFECTIVE_PORT ""
set EFFECTIVE_TIMEOUT ""
set EFFECTIVE_SLEEP_IDLE ""
set EFFECTIVE_METRICS ""
set EFFECTIVE_SLOTS ""
set EFFECTIVE_EXTRA_ARGS ""
set EFFECTIVE_HIP_GRAPHS ""
set EFFECTIVE_HIPBLASLT ""
set EFFECTIVE_HSA_SDMA ""
set EFFECTIVE_VK_HOST_MEM ""
set EFFECTIVE_VK_COOPMAT ""

set REC_CTX 32768
set REC_NGL 99
set REC_CPU_MOE "off"
set REC_N_CPU_MOE 0
set REC_MOE_CACHE_MIB 0
set REC_BATCH 2048
set REC_UBATCH 512
set REC_KV_K "q8_0"
set REC_KV_V "q8_0"
set REC_FLASH_ATTN "on"
set REC_THREADS 6
set REC_THREADS_BATCH 8
set REC_PARALLEL 1
set REC_FIT "on"
set REC_FIT_TARGET 1024
set REC_FIT_CTX 4096
set REC_LOAD_MODE "auto"
set REC_CACHE_REUSE 256
set REC_MMPROJ_OFFLOAD "on"
set REC_IMAGE_MAX_TOKENS "auto"
set REC_MTP_NGL 99
set REC_MTP_N_MAX 2
set REC_TIER_LABEL ""

set CONTAINER_CTX ""
set CONTAINER_NGL ""
set CONTAINER_MODEL ""
set CONTAINER_MMPROJ ""
set CONTAINER_MMPROJ_OFFLOAD ""
set CONTAINER_MTP ""
set CONTAINER_SPEC_TYPE ""
set CONTAINER_MTP_NGL ""
set CONTAINER_MTP_N_MAX ""
set CONTAINER_MTP_N_MIN ""
set CONTAINER_MTP_P_MIN ""
set CONTAINER_NGRAM_N ""
set CONTAINER_NGRAM_M ""
set CONTAINER_NGRAM_MIN_HITS ""
set CONTAINER_NGRAM_CACHE_STATIC ""
set CONTAINER_NGRAM_CACHE_DYNAMIC ""
set CONTAINER_THINK ""
set CONTAINER_REASONING_FORMAT ""
set CONTAINER_CPU_MOE ""
set CONTAINER_N_CPU_MOE ""
set CONTAINER_MOE_CACHE_MIB ""
set CONTAINER_OVERRIDE_TENSOR ""
set CONTAINER_BACKEND ""
set CONTAINER_ROUTER ""
set CONTAINER_BATCH ""
set CONTAINER_UBATCH ""
set CONTAINER_THREADS ""
set CONTAINER_THREADS_BATCH ""
set CONTAINER_POLL ""
set CONTAINER_PRIO ""
set CONTAINER_CPU_STRICT ""
set CONTAINER_PARALLEL ""
set CONTAINER_KV_K ""
set CONTAINER_KV_V ""
set CONTAINER_FLASH_ATTN ""
set CONTAINER_SWA_FULL ""
set CONTAINER_KV_OFFLOAD ""
set CONTAINER_FIT ""
set CONTAINER_FIT_TARGET ""
set CONTAINER_FIT_CTX ""
set CONTAINER_LOAD_MODE ""
set CONTAINER_REPACK ""
set CONTAINER_ROPE_SCALING ""
set CONTAINER_CACHE_REUSE ""
set CONTAINER_CACHE_RAM ""
set CONTAINER_CONTEXT_SHIFT ""
set CONTAINER_SLOT_SIMILARITY ""
set CONTAINER_TEMP ""
set CONTAINER_TOP_P ""
set CONTAINER_TOP_K ""
set CONTAINER_MIN_P ""
set CONTAINER_REPEAT_PENALTY ""
set CONTAINER_PRESENCE_PENALTY ""
set CONTAINER_FREQUENCY_PENALTY ""
set CONTAINER_DRY_MULTIPLIER ""
set CONTAINER_XTC_PROB ""
set CONTAINER_DYNATEMP_RANGE ""
set CONTAINER_BACKEND_SAMPLING ""
set CONTAINER_WARMUP ""
set CONTAINER_WEBUI ""
set CONTAINER_N_PREDICT ""
set CONTAINER_JINJA ""
set CONTAINER_CHAT_TEMPLATE ""
set CONTAINER_IMAGE_MAX_TOKENS ""
set CONTAINER_IMAGE_MIN_TOKENS ""
set CONTAINER_TIMEOUT ""
set CONTAINER_PORT ""
set CONTAINER_SLEEP_IDLE ""
set CONTAINER_METRICS ""
set CONTAINER_SLOTS ""
set CONTAINER_EXTRA_ARGS ""
set CONTAINER_HIP_GRAPHS ""
set CONTAINER_HIPBLASLT ""
set CONTAINER_HSA_SDMA ""
set CONTAINER_VK_HOST_MEM ""
set CONTAINER_VK_COOPMAT ""
set CONTAINER_NEEDS_UPGRADE false
set INTERACTIVE_RESULT ""

set BOLD (set_color --bold)
set GREEN (set_color green)
set YELLOW (set_color yellow)
set RED (set_color red)
set CYAN (set_color cyan)
set BLUE (set_color blue)
set MAGENTA (set_color magenta)
set WHITE (set_color white)
set MUTED (set_color brblack)
set DIM (set_color --dim)
set RESET (set_color normal)

function env_or_default --argument-names var_name default_val
    if set -q $var_name; and test -n "$$var_name"
        echo "$$var_name"
    else
        echo "$default_val"
    end
end

function run_docker
    if test "$DOCKER_NEEDS_SUDO" = "true"
        sudo docker $argv
    else
        docker $argv
    end
end

function run_docker_non_interactive
    if docker info >/dev/null 2>&1
        docker $argv
    else
        sudo -n docker $argv
    end
end

function ensure_sudo
    if docker info >/dev/null 2>&1
        set -g DOCKER_NEEDS_SUDO false
        return 0
    end
    set -g DOCKER_NEEDS_SUDO true
    echo "$CYAN$STARTLLM_BULLET$RESET "(t "Se necesita $BOLD sudo $RESET para manejar Docker. Ingresá tu contraseña:" "$BOLD sudo $RESET is required to manage Docker. Enter your password:")
    sudo -v
    if test $status -ne 0
        echo "$RED$STARTLLM_BULLET "(t "No se pudo validar sudo. Cortamos." "Could not validate sudo. Aborting.")"$RESET"
        return 1
    end
    return 0
end

function ensure_prereqs
    if not test -f "$COMPOSE_FILE"
        echo "$RED$STARTLLM_BULLET "(t "No encontré $COMPOSE_FILE." "Could not find $COMPOSE_FILE.")"$RESET"
        return 1
    end
    if not test -d "$MODEL_DIR"
        echo "$RED$STARTLLM_BULLET "(t "No existe el directorio de modelos $MODEL_DIR." "Models directory $MODEL_DIR does not exist.")"$RESET"
        return 1
    end
    mkdir -p "$NGRAM_CACHE_DIR" >/dev/null 2>&1
    if not command -q docker
        echo "$RED$STARTLLM_BULLET "(t "Falta docker en el PATH." "docker not found in PATH.")"$RESET"
        return 1
    end
    if test "$EFFECTIVE_ROUTER" != "true"
        if test -z "$EFFECTIVE_MODEL"
            echo "$RED$STARTLLM_BULLET "(t "No hay ningún modelo seleccionado." "No model selected.")"$RESET"
            return 1
        end
        validate_model_files "$EFFECTIVE_MODEL"; or return 1
        if test -n "$EFFECTIVE_MMPROJ"; and not test -f "$VISION_DIR/$EFFECTIVE_MMPROJ"
            echo "$RED$STARTLLM_BULLET "(t "No encontré el modelo de visión '$EFFECTIVE_MMPROJ' en $VISION_DIR." "Vision projector '$EFFECTIVE_MMPROJ' not found in $VISION_DIR.")"$RESET"
            return 1
        end
        if test -n "$EFFECTIVE_MTP"; and not test -f "$MTP_DIR/$EFFECTIVE_MTP"
            echo "$RED$STARTLLM_BULLET "(t "No encontré el archivo MTP '$EFFECTIVE_MTP' en $MTP_DIR." "MTP file '$EFFECTIVE_MTP' not found in $MTP_DIR.")"$RESET"
            return 1
        end
        if test -n "$EFFECTIVE_NGRAM_CACHE_STATIC"; and not test -f "$NGRAM_CACHE_DIR/$EFFECTIVE_NGRAM_CACHE_STATIC"
            echo "$RED$STARTLLM_BULLET "(t "No encontré el caché n-gram estático '$EFFECTIVE_NGRAM_CACHE_STATIC' en $NGRAM_CACHE_DIR." "Static n-gram cache '$EFFECTIVE_NGRAM_CACHE_STATIC' not found in $NGRAM_CACHE_DIR.")"$RESET"
            return 1
        end
    end
    return 0
end

function load_state_from_file --argument-names target_file
    for k in \
        LAST_MODEL_FILE LAST_MMPROJ_FILE LAST_MMPROJ_OFFLOAD LAST_MTP_FILE LAST_SPEC_TYPE LAST_MTP_NGL LAST_MTP_N_MAX LAST_MTP_N_MIN LAST_MTP_P_MIN \
        LAST_NGRAM_N LAST_NGRAM_M LAST_NGRAM_MIN_HITS LAST_NGRAM_CACHE_STATIC LAST_NGRAM_CACHE_DYNAMIC \
        LAST_CTX_SIZE LAST_NGL LAST_THINK LAST_REASONING_FORMAT \
        LAST_CPU_MOE LAST_N_CPU_MOE LAST_MOE_CACHE_MIB LAST_OVERRIDE_TENSOR \
        LAST_BACKEND LAST_ROUTER_MODE LAST_BATCH LAST_UBATCH LAST_THREADS LAST_THREADS_BATCH LAST_POLL LAST_PRIO LAST_CPU_STRICT \
        LAST_PARALLEL LAST_KV_K LAST_KV_V LAST_FLASH_ATTN LAST_SWA_FULL LAST_KV_OFFLOAD LAST_FIT LAST_FIT_TARGET LAST_FIT_CTX \
        LAST_LOAD_MODE LAST_REPACK LAST_ROPE_SCALING LAST_CACHE_REUSE LAST_CACHE_RAM LAST_CONTEXT_SHIFT LAST_SLOT_SIMILARITY \
        LAST_TEMP LAST_TOP_P LAST_TOP_K LAST_MIN_P LAST_REPEAT_PENALTY LAST_PRESENCE_PENALTY LAST_FREQUENCY_PENALTY LAST_DRY_MULTIPLIER LAST_XTC_PROB LAST_DYNATEMP_RANGE LAST_BACKEND_SAMPLING LAST_WARMUP LAST_WEBUI \
        LAST_N_PREDICT LAST_JINJA LAST_CHAT_TEMPLATE LAST_IMAGE_MAX_TOKENS LAST_IMAGE_MIN_TOKENS LAST_PORT LAST_TIMEOUT \
        LAST_SLEEP_IDLE LAST_METRICS LAST_SLOTS LAST_EXTRA_ARGS \
        LAST_HIP_GRAPHS LAST_HIPBLASLT LAST_HSA_SDMA LAST_VK_HOST_MEM LAST_VK_COOPMAT
        set -g $k ""
    end

    if not test -f "$target_file"
        return 0
    end
    for line in (python3 "$SCRIPT_DIR/lib/state_toml.py" --read "$target_file" 2>/dev/null)
        set -l kv (string split -m 1 '=' -- "$line")
        if test (count $kv) -eq 2
            set -l key $kv[1]
            set -l val $kv[2]
            if string match -qr '^LAST_(MODEL_FILE|MMPROJ_FILE|MMPROJ_OFFLOAD|MTP_FILE|SPEC_TYPE|MTP_NGL|MTP_N_MAX|MTP_N_MIN|MTP_P_MIN|NGRAM_N|NGRAM_M|NGRAM_MIN_HITS|NGRAM_CACHE_STATIC|NGRAM_CACHE_DYNAMIC|CTX_SIZE|NGL|THINK|REASONING_FORMAT|CPU_MOE|N_CPU_MOE|MOE_CACHE_MIB|OVERRIDE_TENSOR|BACKEND|ROUTER_MODE|BATCH|UBATCH|THREADS|THREADS_BATCH|POLL|PRIO|CPU_STRICT|PARALLEL|KV_K|KV_V|FLASH_ATTN|SWA_FULL|KV_OFFLOAD|FIT|FIT_TARGET|FIT_CTX|LOAD_MODE|REPACK|ROPE_SCALING|CACHE_REUSE|CACHE_RAM|CONTEXT_SHIFT|SLOT_SIMILARITY|TEMP|TOP_P|TOP_K|MIN_P|REPEAT_PENALTY|PRESENCE_PENALTY|FREQUENCY_PENALTY|DRY_MULTIPLIER|XTC_PROB|DYNATEMP_RANGE|BACKEND_SAMPLING|WARMUP|WEBUI|N_PREDICT|JINJA|CHAT_TEMPLATE|IMAGE_MAX_TOKENS|IMAGE_MIN_TOKENS|PORT|TIMEOUT|SLEEP_IDLE|METRICS|SLOTS|EXTRA_ARGS|HIP_GRAPHS|HIPBLASLT|HSA_SDMA|VK_HOST_MEM|VK_COOPMAT)$' -- "$key"
                set -g $key "$val"
            end
        end
    end
end

function load_last_state
    load_state_from_file "$STATE_FILE"
end

function emit_state_kv
    printf "LAST_MODEL_FILE=%s\n" "$EFFECTIVE_MODEL"
        printf "LAST_MMPROJ_FILE=%s\n" "$EFFECTIVE_MMPROJ"
        printf "LAST_MMPROJ_OFFLOAD=%s\n" "$EFFECTIVE_MMPROJ_OFFLOAD"
        printf "LAST_MTP_FILE=%s\n" "$EFFECTIVE_MTP"
        printf "LAST_SPEC_TYPE=%s\n" "$EFFECTIVE_SPEC_TYPE"
        printf "LAST_MTP_NGL=%s\n" "$EFFECTIVE_MTP_NGL"
        printf "LAST_MTP_N_MAX=%s\n" "$EFFECTIVE_MTP_N_MAX"
        printf "LAST_MTP_N_MIN=%s\n" "$EFFECTIVE_MTP_N_MIN"
        printf "LAST_MTP_P_MIN=%s\n" "$EFFECTIVE_MTP_P_MIN"
        printf "LAST_NGRAM_N=%s\n" "$EFFECTIVE_NGRAM_N"
        printf "LAST_NGRAM_M=%s\n" "$EFFECTIVE_NGRAM_M"
        printf "LAST_NGRAM_MIN_HITS=%s\n" "$EFFECTIVE_NGRAM_MIN_HITS"
        printf "LAST_NGRAM_CACHE_STATIC=%s\n" "$EFFECTIVE_NGRAM_CACHE_STATIC"
        printf "LAST_NGRAM_CACHE_DYNAMIC=%s\n" "$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
        printf "LAST_CTX_SIZE=%s\n" "$EFFECTIVE_CTX_SIZE"
        printf "LAST_NGL=%s\n" "$EFFECTIVE_NGL"
        printf "LAST_THINK=%s\n" "$EFFECTIVE_THINK"
        printf "LAST_REASONING_FORMAT=%s\n" "$EFFECTIVE_REASONING_FORMAT"
        printf "LAST_CPU_MOE=%s\n" "$EFFECTIVE_CPU_MOE"
        printf "LAST_N_CPU_MOE=%s\n" "$EFFECTIVE_N_CPU_MOE"
        printf "LAST_MOE_CACHE_MIB=%s\n" "$EFFECTIVE_MOE_CACHE_MIB"
        printf "LAST_OVERRIDE_TENSOR=%s\n" "$EFFECTIVE_OVERRIDE_TENSOR"
        printf "LAST_BACKEND=%s\n" "$EFFECTIVE_BACKEND"
        printf "LAST_ROUTER_MODE=%s\n" "$EFFECTIVE_ROUTER"
        printf "LAST_BATCH=%s\n" "$EFFECTIVE_BATCH"
        printf "LAST_UBATCH=%s\n" "$EFFECTIVE_UBATCH"
        printf "LAST_THREADS=%s\n" "$EFFECTIVE_THREADS"
        printf "LAST_THREADS_BATCH=%s\n" "$EFFECTIVE_THREADS_BATCH"
        printf "LAST_POLL=%s\n" "$EFFECTIVE_POLL"
        printf "LAST_PRIO=%s\n" "$EFFECTIVE_PRIO"
        printf "LAST_CPU_STRICT=%s\n" "$EFFECTIVE_CPU_STRICT"
        printf "LAST_PARALLEL=%s\n" "$EFFECTIVE_PARALLEL"
        printf "LAST_KV_K=%s\n" "$EFFECTIVE_KV_K"
        printf "LAST_KV_V=%s\n" "$EFFECTIVE_KV_V"
        printf "LAST_FLASH_ATTN=%s\n" "$EFFECTIVE_FLASH_ATTN"
        printf "LAST_SWA_FULL=%s\n" "$EFFECTIVE_SWA_FULL"
        printf "LAST_KV_OFFLOAD=%s\n" "$EFFECTIVE_KV_OFFLOAD"
        printf "LAST_FIT=%s\n" "$EFFECTIVE_FIT"
        printf "LAST_FIT_TARGET=%s\n" "$EFFECTIVE_FIT_TARGET"
        printf "LAST_FIT_CTX=%s\n" "$EFFECTIVE_FIT_CTX"
        printf "LAST_LOAD_MODE=%s\n" "$EFFECTIVE_LOAD_MODE"
        printf "LAST_REPACK=%s\n" "$EFFECTIVE_REPACK"
        printf "LAST_ROPE_SCALING=%s\n" "$EFFECTIVE_ROPE_SCALING"
        printf "LAST_CACHE_REUSE=%s\n" "$EFFECTIVE_CACHE_REUSE"
        printf "LAST_CACHE_RAM=%s\n" "$EFFECTIVE_CACHE_RAM"
        printf "LAST_CONTEXT_SHIFT=%s\n" "$EFFECTIVE_CONTEXT_SHIFT"
        printf "LAST_SLOT_SIMILARITY=%s\n" "$EFFECTIVE_SLOT_SIMILARITY"
        printf "LAST_TEMP=%s\n" "$EFFECTIVE_TEMP"
        printf "LAST_TOP_P=%s\n" "$EFFECTIVE_TOP_P"
        printf "LAST_TOP_K=%s\n" "$EFFECTIVE_TOP_K"
        printf "LAST_MIN_P=%s\n" "$EFFECTIVE_MIN_P"
        printf "LAST_REPEAT_PENALTY=%s\n" "$EFFECTIVE_REPEAT_PENALTY"
        printf "LAST_PRESENCE_PENALTY=%s\n" "$EFFECTIVE_PRESENCE_PENALTY"
        printf "LAST_FREQUENCY_PENALTY=%s\n" "$EFFECTIVE_FREQUENCY_PENALTY"
        printf "LAST_DRY_MULTIPLIER=%s\n" "$EFFECTIVE_DRY_MULTIPLIER"
        printf "LAST_XTC_PROB=%s\n" "$EFFECTIVE_XTC_PROB"
        printf "LAST_DYNATEMP_RANGE=%s\n" "$EFFECTIVE_DYNATEMP_RANGE"
        printf "LAST_BACKEND_SAMPLING=%s\n" "$EFFECTIVE_BACKEND_SAMPLING"
        printf "LAST_WARMUP=%s\n" "$EFFECTIVE_WARMUP"
        printf "LAST_WEBUI=%s\n" "$EFFECTIVE_WEBUI"
        printf "LAST_N_PREDICT=%s\n" "$EFFECTIVE_N_PREDICT"
        printf "LAST_JINJA=%s\n" "$EFFECTIVE_JINJA"
        printf "LAST_CHAT_TEMPLATE=%s\n" "$EFFECTIVE_CHAT_TEMPLATE"
        printf "LAST_IMAGE_MAX_TOKENS=%s\n" "$EFFECTIVE_IMAGE_MAX_TOKENS"
        printf "LAST_IMAGE_MIN_TOKENS=%s\n" "$EFFECTIVE_IMAGE_MIN_TOKENS"
        printf "LAST_PORT=%s\n" "$EFFECTIVE_PORT"
        printf "LAST_TIMEOUT=%s\n" "$EFFECTIVE_TIMEOUT"
        printf "LAST_SLEEP_IDLE=%s\n" "$EFFECTIVE_SLEEP_IDLE"
        printf "LAST_METRICS=%s\n" "$EFFECTIVE_METRICS"
        printf "LAST_SLOTS=%s\n" "$EFFECTIVE_SLOTS"
        printf "LAST_EXTRA_ARGS=%s\n" "$EFFECTIVE_EXTRA_ARGS"
        printf "LAST_HIP_GRAPHS=%s\n" "$EFFECTIVE_HIP_GRAPHS"
        printf "LAST_HIPBLASLT=%s\n" "$EFFECTIVE_HIPBLASLT"
        printf "LAST_HSA_SDMA=%s\n" "$EFFECTIVE_HSA_SDMA"
        printf "LAST_VK_HOST_MEM=%s\n" "$EFFECTIVE_VK_HOST_MEM"
    printf "LAST_VK_COOPMAT=%s\n" "$EFFECTIVE_VK_COOPMAT"
end

function save_last_state
    emit_state_kv | python3 "$SCRIPT_DIR/lib/state_toml.py" --write "$STATE_FILE"
end
