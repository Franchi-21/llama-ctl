# ==============================================================================
# lib/ui/core.fish — Visual primitives, fullscreen fzf, and base prompts
# ==============================================================================

function ui_divider
    echo "$MUTED────────────────────────────────────────────────────────────────────$RESET"
end

function ui_banner --argument-names title subtitle
    echo ""
    echo "$CYAN╭─$RESET $BOLD$title$RESET"
    if test -n "$subtitle"
        echo "$CYAN╰─$RESET $MUTED$subtitle$RESET"
    else
        echo "$CYAN╰──────────────────────────────────────────────────────────────$RESET"
    end
end

function ui_section --argument-names title
    echo ""
    echo "$BLUE──$RESET $BOLD$title$RESET $MUTED────────────────────────────────────────$RESET"
end

function ui_kv --argument-names icon label value
    printf "  %s %s%-20s%s %s\n" "$icon" "$MUTED" "$label" "$RESET" "$value"
end

function ui_val --argument-names val
    switch "$val"
        case on true
            printf "%s%s%s%s" "$GREEN" "$BOLD" "$val" "$RESET"
        case off none ninguno ninguna -1 'solo texto' 'text only' '(sin descripción)' '(no description)'
            printf "%s%s%s" "$MUTED" "$val" "$RESET"
        case auto default
            printf "%s%s%s" "$BLUE" "$val" "$RESET"
        case '*'
            printf "%s%s%s%s" "$CYAN" "$BOLD" "$val" "$RESET"
    end
end

function startllm_fzf
    fzf --ansi \
        --height=100% \
        --layout=reverse \
        --border="$STARTLLM_FZF_BORDER" \
        --border-label-pos=3 \
        --info=inline-right \
        --pointer="$STARTLLM_FZF_POINTER" \
        --marker="$STARTLLM_FZF_MARKER" \
        --separator="$STARTLLM_FZF_SEPARATOR" \
        --scrollbar="$STARTLLM_FZF_SCROLLBAR" \
        --highlight-line \
        --cycle \
        --color="$STARTLLM_FZF_COLOR" \
        $argv
end

function prompt_custom_value --argument-names kind default_val prompt_text example_text
    while true
        read -P "$CYAN$prompt_text$RESET $MUTED("(t "Enter para" "Enter for")" $default_val)$RESET: " raw_custom
        if test $status -ne 0
            echo ""
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se tocó nada." "Cancelled. Nothing changed.")"$RESET"
            return 1
        end
        if test -z "$raw_custom"
            set -g INTERACTIVE_RESULT "$default_val"
            return 0
        end
        set -l parsed (parse_value_by_kind "$kind" "$raw_custom")
        if test $status -eq 0
            set -g INTERACTIVE_RESULT "$parsed"
            return 0
        end
        echo "$RED$STARTLLM_BULLET "(t "Valor inválido" "Invalid value")": '$raw_custom'. "(t "Probá con algo como" "Try something like")" $example_text.$RESET"
    end
end

function get_ref_model_and_vision
    load_container_config true
    load_last_state
    set -l m "$REQUESTED_MODEL"
    if test -z "$m"
        set m (string replace -r '^/models/' '' -- "$CONTAINER_MODEL")
    end
    if test -z "$m"
        set m "$LAST_MODEL_FILE"
    end
    if test -z "$m"
        set m "$DEFAULT_MODEL_FILE"
    end

    set -l v "$REQUESTED_MMPROJ"
    if test "$v" = "none"
        set v ""
    else if test -z "$v"
        set v (string replace -r '^/models/vision_models/' '' -- "$CONTAINER_MMPROJ")
        if test -z "$v"
            set v "$LAST_MMPROJ_FILE"
        end
    end
    compute_model_recommendations "$m" "$v"
end

function run_fzf_menu --argument-names header_text prompt_text
    set -l items $argv[3..-1]
    if command -q fzf
        set -l quick_bind false
        if set -q STARTLLM_QUICK_SEARCH_BIND; and test "$STARTLLM_QUICK_SEARCH_BIND" = "true"
            set quick_bind true
        end
        set -l extra_fzf_args
        set -l footer_txt (t " ↑↓ Navegar · ↵ Elegir · Escribí para filtrar · Esc Volver " " ↑↓ Navigate · ↵ Select · Type to filter · Esc Back ")
        if test "$quick_bind" = "true"
            # --expect prints "ctrl-f" as the first output line even when the
            # query has no matches (exit 1), so we can always detect Ctrl+F.
            set extra_fzf_args $extra_fzf_args --expect=ctrl-f
            set footer_txt (t " ↑↓ Navegar · ↵ Elegir · Escribí para filtrar · Ctrl+F Buscar todo · Esc Volver " " ↑↓ Navigate · ↵ Select · Type to filter · Ctrl+F Search all · Esc Back ")
        end
        if set -q STARTLLM_FZF_QUERY; and test -n "$STARTLLM_FZF_QUERY"
            set extra_fzf_args $extra_fzf_args --query "$STARTLLM_FZF_QUERY"
        end
        set -l fzf_out (printf '%s\n' $items | startllm_fzf --delimiter '|' --with-nth=2 \
            $extra_fzf_args \
            --border-label " $header_text " \
            --preview 'printf "%b\n" {3..}' --preview-window 'down,32%,wrap,border-rounded' --preview-label (t " Detalle " " Details ") \
            --footer "$footer_txt" \
            --prompt "$prompt_text")
        set -l key ""
        set -l sel ""
        if test "$quick_bind" = "true"
            if test (count $fzf_out) -ge 1
                set key "$fzf_out[1]"
            end
            if test "$key" = "ctrl-f"
                set -g INTERACTIVE_RESULT "__QUICK_SEARCH__"
                return 0
            end
            if test (count $fzf_out) -ge 2
                set sel "$fzf_out[2]"
            end
        else if test (count $fzf_out) -ge 1
            set sel "$fzf_out[1]"
        end
        if test -z "$sel"
            return 1
        end
        set -g INTERACTIVE_RESULT (string split -m 1 '|' -- "$sel")[1]
        return 0
    end

    echo ""
    echo "$BOLD$header_text$RESET"
    set -l idx 1
    for item in $items
        set -l parts (string split -m 2 '|' -- "$item")
        echo "  $idx) $parts[2]"
        set idx (math "$idx + 1")
    end
    while true
        read -P (t "Elegí [1-"(count $items)"], ?N para ver ayuda (Enter para 1): " "Choose [1-"(count $items)"], ?N for help (Enter for 1): ") ans
        if test $status -ne 0
            return 1
        end
        if test -z "$ans"
            set ans 1
        end
        if string match -qr '^\?[0-9]+$' -- "$ans"
            set -l hidx (string replace -r '^\?' '' -- "$ans")
            if test "$hidx" -ge 1; and test "$hidx" -le (count $items)
                set -l parts (string split -m 2 '|' -- "$items[$hidx]")
                echo ""
                printf "%b\n" "$parts[3]"
            else
                echo "$RED$STARTLLM_BULLET "(t "Número inválido." "Invalid number.")"$RESET"
            end
            continue
        else if string match -qr '^[0-9]+$' -- "$ans"; and test "$ans" -ge 1; and test "$ans" -le (count $items)
            set -g INTERACTIVE_RESULT (string split -m 1 '|' -- "$items[$ans]")[1]
            return 0
        end
        echo "$RED$STARTLLM_BULLET "(t "Opción inválida." "Invalid option.")"$RESET"
    end
end
