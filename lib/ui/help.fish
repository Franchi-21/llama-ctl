# ==============================================================================
# lib/ui/help.fish — General and per-command help for llama-ctl (ES / EN)
# ==============================================================================

function print_usage
    if is_en
        ui_banner "$STARTLLM_SECTION_BULLET llama-ctl" "Lean Docker manager for llama.cpp (ROCm / Vulkan)"
        echo "  $MUTED Usage:$RESET $BOLD""llama-ctl""$RESET $CYAN""[command]""$RESET $GREEN""[--no-monitor | -h]""$RESET"

        ui_section "Core & Tuning"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "up (default)" "$RESET" "Start the last loaded state (validates shards & VRAM)"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "tune" "$RESET" "Interactive 5-category tuning menu + Ctrl+F global search"

        ui_section "Profiles"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "load [name]" "$RESET" "Load a saved profile and start (fzf picker if omitted)"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "edit [name]" "$RESET" "Edit a saved profile interactively (5 categories + Ctrl+F)"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "copy [src] [dst|N]" "$RESET" "Clone a profile sequentially (coding → coding-1, coding-2...)"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "profiles" "$RESET" "List all saved profiles"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "profile <subcmd>" "$RESET" "Manage profiles: ls | show | save | load | edit | copy | rm"

        ui_section "Monitoring & Docker"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "monitor" "$RESET" "Live 6-tab TUI monitor (VRAM, tok/s, slots, logs)"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "bench [live|native]" "$RESET" "Run HTTP live micro-benchmark or native llama-bench"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "status | logs" "$RESET" "Show container status & /health, or stream live logs"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "restart | stop | rm" "$RESET" "Restart, stop (keep container), or remove container"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "update" "$RESET" "Pull latest llama.cpp Docker image and recreate container"

        ui_section "Preferences & Help"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "lang [es|en]" "$RESET" "Switch CLI language (Español / English, saved persistently)"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "theme [name|file|ls]" "$RESET" "Switch TOML visual theme (~/.llama/themes/)"
        printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "help [command]" "$RESET" "Show this overview or help for a specific command"
        echo ""
        echo "  $MUTED$STARTLLM_SUB_BULLET All model/VRAM/sampling/GPU parameters live inside$RESET $CYAN""llama-ctl tune$RESET$MUTED (press Ctrl+F to search).$RESET"
        echo ""
        return 0
    end

    ui_banner "$STARTLLM_SECTION_BULLET llama-ctl" "Gestor CLI minimalista de llama.cpp en Docker (ROCm / Vulkan)"
    echo "  $MUTED Uso:$RESET $BOLD""llama-ctl""$RESET $CYAN""[comando]""$RESET $GREEN""[--no-monitor | -h]""$RESET"

    ui_section "Arranque y Tuning"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "up (default)" "$RESET" "Levanta el último estado guardado (valida shards y VRAM)"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "tune" "$RESET" "Menú interactivo en 5 categorías + Ctrl+F búsqueda global"

    ui_section "Perfiles"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "load [nombre]" "$RESET" "Carga un perfil guardado y levanta el servidor (fzf si se omite)"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "edit [nombre]" "$RESET" "Edita un perfil guardado interactivamente (5 categorías + Ctrl+F)"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "copy [src] [dst|N]" "$RESET" "Clona un perfil en sucesión (coding → coding-1, coding-2...)"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "profiles" "$RESET" "Lista todos los perfiles guardados"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "profile <subcmd>" "$RESET" "Gestiona perfiles: ls | show | save | load | edit | copy | rm"

    ui_section "Monitoreo y Docker"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "monitor" "$RESET" "Monitor TUI en vivo de 6 pestañas (VRAM, tok/s, slots, logs)"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "bench [live|native]" "$RESET" "Benchmark HTTP en vivo o llama-bench nativo en Docker"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "status | logs" "$RESET" "Estado del contenedor + /health, o logs en vivo"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "restart | stop | rm" "$RESET" "Reinicia, frena (sin borrar) o remueve el contenedor"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "update" "$RESET" "Baja la última imagen de llama.cpp y recrea el contenedor"

    ui_section "Preferencias y Ayuda"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "lang [es|en]" "$RESET" "Cambia el idioma del CLI (Español / English, persistente)"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "theme [nombre|toml|ls]" "$RESET" "Cambia el tema visual TOML (~/.llama/themes/)"
    printf "  %s%-22s%s %s\n" "$CYAN$BOLD" "help [comando]" "$RESET" "Muestra esta ayuda o el detalle de un comando puntual"
    echo ""
    echo "  $MUTED$STARTLLM_SUB_BULLET Todos los parámetros del modelo/VRAM/sampling/GPU se ajustan en$RESET $CYAN""llama-ctl tune$RESET$MUTED (Ctrl+F busca todo).$RESET"
    echo ""
end

function print_command_help --argument-names cmd
    if test -z "$cmd" -o "$cmd" = "help"
        print_usage
        return 0
    end
    switch "$cmd"
        case up
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl up" (t "Levanta el último estado guardado en Docker" "Start the last saved state in Docker")
            echo "  "(t "Es el comando por defecto si corrés 'llama-ctl' sin argumentos." "Default command when running 'llama-ctl' with no arguments.")
            echo "  "(t "Usá '--no-monitor' para no abrir el monitor TUI automáticamente." "Pass '--no-monitor' to skip auto-launching the TUI monitor.")
        case tune
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl tune" (t "Menú interactivo completo de configuración" "Full interactive configuration menu")
            echo "  "(t "Agrupa todos los parámetros de llama-server en 5 categorías:" "Groups all llama-server settings into 5 categories:")
            echo "  $STARTLLM_BULLET 1. "(t "Modelo, Router, Visión, MoE, MTP y N-grams" "Model, Router, Vision, MoE, MTP & N-grams")
            echo "  $STARTLLM_BULLET 2. "(t "VRAM, Contexto, KV Cache, Flash Attn, SWA y Auto-Fit" "VRAM, Context, KV Cache, Flash Attn, SWA & Auto-Fit")
            echo "  $STARTLLM_BULLET 3. "(t "Rendimiento, Threads, Slots, Prompt Cache y Backend Sampling" "Performance, Threads, Slots, Prompt Cache & Backend Sampling")
            echo "  $STARTLLM_BULLET 4. "(t "Pensamiento, Reasoning Format, Sampling (DRY/FreqPen) y Templates" "Reasoning, Reasoning Format, Sampling (DRY/FreqPen) & Templates")
            echo "  $STARTLLM_BULLET 5. "(t "Servidor, Backend ROCm/Vulkan, Warmup, Idle, Idioma y Tema" "Server, ROCm/Vulkan Backend, Warmup, Idle, Language & Theme")
            echo "  "(t "Presioná Ctrl+F en cualquier pantalla para búsqueda rápida global." "Press Ctrl+F on any screen for global fuzzy search.")
        case load
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl load [nombre]" (t "Carga un perfil guardado y levanta el contenedor" "Load a saved profile and start the container")
            echo "  "(t "Si omitís el nombre, abre el selector fzf con vista previa." "If name is omitted, opens an fzf picker with preview.")
        case edit
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl edit [nombre]" (t "Editor interactivo de perfiles" "Interactive profile editor")
            echo "  "(t "Abre el menú de 5 categorías + Ctrl+F, descripción, renombrado y edición .toml." "Opens the 5-category menu + Ctrl+F, description, rename, and .toml editing.")
        case copy
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl copy [origen] [destino|N]" (t "Clona un perfil en sucesión" "Clone a profile sequentially")
            echo "  "(t "Ejemplos: 'llama-ctl copy coding' → coding-1 · 'llama-ctl copy coding 3' → coding-1..3." "Examples: 'llama-ctl copy coding' → coding-1 · 'llama-ctl copy coding 3' → coding-1..3.")
        case profiles profile
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl profile <ls|show|save|load|edit|copy|rm>" (t "Gestión de perfiles en ~/.llama/profiles/" "Manage profiles in ~/.llama/profiles/")
            echo "  $STARTLLM_BULLET ls / profiles  — "(t "Lista todos los perfiles guardados." "List all saved profiles.")
            echo "  $STARTLLM_BULLET show [nombre]  — "(t "Muestra la ficha completa de un perfil." "Show full profile details.")
            echo "  $STARTLLM_BULLET save [nombre]  — "(t "Guarda la configuración activa actual." "Save the current active configuration.")
            echo "  $STARTLLM_BULLET load [nombre]  — "(t "Carga un perfil y levanta el servidor." "Load a profile and start the server.")
            echo "  $STARTLLM_BULLET edit [nombre]  — "(t "Abre el editor interactivo de perfil (5 categorías + Ctrl+F)." "Open interactive profile editor (5 categories + Ctrl+F).")
            echo "  $STARTLLM_BULLET copy [src] [d] — "(t "Clona el perfil con nombre nuevo o en sucesión." "Clone profile to a new name or sequential count.")
            echo "  $STARTLLM_BULLET rm [nombre]    — "(t "Borra un perfil con confirmación." "Delete a profile with confirmation.")
        case monitor
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl monitor" (t "Monitor TUI en vivo de 6 pestañas" "Live 6-tab TUI monitor")
            echo "  "(t "Muestra tok/s, VRAM/RAM/CPU, sensores, slots, logs y bench (teclas 1-6, b, q)." "Shows tok/s, VRAM/RAM/CPU, sensors, slots, logs & bench (keys 1-6, b, q).")
        case bench
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl bench [live|llama-bench]" (t "Benchmark de rendimiento" "Performance benchmark")
            echo "  $STARTLLM_BULLET live (default) — "(t "Micro-benchmark HTTP contra el servidor activo." "Live HTTP micro-benchmark against the running server.")
            echo "  $STARTLLM_BULLET llama-bench    — "(t "Ejecuta /app/llama-bench nativo dentro de Docker." "Runs native /app/llama-bench inside Docker.")
        case lang
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl lang [es|en]" (t "Idioma de la interfaz" "Interface language")
            echo "  "(t "Cambia entre Español (es) e English (en). Guardado en ~/.llama/llama-ctl.lang." "Switch between Español (es) and English (en). Saved in ~/.llama/llama-ctl.lang.")
        case theme
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl theme [nombre|archivo.toml|ls]" (t "Temas visuales TOML" "TOML visual themes")
            echo "  "(t "Solo formato .toml. Built-in en themes/ y propios en ~/.llama/themes/." "TOML format only. Built-in in themes/ and custom in ~/.llama/themes/.")
        case status logs restart stop rm down update
            ui_banner "$STARTLLM_SECTION_BULLET llama-ctl $cmd" (t "Control del contenedor Docker $CONTAINER_NAME" "Docker container control for $CONTAINER_NAME")
            echo "  $STARTLLM_BULLET status  — "(t "Estado de Docker, parámetros activos y GET /health." "Docker status, active settings & GET /health.")
            echo "  $STARTLLM_BULLET logs    — "(t "Stream en vivo de docker logs -f." "Live stream of docker logs -f.")
            echo "  $STARTLLM_BULLET restart — "(t "Reinicia o recrea el contenedor si cambió la config." "Restart or recreate container if config changed.")
            echo "  $STARTLLM_BULLET stop    — "(t "Detiene el contenedor sin borrarlo." "Stop container without removing it.")
            echo "  $STARTLLM_BULLET rm      — "(t "Remueve el contenedor con docker compose down." "Remove container via docker compose down.")
            echo "  $STARTLLM_BULLET update  — "(t "Descarga la última imagen llama.cpp y recrea." "Pull latest llama.cpp image and recreate.")
        case '*'
            echo "$RED$STARTLLM_BULLET "(t "No hay ayuda específica para el comando:" "No help section found for command:")" '$cmd'.$RESET"
            echo "  $MUTED$STARTLLM_SUB_BULLET "(t "Corré 'llama-ctl help' para ver todos los comandos." "Run 'llama-ctl help' to see all commands.")"$RESET"
            return 1
    end
    echo ""
    return 0
end
