# ==============================================================================
# i18n.fish — Spanish / English localization for llama-ctl
# ==============================================================================

set -l _base_dir "$HOME/.llama"
if set -q LLAMA_BASE_DIR; and test -n "$LLAMA_BASE_DIR"
    set _base_dir "$LLAMA_BASE_DIR"
end
set LANG_PREF_FILE "$_base_dir/llama-ctl.lang"
set LEGACY_LANG_PREF_FILE "$_base_dir/startllm.lang"

function normalize_lang --argument-names raw
    set -l low (string lower -- (string trim -- "$raw"))
    switch "$low"
        case en eng english inglés ingles
            echo "en"
            return 0
        case es spa esp spanish español espanol
            echo "es"
            return 0
        case '*'
            return 1
    end
end

function init_startllm_lang
    if set -q STARTLLM_LANG; and test -n "$STARTLLM_LANG"
        set -l norm (normalize_lang "$STARTLLM_LANG")
        if test $status -eq 0
            set -g STARTLLM_LANG "$norm"
            return 0
        end
    end
    for pref in "$LANG_PREF_FILE" "$LEGACY_LANG_PREF_FILE"
        if test -f "$pref"
            set -l saved (string trim -- (cat "$pref" 2>/dev/null | head -n 1))
            set -l norm (normalize_lang "$saved")
            if test $status -eq 0
                set -g STARTLLM_LANG "$norm"
                return 0
            end
        end
    end
    set -g STARTLLM_LANG "es"
end

function save_startllm_lang --argument-names lang_code
    set -l norm (normalize_lang "$lang_code")
    if test $status -ne 0
        return 1
    end
    mkdir -p (dirname -- "$LANG_PREF_FILE") 2>/dev/null
    printf "%s\n" "$norm" > "$LANG_PREF_FILE"
    set -g STARTLLM_LANG "$norm"
    return 0
end

function is_en
    test "$STARTLLM_LANG" = "en"
end

function t --argument-names es_text en_text
    if test "$STARTLLM_LANG" = "en"
        printf "%s" "$en_text"
    else
        printf "%s" "$es_text"
    end
end

function lang_display_name --argument-names code
    if test "$code" = "en"
        echo "English (en)"
    else
        echo "Español (es)"
    end
end

function select_lang_interactive
    set -l cur "$STARTLLM_LANG"
    set -l es_tag ""
    set -l en_tag ""
    if test "$cur" = "es"
        set es_tag " $GREEN● "(t "actual" "active")"$RESET"
    else
        set en_tag " $GREEN● "(t "actual" "active")"$RESET"
    end

    set -l opts \
        "es|$BOLD$CYAN""es""$RESET          Español (Argentina / ES)$es_tag" \
        "en|$BOLD$CYAN""en""$RESET          English (EN)$en_tag"

    set -l picked ""
    if command -q fzf
        set -l sel (printf '%s\n' $opts | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $STARTLLM_SECTION_BULLET "(t "Idioma de llama-ctl" "llama-ctl Language")" " \
            --header (t "Elegí el idioma de la interfaz (se guarda en $LANG_PREF_FILE)" "Choose the CLI interface language (saved to $LANG_PREF_FILE)") \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Esc Cancelar " " ↑↓ Navigate · ↵ Select · Esc Cancel ") \
            --prompt (t "$STARTLLM_BULLET Idioma ❯ " "$STARTLLM_BULLET Language ❯ "))
        if test $status -ne 0; or test -z "$sel"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se cambió el idioma." "Cancelled. Language unchanged.")"$RESET"
            return 1
        end
        set picked (string split -m 1 '|' -- "$sel")[1]
    else
        echo "$STARTLLM_SECTION_BULLET "(t "Elegí el idioma:" "Choose language:")
        echo "  1) Español (es)"
        echo "  2) English (en)"
        read -P (t "Elegí [1-2]: " "Choose [1-2]: ") ans
        switch "$ans"
            case 1 es
                set picked "es"
            case 2 en
                set picked "en"
            case '*'
                return 1
        end
    end

    save_startllm_lang "$picked"; or return 1
    echo "$GREEN$STARTLLM_BULLET "(t "Idioma configurado en:" "Language set to:")" $BOLD"(lang_display_name "$STARTLLM_LANG")"$RESET"
    return 0
end

init_startllm_lang
