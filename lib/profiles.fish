function validate_profile_name --argument-names raw
    set -l cleaned (string trim -- "$raw")
    if test -z "$cleaned"
        return 1
    end
    if test (string length -- "$cleaned") -gt 64
        return 1
    end
    if string match -qr '^[A-Za-z0-9][A-Za-z0-9._-]*$' -- "$cleaned"
        if string match -q '*..*' -- "$cleaned"
            return 1
        end
        echo "$cleaned"
        return 0
    end
    return 1
end

function profile_file_path --argument-names name
    echo "$PROFILES_DIR/$name.toml"
end

function list_profile_names
    if not test -d "$PROFILES_DIR"
        return 0
    end
    set -l files
    if command -q fd
        set files (fd --type f --max-depth 1 --extension toml . "$PROFILES_DIR" 2>/dev/null | sort)
    else
        set files (find "$PROFILES_DIR" -maxdepth 1 -type f -name '*.toml' 2>/dev/null | sort)
    end
    for f in $files
        basename "$f" .toml
    end
end

function read_profile_meta --argument-names pfile key
    if not test -f "$pfile"
        return 1
    end
    python3 "$SCRIPT_DIR/lib/state_toml.py" --get "$pfile" "$key" 2>/dev/null
    return $status
end

function format_profile_summary_line --argument-names name
    set -l pfile (profile_file_path "$name")
    set -l p_desc (read_profile_meta "$pfile" "PROFILE_DESC")
    set -l p_router (read_profile_meta "$pfile" "LAST_ROUTER_MODE")
    set -l p_model (read_profile_meta "$pfile" "LAST_MODEL_FILE")
    set -l p_ctx (read_profile_meta "$pfile" "LAST_CTX_SIZE")
    set -l p_bk (read_profile_meta "$pfile" "LAST_BACKEND")
    set -l p_cmoe (read_profile_meta "$pfile" "LAST_CPU_MOE")
    set -l p_ncmoe (read_profile_meta "$pfile" "LAST_N_CPU_MOE")
    set -l p_spec (read_profile_meta "$pfile" "LAST_SPEC_TYPE")
    set -l p_mtp (read_profile_meta "$pfile" "LAST_MTP_FILE")
    set -l p_think (read_profile_meta "$pfile" "LAST_THINK")

    set -l m_lbl ""
    if test "$p_router" = "true"
        set m_lbl "Router"
    else if test -n "$p_model"
        set m_lbl (model_display_name "$p_model")
    else
        set m_lbl (t "(sin modelo)" "(no model)")
    end

    set -l tags
    if test -n "$p_ctx"; and test "$p_router" != "true"
        set tags $tags "ctx:$p_ctx"
    end
    if test -n "$p_bk"
        set tags $tags "$p_bk"
    end
    if test "$p_cmoe" = "on"
        set tags $tags "cpu-moe"
    else if test -n "$p_ncmoe" -a "$p_ncmoe" != "0"
        set tags $tags "ncmoe:$p_ncmoe"
    end
    if test -n "$p_mtp"
        set tags $tags "mtp"
    else if test -n "$p_spec" -a "$p_spec" != "none"
        set tags $tags "$p_spec"
    end
    if test -n "$p_think" -a "$p_think" != "off" -a "$p_think" != "default"
        set tags $tags "think:$p_think"
    end

    set -l tag_str (string join ' · ' -- $tags)
    if test -n "$p_desc"
        printf "%s%-18s%s  %s  %s[%s · %s]%s" "$BOLD$CYAN" "$name" "$RESET" "$p_desc" "$MUTED" "$m_lbl" "$tag_str" "$RESET"
    else
        printf "%s%-18s%s  %s[%s · %s]%s" "$BOLD$CYAN" "$name" "$RESET" "$MUTED" "$m_lbl" "$tag_str" "$RESET"
    end
end

function format_profile_preview --argument-names name
    set -l pfile (profile_file_path "$name")
    set -l p_desc (read_profile_meta "$pfile" "PROFILE_DESC")
    set -l p_upd (read_profile_meta "$pfile" "PROFILE_UPDATED")
    set -l p_router (read_profile_meta "$pfile" "LAST_ROUTER_MODE")
    set -l p_model (read_profile_meta "$pfile" "LAST_MODEL_FILE")
    set -l p_mmproj (read_profile_meta "$pfile" "LAST_MMPROJ_FILE")
    set -l p_ctx (read_profile_meta "$pfile" "LAST_CTX_SIZE")
    set -l p_ngl (read_profile_meta "$pfile" "LAST_NGL")
    set -l p_bk (read_profile_meta "$pfile" "LAST_BACKEND")
    set -l p_port (read_profile_meta "$pfile" "LAST_PORT")
    set -l p_cmoe (read_profile_meta "$pfile" "LAST_CPU_MOE")
    set -l p_ncmoe (read_profile_meta "$pfile" "LAST_N_CPU_MOE")
    set -l p_spec (read_profile_meta "$pfile" "LAST_SPEC_TYPE")
    set -l p_mtp (read_profile_meta "$pfile" "LAST_MTP_FILE")
    set -l p_ng_n (read_profile_meta "$pfile" "LAST_NGRAM_N")
    set -l p_ng_m (read_profile_meta "$pfile" "LAST_NGRAM_M")
    set -l p_ng_hits (read_profile_meta "$pfile" "LAST_NGRAM_MIN_HITS")
    set -l p_lcs (read_profile_meta "$pfile" "LAST_NGRAM_CACHE_STATIC")
    set -l p_lcd (read_profile_meta "$pfile" "LAST_NGRAM_CACHE_DYNAMIC")
    set -l p_kvk (read_profile_meta "$pfile" "LAST_KV_K")
    set -l p_kvv (read_profile_meta "$pfile" "LAST_KV_V")
    set -l p_fa (read_profile_meta "$pfile" "LAST_FLASH_ATTN")
    set -l p_b (read_profile_meta "$pfile" "LAST_BATCH")
    set -l p_ub (read_profile_meta "$pfile" "LAST_UBATCH")
    set -l p_t (read_profile_meta "$pfile" "LAST_THREADS")
    set -l p_tb (read_profile_meta "$pfile" "LAST_THREADS_BATCH")
    set -l p_think (read_profile_meta "$pfile" "LAST_THINK")
    set -l p_temp (read_profile_meta "$pfile" "LAST_TEMP")
    set -l p_idle (read_profile_meta "$pfile" "LAST_SLEEP_IDLE")
    set -l p_extra (read_profile_meta "$pfile" "LAST_EXTRA_ARGS")

    set -l lines "$STARTLLM_SECTION_BULLET "(t "Perfil:" "Profile:")" $name"
    if test -n "$p_desc"
        set lines $lines "$STARTLLM_SUB_BULLET "(t "Descripción:" "Description:")" $p_desc"
    end
    if test -n "$p_upd"
        set lines $lines "$STARTLLM_SUB_BULLET "(t "Guardado:" "Saved:")" $p_upd"
    end
    set lines $lines ""
    if test "$p_router" = "true"
        set lines $lines "$STARTLLM_BULLET "(t "Modo: Router multi-modelo" "Mode: Multi-model Router")
    else
        set lines $lines "$STARTLLM_BULLET "(t "Modelo:" "Model:")" $p_model"
        if test -n "$p_mmproj"
            set lines $lines "$STARTLLM_BULLET "(t "Visión:" "Vision:")" $p_mmproj"
        end
    end
    set lines $lines "$STARTLLM_BULLET Ctx: $p_ctx · NGL: $p_ngl · KV: $p_kvk/$p_kvv · FA: $p_fa"
    if test "$p_cmoe" = "on" -o (test -n "$p_ncmoe" -a "$p_ncmoe" != "0"; and echo 1; or echo 0) = "1"
        set lines $lines "$STARTLLM_BULLET MoE: cpu-moe=$p_cmoe · n-cpu-moe=$p_ncmoe"
    end
    if test -n "$p_mtp"
        set lines $lines "$STARTLLM_BULLET Speculative: $p_spec (MTP: $p_mtp)"
    else if test -n "$p_spec" -a "$p_spec" != "none"
        set -l ng_detail "$p_spec"
        if test -n "$p_ng_n" -a "$p_ng_n" != "auto"
            set ng_detail "$ng_detail n=$p_ng_n"
        end
        if test -n "$p_ng_m" -a "$p_ng_m" != "auto"
            set ng_detail "$ng_detail m=$p_ng_m"
        end
        if test -n "$p_ng_hits" -a "$p_ng_hits" != "auto"
            set ng_detail "$ng_detail hits=$p_ng_hits"
        end
        if test -n "$p_lcs"
            set ng_detail "$ng_detail lcs=$p_lcs"
        end
        if test -n "$p_lcd"
            set ng_detail "$ng_detail lcd=$p_lcd"
        end
        set lines $lines "$STARTLLM_BULLET Speculative: $ng_detail"
    end
    set lines $lines "$STARTLLM_BULLET Backend: $p_bk · "(t "Puerto:" "Port:")" $p_port · Batch: $p_b/$p_ub · Threads: $p_t/$p_tb"
    set lines $lines "$STARTLLM_BULLET Think: $p_think · Temp: $p_temp · Idle: $p_idle"
    if test -n "$p_extra"
        set lines $lines "$STARTLLM_BULLET Extra: $p_extra"
    end
    string join '\n' -- $lines
end

function list_profiles_table
    set -l names (list_profile_names)
    if test (count $names) -eq 0
        echo "$YELLOW$STARTLLM_BULLET "(t "Todavía no hay perfiles guardados en $PROFILES_DIR." "No saved profiles yet in $PROFILES_DIR.")"$RESET"
        echo "$MUTED$STARTLLM_SUB_BULLET$RESET "(t "Guardá uno con: llama-ctl profile save <nombre>" "Save one with: llama-ctl profile save <name>")
        return 0
    end

    ui_banner "$STARTLLM_SECTION_BULLET "(t "Perfiles guardados" "Saved profiles") "$PROFILES_DIR ("(count $names)" "(t "perfiles" "profiles")")"
    echo ""
    for n in $names
        set -l pfile (profile_file_path "$n")
        set -l p_desc (read_profile_meta "$pfile" "PROFILE_DESC")
        set -l p_router (read_profile_meta "$pfile" "LAST_ROUTER_MODE")
        set -l p_model (read_profile_meta "$pfile" "LAST_MODEL_FILE")
        set -l p_ctx (read_profile_meta "$pfile" "LAST_CTX_SIZE")
        set -l p_bk (read_profile_meta "$pfile" "LAST_BACKEND")
        set -l p_spec (read_profile_meta "$pfile" "LAST_SPEC_TYPE")
        set -l p_cmoe (read_profile_meta "$pfile" "LAST_CPU_MOE")

        set -l m_lbl (test "$p_router" = "true"; and echo "Router"; or model_display_name "$p_model")
        set -l extras "$p_bk"
        if test "$p_router" != "true" -a -n "$p_ctx"
            set extras "$extras · ctx=$p_ctx"
        end
        if test "$p_cmoe" = "on"
            set extras "$extras · cpu-moe"
        end
        if test -n "$p_spec" -a "$p_spec" != "none"
            set extras "$extras · $p_spec"
        end

        if test -n "$p_desc"
            printf "  %s%s%s %s%-18s%s %s  %s[%s · %s]%s\n" \
                "$MAGENTA" "$STARTLLM_BULLET" "$RESET" "$BOLD$CYAN" "$n" "$RESET" "$p_desc" "$MUTED" "$m_lbl" "$extras" "$RESET"
        else
            printf "  %s%s%s %s%-18s%s %s%s%s  %s[%s · %s]%s\n" \
                "$MAGENTA" "$STARTLLM_BULLET" "$RESET" "$BOLD$CYAN" "$n" "$RESET" "$MUTED" (t "(sin descripción)" "(no description)") "$RESET" "$MUTED" "$m_lbl" "$extras" "$RESET"
        end
    end
    echo ""
    echo "  $MUTED$STARTLLM_SUB_BULLET $CYAN""llama-ctl load <name>$MUTED · $CYAN""llama-ctl edit <name>$MUTED · $CYAN""llama-ctl copy <name>$MUTED · $CYAN""llama-ctl profile show <name>$MUTED · $CYAN""llama-ctl profile rm <name>$RESET"
    echo ""
end

function show_profile_detail --argument-names name
    set -l pfile (profile_file_path "$name")
    if not test -f "$pfile"
        echo "$RED$STARTLLM_BULLET "(t "No existe el perfil '$name' en $PROFILES_DIR." "Profile '$name' does not exist in $PROFILES_DIR.")"$RESET"
        return 1
    end
    printf "%b\n" (format_profile_preview "$name")
    return 0
end

function select_profile_interactive --argument-names header_title prompt_label
    set -l names (list_profile_names)
    if test (count $names) -eq 0
        echo "$YELLOW$STARTLLM_BULLET "(t "No hay perfiles guardados en $PROFILES_DIR." "No saved profiles in $PROFILES_DIR.")"$RESET"
        echo "$MUTED$STARTLLM_SUB_BULLET$RESET "(t "Creá uno con: llama-ctl profile save <nombre>" "Create one with: llama-ctl profile save <name>")
        return 1
    end

    set -l items
    for n in $names
        set -l summary (format_profile_summary_line "$n")
        set -l preview (format_profile_preview "$n" | string replace -a '|' '/')
        set summary (string replace -a '|' '/' -- "$summary")
        set items $items "$n|$summary|$preview"
    end

    run_fzf_menu "$header_title" "$prompt_label" $items; or return 1
    return 0
end

function save_named_profile --argument-names name desc
    set -l valid_name (validate_profile_name "$name")
    if test $status -ne 0
        echo "$RED$STARTLLM_BULLET "(t "Nombre de perfil inválido '$name'. Usá letras, números, '.', '_' o '-' (máx. 64 chars)." "Invalid profile name '$name'. Use letters, numbers, '.', '_' or '-' (max 64 chars).")"$RESET"
        return 1
    end

    mkdir -p "$PROFILES_DIR"; or return 1
    set -l pfile (profile_file_path "$valid_name")
    set -l final_desc (string trim -- "$desc")
    set final_desc (string replace -a \n ' ' -- "$final_desc")

    if test -f "$pfile"; and test -z "$final_desc"; and test "$HAS_PROFILE_DESC" != "true"
        set -l prev_desc (read_profile_meta "$pfile" "PROFILE_DESC")
        if test -n "$prev_desc"
            set final_desc "$prev_desc"
        end
    end

    set -l now_ts (date '+%Y-%m-%d %H:%M')
    begin
        printf "PROFILE_NAME=%s\n" "$valid_name"
        printf "PROFILE_DESC=%s\n" "$final_desc"
        printf "PROFILE_UPDATED=%s\n" "$now_ts"
        emit_state_kv
    end | python3 "$SCRIPT_DIR/lib/state_toml.py" --write "$pfile"; or return 1

    echo "$GREEN$STARTLLM_BULLET "(t "Perfil '$BOLD$valid_name$RESET$GREEN' guardado en $pfile" "Profile '$BOLD$valid_name$RESET$GREEN' saved to $pfile")"$RESET"
    if test -n "$final_desc"
        echo "$STARTLLM_SUB_BULLET "(t "Descripción:" "Description:")" $final_desc"
    end
    echo "$STARTLLM_SUB_BULLET Config: "(format_active_params)
    return 0
end

function prompt_save_profile_after_launch
    if not isatty stdin
        return 0
    end
    echo ""
    read -P (t "$STARTLLM_BULLET ¿Querés guardar esta configuración como un perfil con nombre? [s/N]: " "$STARTLLM_BULLET Save this configuration as a named profile? [y/N]: ") ask_save_prof
    if test $status -ne 0; or not string match -qi -r '^(s|y)' -- "$ask_save_prof"
        return 0
    end
    read -P (t "$STARTLLM_BULLET Nombre del perfil: " "$STARTLLM_BULLET Profile name: ") new_p_name
    if test $status -ne 0 -o -z "$new_p_name"
        echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se guardó ningún perfil." "Cancelled. No profile saved.")"$RESET"
        return 0
    end
    set -l prev_d ""
    set -l pf_chk (profile_file_path "$new_p_name")
    if test -f "$pf_chk"
        set prev_d (read_profile_meta "$pf_chk" "PROFILE_DESC")
    end
    set -l new_p_desc ""
    if test -n "$prev_d"
        read -P (t "$STARTLLM_SUB_BULLET Descripción (Enter para mantener '$prev_d'): " "$STARTLLM_SUB_BULLET Description (Enter to keep '$prev_d'): ") new_p_desc
    else
        read -P (t "$STARTLLM_SUB_BULLET Descripción opcional (Enter para omitir): " "$STARTLLM_SUB_BULLET Optional description (Enter to skip): ") new_p_desc
    end
    if test $status -ne 0
        echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado." "Cancelled.")"$RESET"
        return 0
    end
    set -l prev_has_desc "$HAS_PROFILE_DESC"
    if test -n "$new_p_desc"
        set -g HAS_PROFILE_DESC true
    else
        set -g HAS_PROFILE_DESC false
    end
    save_named_profile "$new_p_name" "$new_p_desc"
    set -g HAS_PROFILE_DESC "$prev_has_desc"
    return 0
end

function delete_named_profile --argument-names name
    set -l pfile (profile_file_path "$name")
    if not test -f "$pfile"
        echo "$RED$STARTLLM_BULLET "(t "No existe el perfil '$name'." "Profile '$name' does not exist.")"$RESET"
        return 1
    end
    read -P (t "$STARTLLM_BULLET ¿Borrar el perfil '$name'? [s/N]: " "$STARTLLM_BULLET Delete profile '$name'? [y/N]: ") confirm_del
    if not string match -qi -r '^(s|y)' -- "$confirm_del"
        echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se borró nada." "Cancelled. Nothing deleted.")"$RESET"
        return 0
    end
    rm -f "$pfile"; or return 1
    echo "$GREEN$STARTLLM_BULLET "(t "Perfil '$name' eliminado." "Profile '$name' deleted.")"$RESET"
    return 0
end

function next_sequential_profile_name --argument-names base_name
    set -l prefix "$base_name"
    set -l sep "-"
    set -l start_num 1
    set -l pad_len 0

    set -l m (string match -r '^(.*)([-_])([0-9]+)$' -- "$base_name")
    if test (count $m) -ge 4
        set prefix "$m[2]"
        set sep "$m[3]"
        set -l num_str "$m[4]"
        set pad_len (string length -- "$num_str")
        set -l stripped (string replace -r '^0+' '' -- "$num_str")
        if test -z "$stripped"
            set stripped 0
        end
        set start_num (math "$stripped + 1")
    end

    set -l n $start_num
    while true
        set -l num_fmt "$n"
        if test "$pad_len" -gt 1
            set num_fmt (printf "%0*d" "$pad_len" "$n")
        end
        set -l candidate "$prefix$sep$num_fmt"
        if not test -f (profile_file_path "$candidate")
            echo "$candidate"
            return 0
        end
        set n (math "$n + 1")
    end
end

function _write_profile_clone --argument-names src_file dst_name custom_desc
    set -l dst_file (profile_file_path "$dst_name")
    set -l now_ts (date '+%Y-%m-%d %H:%M')
    if test "$HAS_PROFILE_DESC" = "true"
        set -l final_desc (string trim -- "$custom_desc")
        set final_desc (string replace -a \n ' ' -- "$final_desc")
        python3 "$SCRIPT_DIR/lib/state_toml.py" --clone "$src_file" "$dst_file" "$dst_name" "$now_ts" --desc "$final_desc"
    else
        python3 "$SCRIPT_DIR/lib/state_toml.py" --clone "$src_file" "$dst_file" "$dst_name" "$now_ts"
    end
end

function copy_profile_sequence --argument-names src_name target_or_count custom_desc
    if test -z "$src_name"
        select_profile_interactive (t "$STARTLLM_SECTION_BULLET Elegí un perfil para copiar" "$STARTLLM_SECTION_BULLET Choose a profile to copy") (t "$STARTLLM_BULLET Copiar ❯ " "$STARTLLM_BULLET Copy ❯ "); or return 1
        set src_name "$INTERACTIVE_RESULT"
    end

    set -l src_file (profile_file_path "$src_name")
    if not test -f "$src_file"
        echo "$RED$STARTLLM_BULLET "(t "No existe el perfil '$src_name' en $PROFILES_DIR." "Profile '$src_name' does not exist in $PROFILES_DIR.")"$RESET"
        return 1
    end

    mkdir -p "$PROFILES_DIR"; or return 1

    set -l mode_arg (string trim -- "$target_or_count")
    set -l should_prompt false
    if test "$target_or_count" = "__PROMPT__"
        set should_prompt true
    else if test -z "$mode_arg"
        set should_prompt true
    end
    if test "$should_prompt" = "true"
        set -l suggested (next_sequential_profile_name "$src_name")
        if isatty stdin
            read -P (t "$STARTLLM_BULLET Nombre destino o cantidad en sucesión (Enter para '$suggested', ej: 3 o nuevo-nombre): " "$STARTLLM_BULLET Target name or sequential count (Enter for '$suggested', e.g. 3 or new-name): ") ans_copy
            if test $status -ne 0
                echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado." "Cancelled.")"$RESET"
                return 0
            end
            set mode_arg (string trim -- "$ans_copy")
            if test -z "$mode_arg"
                set mode_arg "$suggested"
            end
        else
            set mode_arg "$suggested"
        end
    end

    if string match -qr '^[0-9]+$' -- "$mode_arg"
        set -l qty "$mode_arg"
        if test "$qty" -le 0 -o "$qty" -gt 50
            echo "$RED$STARTLLM_BULLET "(t "Cantidad inválida '$qty' (usá entre 1 y 50)." "Invalid count '$qty' (use 1 to 50).")"$RESET"
            return 1
        end
        set -l created
        set -l cur_seed "$src_name"
        for _idx in (seq 1 $qty)
            set -l next_n (next_sequential_profile_name "$cur_seed")
            _write_profile_clone "$src_file" "$next_n" "$custom_desc"; or return 1
            set created $created "$next_n"
            set cur_seed "$next_n"
        end
        echo "$GREEN$STARTLLM_BULLET "(t "Copiado '$BOLD$src_name$RESET$GREEN' en sucesión ($qty):" "Cloned '$BOLD$src_name$RESET$GREEN' sequentially ($qty):")" $BOLD"(string join ', ' -- $created)"$RESET"
        return 0
    end

    set -l valid_dst (validate_profile_name "$mode_arg")
    if test $status -ne 0
        echo "$RED$STARTLLM_BULLET "(t "Nombre de perfil inválido '$mode_arg'." "Invalid profile name '$mode_arg'.")"$RESET"
        return 1
    end

    set -l dst_file (profile_file_path "$valid_dst")
    if test -f "$dst_file"
        set -l seq_fallback (next_sequential_profile_name "$valid_dst")
        if isatty stdin
            read -P (t "$STARTLLM_BULLET Ya existe '$valid_dst'. ¿Usar siguiente en sucesión '$seq_fallback'? [S/n]: " "$STARTLLM_BULLET '$valid_dst' already exists. Use next sequential name '$seq_fallback'? [Y/n]: ") seq_ans
            if test $status -ne 0
                echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado." "Cancelled.")"$RESET"
                return 0
            end
            if test -z "$seq_ans"; or string match -qi -r '^(s|y)' -- "$seq_ans"
                set valid_dst "$seq_fallback"
            else
                echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se sobrescribió '$valid_dst'." "Cancelled. Did not overwrite '$valid_dst'.")"$RESET"
                return 0
            end
        else
            set valid_dst "$seq_fallback"
        end
    end

    _write_profile_clone "$src_file" "$valid_dst" "$custom_desc"; or return 1
    echo "$GREEN$STARTLLM_BULLET "(t "Perfil '$BOLD$src_name$RESET$GREEN' copiado como '$BOLD$valid_dst$RESET$GREEN' en" "Profile '$BOLD$src_name$RESET$GREEN' copied as '$BOLD$valid_dst$RESET$GREEN' at")" "(profile_file_path "$valid_dst")"$RESET"
    return 0
end

function apply_profile_to_requested --argument-names name force_replace
    set -l pfile (profile_file_path "$name")
    if not test -f "$pfile"
        echo "$RED$STARTLLM_BULLET "(t "No existe el perfil '$name' en $PROFILES_DIR." "Profile '$name' does not exist in $PROFILES_DIR.")"$RESET"
        return 1
    end

    load_state_from_file "$pfile"

    # When force_replace=true (e.g. from tune), clear any prior REQUESTED_* values
    if test "$force_replace" = "true"
        for rk in \
            REQUESTED_MODEL REQUESTED_MMPROJ REQUESTED_MMPROJ_OFFLOAD \
            REQUESTED_MTP REQUESTED_SPEC_TYPE REQUESTED_MTP_NGL REQUESTED_MTP_N_MAX REQUESTED_MTP_N_MIN REQUESTED_MTP_P_MIN \
            REQUESTED_NGRAM_N REQUESTED_NGRAM_M REQUESTED_NGRAM_MIN_HITS \
            REQUESTED_NGRAM_CACHE_STATIC REQUESTED_NGRAM_CACHE_DYNAMIC \
            REQUESTED_CTX REQUESTED_NGL REQUESTED_THINK REQUESTED_REASONING_FORMAT \
            REQUESTED_CPU_MOE REQUESTED_N_CPU_MOE REQUESTED_MOE_CACHE_MIB REQUESTED_OVERRIDE_TENSOR \
            REQUESTED_BACKEND REQUESTED_ROUTER REQUESTED_BATCH REQUESTED_UBATCH \
            REQUESTED_THREADS REQUESTED_THREADS_BATCH REQUESTED_POLL REQUESTED_PRIO REQUESTED_CPU_STRICT REQUESTED_PARALLEL \
            REQUESTED_KV_K REQUESTED_KV_V REQUESTED_FLASH_ATTN REQUESTED_SWA_FULL REQUESTED_KV_OFFLOAD \
            REQUESTED_FIT REQUESTED_FIT_TARGET REQUESTED_FIT_CTX REQUESTED_LOAD_MODE REQUESTED_REPACK REQUESTED_ROPE_SCALING \
            REQUESTED_CACHE_REUSE REQUESTED_CACHE_RAM REQUESTED_CONTEXT_SHIFT REQUESTED_SLOT_SIMILARITY \
            REQUESTED_TEMP REQUESTED_TOP_P REQUESTED_TOP_K REQUESTED_MIN_P \
            REQUESTED_REPEAT_PENALTY REQUESTED_PRESENCE_PENALTY REQUESTED_FREQUENCY_PENALTY REQUESTED_DRY_MULTIPLIER REQUESTED_XTC_PROB REQUESTED_DYNATEMP_RANGE REQUESTED_BACKEND_SAMPLING REQUESTED_WARMUP REQUESTED_WEBUI REQUESTED_N_PREDICT \
            REQUESTED_JINJA REQUESTED_CHAT_TEMPLATE REQUESTED_IMAGE_MAX_TOKENS REQUESTED_IMAGE_MIN_TOKENS \
            REQUESTED_PORT REQUESTED_TIMEOUT REQUESTED_SLEEP_IDLE \
            REQUESTED_METRICS REQUESTED_SLOTS REQUESTED_EXTRA_ARGS \
            REQUESTED_HIP_GRAPHS REQUESTED_HIPBLASLT REQUESTED_HSA_SDMA REQUESTED_VK_HOST_MEM REQUESTED_VK_COOPMAT
            set -g $rk ""
        end
    end

    if test -z "$REQUESTED_ROUTER"
        set -g REQUESTED_ROUTER (env_or_default LAST_ROUTER_MODE "$DEFAULT_ROUTER_MODE")
    end
    if test -z "$REQUESTED_MODEL"; and test -n "$LAST_MODEL_FILE"
        set -g REQUESTED_MODEL "$LAST_MODEL_FILE"
    end
    if test -z "$REQUESTED_MMPROJ"
        if test -n "$LAST_MMPROJ_FILE"
            set -g REQUESTED_MMPROJ "$LAST_MMPROJ_FILE"
        else
            set -g REQUESTED_MMPROJ "none"
        end
    end
    if test -z "$REQUESTED_MMPROJ_OFFLOAD"
        set -g REQUESTED_MMPROJ_OFFLOAD (env_or_default LAST_MMPROJ_OFFLOAD "$DEFAULT_MMPROJ_OFFLOAD")
    end
    if test -z "$REQUESTED_MTP"
        if test -n "$LAST_MTP_FILE"
            set -g REQUESTED_MTP "$LAST_MTP_FILE"
        else
            set -g REQUESTED_MTP "none"
        end
    end
    if test -z "$REQUESTED_SPEC_TYPE"
        set -g REQUESTED_SPEC_TYPE (env_or_default LAST_SPEC_TYPE "$DEFAULT_SPEC_TYPE")
    end
    if test -z "$REQUESTED_MTP_NGL"
        set -g REQUESTED_MTP_NGL (env_or_default LAST_MTP_NGL "$DEFAULT_MTP_NGL")
    end
    if test -z "$REQUESTED_MTP_N_MAX"
        set -g REQUESTED_MTP_N_MAX (env_or_default LAST_MTP_N_MAX "$DEFAULT_MTP_N_MAX")
    end
    if test -z "$REQUESTED_MTP_N_MIN"
        set -g REQUESTED_MTP_N_MIN (env_or_default LAST_MTP_N_MIN "$DEFAULT_MTP_N_MIN")
    end
    if test -z "$REQUESTED_MTP_P_MIN"
        set -g REQUESTED_MTP_P_MIN (env_or_default LAST_MTP_P_MIN "$DEFAULT_MTP_P_MIN")
    end
    if test -z "$REQUESTED_NGRAM_N"
        set -g REQUESTED_NGRAM_N (env_or_default LAST_NGRAM_N "$DEFAULT_NGRAM_N")
    end
    if test -z "$REQUESTED_NGRAM_M"
        set -g REQUESTED_NGRAM_M (env_or_default LAST_NGRAM_M "$DEFAULT_NGRAM_M")
    end
    if test -z "$REQUESTED_NGRAM_MIN_HITS"
        set -g REQUESTED_NGRAM_MIN_HITS (env_or_default LAST_NGRAM_MIN_HITS "$DEFAULT_NGRAM_MIN_HITS")
    end
    if test -z "$REQUESTED_NGRAM_CACHE_STATIC"
        if test -n "$LAST_NGRAM_CACHE_STATIC"
            set -g REQUESTED_NGRAM_CACHE_STATIC "$LAST_NGRAM_CACHE_STATIC"
        else
            set -g REQUESTED_NGRAM_CACHE_STATIC "__CLEAR__"
        end
    end
    if test -z "$REQUESTED_NGRAM_CACHE_DYNAMIC"
        if test -n "$LAST_NGRAM_CACHE_DYNAMIC"
            set -g REQUESTED_NGRAM_CACHE_DYNAMIC "$LAST_NGRAM_CACHE_DYNAMIC"
        else
            set -g REQUESTED_NGRAM_CACHE_DYNAMIC "__CLEAR__"
        end
    end

    set -l pairs \
        "REQUESTED_CTX|LAST_CTX_SIZE|$DEFAULT_CTX_SIZE" \
        "REQUESTED_NGL|LAST_NGL|$DEFAULT_NGL" \
        "REQUESTED_THINK|LAST_THINK|$DEFAULT_THINK" \
        "REQUESTED_REASONING_FORMAT|LAST_REASONING_FORMAT|$DEFAULT_REASONING_FORMAT" \
        "REQUESTED_CPU_MOE|LAST_CPU_MOE|$DEFAULT_CPU_MOE" \
        "REQUESTED_N_CPU_MOE|LAST_N_CPU_MOE|$DEFAULT_N_CPU_MOE" \
        "REQUESTED_MOE_CACHE_MIB|LAST_MOE_CACHE_MIB|$DEFAULT_MOE_CACHE_MIB" \
        "REQUESTED_BACKEND|LAST_BACKEND|$DEFAULT_BACKEND" \
        "REQUESTED_BATCH|LAST_BATCH|$DEFAULT_BATCH_SIZE" \
        "REQUESTED_UBATCH|LAST_UBATCH|$DEFAULT_UBATCH_SIZE" \
        "REQUESTED_THREADS|LAST_THREADS|$DEFAULT_THREADS" \
        "REQUESTED_THREADS_BATCH|LAST_THREADS_BATCH|$DEFAULT_THREADS_BATCH" \
        "REQUESTED_POLL|LAST_POLL|$DEFAULT_POLL" \
        "REQUESTED_PRIO|LAST_PRIO|$DEFAULT_PRIO" \
        "REQUESTED_CPU_STRICT|LAST_CPU_STRICT|$DEFAULT_CPU_STRICT" \
        "REQUESTED_PARALLEL|LAST_PARALLEL|$DEFAULT_PARALLEL" \
        "REQUESTED_KV_K|LAST_KV_K|$DEFAULT_KV_K" \
        "REQUESTED_KV_V|LAST_KV_V|$DEFAULT_KV_V" \
        "REQUESTED_FLASH_ATTN|LAST_FLASH_ATTN|$DEFAULT_FLASH_ATTN" \
        "REQUESTED_SWA_FULL|LAST_SWA_FULL|$DEFAULT_SWA_FULL" \
        "REQUESTED_KV_OFFLOAD|LAST_KV_OFFLOAD|$DEFAULT_KV_OFFLOAD" \
        "REQUESTED_FIT|LAST_FIT|$DEFAULT_FIT" \
        "REQUESTED_FIT_TARGET|LAST_FIT_TARGET|$DEFAULT_FIT_TARGET" \
        "REQUESTED_FIT_CTX|LAST_FIT_CTX|$DEFAULT_FIT_CTX" \
        "REQUESTED_LOAD_MODE|LAST_LOAD_MODE|$DEFAULT_LOAD_MODE" \
        "REQUESTED_REPACK|LAST_REPACK|$DEFAULT_REPACK" \
        "REQUESTED_ROPE_SCALING|LAST_ROPE_SCALING|$DEFAULT_ROPE_SCALING" \
        "REQUESTED_CACHE_REUSE|LAST_CACHE_REUSE|$DEFAULT_CACHE_REUSE" \
        "REQUESTED_CACHE_RAM|LAST_CACHE_RAM|$DEFAULT_CACHE_RAM" \
        "REQUESTED_CONTEXT_SHIFT|LAST_CONTEXT_SHIFT|$DEFAULT_CONTEXT_SHIFT" \
        "REQUESTED_SLOT_SIMILARITY|LAST_SLOT_SIMILARITY|$DEFAULT_SLOT_SIMILARITY" \
        "REQUESTED_TEMP|LAST_TEMP|$DEFAULT_TEMP" \
        "REQUESTED_TOP_P|LAST_TOP_P|$DEFAULT_TOP_P" \
        "REQUESTED_TOP_K|LAST_TOP_K|$DEFAULT_TOP_K" \
        "REQUESTED_MIN_P|LAST_MIN_P|$DEFAULT_MIN_P" \
        "REQUESTED_REPEAT_PENALTY|LAST_REPEAT_PENALTY|$DEFAULT_REPEAT_PENALTY" \
        "REQUESTED_PRESENCE_PENALTY|LAST_PRESENCE_PENALTY|$DEFAULT_PRESENCE_PENALTY" \
        "REQUESTED_FREQUENCY_PENALTY|LAST_FREQUENCY_PENALTY|$DEFAULT_FREQUENCY_PENALTY" \
        "REQUESTED_DRY_MULTIPLIER|LAST_DRY_MULTIPLIER|$DEFAULT_DRY_MULTIPLIER" \
        "REQUESTED_XTC_PROB|LAST_XTC_PROB|$DEFAULT_XTC_PROB" \
        "REQUESTED_DYNATEMP_RANGE|LAST_DYNATEMP_RANGE|$DEFAULT_DYNATEMP_RANGE" \
        "REQUESTED_BACKEND_SAMPLING|LAST_BACKEND_SAMPLING|$DEFAULT_BACKEND_SAMPLING" \
        "REQUESTED_WARMUP|LAST_WARMUP|$DEFAULT_WARMUP" \
        "REQUESTED_WEBUI|LAST_WEBUI|$DEFAULT_WEBUI" \
        "REQUESTED_N_PREDICT|LAST_N_PREDICT|$DEFAULT_N_PREDICT" \
        "REQUESTED_JINJA|LAST_JINJA|$DEFAULT_JINJA" \
        "REQUESTED_IMAGE_MAX_TOKENS|LAST_IMAGE_MAX_TOKENS|$DEFAULT_IMAGE_MAX_TOKENS" \
        "REQUESTED_IMAGE_MIN_TOKENS|LAST_IMAGE_MIN_TOKENS|$DEFAULT_IMAGE_MIN_TOKENS" \
        "REQUESTED_PORT|LAST_PORT|$DEFAULT_PORT" \
        "REQUESTED_TIMEOUT|LAST_TIMEOUT|$DEFAULT_TIMEOUT" \
        "REQUESTED_SLEEP_IDLE|LAST_SLEEP_IDLE|$DEFAULT_SLEEP_IDLE" \
        "REQUESTED_METRICS|LAST_METRICS|$DEFAULT_METRICS" \
        "REQUESTED_SLOTS|LAST_SLOTS|$DEFAULT_SLOTS" \
        "REQUESTED_HIP_GRAPHS|LAST_HIP_GRAPHS|$DEFAULT_HIP_GRAPHS" \
        "REQUESTED_HIPBLASLT|LAST_HIPBLASLT|$DEFAULT_HIPBLASLT" \
        "REQUESTED_HSA_SDMA|LAST_HSA_SDMA|$DEFAULT_HSA_SDMA" \
        "REQUESTED_VK_HOST_MEM|LAST_VK_HOST_MEM|$DEFAULT_VK_HOST_MEM" \
        "REQUESTED_VK_COOPMAT|LAST_VK_COOPMAT|$DEFAULT_VK_COOPMAT"

    for p in $pairs
        set -l parts (string split '|' -- "$p")
        set -l req_k $parts[1]
        set -l last_k $parts[2]
        set -l def_v $parts[3]
        if test -z "$$req_k"
            set -g $req_k (env_or_default "$last_k" "$def_v")
        end
    end

    for cp in "REQUESTED_OVERRIDE_TENSOR|LAST_OVERRIDE_TENSOR" "REQUESTED_CHAT_TEMPLATE|LAST_CHAT_TEMPLATE" "REQUESTED_EXTRA_ARGS|LAST_EXTRA_ARGS"
        set -l parts (string split '|' -- "$cp")
        set -l req_k $parts[1]
        set -l last_k $parts[2]
        if test -z "$$req_k"
            if test -n "$$last_k"
                set -g $req_k "$$last_k"
            else
                set -g $req_k "__CLEAR__"
            end
        end
    end

    return 0
end

function open_profile_in_editor --argument-names name
    set -l pfile (profile_file_path "$name")
    if not test -f "$pfile"
        echo "$RED$STARTLLM_BULLET "(t "No existe el perfil '$name' en $PROFILES_DIR." "Profile '$name' does not exist in $PROFILES_DIR.")"$RESET"
        return 1
    end

    set -l ed ""
    if set -q VISUAL; and test -n "$VISUAL"
        set ed "$VISUAL"
    else if set -q EDITOR; and test -n "$EDITOR"
        set ed "$EDITOR"
    else
        for candidate in micro nano nvim vim vi
            if command -q $candidate
                set ed "$candidate"
                break
            end
        end
    end

    if test -z "$ed"
        echo "$RED$STARTLLM_BULLET "(t "No encontré ningún editor de texto (\$VISUAL, \$EDITOR, micro, nano, nvim, vim, vi)." "No text editor found (\$VISUAL, \$EDITOR, micro, nano, nvim, vim, vi).")"$RESET"
        echo "$MUTED$STARTLLM_SUB_BULLET$RESET "(t "Archivo del perfil:" "Profile file:")" $pfile"
        return 1
    end

    set -l ed_cmd (string split ' ' -- "$ed")
    $ed_cmd "$pfile"
end

function edit_profile_interactive --argument-names name
    set -l pfile (profile_file_path "$name")
    if not test -f "$pfile"
        echo "$RED$STARTLLM_BULLET "(t "No existe el perfil '$name' en $PROFILES_DIR." "Profile '$name' does not exist in $PROFILES_DIR.")"$RESET"
        return 1
    end

    set -l orig_name "$name"
    set -l cur_name "$name"
    set -l cur_desc (read_profile_meta "$pfile" "PROFILE_DESC")
    set -g EDIT_PROFILE_ACTION ""

    apply_profile_to_requested "$orig_name" true; or return 1

    while true
        resolve_effective_values
        compute_model_recommendations "$EFFECTIVE_MODEL" "$EFFECTIVE_MMPROJ"
        set -l disp_m (model_display_name "$EFFECTIVE_MODEL")
        set -l badge_m (format_model_badge "$EFFECTIVE_MODEL")

        set -l moe_short "off"
        if test "$EFFECTIVE_CPU_MOE" = "on"
            set moe_short "cpu-moe"
        else if test "$EFFECTIVE_N_CPU_MOE" -gt 0
            set moe_short "n-cpu-moe=$EFFECTIVE_N_CPU_MOE"
        end
        set -l vis_short (test -n "$EFFECTIVE_MMPROJ"; and echo "on"; or echo "off")
        set -l mtp_short (test -n "$EFFECTIVE_MTP"; and echo "on"; or echo "off")
        set -l idle_short (test "$EFFECTIVE_SLEEP_IDLE" = "-1"; and echo "off"; or echo "$EFFECTIVE_SLEEP_IDLE"s)
        set -l samp_short "auto"
        if test "$EFFECTIVE_TEMP" != "auto" -o "$EFFECTIVE_TOP_P" != "auto" -o "$EFFECTIVE_TOP_K" != "auto" -o "$EFFECTIVE_MIN_P" != "auto"
            set samp_short "T=$EFFECTIVE_TEMP/P=$EFFECTIVE_TOP_P/K=$EFFECTIVE_TOP_K"
        end

        set -l desc_lbl (test -n "$cur_desc"; and echo "$cur_desc"; or echo (t "(sin descripción)" "(no description)"))
        set -l desc_safe (string replace -a '|' '/' -- "$desc_lbl")
        set -l name_lbl "$cur_name"
        if test "$cur_name" != "$orig_name"
            set name_lbl "$orig_name → $cur_name"
        end

        set -l b_dot "$STARTLLM_BULLET"
        set -l b_sub "$STARTLLM_SUB_BULLET"
        set -l b_sec "$STARTLLM_SECTION_BULLET"
        set -l next_seq_lbl (next_sequential_profile_name "$orig_name")
        set -l menu_items \
            "save|$GREEN$BOLD$b_sec "(t "Guardar cambios en '$cur_name'" "Save changes to '$cur_name'")"$RESET|$b_sec "(t "Guarda la configuración editada en ~/.llama/profiles/$cur_name.toml sin tocar Docker." "Saves edited settings to ~/.llama/profiles/$cur_name.toml without touching Docker.") \
            "save_launch|$GREEN$b_sec "(t "Guardar cambios y arrancar contenedor con '$cur_name'" "Save changes and start container with '$cur_name'")"$RESET|$b_sec "(t "Guarda el perfil '$cur_name' y levanta/recrea $CONTAINER_NAME ahora." "Saves profile '$cur_name' and starts/recreates $CONTAINER_NAME immediately.") \
            "quick_search|$CYAN$BOLD$b_sec "(t "Buscar cualquier parámetro" "Search any parameter")"$RESET $MUTED("(t "búsqueda rápida global · Ctrl+F" "global quick search · Ctrl+F")")$RESET|$b_sec "(t "Búsqueda rápida en las 5 categorías a la vez." "Quick search across all 5 categories at once.") \
            "clone|$BLUE$b_dot "(t "Copiar perfil en sucesión" "Clone profile sequentially")"$RESET $MUTED("(t "siguiente" "next")": $next_seq_lbl)$RESET|$b_dot "(t "Crea copias de '$orig_name' en sucesión ($next_seq_lbl, ...) sin modificar el original." "Creates sequential copies of '$orig_name' ($next_seq_lbl, ...) without changing the original.") \
            "desc|$b_dot "(t "Descripción:" "Description:")" $CYAN$desc_safe$RESET|$b_dot "(t "Editar la descripción del perfil '$cur_name'" "Edit description for profile '$cur_name'") \
            "rename|$b_dot "(t "Renombrar perfil:" "Rename profile:")" $BOLD$name_lbl$RESET|$b_dot "(t "Cambia el nombre del archivo en ~/.llama/profiles/ (se aplica al guardar)." "Renames the profile file in ~/.llama/profiles/ (applied on save).") \
            "cat_model|$MAGENTA$b_sec$RESET $BOLD"(t "1. Modelo, Visión, MoE, MTP y N-grams" "1. Model, Vision, MoE, MTP & N-grams")"$RESET $MUTED""[$disp_m · vis:$vis_short · moe:$moe_short · mtp:$mtp_short]$RESET|$b_sec 1. "(t "Modelo, Visión, MoE, MTP y N-grams" "Model, Vision, MoE, MTP & N-grams")"\\n\\n$b_sub Model: $EFFECTIVE_MODEL [$badge_m]\\n$b_sub Vision: "(test -n "$EFFECTIVE_MMPROJ"; and echo "$EFFECTIVE_MMPROJ (GPU:$EFFECTIVE_MMPROJ_OFFLOAD)"; or echo (t "solo texto" "text only"))"\\n$b_sub Speculative: "(test -n "$EFFECTIVE_MTP"; and echo "$EFFECTIVE_MTP (ngld:$EFFECTIVE_MTP_NGL)"; or echo "$EFFECTIVE_SPEC_TYPE")"\\n$b_sub MoE: $moe_short" \
            "cat_vram|$CYAN$b_sec$RESET $BOLD"(t "2. VRAM, Contexto y Memoria          " "2. VRAM, Context & Memory            ")"$RESET $MUTED""[ctx:$EFFECTIVE_CTX_SIZE · ngl:$EFFECTIVE_NGL · kv:$EFFECTIVE_KV_K/$EFFECTIVE_KV_V · lm:$EFFECTIVE_LOAD_MODE]$RESET|$b_sec 2. "(t "VRAM, Contexto y Memoria" "VRAM, Context & Memory")"\\n\\n$b_sub Context: $EFFECTIVE_CTX_SIZE · NGL: $EFFECTIVE_NGL · KV: $EFFECTIVE_KV_K/$EFFECTIVE_KV_V · Load: $EFFECTIVE_LOAD_MODE" \
            "cat_perf|$YELLOW$b_sec$RESET $BOLD"(t "3. Rendimiento y Prompt Cache        " "3. Performance & Prompt Cache        ")"$RESET $MUTED""[b:$EFFECTIVE_BATCH/$EFFECTIVE_UBATCH · t:$EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH · np:$EFFECTIVE_PARALLEL · reuse:$EFFECTIVE_CACHE_REUSE]$RESET|$b_sec 3. "(t "Rendimiento y Prompt Cache" "Performance & Prompt Cache")"\\n\\n$b_sub Batch: $EFFECTIVE_BATCH/$EFFECTIVE_UBATCH · Threads: $EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH · Parallel: $EFFECTIVE_PARALLEL" \
            "cat_gen|$GREEN$b_sec$RESET $BOLD"(t "4. Pensamiento, Sampling y Templates " "4. Reasoning, Sampling & Templates   ")"$RESET $MUTED""[think:$EFFECTIVE_THINK · samp:$samp_short · jinja:$EFFECTIVE_JINJA]$RESET|$b_sec 4. "(t "Pensamiento, Sampling y Templates" "Reasoning, Sampling & Templates")"\\n\\n$b_sub Think: $EFFECTIVE_THINK · Sampling: $samp_short · Jinja: $EFFECTIVE_JINJA" \
            "cat_srv|$BLUE$b_sec$RESET $BOLD"(t "5. Servidor, Red e Idle              " "5. Server, Network & Idle            ")"$RESET $MUTED""[bk:$EFFECTIVE_BACKEND · :$EFFECTIVE_PORT · idle:$idle_short]$RESET|$b_sec 5. "(t "Servidor, Red e Idle" "Server, Network & Idle")"\\n\\n$b_sub Backend: $EFFECTIVE_BACKEND · Port: 127.0.0.1:$EFFECTIVE_PORT · Idle: $idle_short" \
            "rec|$YELLOW$b_dot "(t "Cargar perfil recomendado para $disp_m" "Load recommended profile for $disp_m")"$RESET $MUTED($REC_TIER_LABEL)$RESET|$b_dot "(t "Auto-ajusta parámetros al hardware para $disp_m." "Auto-tunes settings for your hardware and $disp_m.") \
            "raw|$MUTED$b_sub "(t "Abrir archivo .toml en editor de texto" "Open .toml file in text editor")"$RESET|$b_sub "(t "Abre ~/.llama/profiles/$orig_name.toml en tu editor." "Opens ~/.llama/profiles/$orig_name.toml in your editor.") \
            "cancel|$RED$b_sub "(t "Salir sin guardar" "Exit without saving")"$RESET|$b_sub "(t "Cierra el editor sin modificar el archivo en disco." "Closes the editor without modifying the profile on disk.")

        set -g STARTLLM_QUICK_SEARCH_BIND "true"
        run_fzf_menu (t "$b_sec Editando perfil '$name_lbl' — $disp_m [$badge_m]" "$b_sec Editing profile '$name_lbl' — $disp_m [$badge_m]") (t "$b_sec Editar ❯ " "$b_sec Edit ❯ ") $menu_items
        set -l rc $status
        set -g STARTLLM_QUICK_SEARCH_BIND "false"
        if test $rc -ne 0
            set -g EDIT_PROFILE_ACTION "cancelled"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se guardaron cambios en '$orig_name'." "Cancelled. No changes saved to '$orig_name'.")"$RESET"
            return 1
        end

        switch "$INTERACTIVE_RESULT"
            case quick_search __QUICK_SEARCH__
                tune_quick_search false ""
            case save save_launch
                set -l launch_after (test "$INTERACTIVE_RESULT" = "save_launch"; and echo "true"; or echo "false")
                resolve_effective_values
                if test "$cur_name" != "$orig_name"
                    set -l target_pfile (profile_file_path "$cur_name")
                    if test -f "$target_pfile"
                        read -P (t "$STARTLLM_BULLET Ya existe el perfil '$cur_name'. ¿Sobrescribirlo? [s/N]: " "$STARTLLM_BULLET Profile '$cur_name' already exists. Overwrite? [y/N]: ") ow_ans
                        if not string match -qi -r '^(s|y)' -- "$ow_ans"
                            continue
                        end
                    end
                end
                set -l prev_has_desc "$HAS_PROFILE_DESC"
                set -g HAS_PROFILE_DESC true
                save_named_profile "$cur_name" "$cur_desc"
                set -l save_rc $status
                set -g HAS_PROFILE_DESC "$prev_has_desc"
                if test $save_rc -ne 0
                    continue
                end
                if test "$cur_name" != "$orig_name"
                    rm -f (profile_file_path "$orig_name")
                    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Perfil renombrado:" "Profile renamed:")" $BOLD$orig_name$RESET → $BOLD$cur_name$RESET"
                end
                set -g PROFILE_NAME_ARG "$cur_name"
                if test "$launch_after" = "true"
                    set -g EDIT_PROFILE_ACTION "launch"
                else
                    set -g EDIT_PROFILE_ACTION "saved"
                end
                return 0

            case desc
                if test -n "$cur_desc"
                    read -P (t "$STARTLLM_SUB_BULLET Nueva descripción (editá o '-' para borrar): " "$STARTLLM_SUB_BULLET New description (edit or '-' to clear): ") -c "$cur_desc" new_d
                else
                    read -P (t "$STARTLLM_SUB_BULLET Nueva descripción (Enter para omitir): " "$STARTLLM_SUB_BULLET New description (Enter to skip): ") new_d
                end
                if test $status -eq 0
                    if test "$new_d" = "-"
                        set cur_desc ""
                        echo "$GREEN$STARTLLM_BULLET$RESET "(t "Descripción eliminada (se aplicará al guardar)." "Description cleared (applied on save).")
                    else if test -n "$new_d"
                        set cur_desc (string trim -- "$new_d")
                        echo "$GREEN$STARTLLM_BULLET$RESET "(t "Descripción actualizada (se aplicará al guardar)." "Description updated (applied on save).")
                    end
                end

            case rename
                read -P (t "$STARTLLM_BULLET Nuevo nombre del perfil (actual: $cur_name): " "$STARTLLM_BULLET New profile name (current: $cur_name): ") -c "$cur_name" new_n
                if test $status -eq 0 -a -n "$new_n"
                    set -l valid_n (validate_profile_name "$new_n")
                    if test $status -eq 0
                        set cur_name "$valid_n"
                        echo "$GREEN$STARTLLM_BULLET$RESET "(t "Nuevo nombre: $BOLD$cur_name$RESET (se aplicará al guardar)." "New name: $BOLD$cur_name$RESET (applied on save).")
                    else
                        echo "$RED$STARTLLM_BULLET "(t "Nombre inválido '$new_n'." "Invalid name '$new_n'.")"$RESET"
                    end
                end

            case rec
                apply_recommended_profile_vars "$EFFECTIVE_MMPROJ"
                echo "$GREEN$STARTLLM_BULLET$RESET "(t "Cargados los valores recomendados para $disp_m ($REC_TIER_LABEL)." "Loaded recommended settings for $disp_m ($REC_TIER_LABEL).")

            case cat_model
                tune_submenu_model_moe
            case cat_vram
                tune_submenu_vram_mem
            case cat_perf
                tune_submenu_perf_cache
            case cat_gen
                tune_submenu_gen_sampling
            case cat_srv
                tune_submenu_server_idle

            case raw
                if open_profile_in_editor "$orig_name"
                    apply_profile_to_requested "$orig_name" true
                    set cur_desc (read_profile_meta (profile_file_path "$orig_name") "PROFILE_DESC")
                    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Perfil '$orig_name' recargado desde el archivo." "Profile '$orig_name' reloaded from file.")
                end

            case clone
                copy_profile_sequence "$orig_name" "__PROMPT__" ""

            case cancel
                set -g EDIT_PROFILE_ACTION "cancelled"
                echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se guardaron cambios en '$orig_name'." "Cancelled. No changes saved to '$orig_name'.")"$RESET"
                return 1
        end
    end
end
