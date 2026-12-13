# ==============================================================================
# Fish completions for llama-ctl (dynamic ES / EN on every <TAB>)
# ==============================================================================

complete -c llama-ctl -e

function __llama_ctl_base_dir
    if set -q LLAMA_DIR; and test -n "$LLAMA_DIR"
        string replace -r '^~' "$HOME" -- "$LLAMA_DIR" | string replace -r '/+$' ''
        return
    end
    set -l env_file (dirname (realpath (status current-filename)))/../.env
    if test -f "$env_file"
        set -l v (string match -r '^LLAMA_DIR=(.*)$' < "$env_file" | tail -n 1 | string trim -c ' "\'')
        if test -n "$v"
            string replace -r '^~' "$HOME" -- "$v" | string replace -r '/+$' ''
            return
        end
    end
    echo "$HOME/.llama"
end

function __llama_ctl_lang
    if set -q STARTLLM_LANG; and test "$STARTLLM_LANG" = "en"
        echo "en"; return
    end
    set -l base (__llama_ctl_base_dir)
    for f in "$base/llama-ctl.lang" "$base/startllm.lang"
        if test -f "$f"
            set -l v (string lower -- (string trim -- (head -n 1 "$f" 2>/dev/null)))
            if test "$v" = "en"
                echo "en"; return
            end
            echo "es"; return
        end
    end
    echo "es"
end

function __llama_ctl_tr --argument-names es_text en_text
    if test (__llama_ctl_lang) = "en"
        echo "$en_text"
    else
        echo "$es_text"
    end
end

function __llama_ctl_no_subcommand
    set -l tokens (commandline -opc)
    set -l cmds up tune load edit copy profiles profile monitor bench lang theme logs status restart stop rm down update help
    for tok in $tokens[2..-1]
        if contains -- "$tok" $cmds
            return 1
        end
    end
    return 0
end

function __llama_ctl_needs_arg1 --argument-names target
    set -l tokens (commandline -opc)
    test (count $tokens) -eq 2; and test "$tokens[2]" = "$target"
end

function __llama_ctl_subcommands
    printf "up\t%s\n" (__llama_ctl_tr "Levanta el último estado guardado (default)" "Start last saved state (default)")
    printf "tune\t%s\n" (__llama_ctl_tr "Menú interactivo completo (5 categorías + Ctrl+F)" "Interactive tuning menu (5 categories + Ctrl+F)")
    printf "load\t%s\n" (__llama_ctl_tr "Carga un perfil guardado y levanta el servidor" "Load a saved profile and start server")
    printf "edit\t%s\n" (__llama_ctl_tr "Edita un perfil guardado (menú interactivo + Ctrl+F)" "Edit a saved profile (interactive menu + Ctrl+F)")
    printf "copy\t%s\n" (__llama_ctl_tr "Clona un perfil (nombre o sucesión)" "Clone a profile (name or sequential count)")
    printf "profiles\t%s\n" (__llama_ctl_tr "Lista todos los perfiles guardados" "List all saved profiles")
    printf "profile\t%s\n" (__llama_ctl_tr "Gestiona perfiles (ls|show|save|load|edit|copy|rm)" "Manage profiles (ls|show|save|load|edit|copy|rm)")
    printf "monitor\t%s\n" (__llama_ctl_tr "Monitor TUI en vivo (VRAM, tok/s, slots, logs)" "Live TUI monitor (VRAM, tok/s, slots, logs)")
    printf "bench\t%s\n" (__llama_ctl_tr "Benchmark HTTP en vivo o llama-bench nativo" "Live HTTP or native llama-bench benchmark")
    printf "lang\t%s\n" (__llama_ctl_tr "Cambia el idioma de la interfaz (es|en)" "Switch interface language (es|en)")
    printf "theme\t%s\n" (__llama_ctl_tr "Cambia el tema visual TOML (nombre|archivo|ls)" "Switch TOML visual theme (name|file|ls)")
    printf "status\t%s\n" (__llama_ctl_tr "Estado del contenedor, config efectiva y /health" "Container status, active config & /health")
    printf "logs\t%s\n" (__llama_ctl_tr "Logs en vivo del contenedor" "Stream live container logs")
    printf "restart\t%s\n" (__llama_ctl_tr "Reinicia el contenedor" "Restart container")
    printf "stop\t%s\n" (__llama_ctl_tr "Frena el contenedor (sin borrarlo)" "Stop container (keep saved)")
    printf "rm\t%s\n" (__llama_ctl_tr "Remueve el contenedor de Docker" "Remove Docker container")
    printf "update\t%s\n" (__llama_ctl_tr "Descarga la última imagen llama.cpp y recrea" "Pull latest llama.cpp image and recreate")
    printf "help\t%s\n" (__llama_ctl_tr "Muestra ayuda general o de un comando" "Show general or per-command help")
end

function __llama_ctl_profile_subcommands
    printf "ls\t%s\n" (__llama_ctl_tr "Lista todos los perfiles guardados" "List all saved profiles")
    printf "show\t%s\n" (__llama_ctl_tr "Muestra la ficha completa de un perfil" "Show full profile details")
    printf "save\t%s\n" (__llama_ctl_tr "Guarda la configuración activa actual" "Save current active configuration")
    printf "load\t%s\n" (__llama_ctl_tr "Carga un perfil y levanta el servidor" "Load a profile and start server")
    printf "edit\t%s\n" (__llama_ctl_tr "Edita un perfil interactivamente" "Edit a profile interactively")
    printf "copy\t%s\n" (__llama_ctl_tr "Clona un perfil (nombre o sucesión)" "Clone a profile (name or sequential count)")
    printf "rm\t%s\n" (__llama_ctl_tr "Elimina un perfil guardado" "Delete a saved profile")
end

function __llama_ctl_profiles
    set -l pdir (__llama_ctl_base_dir)"/profiles"
    test -d "$pdir"; or return
    for f in "$pdir"/*.toml
        test -f "$f"; or continue
        set -l name (basename -- "$f" .toml)
        set -l desc (string match -r '^description\s*=\s*"(.*)"$' < "$f" | tail -n 1)
        if test -n "$desc"
            printf "%s\t%s\n" "$name" "$desc"
        else
            printf "%s\t%s\n" "$name" (__llama_ctl_tr "Perfil guardado" "Saved profile")
        end
    end
end

function __llama_ctl_themes
    printf "ls\t%s\n" (__llama_ctl_tr "Lista temas TOML disponibles" "List available TOML themes")
    set -l seen
    set -l dirs (__llama_ctl_base_dir)"/themes" (dirname (realpath (status current-filename)))/../themes
    for d in $dirs
        test -d "$d"; or continue
        for f in "$d"/*.toml
            test -f "$f"; or continue
            set -l stem (basename -- "$f" .toml)
            if not contains -- "$stem" $seen
                set seen $seen "$stem"
                printf "%s\t%s\n" "$stem" (__llama_ctl_tr "Tema TOML" "TOML theme")
            end
        end
    end
end

function __llama_ctl_langs
    printf "es\t%s\n" (__llama_ctl_tr "Español (Argentina / ES)" "Spanish (ES)")
    printf "en\t%s\n" (__llama_ctl_tr "Inglés (EN)" "English (EN)")
end

function __llama_ctl_bench_modes
    printf "live\t%s\n" (__llama_ctl_tr "Micro-benchmark HTTP en vivo (default)" "Live HTTP micro-benchmark (default)")
    printf "llama-bench\t%s\n" (__llama_ctl_tr "Benchmark nativo /app/llama-bench en Docker" "Native /app/llama-bench inside Docker")
end

function __llama_ctl_profile_needs_name
    set -l tokens (commandline -opc)
    test (count $tokens) -eq 3; and test "$tokens[2]" = "profile"; and contains -- "$tokens[3]" show save load edit copy rm
end

# Top-level commands (evaluated dynamically in current ES/EN language)
complete -c llama-ctl -f -n "__llama_ctl_no_subcommand" -a "(__llama_ctl_subcommands)"

# Minimal flags
complete -c llama-ctl -s h -l help -d (__llama_ctl_tr "Muestra ayuda" "Show help")
complete -c llama-ctl -l no-monitor -d (__llama_ctl_tr "No abrir monitor TUI al arrancar" "Do not auto-launch TUI monitor on start")

# Dynamic argument completions
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 load" -a "(__llama_ctl_profiles)"
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 edit" -a "(__llama_ctl_profiles)"
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 copy" -a "(__llama_ctl_profiles)"
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 profile" -a "(__llama_ctl_profile_subcommands)"
complete -c llama-ctl -f -n "__llama_ctl_profile_needs_name" -a "(__llama_ctl_profiles)"
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 lang" -a "(__llama_ctl_langs)"
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 theme" -a "(__llama_ctl_themes)"
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 bench" -a "(__llama_ctl_bench_modes)"
complete -c llama-ctl -f -n "__llama_ctl_needs_arg1 help" -a "(__llama_ctl_subcommands)"
