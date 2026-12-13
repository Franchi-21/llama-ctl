#!/usr/bin/env bash
# ==============================================================================
# llama-ctl installer for Linux (CachyOS / Arch)
# ==============================================================================

set -euo pipefail

SCRIPT_SOURCE="${BASH_SOURCE[0]}"
while [ -L "$SCRIPT_SOURCE" ]; do
    SCRIPT_DIR="$(cd -P "$(dirname "$SCRIPT_SOURCE")" && pwd)"
    SCRIPT_SOURCE="$(readlink "$SCRIPT_SOURCE")"
    [[ $SCRIPT_SOURCE != /* ]] && SCRIPT_SOURCE="$SCRIPT_DIR/$SCRIPT_SOURCE"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SCRIPT_SOURCE")" && pwd)"

LANG_CODE=""
LLAMA_DIR_ARG=""
MODELS_DIR_ARG=""
DRY_RUN=false
ASSUME_YES=false
SKIP_DEPS=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --lang en|es          Installer & CLI language (default: prompt, English default)
  --dir <path>          Base data directory (default: ~/.llama; creates models/, profiles/, themes/, ngram-cache/)
  --models-dir <path>   Models directory (also creates base structure alongside it)
  -n, --dry-run         Simulate installation without modifying files or packages
  -y, --yes             Accept all prompts automatically
  --skip-deps           Skip system and Python package installation
  -h, --help            Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --lang) LANG_CODE="${2:-en}"; shift ;;
        --dir) LLAMA_DIR_ARG="${2:-}"; shift ;;
        --models-dir) MODELS_DIR_ARG="${2:-}"; shift ;;
        -n|--dry-run) DRY_RUN=true ;;
        -y|--yes) ASSUME_YES=true ;;
        --skip-deps) SKIP_DEPS=true ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1 (use --help)" >&2; exit 1 ;;
    esac
    shift
done

# ------------------------------------------------------------------------------
# Step 0: Language selection (English by default, Spanish optional)
# ------------------------------------------------------------------------------
if [ -z "$LANG_CODE" ]; then
    if [ "$ASSUME_YES" = true ] || [ ! -t 0 ]; then
        LANG_CODE="en"
    else
        echo ""
        echo "◆ llama-ctl installer"
        echo "  1) English [default]"
        echo "  2) Español"
        read -rp "  • Select language / Seleccioná idioma [1/2]: " lang_choice
        case "${lang_choice,,}" in
            2|es|esp|español|espanol|spanish) LANG_CODE="es" ;;
            *) LANG_CODE="en" ;;
        esac
    fi
else
    case "${LANG_CODE,,}" in
        es|esp|español|espanol|spanish) LANG_CODE="es" ;;
        *) LANG_CODE="en" ;;
    esac
fi

tr_msg() {
    if [ "$LANG_CODE" = "es" ]; then
        printf '%s' "$2"
    else
        printf '%s' "$1"
    fi
}

run_cmd() {
    if [ "$DRY_RUN" = true ]; then
        printf '  ◦ [DRY-RUN] %s\n' "$*"
    else
        "$@"
    fi
}

ask_confirm() {
    local prompt="$1"
    local default="${2:-Y}"
    if [ "$ASSUME_YES" = true ]; then
        return 0
    fi
    if [ ! -t 0 ]; then
        [[ "$default" =~ ^[yYsS]$ ]]
        return
    fi
    local reply
    read -rp "$prompt " reply
    reply="${reply:-$default}"
    [[ "$reply" =~ ^[yYsS]$ ]]
}

detect_distro() {
    local id="" id_like=""
    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        id="${ID,,}"
        id_like="${ID_LIKE,,}"
    fi
    case "$id" in
        cachyos|arch|endeavouros|manjaro) echo "cachyos" ;;
        *)
            if [[ "$id_like" == *arch* ]] || command -v pacman >/dev/null 2>&1; then
                echo "cachyos"
            else
                echo "unsupported"
            fi
            ;;
    esac
}

echo ""
echo "◆ $(tr_msg "llama-ctl Installer" "Instalador de llama-ctl") ($SCRIPT_DIR)"
if [ "$DRY_RUN" = true ]; then
    echo "  ◦ $(tr_msg "DRY-RUN mode: no changes will be applied" "Modo SIMULACIÓN: no se aplicarán cambios")"
fi

DISTRO="$(detect_distro)"
echo "  • $(tr_msg "Detected Linux distro family:" "Familia Linux detectada:") $DISTRO"

# ------------------------------------------------------------------------------
# Step 1: Dependencies (CachyOS / Arch)
# ------------------------------------------------------------------------------
echo ""
echo "◆ [1/5] $(tr_msg "Checking dependencies..." "Verificando dependencias...")"
if [ "$SKIP_DEPS" = true ]; then
    echo "  ◦ $(tr_msg "Skipped (--skip-deps)." "Omitido (--skip-deps).")"
else
    case "$DISTRO" in
        cachyos)
            PAC_PKGS=(fish fzf docker docker-compose python python-pip python-rich python-psutil curl fd)
            MISSING=()
            for pkg in "${PAC_PKGS[@]}"; do
                pacman -Qq "$pkg" >/dev/null 2>&1 || MISSING+=("$pkg")
            done
            if [ "${#MISSING[@]}" -eq 0 ]; then
                echo "  • $(tr_msg "All CachyOS/Arch system packages are installed." "Todos los paquetes de sistema de CachyOS/Arch están instalados.")"
            else
                echo "  • $(tr_msg "Missing packages:" "Paquetes faltantes:") ${MISSING[*]}"
                if ask_confirm "  • $(tr_msg "Install with sudo pacman? [Y/n]:" "¿Instalar con sudo pacman? [S/n]:")" "Y"; then
                    FLAGS=(-S --needed)
                    [ "$ASSUME_YES" = true ] && FLAGS+=(--noconfirm)
                    run_cmd sudo pacman "${FLAGS[@]}" "${MISSING[@]}"
                fi
            fi
            ;;
        *)
            echo "  • $(tr_msg "Unsupported distro for automatic install. Supported: CachyOS / Arch Linux." "Distro no soportada para instalación automática. Soportadas: CachyOS / Arch Linux.")"
            echo "  ◦ $(tr_msg "Install manually: fish, fzf, docker, docker compose, python3, curl, rich, psutil, textual, textual-plotext." "Instalá manualmente: fish, fzf, docker, docker compose, python3, curl, rich, psutil, textual, textual-plotext.")"
            ;;
    esac

    # Python TUI packages for llm_metrics.py (textual + textual-plotext)
    PY_MISSING=()
    for mod in rich psutil textual textual_plotext; do
        python3 -c "import $mod" >/dev/null 2>&1 || PY_MISSING+=("$mod")
    done
    if [ "${#PY_MISSING[@]}" -eq 0 ]; then
        echo "  • $(tr_msg "Python TUI monitor packages (rich, psutil, textual, textual-plotext) are ready." "Paquetes Python del monitor TUI (rich, psutil, textual, textual-plotext) listos.")"
    else
        PIP_PKGS=()
        for mod in "${PY_MISSING[@]}"; do
            if [ "$mod" = "textual_plotext" ]; then
                PIP_PKGS+=(textual-plotext)
            else
                PIP_PKGS+=("$mod")
            fi
        done
        echo "  • $(tr_msg "Missing Python packages for monitor:" "Paquetes Python faltantes para el monitor:") ${PIP_PKGS[*]}"
        if ask_confirm "  • $(tr_msg "Install missing Python packages with pip (--user)? [Y/n]:" "¿Instalar paquetes Python faltantes con pip (--user)? [S/n]:")" "Y"; then
            if [ "$DRY_RUN" = true ]; then
                run_cmd python3 -m pip install --user --break-system-packages "${PIP_PKGS[@]}"
            else
                python3 -m pip install --user --break-system-packages "${PIP_PKGS[@]}" 2>/dev/null \
                    || python3 -m pip install --user "${PIP_PKGS[@]}"
            fi
        fi
    fi

    # Enable Docker daemon if inactive
    if command -v docker >/dev/null 2>&1 && command -v systemctl >/dev/null 2>&1; then
        if ! systemctl is-active --quiet docker 2>/dev/null; then
            if ask_confirm "  • $(tr_msg "Enable and start docker.service (sudo)? [Y/n]:" "¿Habilitar e iniciar docker.service (sudo)? [S/n]:")" "Y"; then
                run_cmd sudo systemctl enable --now docker
            fi
        fi
    fi
fi

# ------------------------------------------------------------------------------
# Step 2: Destination & base folder structure
# ------------------------------------------------------------------------------
echo ""
echo "◆ [2/5] $(tr_msg "Configuring data & models directory..." "Configurando carpeta base y de modelos...")"
DEFAULT_MODELS_DIR="$HOME/.llama/models"
if [ -n "$LLAMA_DIR_ARG" ]; then
    RAW_DIR="$LLAMA_DIR_ARG"
elif [ -n "$MODELS_DIR_ARG" ]; then
    RAW_DIR="$MODELS_DIR_ARG"
elif [ "$ASSUME_YES" = true ] || [ ! -t 0 ]; then
    RAW_DIR="$DEFAULT_MODELS_DIR"
else
    read -rp "  • $(tr_msg "Install / models destination [Enter for $DEFAULT_MODELS_DIR]:" "Carpeta de destino / modelos [Enter para $DEFAULT_MODELS_DIR]:") " user_base_dir
    RAW_DIR="${user_base_dir:-$DEFAULT_MODELS_DIR}"
fi
RAW_DIR="${RAW_DIR/#\~/$HOME}"
RAW_DIR="${RAW_DIR%/}"
[ -z "$RAW_DIR" ] && RAW_DIR="$DEFAULT_MODELS_DIR"

if [ -n "$LLAMA_DIR_ARG" ]; then
    LLAMA_DIR="$RAW_DIR"
    if [ -n "$MODELS_DIR_ARG" ]; then
        MODELS_DIR="${MODELS_DIR_ARG/#\~/$HOME}"
        MODELS_DIR="${MODELS_DIR%/}"
    else
        MODELS_DIR="$LLAMA_DIR/models"
    fi
elif [[ "$RAW_DIR" == */models ]]; then
    MODELS_DIR="$RAW_DIR"
    LLAMA_DIR="$(dirname "$RAW_DIR")"
else
    LLAMA_DIR="$RAW_DIR"
    MODELS_DIR="$LLAMA_DIR/models"
fi
NGRAM_CACHE_DIR="$LLAMA_DIR/ngram-cache"

REQUIRED_DIRS=(
    "$LLAMA_DIR"
    "$MODELS_DIR"
    "$MODELS_DIR/vision_models"
    "$MODELS_DIR/mtps"
    "$LLAMA_DIR/profiles"
    "$LLAMA_DIR/themes"
    "$NGRAM_CACHE_DIR"
)

MISSING_DIRS=()
for d in "${REQUIRED_DIRS[@]}"; do
    if [ -e "$d" ] && [ ! -d "$d" ]; then
        echo "  • $(tr_msg "Error: path exists and is not a directory:" "Error: la ruta existe y no es un directorio:") $d" >&2
        exit 1
    fi
    [ -d "$d" ] || MISSING_DIRS+=("$d")
done

if [ "${#MISSING_DIRS[@]}" -eq 0 ]; then
    echo "  • $(tr_msg "Base structure already exists:" "La estructura base ya existe:") $LLAMA_DIR"
else
    run_cmd mkdir -p "${MISSING_DIRS[@]}"
    echo "  • $(tr_msg "Created missing folders under:" "Carpetas faltantes creadas en:") $LLAMA_DIR"
fi
echo "  ◦ $(tr_msg "Models:" "Modelos:") $MODELS_DIR/{vision_models,mtps}"
echo "  ◦ $(tr_msg "Config:" "Config:")  $LLAMA_DIR/{profiles,themes,ngram-cache}"

# Persist paths in .env so docker-compose.yml and llama-ctl both use them
ENV_FILE="$SCRIPT_DIR/.env"
set_env_var() {
    local key="$1"
    local val="$2"
    if [ "$DRY_RUN" = true ]; then
        echo "  ◦ [DRY-RUN] Set ${key}=${val} in $ENV_FILE"
        return 0
    fi
    if [ -f "$ENV_FILE" ]; then
        if grep -q "^${key}=" "$ENV_FILE"; then
            sed -i "s|^${key}=.*|${key}=${val}|" "$ENV_FILE"
        else
            printf '\n%s=%s\n' "$key" "$val" >> "$ENV_FILE"
        fi
    else
        printf '%s=%s\n' "$key" "$val" > "$ENV_FILE"
    fi
}
set_env_var "LLAMA_DIR" "$LLAMA_DIR"
set_env_var "MODELS_DIR" "$MODELS_DIR"
set_env_var "NGRAM_CACHE_DIR" "$NGRAM_CACHE_DIR"

# ------------------------------------------------------------------------------
# Step 3: Save chosen language preference
# ------------------------------------------------------------------------------
echo ""
echo "◆ [3/5] $(tr_msg "Saving language preference..." "Guardando preferencia de idioma...")"
LANG_FILE="$LLAMA_DIR/llama-ctl.lang"
if [ "$DRY_RUN" = true ]; then
    echo "  ◦ [DRY-RUN] Write '$LANG_CODE' to $LANG_FILE"
else
    printf '%s\n' "$LANG_CODE" > "$LANG_FILE"
fi
echo "  • $(tr_msg "Language set to:" "Idioma configurado en:") $LANG_CODE"

# ------------------------------------------------------------------------------
# Step 4: Executable permissions & symlinks in ~/.local/bin
# ------------------------------------------------------------------------------
echo ""
echo "◆ [4/5] $(tr_msg "Linking binaries into ~/.local/bin..." "Creando symlinks en ~/.local/bin...")"
run_cmd chmod +x \
    "$SCRIPT_DIR/llama-ctl.fish" \
    "$SCRIPT_DIR/llm_metrics.py" \
    "$SCRIPT_DIR/lib/state_toml.py" \
    "$SCRIPT_DIR/lib/theme/loader.py" \
    "$SCRIPT_DIR/install.sh"

LOCAL_BIN="$HOME/.local/bin"
run_cmd mkdir -p "$LOCAL_BIN"
run_cmd ln -sfn "$SCRIPT_DIR/llama-ctl.fish" "$LOCAL_BIN/llama-ctl"
run_cmd ln -sfn "$SCRIPT_DIR/llm_metrics.py" "$LOCAL_BIN/metrics"
echo "  • $LOCAL_BIN/llama-ctl -> $SCRIPT_DIR/llama-ctl.fish"
echo "  • $LOCAL_BIN/metrics   -> $SCRIPT_DIR/llm_metrics.py"

# ------------------------------------------------------------------------------
# Step 5: Fish PATH & completions
# ------------------------------------------------------------------------------
echo ""
echo "◆ [5/5] $(tr_msg "Configuring Fish completions & PATH..." "Configurando completions y PATH en Fish...")"
FISH_COMP_DIR="$HOME/.config/fish/completions"
run_cmd mkdir -p "$FISH_COMP_DIR"
run_cmd ln -sfn "$SCRIPT_DIR/completions/llama-ctl.fish" "$FISH_COMP_DIR/llama-ctl.fish"

if command -v fish >/dev/null 2>&1 && [ "$DRY_RUN" = false ]; then
    if ! fish -c 'contains -- "$HOME/.local/bin" $fish_user_paths' >/dev/null 2>&1; then
        fish -c "fish_add_path -U '$HOME/.local/bin'" >/dev/null 2>&1 || true
    fi
fi

echo ""
echo "◆ $(tr_msg "Installation complete." "Instalación completada.")"
echo "  • $(tr_msg "Put your GGUF models in:" "Poné tus modelos GGUF en:") $MODELS_DIR"
echo "  • $(tr_msg "Run:" "Ejecutá:") llama-ctl tune"
