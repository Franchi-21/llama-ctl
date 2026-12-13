# ==============================================================================
# lib/theme/ui.fish — Theme listing and interactive fzf picker (TOML only)
# ==============================================================================

function list_available_themes
    set -l seen
    for dir in "$USER_THEMES_DIR" "$BUILTIN_THEMES_DIR"
        if not test -d "$dir"
            continue
        end
        set -l files
        if command -q fd
            set files (fd --max-depth 1 --type f -e toml . "$dir" 2>/dev/null | sort -f)
        else
            set files (find "$dir" -maxdepth 1 -type f -iname '*.toml' 2>/dev/null | sort -f)
        end
        for f in $files
            set -l base (basename -- "$f")
            set -l stem (string replace -ir '\.toml$' '' -- "$base")
            if not contains -- "$stem" $seen
                set seen $seen "$stem"
                set -l origin "built-in"
                if test "$dir" = "$USER_THEMES_DIR"
                    set origin "user"
                end
                echo "$stem|$f|$origin"
            end
        end
    end
end

function list_themes_table
    set -l rows (list_available_themes)
    ui_banner "$STARTLLM_SECTION_BULLET "(t "Temas disponibles" "Available themes") (t "Activo: $STARTLLM_THEME · Custom en $USER_THEMES_DIR (*.toml)" "Active: $STARTLLM_THEME · Custom in $USER_THEMES_DIR (*.toml)")
    echo ""
    for r in $rows
        set -l parts (string split -m 2 '|' -- "$r")
        set -l tname $parts[1]
        set -l tpath $parts[2]
        set -l torig $parts[3]
        set -l ext (string upper -- (string replace -r '^.*\.' '' -- "$tpath"))
        set -l mark "$MUTED$STARTLLM_SUB_BULLET$RESET"
        if test "$tname" = "$STARTLLM_THEME"
            set mark "$GREEN$STARTLLM_BULLET$RESET"
        end
        printf "  %s %s%-20s%s %s[%s · %s]%s  %s%s%s\n" \
            "$mark" "$BOLD$CYAN" "$tname" "$RESET" "$MAGENTA" "$ext" "$torig" "$RESET" "$MUTED" "$tpath" "$RESET"
    end
    echo ""
    echo "  $MUTED$STARTLLM_SUB_BULLET $CYAN""llama-ctl theme <name|path.toml>$MUTED · $CYAN""llama-ctl theme ls$RESET"
    echo ""
end

function select_theme_interactive
    set -l rows (list_available_themes)
    if test (count $rows) -eq 0
        echo "$RED$STARTLLM_BULLET "(t "No se encontraron temas en $BUILTIN_THEMES_DIR ni $USER_THEMES_DIR." "No themes found in $BUILTIN_THEMES_DIR or $USER_THEMES_DIR.")"$RESET"
        return 1
    end

    set -l items
    for r in $rows
        set -l parts (string split -m 2 '|' -- "$r")
        set -l tname $parts[1]
        set -l tpath $parts[2]
        set -l torig $parts[3]
        set -l ext (string upper -- (string replace -r '^.*\.' '' -- "$tpath"))
        set -l tag ""
        if test "$tname" = "$STARTLLM_THEME"
            set tag " $GREEN$STARTLLM_BULLET "(t "actual" "active")"$RESET"
        end
        set -l preview (python3 "$SCRIPT_DIR/lib/theme/loader.py" --preview "$tpath" 2>/dev/null)
        if test -z "$preview"
            set preview "$STARTLLM_SECTION_BULLET $tname ($tpath)"
        end
        set items $items (printf "%s|%s%s%s %s%-22s%s %s[%s · %s]%s%s|%s" \
            "$tname" "$MAGENTA" "$STARTLLM_BULLET" "$RESET" "$BOLD$CYAN" "$tname" "$RESET" "$MUTED" "$ext" "$torig" "$RESET" "$tag" "$preview")
    end

    set -l prev_bind "$STARTLLM_QUICK_SEARCH_BIND"
    set -g STARTLLM_QUICK_SEARCH_BIND "false"
    run_fzf_menu (t "$STARTLLM_SECTION_BULLET Elegí un tema (TOML · custom en ~/.llama/themes/)" "$STARTLLM_SECTION_BULLET Choose a theme (TOML · custom in ~/.llama/themes/)") (t "$STARTLLM_SECTION_BULLET Tema ❯ " "$STARTLLM_SECTION_BULLET Theme ❯ ") $items
    set -l rc $status
    set -g STARTLLM_QUICK_SEARCH_BIND "$prev_bind"

    if test $rc -ne 0
        echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se cambió el tema." "Cancelled. Theme unchanged.")"$RESET"
        return 1
    end

    save_startllm_theme "$INTERACTIVE_RESULT"; or return 1
    echo "$GREEN$STARTLLM_BULLET "(t "Tema aplicado:" "Theme applied:")" $BOLD$STARTLLM_THEME$RESET"
    return 0
end
