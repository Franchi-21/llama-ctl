#!/usr/bin/fish

set SCRIPT_DIR (dirname (realpath (status current-filename)))
source "$SCRIPT_DIR/lib/config.fish"
source "$SCRIPT_DIR/lib/i18n.fish"
source "$SCRIPT_DIR/lib/theme.fish"
source "$SCRIPT_DIR/lib/parsers.fish"
source "$SCRIPT_DIR/lib/models.fish"
source "$SCRIPT_DIR/lib/docker.fish"
source "$SCRIPT_DIR/lib/profiles.fish"
source "$SCRIPT_DIR/lib/ui.fish"

set ACTION ""
set LANG_ARG ""
set THEME_ARG ""
set HELP_TOPIC ""
set PROFILE_SUBACTION ""
set PROFILE_NAME_ARG ""
set PROFILE_TARGET_ARG ""
set PROFILE_DESC_ARG ""
set HAS_PROFILE_DESC false
set BENCH_MODE ""
set AUTO_LAUNCH_METRICS true

# Runtime state manipulated interactively by `tune` and profile loaders
set REQUESTED_MODEL ""
set REQUESTED_MMPROJ ""
set REQUESTED_MMPROJ_OFFLOAD ""
set REQUESTED_MTP ""
set REQUESTED_SPEC_TYPE ""
set REQUESTED_MTP_NGL ""
set REQUESTED_MTP_N_MAX ""
set REQUESTED_MTP_N_MIN ""
set REQUESTED_MTP_P_MIN ""
set REQUESTED_NGRAM_N ""
set REQUESTED_NGRAM_M ""
set REQUESTED_NGRAM_MIN_HITS ""
set REQUESTED_NGRAM_CACHE_STATIC ""
set REQUESTED_NGRAM_CACHE_DYNAMIC ""
set REQUESTED_CTX ""
set REQUESTED_NGL ""
set REQUESTED_THINK ""
set REQUESTED_REASONING_FORMAT ""
set REQUESTED_CPU_MOE ""
set REQUESTED_N_CPU_MOE ""
set REQUESTED_MOE_CACHE_MIB ""
set REQUESTED_OVERRIDE_TENSOR ""
set REQUESTED_BACKEND ""
set REQUESTED_ROUTER ""
set REQUESTED_BATCH ""
set REQUESTED_UBATCH ""
set REQUESTED_THREADS ""
set REQUESTED_THREADS_BATCH ""
set REQUESTED_POLL ""
set REQUESTED_PRIO ""
set REQUESTED_CPU_STRICT ""
set REQUESTED_PARALLEL ""
set REQUESTED_KV_K ""
set REQUESTED_KV_V ""
set REQUESTED_FLASH_ATTN ""
set REQUESTED_SWA_FULL ""
set REQUESTED_KV_OFFLOAD ""
set REQUESTED_FIT ""
set REQUESTED_FIT_TARGET ""
set REQUESTED_FIT_CTX ""
set REQUESTED_LOAD_MODE ""
set REQUESTED_REPACK ""
set REQUESTED_ROPE_SCALING ""
set REQUESTED_CACHE_REUSE ""
set REQUESTED_CACHE_RAM ""
set REQUESTED_CONTEXT_SHIFT ""
set REQUESTED_SLOT_SIMILARITY ""
set REQUESTED_TEMP ""
set REQUESTED_TOP_P ""
set REQUESTED_TOP_K ""
set REQUESTED_MIN_P ""
set REQUESTED_REPEAT_PENALTY ""
set REQUESTED_PRESENCE_PENALTY ""
set REQUESTED_FREQUENCY_PENALTY ""
set REQUESTED_DRY_MULTIPLIER ""
set REQUESTED_XTC_PROB ""
set REQUESTED_DYNATEMP_RANGE ""
set REQUESTED_BACKEND_SAMPLING ""
set REQUESTED_WARMUP ""
set REQUESTED_WEBUI ""
set REQUESTED_N_PREDICT ""
set REQUESTED_JINJA ""
set REQUESTED_CHAT_TEMPLATE ""
set REQUESTED_IMAGE_MAX_TOKENS ""
set REQUESTED_IMAGE_MIN_TOKENS ""
set REQUESTED_PORT ""
set REQUESTED_TIMEOUT ""
set REQUESTED_SLEEP_IDLE ""
set REQUESTED_METRICS ""
set REQUESTED_SLOTS ""
set REQUESTED_HIP_GRAPHS ""
set REQUESTED_HIPBLASLT ""
set REQUESTED_HSA_SDMA ""
set REQUESTED_VK_HOST_MEM ""
set REQUESTED_VK_COOPMAT ""
set REQUESTED_EXTRA_ARGS ""

set known_actions up tune load edit copy profiles profile monitor bench lang theme logs status restart stop rm down update help

set i 1
set argc (count $argv)
while test $i -le $argc
    set arg $argv[$i]
    switch $arg
        case -h --help
            if test -n "$ACTION" -a "$ACTION" != "help"
                set HELP_TOPIC "$ACTION"
            end
            set ACTION "help"
            break

        case --no-monitor
            set AUTO_LAUNCH_METRICS false

        case '-*'
            echo "$RED$STARTLLM_BULLET "(t "Opción desconocida:" "Unknown option:")" $arg$RESET"
            echo "  $MUTED$STARTLLM_SUB_BULLET "(t "Todos los parámetros del modelo se configuran de forma interactiva con: llama-ctl tune" "All model settings are configured interactively via: llama-ctl tune")"$RESET"
            exit 1

        case '*'
            if test -z "$ACTION"
                set ACTION "$arg"
            else if test "$ACTION" = "lang"; and test -z "$LANG_ARG"
                set LANG_ARG "$arg"
            else if test "$ACTION" = "theme"; and test -z "$THEME_ARG"
                set THEME_ARG "$arg"
            else if test "$ACTION" = "help"; and test -z "$HELP_TOPIC"
                set HELP_TOPIC "$arg"
            else if test "$ACTION" = "bench"; and test -z "$BENCH_MODE"
                set BENCH_MODE "$arg"
            else if test "$ACTION" = "load" -o "$ACTION" = "edit"; and test -z "$PROFILE_NAME_ARG"
                set PROFILE_NAME_ARG "$arg"
            else if test "$ACTION" = "copy"
                if test -z "$PROFILE_NAME_ARG"
                    set PROFILE_NAME_ARG "$arg"
                else if test -z "$PROFILE_TARGET_ARG"
                    set PROFILE_TARGET_ARG "$arg"
                else
                    echo "$RED$STARTLLM_BULLET "(t "Argumento inesperado:" "Unexpected argument:")" $arg$RESET"
                    print_usage
                    exit 1
                end
            else if test "$ACTION" = "profile"
                if test -z "$PROFILE_SUBACTION"
                    switch "$arg"
                        case ls list show save load edit copy rm del delete
                            set PROFILE_SUBACTION "$arg"
                        case '*'
                            set PROFILE_SUBACTION "show"
                            set PROFILE_NAME_ARG "$arg"
                    end
                else if test -z "$PROFILE_NAME_ARG"
                    set PROFILE_NAME_ARG "$arg"
                else if test "$PROFILE_SUBACTION" = "copy"; and test -z "$PROFILE_TARGET_ARG"
                    set PROFILE_TARGET_ARG "$arg"
                else
                    echo "$RED$STARTLLM_BULLET "(t "Argumento inesperado:" "Unexpected argument:")" $arg$RESET"
                    print_usage
                    exit 1
                end
            else
                echo "$RED$STARTLLM_BULLET "(t "Argumento inesperado:" "Unexpected argument:")" $arg$RESET"
                print_usage
                exit 1
            end
    end
    set i (math "$i + 1")
end

if test -z "$ACTION"
    set ACTION "up"
end

if not contains -- "$ACTION" $known_actions
    echo "$RED$STARTLLM_BULLET "(t "Comando desconocido:" "Unknown command:")" $ACTION$RESET"
    print_usage
    exit 1
end

if test "$ACTION" = "help"
    print_command_help "$HELP_TOPIC"
    exit $status
end

if test "$ACTION" = "profile"
    if test -z "$PROFILE_SUBACTION"
        set PROFILE_SUBACTION "ls"
    end
    switch "$PROFILE_SUBACTION"
        case save
            set ACTION "profile_save"
        case load
            set ACTION "load"
        case edit
            set ACTION "profile_edit"
        case copy
            set ACTION "copy"
    end
end

switch $ACTION
    case theme
        if test "$THEME_ARG" = "ls" -o "$THEME_ARG" = "list"
            list_themes_table
            exit 0
        else if test -n "$THEME_ARG"
            if save_startllm_theme "$THEME_ARG"
                echo "$GREEN$STARTLLM_BULLET "(t "Tema aplicado:" "Theme applied:")" $BOLD$STARTLLM_THEME$RESET"
                exit 0
            else
                echo "$RED$STARTLLM_BULLET "(t "Tema inválido o no encontrado:" "Invalid or unknown theme:")" '$THEME_ARG'.$RESET"
                echo "  $MUTED$STARTLLM_SUB_BULLET "(t "Corré 'llama-ctl theme ls' para ver los disponibles (solo .toml)." "Run 'llama-ctl theme ls' to see available themes (.toml only).")"$RESET"
                exit 1
            end
        else
            select_theme_interactive; or exit 0
            exit 0
        end

    case lang
        if test -n "$LANG_ARG"
            if save_startllm_lang "$LANG_ARG"
                echo "$GREEN$STARTLLM_BULLET "(t "Idioma configurado en:" "Language set to:")" $BOLD"(lang_display_name "$STARTLLM_LANG")"$RESET"
                exit 0
            else
                echo "$RED$STARTLLM_BULLET "(t "Idioma inválido" "Invalid language")": '$LANG_ARG'. "(t "Usá 'es' o 'en'." "Use 'es' or 'en'.")"$RESET"
                exit 1
            end
        else
            select_lang_interactive; or exit 0
            exit 0
        end

    case profiles
        list_profiles_table
        exit 0

    case profile
        switch "$PROFILE_SUBACTION"
            case ls list ''
                list_profiles_table
            case show
                if test -z "$PROFILE_NAME_ARG"
                    select_profile_interactive (t "$STARTLLM_SECTION_BULLET Elegí un perfil para inspeccionar" "$STARTLLM_SECTION_BULLET Choose a profile to inspect") (t "$STARTLLM_BULLET Perfil ❯ " "$STARTLLM_BULLET Profile ❯ "); or exit 0
                    set PROFILE_NAME_ARG "$INTERACTIVE_RESULT"
                end
                show_profile_detail "$PROFILE_NAME_ARG"; or exit 1
            case rm del delete
                if test -z "$PROFILE_NAME_ARG"
                    select_profile_interactive (t "$STARTLLM_SECTION_BULLET Elegí un perfil para borrar" "$STARTLLM_SECTION_BULLET Choose a profile to delete") (t "$STARTLLM_BULLET Borrar ❯ " "$STARTLLM_BULLET Delete ❯ "); or exit 0
                    set PROFILE_NAME_ARG "$INTERACTIVE_RESULT"
                end
                delete_named_profile "$PROFILE_NAME_ARG"; or exit 1
            case '*'
                echo "$RED$STARTLLM_BULLET "(t "Subcomando de profile desconocido:" "Unknown profile subcommand:")" $PROFILE_SUBACTION$RESET"
                exit 1
        end
        exit 0

    case profile_save
        load_container_config true
        resolve_effective_values
        if test -z "$PROFILE_NAME_ARG"
            read -P (t "$STARTLLM_BULLET Nombre del perfil a guardar: " "$STARTLLM_BULLET Profile name to save: ") PROFILE_NAME_ARG
            if test $status -ne 0 -o -z "$PROFILE_NAME_ARG"
                echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se guardó ningún perfil." "Cancelled. No profile saved.")"$RESET"
                exit 0
            end
        end
        set -l prev_d ""
        set -l pf_chk (profile_file_path "$PROFILE_NAME_ARG")
        if test -f "$pf_chk"
            set prev_d (read_profile_meta "$pf_chk" "PROFILE_DESC")
        end
        if test -n "$prev_d"
            read -P (t "$STARTLLM_SUB_BULLET Descripción (Enter para mantener '$prev_d'): " "$STARTLLM_SUB_BULLET Description (Enter to keep '$prev_d'): ") PROFILE_DESC_ARG
        else
            read -P (t "$STARTLLM_SUB_BULLET Descripción opcional (Enter para omitir): " "$STARTLLM_SUB_BULLET Optional description (Enter to skip): ") PROFILE_DESC_ARG
        end
        if test $status -ne 0
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado." "Cancelled.")"$RESET"
            exit 0
        end
        if test -n "$PROFILE_DESC_ARG"
            set HAS_PROFILE_DESC true
        end
        save_named_profile "$PROFILE_NAME_ARG" "$PROFILE_DESC_ARG"; or exit 1
        exit 0

    case edit profile_edit
        if test -z "$PROFILE_NAME_ARG"
            select_profile_interactive (t "$STARTLLM_SECTION_BULLET Elegí un perfil para editar" "$STARTLLM_SECTION_BULLET Choose a profile to edit") (t "$STARTLLM_BULLET Editar ❯ " "$STARTLLM_BULLET Edit ❯ "); or exit 0
            set PROFILE_NAME_ARG "$INTERACTIVE_RESULT"
        end
        edit_profile_interactive "$PROFILE_NAME_ARG"; or exit 0
        if test "$EDIT_PROFILE_ACTION" = "launch"
            exec "$SCRIPT_DIR/llama-ctl.fish" load "$PROFILE_NAME_ARG"
        end
        exit 0

    case copy
        copy_profile_sequence "$PROFILE_NAME_ARG" "$PROFILE_TARGET_ARG" "$PROFILE_DESC_ARG"; or exit 1
        exit 0

    case up tune load
        if test "$ACTION" = "load"
            if test -z "$PROFILE_NAME_ARG"
                select_profile_interactive (t "$STARTLLM_SECTION_BULLET Elegí un perfil para cargar" "$STARTLLM_SECTION_BULLET Choose a profile to load") (t "$STARTLLM_BULLET Perfil ❯ " "$STARTLLM_BULLET Profile ❯ "); or exit 0
                set PROFILE_NAME_ARG "$INTERACTIVE_RESULT"
            end
            apply_profile_to_requested "$PROFILE_NAME_ARG" false; or exit 1
            set -l ld_desc (read_profile_meta (profile_file_path "$PROFILE_NAME_ARG") "PROFILE_DESC")
            if test -n "$ld_desc"
                echo "$STARTLLM_SECTION_BULLET "(t "Cargando perfil" "Loading profile")" $BOLD$PROFILE_NAME_ARG$RESET — $ld_desc"
            else
                echo "$STARTLLM_SECTION_BULLET "(t "Cargando perfil" "Loading profile")" $BOLD$PROFILE_NAME_ARG$RESET..."
            end
        else if test "$ACTION" = "tune"
            load_container_config true
            run_tune_menu; or exit 0
        end

        ensure_sudo; or exit 1
        cleanup_legacy_container_if_needed
        set -l exists false
        if container_exists
            set exists true
            load_container_config false
        end
        resolve_effective_values
        ensure_prereqs; or exit 1
        check_vram_threshold; or exit 0

        set -l did_change false
        if test "$exists" = "true"
            if container_needs_recreate
                echo "$CYAN$STARTLLM_BULLET$RESET "(t "Recreando" "Recreating")" $BOLD$CONTAINER_NAME$RESET ("(format_active_params)")..."
                run_compose up -d --force-recreate; or exit 1
                set did_change true
            else if container_running
                echo "$BLUE$STARTLLM_BULLET$RESET "(t "El contenedor $BOLD$CONTAINER_NAME$RESET ya está corriendo" "Container $BOLD$CONTAINER_NAME$RESET is already running")" ("(format_active_params)")."
            else
                echo "$GREEN$STARTLLM_BULLET$RESET "(t "Iniciando último estado guardado en" "Starting last saved state in")" $BOLD$CONTAINER_NAME$RESET ("(format_active_params)")..."
                run_docker start "$CONTAINER_NAME" >/dev/null; or exit 1
                save_last_state
            end
        else
            echo "$CYAN$STARTLLM_BULLET$RESET "(t "Creando y levantando" "Creating and starting")" $BOLD$CONTAINER_NAME$RESET ("(format_active_params)")..."
            run_compose up -d; or exit 1
            set did_change true
        end
        wait_for_health; or exit 1
        ui_banner "$STARTLLM_SECTION_BULLET "(t "Servidor listo" "Server ready") "$CONTAINER_NAME · $EFFECTIVE_BACKEND"
        ui_kv "$CYAN$STARTLLM_BULLET$RESET" "Web UI" "$CYAN$BOLD""http://127.0.0.1:$EFFECTIVE_PORT""$RESET"
        ui_kv "$BLUE$STARTLLM_BULLET$RESET" "OpenAI API" "$BLUE""http://127.0.0.1:$EFFECTIVE_PORT/v1""$RESET"
        ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" (t "Config activa" "Active config") (format_active_params)
        if test "$did_change" = "true"; and test "$ACTION" != "load"
            prompt_save_profile_after_launch
        end
        echo ""
        echo "  $MUTED$STARTLLM_SUB_BULLET "(t "Atajos" "Shortcuts")": $CYAN""llama-ctl tune$MUTED · $CYAN""llama-ctl load$MUTED · $CYAN""llama-ctl monitor$MUTED · $CYAN""llama-ctl bench$MUTED · $CYAN""llama-ctl status$MUTED · $CYAN""llama-ctl stop$RESET"
        if test "$AUTO_LAUNCH_METRICS" = "true"; and isatty stdin; and isatty stdout
            python3 "$SCRIPT_DIR/llm_metrics.py" --port "$EFFECTIVE_PORT"
        end

    case monitor
        if container_exists
            load_container_config false
        else
            load_last_state
        end
        resolve_effective_values
        set -l p_chk (env_or_default EFFECTIVE_PORT "$DEFAULT_PORT")
        python3 "$SCRIPT_DIR/llm_metrics.py" --port "$p_chk"

    case bench
        if container_exists
            load_container_config false
        else
            load_last_state
        end
        resolve_effective_values
        set -l p_chk (env_or_default EFFECTIVE_PORT "$DEFAULT_PORT")
        if test "$BENCH_MODE" = "llama-bench" -o "$BENCH_MODE" = "native"
            ensure_sudo; or exit 1
            set -l img "ghcr.io/ggml-org/llama.cpp:server-$EFFECTIVE_BACKEND"
            echo "$CYAN$STARTLLM_BULLET$RESET "(t "Probando llama-bench nativo dentro de $img sobre $EFFECTIVE_MODEL..." "Running native llama-bench inside $img on $EFFECTIVE_MODEL...")
            run_docker run --rm --device=/dev/kfd --device=/dev/dri \
                -v "$MODEL_DIR:/models:ro" \
                -e HSA_OVERRIDE_GFX_VERSION=(env_or_default HSA_OVERRIDE_GFX_VERSION "$DEFAULT_HSA_OVERRIDE_GFX_VERSION") \
                --entrypoint /app/llama-bench "$img" \
                -m "/models/$EFFECTIVE_MODEL" -ngl "$EFFECTIVE_NGL" -fa (test "$EFFECTIVE_FLASH_ATTN" = "off"; and echo 0; or echo 1) -t "$EFFECTIVE_THREADS" -p 512,2048 -n 128
            if test $status -ne 0
                echo "$YELLOW$STARTLLM_BULLET "(t "La imagen '$img' no incluye /app/llama-bench o falló. Corriendo benchmark HTTP en vivo..." "Image '$img' has no /app/llama-bench or failed. Running live HTTP benchmark...")"$RESET"
                python3 "$SCRIPT_DIR/llm_metrics.py" --port "$p_chk" --bench
            end
        else
            python3 "$SCRIPT_DIR/llm_metrics.py" --port "$p_chk" --bench
        end

    case logs
        ensure_sudo; or exit 1
        run_docker logs -f --tail=100 "$CONTAINER_NAME"

    case status
        ensure_sudo; or exit 1
        ui_banner "$STARTLLM_SECTION_BULLET "(t "Estado de" "Status of")" $CONTAINER_NAME" (t "Contenedor Docker y parámetros efectivos" "Docker container & effective settings")
        run_docker ps -a --filter "name=^/$CONTAINER_NAME\$" --format "table {{.Names}}\t{{.Status}}\t{{.Image}}\t{{.Ports}}"
        if load_container_config false
            resolve_effective_values
            ui_section (t "Modelo y Multimodal" "Model & Multimodal")
            if test "$CONTAINER_ROUTER" = "true"
                ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" (t "Modo" "Mode") "$BOLD$CYAN"(t "Router multi-modelo" "Multi-model Router")"$RESET $MUTED($ROUTER_PRESET_FILE)$RESET"
            else
                set -l m_name (string replace -r '^/models/' '' -- "$CONTAINER_MODEL")
                set -l m_badge (format_model_badge "$m_name")
                ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" (t "Modelo" "Model") "$BOLD$CYAN"(model_display_name "$m_name")"$RESET $MAGENTA""[$m_badge]$RESET $MUTED($m_name)$RESET"
                if test -n "$CONTAINER_MMPROJ"
                    set -l v_name (string replace -r '^/models/vision_models/' '' -- "$CONTAINER_MMPROJ")
                    ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" (t "Visión (mmproj)" "Vision (mmproj)") "$BOLD$v_name$RESET $MUTED(GPU: $CONTAINER_MMPROJ_OFFLOAD · img_max: $EFFECTIVE_IMAGE_MAX_TOKENS)$RESET"
                else
                    ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" (t "Visión (mmproj)" "Vision (mmproj)") (ui_val (t "solo texto" "text only"))
                end
                if test -n "$EFFECTIVE_MTP"
                    ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" "Speculative / MTP" "$BOLD$GREEN$EFFECTIVE_MTP$RESET $MUTED(spec: $EFFECTIVE_SPEC_TYPE · ngld: $EFFECTIVE_MTP_NGL · n-max: $EFFECTIVE_MTP_N_MAX)$RESET"
                else if test "$EFFECTIVE_SPEC_TYPE" != "none" -a -n "$EFFECTIVE_SPEC_TYPE"
                    ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" "Speculative" "$BOLD$GREEN$EFFECTIVE_SPEC_TYPE$RESET"
                end
                if test "$EFFECTIVE_CPU_MOE" = "on" -o "$EFFECTIVE_N_CPU_MOE" -gt 0 -o "$EFFECTIVE_MOE_CACHE_MIB" -gt 0 -o -n "$EFFECTIVE_OVERRIDE_TENSOR"
                    ui_kv "$MAGENTA$STARTLLM_BULLET$RESET" "MoE Offload" "cpu-moe="(ui_val "$EFFECTIVE_CPU_MOE")" · n-cpu-moe="(ui_val "$EFFECTIVE_N_CPU_MOE")" · cache="(ui_val "$EFFECTIVE_MOE_CACHE_MIB MiB")" · -ot="(ui_val (test -n "$EFFECTIVE_OVERRIDE_TENSOR"; and echo "$EFFECTIVE_OVERRIDE_TENSOR"; or echo "none"))
                end
            end

            ui_section (t "VRAM, Memoria y Rendimiento" "VRAM, Memory & Performance")
            if test "$CONTAINER_ROUTER" != "true"
                ui_kv "$CYAN$STARTLLM_BULLET$RESET" (t "Contexto / KV" "Context / KV") (ui_val "$EFFECTIVE_CTX_SIZE")" tok  ·  KV: "(ui_val "$EFFECTIVE_KV_K/$EFFECTIVE_KV_V")"  ·  FA: "(ui_val "$EFFECTIVE_FLASH_ATTN")"  ·  Load: "(ui_val "$EFFECTIVE_LOAD_MODE")
            end
            ui_kv "$CYAN$STARTLLM_BULLET$RESET" "Backend / GPU" (ui_val "$EFFECTIVE_BACKEND")"  ·  NGL: "(ui_val "$EFFECTIVE_NGL")"  ·  Batch: "(ui_val "$EFFECTIVE_BATCH/$EFFECTIVE_UBATCH")"  ·  Fit: "(ui_val "$EFFECTIVE_FIT")" $MUTED($EFFECTIVE_FIT_TARGET MiB / min $EFFECTIVE_FIT_CTX)$RESET"
            ui_kv "$YELLOW$STARTLLM_BULLET$RESET" "CPU / Slots" "Threads: "(ui_val "$EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH")"  ·  Poll: "(ui_val "$EFFECTIVE_POLL")"  ·  Prio: "(ui_val "$EFFECTIVE_PRIO")"  ·  Strict: "(ui_val "$EFFECTIVE_CPU_STRICT")"  ·  "(t "Paralelo" "Parallel")": "(ui_val "$EFFECTIVE_PARALLEL")
            ui_kv "$YELLOW$STARTLLM_BULLET$RESET" "KV / Cache" "Offload: "(ui_val "$EFFECTIVE_KV_OFFLOAD")"  ·  SWA: "(ui_val "$EFFECTIVE_SWA_FULL")"  ·  Reuse: "(ui_val "$EFFECTIVE_CACHE_REUSE tok")"  ·  RAM: "(ui_val "$EFFECTIVE_CACHE_RAM MiB")"  ·  BkSamp: "(ui_val "$EFFECTIVE_BACKEND_SAMPLING")
            ui_kv "$BLUE$STARTLLM_BULLET$RESET" "GPU Tuning" "hip_graphs="(ui_val "$EFFECTIVE_HIP_GRAPHS")" · hipblaslt="(ui_val "$EFFECTIVE_HIPBLASLT")" · hsa_sdma="(ui_val "$EFFECTIVE_HSA_SDMA")" · vk_host="(ui_val "$EFFECTIVE_VK_HOST_MEM")" · vk_coopmat="(ui_val "$EFFECTIVE_VK_COOPMAT")

            ui_section (t "Generación y Servidor" "Generation & Server")
            set -l idle_str (test "$EFFECTIVE_SLEEP_IDLE" = "-1"; and echo "off"; or echo "$EFFECTIVE_SLEEP_IDLE s")
            ui_kv "$GREEN$STARTLLM_BULLET$RESET" "Think / Sampling" "Think: "(ui_val "$EFFECTIVE_THINK")" (fmt:"(ui_val "$EFFECTIVE_REASONING_FORMAT")")  ·  T="(ui_val "$EFFECTIVE_TEMP")" P="(ui_val "$EFFECTIVE_TOP_P")" K="(ui_val "$EFFECTIVE_TOP_K")" DRY="(ui_val "$EFFECTIVE_DRY_MULTIPLIER")
            ui_kv "$BLUE$STARTLLM_BULLET$RESET" "Templates / Idle" "Jinja: "(ui_val "$EFFECTIVE_JINJA")"  ·  Warmup: "(ui_val "$EFFECTIVE_WARMUP")"  ·  WebUI: "(ui_val "$EFFECTIVE_WEBUI")"  ·  Idle: "(ui_val "$idle_str")"  ·  "(t "Puerto" "Port")": "(ui_val "$EFFECTIVE_PORT")
            if test -n "$EFFECTIVE_EXTRA_ARGS"
                ui_kv "$BLUE$STARTLLM_BULLET$RESET" "Extra args" "$YELLOW$EFFECTIVE_EXTRA_ARGS$RESET"
            end
        end
        if command -q curl
            ui_section (t "Healthcheck HTTP" "HTTP Healthcheck")
            set -l p_chk (env_or_default EFFECTIVE_PORT "$DEFAULT_PORT")
            set -l h_out (curl -fsS "http://localhost:$p_chk/health" 2>/dev/null)
            if test $status -eq 0
                ui_kv "$GREEN$STARTLLM_BULLET$RESET" "GET /health" "$GREEN$h_out$RESET"
            else
                ui_kv "$RED$STARTLLM_BULLET$RESET" "GET /health" "$RED"(t "Sin respuesta en" "No response at")" http://localhost:$p_chk/health$RESET"
            end
            if test "$CONTAINER_ROUTER" = "true"
                curl -fsS "http://localhost:$p_chk/v1/models" 2>/dev/null; and echo ""
            end
        end
        echo ""

    case restart
        ensure_sudo; or exit 1
        if container_exists
            load_container_config false
            resolve_effective_values
            ensure_prereqs; or exit 1
            check_vram_threshold; or exit 0
            if container_needs_recreate
                echo "$CYAN$STARTLLM_BULLET$RESET "(t "Recreando" "Recreating")" $BOLD$CONTAINER_NAME$RESET ("(format_active_params)")..."
                run_compose up -d --force-recreate; or exit 1
            else
                echo "$CYAN$STARTLLM_BULLET$RESET "(t "Reiniciando" "Restarting")" $BOLD$CONTAINER_NAME$RESET..."
                run_docker restart "$CONTAINER_NAME"; or exit 1
            end
            wait_for_health; or exit 1
            if test "$AUTO_LAUNCH_METRICS" = "true"; and isatty stdin; and isatty stdout
                python3 "$SCRIPT_DIR/llm_metrics.py" --port "$EFFECTIVE_PORT"
            end
        else
            echo "$RED$STARTLLM_BULLET "(t "El contenedor todavía no fue creado. Corré: llama-ctl" "Container has not been created yet. Run: llama-ctl")"$RESET"
            exit 1
        end

    case stop
        ensure_sudo; or exit 1
        echo "$YELLOW$STARTLLM_BULLET$RESET "(t "Frenando $BOLD$CONTAINER_NAME$RESET (permanece guardado en Docker)..." "Stopping $BOLD$CONTAINER_NAME$RESET (container preserved in Docker)...")
        run_docker stop "$CONTAINER_NAME"

    case rm down
        ensure_sudo; or exit 1
        echo "$RED$STARTLLM_BULLET$RESET "(t "Removiendo contenedor de Docker..." "Removing Docker container...")
        if test -f "$OVERRIDE_FILE"
            if test "$DOCKER_NEEDS_SUDO" = "true"
                sudo docker compose -f "$COMPOSE_FILE" -f "$OVERRIDE_FILE" down
            else
                docker compose -f "$COMPOSE_FILE" -f "$OVERRIDE_FILE" down
            end
        else
            if test "$DOCKER_NEEDS_SUDO" = "true"
                sudo docker compose -f "$COMPOSE_FILE" down
            else
                docker compose -f "$COMPOSE_FILE" down
            end
        end

    case update
        ensure_sudo; or exit 1
        cleanup_legacy_container_if_needed
        if container_exists
            load_container_config false
        end
        resolve_effective_values
        ensure_prereqs; or exit 1
        echo "$CYAN$STARTLLM_BULLET$RESET "(t "Actualizando imagen" "Pulling latest image")" ghcr.io/ggml-org/llama.cpp:server-$EFFECTIVE_BACKEND ("(format_active_params)")..."
        run_compose pull; or exit 1
        run_compose up -d --force-recreate; or exit 1
        wait_for_health
end
