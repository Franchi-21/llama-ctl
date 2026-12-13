# ==============================================================================
# lib/theme.fish — TOML theme manager for llama-ctl
# ==============================================================================

set -l _theme_base "$HOME/.llama"
if set -q LLAMA_BASE_DIR; and test -n "$LLAMA_BASE_DIR"
    set _theme_base "$LLAMA_BASE_DIR"
end
set BUILTIN_THEMES_DIR "$SCRIPT_DIR/themes"
set USER_THEMES_DIR "$_theme_base/themes"
set THEME_PREF_FILE "$_theme_base/llama-ctl.theme"
set LEGACY_THEME_PREF_FILE "$_theme_base/startllm.theme"

set -g STARTLLM_THEME "tokyo-night"
set -g STARTLLM_FZF_COLOR "bg+:#24283b,fg:#c0caf5,fg+:#ffffff,hl:#7dcfff,hl+:#7dcfff:bold,border:#565f89,label:#7aa2f7:bold,header:#a9b1d6,prompt:#bb9af7:bold,pointer:#7dcfff:bold,marker:#9ece6a:bold,info:#565f89,separator:#3b4261,gutter:#1f2335,preview-border:#565f89,preview-label:#9ece6a:bold,footer:#565f89"
set -g STARTLLM_FZF_BORDER "rounded"
set -g STARTLLM_FZF_POINTER "▶"
set -g STARTLLM_FZF_MARKER "✓"
set -g STARTLLM_FZF_SCROLLBAR "▌"
set -g STARTLLM_FZF_SEPARATOR "─"
set -g STARTLLM_BULLET "•"
set -g STARTLLM_SUB_BULLET "◦"
set -g STARTLLM_SECTION_BULLET "◆"

function resolve_theme_file --argument-names spec
    set -l cleaned (string trim -- "$spec")
    if test -z "$cleaned"
        return 1
    end
    set -l low (string lower -- "$cleaned")
    if contains -- "$low" none off system rice default-terminal
        set cleaned "terminal"
    end
    if test -f "$cleaned"; and string match -qi '*.toml' -- "$cleaned"
        echo "$cleaned"
        return 0
    end
    for dir in "$USER_THEMES_DIR" "$BUILTIN_THEMES_DIR"
        if test -f "$dir/$cleaned.toml"
            echo "$dir/$cleaned.toml"
            return 0
        end
        if test -f "$dir/$cleaned"; and string match -qi '*.toml' -- "$dir/$cleaned"
            echo "$dir/$cleaned"
            return 0
        end
    end
    return 1
end

function apply_startllm_theme --argument-names spec
    set -l tfile (resolve_theme_file "$spec")
    if test $status -ne 0
        return 1
    end
    if not command -q python3
        return 1
    end
    set -l kv_lines (python3 "$SCRIPT_DIR/lib/theme/loader.py" --env "$tfile" 2>/dev/null)
    if test $status -ne 0 -o (count $kv_lines) -eq 0
        return 1
    end

    for line in $kv_lines
        set -l kv (string split -m 1 '=' -- "$line")
        if test (count $kv) -ne 2
            continue
        end
        switch "$kv[1]"
            case THEME_NAME
                set -g STARTLLM_THEME "$kv[2]"
            case CLI_CYAN
                set -g CYAN (set_color "$kv[2]")
            case CLI_BLUE
                set -g BLUE (set_color "$kv[2]")
            case CLI_MAGENTA
                set -g MAGENTA (set_color "$kv[2]")
            case CLI_GREEN
                set -g GREEN (set_color "$kv[2]")
            case CLI_YELLOW
                set -g YELLOW (set_color "$kv[2]")
            case CLI_RED
                set -g RED (set_color "$kv[2]")
            case CLI_WHITE
                set -g WHITE (set_color "$kv[2]")
            case CLI_MUTED
                set -g MUTED (set_color "$kv[2]")
            case FZF_COLOR
                set -g STARTLLM_FZF_COLOR "$kv[2]"
            case STYLE_BORDER
                set -g STARTLLM_FZF_BORDER "$kv[2]"
            case STYLE_POINTER
                set -g STARTLLM_FZF_POINTER "$kv[2]"
            case STYLE_MARKER
                set -g STARTLLM_FZF_MARKER "$kv[2]"
            case STYLE_SCROLLBAR
                set -g STARTLLM_FZF_SCROLLBAR "$kv[2]"
            case STYLE_SEPARATOR
                set -g STARTLLM_FZF_SEPARATOR "$kv[2]"
            case STYLE_BULLET
                set -g STARTLLM_BULLET "$kv[2]"
            case STYLE_SUB_BULLET
                set -g STARTLLM_SUB_BULLET "$kv[2]"
            case STYLE_SECTION_BULLET
                set -g STARTLLM_SECTION_BULLET "$kv[2]"
        end
    end
    return 0
end

function save_startllm_theme --argument-names spec
    set -l tfile (resolve_theme_file "$spec")
    if test $status -ne 0
        return 1
    end
    apply_startllm_theme "$tfile"; or return 1
    mkdir -p (dirname -- "$THEME_PREF_FILE") 2>/dev/null
    printf "%s\n" "$spec" > "$THEME_PREF_FILE"
    return 0
end

function init_startllm_theme
    if set -q LLAMA_CTL_THEME_OVERRIDE; and test -n "$LLAMA_CTL_THEME_OVERRIDE"
        apply_startllm_theme "$LLAMA_CTL_THEME_OVERRIDE"; and return 0
    end
    if set -q STARTLLM_THEME_OVERRIDE; and test -n "$STARTLLM_THEME_OVERRIDE"
        apply_startllm_theme "$STARTLLM_THEME_OVERRIDE"; and return 0
    end
    for pref in "$THEME_PREF_FILE" "$LEGACY_THEME_PREF_FILE"
        if test -f "$pref"
            set -l saved (string trim -- (cat "$pref" 2>/dev/null | head -n 1))
            if test -n "$saved"
                apply_startllm_theme "$saved"; and return 0
            end
        end
    end
    apply_startllm_theme "tokyo-night" >/dev/null 2>&1
end

source "$SCRIPT_DIR/lib/theme/ui.fish"
init_startllm_theme
