# ==============================================================================
# lib/ui/selectors.fish — Bilingual interactive fzf selectors (ES / EN)
# ==============================================================================

function select_preset_interactive --argument-names kind header_title prompt_label current_val recommended_val default_val custom_hint
    set -l presets $argv[8..-1]
    set -l preset_values
    set -l options
    for entry in $presets
        set -l parts (string split -m 1 '|' -- "$entry")
        set -l val $parts[1]
        set -l desc $parts[2]
        set preset_values $preset_values $val
        set -l tag ""
        if test -n "$recommended_val"; and test "$val" = "$recommended_val"; and not string match -qi '*(recomendado)*' -- "$desc"; and not string match -qi '*(recommended)*' -- "$desc"
            set tag "$tag $YELLOW$STARTLLM_SUB_BULLET rec$RESET"
        end
        if test "$val" = "$current_val"
            set tag "$tag $GREEN$STARTLLM_BULLET "(t "actual" "active")"$RESET"
        end
        set options $options (printf "%s|%s%-13s%s %s%s" "$val" "$BOLD$CYAN" "$val" "$RESET" "$desc" "$tag")
    end
    set options $options (printf "custom|%s%-13s%s %s(%s)%s" "$MAGENTA$BOLD" "custom" "$RESET" "$MUTED" "$custom_hint" "$RESET")

    set -l brief_help (param_brief_explanation "$kind")
    set -l meta_line ""
    if test -n "$current_val"
        set meta_line (t "Actual" "Current")": $BOLD$CYAN$current_val$RESET"
    end
    if test -n "$recommended_val"
        if test -n "$meta_line"
            set meta_line "$meta_line  $MUTED·$RESET  Rec: $YELLOW$BOLD$recommended_val$RESET"
        else
            set meta_line "Rec: $YELLOW$BOLD$recommended_val$RESET"
        end
    end
    set -l header_text "$meta_line"
    if test -n "$brief_help"
        if test -n "$header_text"
            set header_text "$header_text"\n"$MUTED$STARTLLM_SUB_BULLET $brief_help$RESET"
        else
            set header_text "$MUTED$STARTLLM_SUB_BULLET $brief_help$RESET"
        end
    end

    if command -q fzf
        set -l selection (printf '%s\n' $options | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $header_title " \
            --header "$header_text" \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Escribí para filtrar · Esc Volver " " ↑↓ Navigate · ↵ Select · Type to filter · Esc Back ") \
            --prompt "$prompt_label")
        if test $status -ne 0; or test -z "$selection"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "No seleccionaste nada. Cortamos acá." "Nothing selected. Cancelled.")"$RESET"
            return 1
        end
        set -l picked (string split -m 1 '|' -- "$selection")[1]
        if test "$picked" = "custom"
            prompt_custom_value "$kind" "$default_val" (t "$STARTLLM_BULLET Ingresá el valor" "$STARTLLM_BULLET Enter value") "$custom_hint"; or return 1
        else
            set -g INTERACTIVE_RESULT "$picked"
        end
    else
        echo "$prompt_label$header_title"
        if test -n "$brief_help"
            echo "   $CYAN$STARTLLM_SUB_BULLET $brief_help$RESET"
        end
        set -l idx 1
        for opt in $options
            set -l lbl (string split -m 1 '|' -- "$opt")[2]
            echo "  $idx) $lbl"
            set idx (math "$idx + 1")
        end
        set -l max_idx (count $options)
        while true
            read -P (t "Elegí [1-$max_idx], escribí un valor directo o Enter para $default_val: " "Choose [1-$max_idx], type a value directly, or Enter for $default_val: ") raw_choice
            if test $status -ne 0
                echo ""
                echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se tocó nada." "Cancelled. Nothing changed.")"$RESET"
                return 1
            end
            if test -z "$raw_choice"
                set -g INTERACTIVE_RESULT "$default_val"
                break
            end
            if string match -qr '^[0-9]+$' -- "$raw_choice"
                if test "$raw_choice" -ge 1; and test "$raw_choice" -le (count $preset_values)
                    set -g INTERACTIVE_RESULT "$preset_values[$raw_choice]"
                    break
                else if test "$raw_choice" -eq "$max_idx"
                    prompt_custom_value "$kind" "$default_val" (t "$STARTLLM_BULLET Ingresá el valor" "$STARTLLM_BULLET Enter value") "$custom_hint"; or return 1
                    break
                end
            end
            set -l parsed (parse_value_by_kind "$kind" "$raw_choice")
            if test $status -eq 0
                set -g INTERACTIVE_RESULT "$parsed"
                break
            end
            echo "$RED$STARTLLM_BULLET "(t "Opción inválida" "Invalid option")": '$raw_choice'.$RESET"
        end
    end

    return 0
end

function select_model_interactive
    load_container_config true
    load_last_state
    set -l models (list_base_models)
    if test (count $models) -eq 0
        echo "$RED$STARTLLM_BULLET "(t "No encontré modelos .gguf en $MODEL_DIR." "No .gguf models found in $MODEL_DIR.")"$RESET"
        return 1
    end

    set -l current_m "$REQUESTED_MODEL"
    if test -z "$current_m"
        set current_m (string replace -r '^/models/' '' -- "$CONTAINER_MODEL")
    end
    if test -z "$current_m"
        set current_m "$LAST_MODEL_FILE"
    end

    set -l options
    for m in $models
        set -l disp (model_display_name "$m")
        set -l badge (format_model_badge "$m")
        set -l dir_part (dirname -- "$m")
        set -l dir_tag ""
        if test "$dir_part" != "."
            set dir_tag " $MUTED($dir_part/)$RESET"
        end
        set -l tag ""
        if test "$m" = "$current_m"
            set tag " $GREEN$STARTLLM_BULLET "(t "actual" "active")"$RESET"
        end
        set options $options (printf "%s|%s%-42s%s  %s[%s]%s%s%s" "$m" "$BOLD" "$disp" "$RESET" "$CYAN" "$badge" "$RESET" "$dir_tag" "$tag")
    end

    set -l picked_model ""
    if command -q fzf
        set -l selection (printf '%s\n' $options | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $STARTLLM_SECTION_BULLET "(t "Modelos GGUF" "GGUF Models")" ($MODEL_DIR) " \
            --header "$MUTED "(t "Soporta subcarpetas, shards multi-parte y detección automática de MoE" "Supports subfolders, multi-part shards, and automatic MoE detection")" $RESET" \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Escribí para buscar modelo · Esc Cancelar " " ↑↓ Navigate · ↵ Select · Type to search model · Esc Cancel ") \
            --prompt (t "$STARTLLM_SECTION_BULLET Modelo ❯ " "$STARTLLM_SECTION_BULLET Model ❯ "))
        if test $status -ne 0; or test -z "$selection"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "No seleccionaste ningún modelo. Cortamos acá." "No model selected. Cancelled.")"$RESET"
            return 1
        end
        set picked_model (string split -m 1 '|' -- "$selection")[1]
    else
        echo "$STARTLLM_SECTION_BULLET "(t "Elegí el modelo LLM principal" "Choose main LLM model")" ($MODEL_DIR):"
        set -l idx 1
        for opt in $options
            set -l lbl (string split -m 1 '|' -- "$opt")[2]
            echo "  $idx) $lbl"
            set idx (math "$idx + 1")
        end
        set -l max_idx (count $options)
        while true
            read -P (t "Elegí [1-$max_idx]: " "Choose [1-$max_idx]: ") raw_choice
            if test $status -ne 0
                return 1
            end
            if string match -qr '^[0-9]+$' -- "$raw_choice"; and test "$raw_choice" -ge 1; and test "$raw_choice" -le "$max_idx"
                set picked_model "$models[$raw_choice]"
                break
            end
            echo "$RED$STARTLLM_BULLET "(t "Opción inválida." "Invalid option.")"$RESET"
        end
    end

    validate_model_files "$picked_model"; or return 1
    set -g REQUESTED_MODEL "$picked_model"
    set -g REQUESTED_ROUTER "false"
    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Modelo seleccionado:" "Selected model:")" $BOLD"(model_display_name "$REQUESTED_MODEL")"$RESET ["(format_model_badge "$REQUESTED_MODEL")"]"
    return 0
end

function select_vision_interactive --argument-names target_model
    load_container_config true
    load_last_state
    set -l visions (list_vision_models)
    if test (count $visions) -eq 0
        echo "$YELLOW$STARTLLM_BULLET "(t "No hay proyectores .gguf en $VISION_DIR. Queda solo texto." "No .gguf projectors found in $VISION_DIR. Text-only mode.")"$RESET"
        set -g REQUESTED_MMPROJ "none"
        return 0
    end

    set -l current_v ""
    if test "$REQUESTED_MMPROJ" = "none"
        set current_v ""
    else if test -n "$REQUESTED_MMPROJ"
        set current_v "$REQUESTED_MMPROJ"
    else
        set current_v (string replace -r '^/models/vision_models/' '' -- "$CONTAINER_MMPROJ")
        if test -z "$current_v"
            set current_v "$LAST_MMPROJ_FILE"
        end
    end

    set -l suggested
    set -l others
    for v in $visions
        set -l sc 0
        if test -n "$target_model"
            set sc (match_mmproj_score "$target_model" "$v")
        end
        if test "$sc" -gt 0
            set suggested $suggested $v
        else
            set others $others $v
        end
    end

    set -l ordered_visions $suggested $others
    set -l options
    set -l none_tag ""
    if test -z "$current_v"
        set none_tag " $GREEN$STARTLLM_BULLET "(t "actual" "active")"$RESET"
    end
    set options $options "none|$MUTED""none  ($STARTLLM_SUB_BULLET "(t "Sin visión — solo texto" "No vision — text only")")""$RESET$none_tag"

    for v in $ordered_visions
        set -l sz (format_size_label "$VISION_DIR/$v")
        set -l hints ""
        if contains -- "$v" $suggested
            set hints " $YELLOW$STARTLLM_SUB_BULLET "(t "sugerido" "suggested")"$RESET"
        end
        if test "$v" = "$current_v"
            set hints "$hints $GREEN$STARTLLM_BULLET "(t "actual" "active")"$RESET"
        end
        set options $options (printf "%s|%s%s%s  %s[%s]%s%s" "$v" "$BOLD" "$v" "$RESET" "$CYAN" "$sz" "$RESET" "$hints")
    end

    set -l picked_v ""
    if command -q fzf
        set -l selection (printf '%s\n' $options | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $STARTLLM_SECTION_BULLET "(t "Proyector de Visión" "Vision Projector")" ($VISION_DIR) " \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Escribí para buscar · Esc Cancelar " " ↑↓ Navigate · ↵ Select · Type to search · Esc Cancel ") \
            --prompt (t "$STARTLLM_SECTION_BULLET Visión ❯ " "$STARTLLM_SECTION_BULLET Vision ❯ "))
        if test $status -ne 0; or test -z "$selection"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "No cambiaste visión." "Vision unchanged.")"$RESET"
            return 1
        end
        set picked_v (string split -m 1 '|' -- "$selection")[1]
    else
        echo "$STARTLLM_SECTION_BULLET "(t "Elegí el proyector de visión" "Choose vision projector")" ($VISION_DIR):"
        set -l idx 1
        for opt in $options
            set -l lbl (string split -m 1 '|' -- "$opt")[2]
            echo "  $idx) $lbl"
            set idx (math "$idx + 1")
        end
        set -l max_idx (count $options)
        while true
            read -P (t "Elegí [1-$max_idx]: " "Choose [1-$max_idx]: ") raw_choice
            if test $status -ne 0
                return 1
            end
            if test "$raw_choice" = "1"
                set picked_v "none"
                break
            else if string match -qr '^[0-9]+$' -- "$raw_choice"; and test "$raw_choice" -ge 2; and test "$raw_choice" -le "$max_idx"
                set -l v_idx (math "$raw_choice - 1")
                set picked_v "$ordered_visions[$v_idx]"
                break
            end
            echo "$RED$STARTLLM_BULLET "(t "Opción inválida." "Invalid option.")"$RESET"
        end
    end

    set -g REQUESTED_MMPROJ "$picked_v"
    if test "$picked_v" = "none"
        echo "$GREEN$STARTLLM_BULLET$RESET "(t "Visión:" "Vision:")" $BOLD "(t "solo texto (sin mmproj)" "text only (no mmproj)")"$RESET"
    else
        echo "$GREEN$STARTLLM_BULLET$RESET "(t "Visión seleccionada:" "Selected vision:")" $BOLD$picked_v$RESET"
        if test -z "$REQUESTED_MMPROJ_OFFLOAD"; and isatty stdin
            get_ref_model_and_vision
            set -l rec_hint (t "S/n" "Y/n")
            if test "$REC_MMPROJ_OFFLOAD" = "off"
                set rec_hint (t "s/N (recomendado CPU para cuidar VRAM)" "y/N (CPU recommended to save VRAM)")
            end
            read -P (t "$STARTLLM_BULLET ¿Cargar mmproj en VRAM de la GPU? [$rec_hint]: " "$STARTLLM_BULLET Load mmproj into GPU VRAM? [$rec_hint]: ") offload_ans
            if test -z "$offload_ans"
                set -g REQUESTED_MMPROJ_OFFLOAD "$REC_MMPROJ_OFFLOAD"
            else if string match -qi 'n*' -- "$offload_ans"
                set -g REQUESTED_MMPROJ_OFFLOAD "off"
            else
                set -g REQUESTED_MMPROJ_OFFLOAD "on"
            end
        end
    end
    return 0
end

function select_mtp_interactive --argument-names target_model
    load_container_config true
    load_last_state
    set -l mtps (list_mtp_models)
    if test (count $mtps) -eq 0
        echo "$YELLOW$STARTLLM_BULLET "(t "No hay archivos MTP .gguf en $MTP_DIR." "No MTP .gguf files found in $MTP_DIR.")"$RESET"
        set -g REQUESTED_MTP "none"
        set -g REQUESTED_SPEC_TYPE "none"
        return 0
    end

    set -l current_m ""
    if test "$REQUESTED_MTP" = "none"
        set current_m ""
    else if test -n "$REQUESTED_MTP"
        set current_m "$REQUESTED_MTP"
    else
        set current_m (string replace -r '^/models/mtps/' '' -- "$CONTAINER_MTP")
        if test -z "$current_m"
            set current_m "$LAST_MTP_FILE"
        end
    end

    set -l suggested
    set -l others
    for mp in $mtps
        set -l sc 0
        if test -n "$target_model"
            set sc (match_mtp_score "$target_model" "$mp")
        end
        if test "$sc" -gt 0
            set suggested $suggested $mp
        else
            set others $others $mp
        end
    end

    set -l ordered_mtps $suggested $others
    set -l options
    set -l none_tag ""
    if test -z "$current_m"
        set none_tag " $GREEN$STARTLLM_BULLET "(t "actual" "active")"$RESET"
    end
    set options $options "none|$MUTED""none  ($STARTLLM_SUB_BULLET "(t "Sin MTP / speculative decoding" "No MTP / speculative decoding")")""$RESET$none_tag"

    for mp in $ordered_mtps
        set -l sz (format_size_label "$MTP_DIR/$mp")
        set -l hints ""
        if contains -- "$mp" $suggested
            set hints " $YELLOW$STARTLLM_SUB_BULLET "(t "sugerido" "suggested")"$RESET"
        end
        if test "$mp" = "$current_m"
            set hints "$hints $GREEN$STARTLLM_BULLET "(t "actual" "active")"$RESET"
        end
        set options $options (printf "%s|%s%s%s  %s[%s]%s%s" "$mp" "$BOLD" "$mp" "$RESET" "$CYAN" "$sz" "$RESET" "$hints")
    end

    set -l picked_m ""
    if command -q fzf
        set -l selection (printf '%s\n' $options | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $STARTLLM_BULLET Draft MTP ($MTP_DIR) " \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Escribí para buscar · Esc Cancelar " " ↑↓ Navigate · ↵ Select · Type to search · Esc Cancel ") \
            --prompt "$STARTLLM_BULLET MTP ❯ ")
        if test $status -ne 0; or test -z "$selection"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "No cambiaste MTP." "MTP unchanged.")"$RESET"
            return 1
        end
        set picked_m (string split -m 1 '|' -- "$selection")[1]
    else
        echo "$STARTLLM_BULLET "(t "Elegí el archivo MTP draft" "Choose MTP draft file")" ($MTP_DIR):"
        set -l idx 1
        for opt in $options
            set -l lbl (string split -m 1 '|' -- "$opt")[2]
            echo "  $idx) $lbl"
            set idx (math "$idx + 1")
        end
        set -l max_idx (count $options)
        while true
            read -P (t "Elegí [1-$max_idx]: " "Choose [1-$max_idx]: ") raw_choice
            if test $status -ne 0
                return 1
            end
            if test "$raw_choice" = "1"
                set picked_m "none"
                break
            else if string match -qr '^[0-9]+$' -- "$raw_choice"; and test "$raw_choice" -ge 2; and test "$raw_choice" -le "$max_idx"
                set -l m_idx (math "$raw_choice - 1")
                set picked_m "$ordered_mtps[$m_idx]"
                break
            end
            echo "$RED$STARTLLM_BULLET "(t "Opción inválida." "Invalid option.")"$RESET"
        end
    end

    set -g REQUESTED_MTP "$picked_m"
    if test "$picked_m" = "none"
        set -g REQUESTED_SPEC_TYPE "none"
        echo "$GREEN$STARTLLM_BULLET$RESET "(t "MTP desactivado." "MTP disabled.")
    else
        set -g REQUESTED_SPEC_TYPE "draft-mtp"
        echo "$GREEN$STARTLLM_BULLET$RESET "(t "MTP seleccionado:" "Selected MTP:")" $BOLD$picked_m$RESET (spec-type: draft-mtp)"
        if test -z "$REQUESTED_MTP_NGL"; and isatty stdin
            read -P (t "$STARTLLM_BULLET ¿Cargar MTP en VRAM de la GPU? [S/n] (n = CPU para ahorrar VRAM): " "$STARTLLM_BULLET Load MTP into GPU VRAM? [Y/n] (n = CPU to save VRAM): ") mtp_gpu_ans
            if string match -qi 'n*' -- "$mtp_gpu_ans"
                set -g REQUESTED_MTP_NGL 0
            else
                set -g REQUESTED_MTP_NGL 99
            end
        end
    end
    return 0
end

function select_mtp_ngl_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_MTP_NGL (env_or_default CONTAINER_MTP_NGL (env_or_default LAST_MTP_NGL "$DEFAULT_MTP_NGL")))
    select_preset_interactive "mtp_ngl" \
        (t "Capas GPU del modelo draft MTP (-ngld / LLAMA_ARG_N_GPU_LAYERS_DRAFT)" "MTP Draft GPU Layers (-ngld / LLAMA_ARG_N_GPU_LAYERS_DRAFT)") \
        "$STARTLLM_BULLET MTP NGL ❯ " \
        "$cur" "$DEFAULT_MTP_NGL" "$DEFAULT_MTP_NGL" \
        (t "99 (todas) o 0 (CPU)" "99 (all) or 0 (CPU)") \
        "99|"(t "Todas las capas draft en GPU — máximo speedup (~1.5 GB VRAM)" "All draft layers on GPU — max speedup (~1.5 GB VRAM)") \
        "0|"(t "Solo CPU — ahorra ~1.5 GB de VRAM con draft apenas más lento" "CPU only — saves ~1.5 GB VRAM with slightly slower draft"); or return 1
    set -g REQUESTED_MTP_NGL "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Capas GPU del MTP:" "MTP GPU layers:")" $BOLD$REQUESTED_MTP_NGL$RESET"
    return 0
end

function select_mtp_n_max_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_MTP_N_MAX (env_or_default CONTAINER_MTP_N_MAX (env_or_default LAST_MTP_N_MAX "$DEFAULT_MTP_N_MAX")))
    select_preset_interactive "mtp_n_max" \
        (t "Tokens borrador máximos por paso (--spec-draft-n-max)" "Max Draft Tokens per Step (--spec-draft-n-max)") \
        "$STARTLLM_BULLET MTP n-max ❯ " \
        "$cur" "$DEFAULT_MTP_N_MAX" "$DEFAULT_MTP_N_MAX" \
        (t "ej: 2, 3, 4" "e.g. 2, 3, 4") \
        "2|"(t "2 tokens — punto dulce equilibrado entre aceptación y verificación" "2 tokens — balanced sweet spot between acceptance and verification") \
        "3|"(t "3 tokens — especulación más agresiva, útil en código o texto estructurado" "3 tokens — more aggressive speculation, great for code/structured text") \
        "4|"(t "4 tokens — mayor overhead si baja la aceptación en texto creativo" "4 tokens — higher overhead if acceptance drops on creative text") \
        "1|"(t "1 token — mínimo overhead, aceleración conservadora" "1 token — minimal overhead, conservative speedup"); or return 1
    set -g REQUESTED_MTP_N_MAX "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET MTP draft-n-max: $BOLD$REQUESTED_MTP_N_MAX$RESET"
    return 0
end

function select_mtp_n_min_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_MTP_N_MIN (env_or_default CONTAINER_MTP_N_MIN (env_or_default LAST_MTP_N_MIN "$DEFAULT_MTP_N_MIN")))
    select_preset_interactive "mtp_n_min" \
        (t "Tokens borrador mínimos por paso (--spec-draft-n-min)" "Min Draft Tokens per Step (--spec-draft-n-min)") \
        "$STARTLLM_BULLET MTP n-min ❯ " \
        "$cur" "$DEFAULT_MTP_N_MIN" "$DEFAULT_MTP_N_MIN" \
        (t "auto o entero >= 0 (ej: 0, 1, 2)" "auto or int >= 0 (e.g. 0, 1, 2)") \
        "auto|"(t "Default de llama.cpp (0) — aprovecha incluso 1 token borrador" "llama.cpp default (0) — uses even 1 proposed draft token") \
        "0|"(t "Sin mínimo (0) — acepta cualquier cantidad propuesta por el draft" "No minimum (0) — accepts any draft count") \
        "1|"(t "Mínimo 1 token — solo verifica si propone al menos 1 token" "Min 1 token — only verifies if at least 1 token is proposed") \
        "2|"(t "Mínimo 2 tokens — evita verificar rachas cortas de 1 solo token" "Min 2 tokens — skips 1-token streaks"); or return 1
    set -g REQUESTED_MTP_N_MIN "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET MTP draft-n-min: $BOLD$REQUESTED_MTP_N_MIN$RESET"
    return 0
end

function select_mtp_p_min_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_MTP_P_MIN (env_or_default CONTAINER_MTP_P_MIN (env_or_default LAST_MTP_P_MIN "$DEFAULT_MTP_P_MIN")))
    select_preset_interactive "mtp_p_min" \
        (t "Probabilidad mínima del borrador (--spec-draft-p-min)" "Min Draft Probability (--spec-draft-p-min)") \
        "$STARTLLM_BULLET MTP p-min ❯ " \
        "$cur" "$DEFAULT_MTP_P_MIN" "$DEFAULT_MTP_P_MIN" \
        (t "auto o decimal 0.0..1.0 (ej: 0.75)" "auto or float 0.0..1.0 (e.g. 0.75)") \
        "auto|"(t "Default de llama.cpp (~0.75-0.80) — equilibrio automático" "llama.cpp default (~0.75-0.80) — automatic balance") \
        "0.75|"(t "Equilibrado (0.75) — buen balance entre tokens adelantados y rechazos" "Balanced (0.75) — good balance between speedup and rejections") \
        "0.85|"(t "Conservador (0.85) — solo arriesga tokens muy seguros" "Conservative (0.85) — only speculates high-confidence tokens") \
        "0.60|"(t "Agresivo (0.60) — especula más en código repetitivo o predecible" "Aggressive (0.60) — speculates more on repetitive code/text") \
        "0.50|"(t "Muy agresivo (0.50) — máximo intento de especulación" "Very aggressive (0.50) — maximum speculation attempts"); or return 1
    set -g REQUESTED_MTP_P_MIN "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET MTP draft-p-min: $BOLD$REQUESTED_MTP_P_MIN$RESET"
    return 0
end

function select_ctx_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_CTX (env_or_default CONTAINER_CTX "$LAST_CTX_SIZE"))
    select_preset_interactive "ctx" \
        (t "Tamaño de ventana de contexto (LLAMA_ARG_CTX_SIZE)" "Context Window Size (LLAMA_ARG_CTX_SIZE)") \
        (t "$STARTLLM_BULLET Contexto ❯ " "$STARTLLM_BULLET Context ❯ ") \
        "$cur" "$REC_CTX" "$REC_CTX" \
        (t "ej: 24k o 40960" "e.g. 24k or 40960") \
        "131072|"(t "128k tokens — ventana máxima, ideal para modelos chicos (<= 4B)" "128k tokens — max window, ideal for small models (<= 4B)") \
        "65536|"(t "64k tokens — sesiones largas, repos y documentos extensos" "64k tokens — long sessions, repos, and large documents") \
        "49152|"(t "48k tokens — contexto medio-alto manteniendo buen margen de VRAM" "48k tokens — medium-high context keeping solid VRAM headroom") \
        "32768|"(t "32k tokens — punto equilibrado para modelos medianos y MoE" "32k tokens — balanced sweet spot for medium & MoE models") \
        "16384|"(t "16k tokens — margen seguro con visión pesada o modelos > 8 GB" "16k tokens — safe margin for heavy vision or > 8 GB models") \
        "8192|"(t "8k tokens — consumo liviano para chats cortos y rápidos" "8k tokens — lightweight VRAM for short fast chats") \
        "4096|"(t "4k tokens — consumo mínimo de KV Cache en VRAM" "4k tokens — minimal KV Cache VRAM usage"); or return 1
    set -g REQUESTED_CTX "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Contexto seleccionado:" "Selected context:")" $BOLD$REQUESTED_CTX$RESET tokens"
    return 0
end

function select_ngl_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_NGL (env_or_default CONTAINER_NGL "$LAST_NGL"))
    select_preset_interactive "ngl" \
        (t "Capas descargadas a GPU (LLAMA_ARG_N_GPU_LAYERS)" "GPU Offloaded Layers (LLAMA_ARG_N_GPU_LAYERS)") \
        (t "$STARTLLM_BULLET Capas GPU ❯ " "$STARTLLM_BULLET GPU Layers ❯ ") \
        "$cur" "$REC_NGL" "$REC_NGL" \
        (t "ej: 36 o all" "e.g. 36 or all") \
        "99|"(t "Todas las capas en GPU (all) — máximo rendimiento (también con --cpu-moe)" "All layers on GPU (all) — peak speed (also keep 99 with --cpu-moe)") \
        "40|"(t "Offload parcial alto — mayoría en GPU dejando margen extra de VRAM" "High partial offload — most layers on GPU with extra VRAM headroom") \
        "32|"(t "Offload parcial medio — reparte capas entre GPU y CPU" "Medium partial offload — splits layers between GPU and CPU") \
        "24|"(t "Mitad aprox. en GPU y el resto en RAM de CPU" "Roughly half on GPU, rest in CPU RAM") \
        "16|"(t "Offload liviano en GPU — bajo uso de VRAM, generación más lenta" "Light GPU offload — low VRAM usage, slower generation") \
        "0|"(t "0 capas — ejecución 100% en CPU, cero VRAM ocupada" "0 layers — 100% CPU execution, zero VRAM used"); or return 1
    set -g REQUESTED_NGL "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Capas GPU seleccionadas:" "Selected GPU layers:")" $BOLD$REQUESTED_NGL$RESET"
    return 0
end

function select_moe_interactive
    get_ref_model_and_vision
    set -l cur_cm (env_or_default REQUESTED_CPU_MOE (env_or_default CONTAINER_CPU_MOE (env_or_default LAST_CPU_MOE "$DEFAULT_CPU_MOE")))
    set -l cur_ncm (env_or_default REQUESTED_N_CPU_MOE (env_or_default CONTAINER_N_CPU_MOE (env_or_default LAST_N_CPU_MOE "$DEFAULT_N_CPU_MOE")))
    set -l cur_mode "off"
    if test "$cur_cm" = "on"
        set cur_mode "cpu-moe"
    else if test "$cur_ncm" -gt 0
        set cur_mode "n:$cur_ncm"
    end
    set -l rec_mode "off"
    if test "$REC_CPU_MOE" = "on"
        set rec_mode "cpu-moe"
    end

    set -l moe_meta (string split ' ' -- (get_gguf_moe_info "$REF_MODEL"))
    set -l max_layers 0
    set -l expert_cnt 0
    set -l expert_used 0
    if test (count $moe_meta) -ge 3
        set max_layers "$moe_meta[1]"
        set expert_cnt "$moe_meta[2]"
        set expert_used "$moe_meta[3]"
    end

    set -l hdr_title (t "Offload de expertos MoE a RAM (--cpu-moe / --n-cpu-moe)" "MoE Expert Offload to RAM (--cpu-moe / --n-cpu-moe)")
    set -l custom_hint (t "cantidad N de capas MoE en RAM (ej: 24, 32)" "number N of MoE layers in RAM (e.g. 24, 32)")
    set -l preset_args \
        "off|"(t "Desactivado — mantiene todas las capas en GPU según --n-gpu-layers" "Disabled — keeps all layers on GPU per --n-gpu-layers") \
        "cpu-moe|"(t "Todas las capas MoE en RAM/CPU — atención y KV Cache en GPU (MoE grandes)" "All MoE layers in RAM/CPU — attention & KV Cache on GPU (large MoE)")

    if test "$max_layers" -gt 0
        if test "$expert_cnt" -gt 0
            set hdr_title "$hdr_title | "(t "Tope: $max_layers capas, $expert_cnt expertos ($expert_used activos)" "Cap: $max_layers layers, $expert_cnt experts ($expert_used active)")
        else
            set hdr_title "$hdr_title | "(t "Tope: $max_layers capas" "Cap: $max_layers layers")
        end
        set custom_hint (t "cantidad N de capas MoE en RAM (tope: 0..$max_layers)" "number N of MoE layers in RAM (cap: 0..$max_layers)")
        set -l l75 (math "round($max_layers * 0.75)")
        set -l l50 (math "round($max_layers * 0.50)")
        set -l l25 (math "round($max_layers * 0.25)")
        if test "$l75" -gt 0 -a "$l75" -lt "$max_layers"
            set -l gpu_rem (math "$max_layers - $l75")
            set preset_args $preset_args "n:$l75|"(t "Primeras $l75/$max_layers capas MoE (~75%) en RAM, $gpu_rem en VRAM" "First $l75/$max_layers MoE layers (~75%) in RAM, $gpu_rem in VRAM")
        end
        if test "$l50" -gt 0 -a "$l50" -lt "$l75"
            set -l gpu_rem (math "$max_layers - $l50")
            set preset_args $preset_args "n:$l50|"(t "Primeras $l50/$max_layers capas MoE (~50%) en RAM, $gpu_rem en VRAM" "First $l50/$max_layers MoE layers (~50%) in RAM, $gpu_rem in VRAM")
        end
        if test "$l25" -gt 0 -a "$l25" -lt "$l50"
            set -l gpu_rem (math "$max_layers - $l25")
            set preset_args $preset_args "n:$l25|"(t "Primeras $l25/$max_layers capas MoE (~25%) en RAM, $gpu_rem en VRAM" "First $l25/$max_layers MoE layers (~25%) in RAM, $gpu_rem in VRAM")
        end
    else
        set preset_args $preset_args \
            "n:32|"(t "Primeras 32 capas MoE en RAM/CPU, el resto en VRAM" "First 32 MoE layers in RAM/CPU, rest in VRAM") \
            "n:24|"(t "Primeras 24 capas MoE en RAM/CPU, el resto en VRAM" "First 24 MoE layers in RAM/CPU, rest in VRAM") \
            "n:16|"(t "Primeras 16 capas MoE en RAM/CPU, el resto en VRAM" "First 16 MoE layers in RAM/CPU, rest in VRAM")
    end

    select_preset_interactive "moe_mode" \
        "$hdr_title" "$STARTLLM_BULLET MoE Offload ❯ " "$cur_mode" "$rec_mode" "$rec_mode" "$custom_hint" $preset_args; or return 1

    set -l val "$INTERACTIVE_RESULT"
    if test "$val" = "off" -o "$val" = "0"
        set -g REQUESTED_CPU_MOE "off"
        set -g REQUESTED_N_CPU_MOE 0
        echo "$GREEN$STARTLLM_BULLET$RESET "(t "MoE Offload desactivado." "MoE Offload disabled.")
    else if test "$val" = "cpu-moe" -o "$val" = "all" -o "$val" = "on"
        set -g REQUESTED_CPU_MOE "on"
        set -g REQUESTED_N_CPU_MOE 0
        echo "$GREEN$STARTLLM_BULLET$RESET MoE Offload: $BOLD--cpu-moe$RESET ("(t "todas las capas de expertos en RAM/CPU" "all expert layers in RAM/CPU")")."
    else
        set -l n (string replace -r '^n:' '' -- "$val")
        if string match -qr '^[0-9]+$' -- "$n"
            if test "$max_layers" -gt 0 -a "$n" -gt "$max_layers"
                echo "$YELLOW$STARTLLM_BULLET "(t "Pediste $n capas y el tope de este modelo es $max_layers; ajustando a $max_layers." "Requested $n layers but model cap is $max_layers; clamping to $max_layers.")"$RESET"
                set n "$max_layers"
            end
            set -g REQUESTED_CPU_MOE "off"
            set -g REQUESTED_N_CPU_MOE "$n"
            if test "$max_layers" -gt 0
                set -l gpu_rem (math "$max_layers - $n")
                echo "$GREEN$STARTLLM_BULLET$RESET MoE Offload: $BOLD--n-cpu-moe $n$RESET ($n/$max_layers "(t "capas en RAM, $gpu_rem en VRAM" "layers in RAM, $gpu_rem in VRAM")")."
            else
                echo "$GREEN$STARTLLM_BULLET$RESET MoE Offload: $BOLD--n-cpu-moe $n$RESET."
            end
        end
    end
    return 0
end

function select_moe_cache_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_MOE_CACHE_MIB (env_or_default CONTAINER_MOE_CACHE_MIB (env_or_default LAST_MOE_CACHE_MIB "$DEFAULT_MOE_CACHE_MIB")))
    select_preset_interactive "moe_cache_mib" \
        (t "Caché GPU en VRAM para expertos MoE en CPU (--moe-cache-mib)" "GPU VRAM Cache for CPU MoE Experts (--moe-cache-mib)") \
        "$STARTLLM_BULLET MoE Cache ❯ " "$cur" "$REC_MOE_CACHE_MIB" "$REC_MOE_CACHE_MIB" \
        (t "MiB en VRAM (0 = off, ej: 1024, 2048)" "MiB in VRAM (0 = off, e.g. 1024, 2048)") \
        "0|"(t "Desactivado — deja toda la VRAM libre para KV Cache" "Disabled — leaves all VRAM free for KV Cache") \
        "1024|"(t "1024 MiB (1 GB) — cachea expertos calientes en GPU" "1024 MiB (1 GB) — caches hot experts on GPU") \
        "2048|"(t "2048 MiB (2 GB) — caché más amplia cuando sobra VRAM" "2048 MiB (2 GB) — larger cache when VRAM allows") \
        "3072|"(t "3072 MiB (3 GB) — caché agresiva con contextos moderados" "3072 MiB (3 GB) — aggressive cache for moderate contexts"); or return 1
    set -g REQUESTED_MOE_CACHE_MIB "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET MoE GPU Cache: $BOLD$REQUESTED_MOE_CACHE_MIB MiB$RESET"
    return 0
end

function select_think_interactive
    load_container_config true
    load_last_state
    set -l current_think (env_or_default REQUESTED_THINK (env_or_default CONTAINER_THINK (env_or_default LAST_THINK "$DEFAULT_THINK")))
    select_preset_interactive "think" \
        (t "Modo de pensamiento / razonamiento (REASONING / THINK_BUDGET)" "Reasoning / Thinking Mode (REASONING / THINK_BUDGET)") \
        (t "$STARTLLM_BULLET Pensamiento ❯ " "$STARTLLM_BULLET Thinking ❯ ") \
        "$current_think" "" "$DEFAULT_THINK" "default|off|low|medium|high" \
        "default|"(t "Por defecto del modelo — decide el template o el cliente" "Model default — template or client decides") \
        "off|"(t "Desactivado — respuesta directa al instante y máximo tok/s" "Disabled — instant direct answer and max tok/s") \
        "low|"(t "Presupuesto bajo (~1024 tokens) — chequeos rápidos" "Low budget (~1024 tokens) — quick checks") \
        "medium|"(t "Presupuesto medio (~2048 tokens) — balanceado para código" "Medium budget (~2048 tokens) — balanced for coding") \
        "high|"(t "Sin límite — cadena de pensamiento completa" "Unlimited — full chain-of-thought for hard problems"); or return 1
    set -g REQUESTED_THINK "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Modo de pensamiento:" "Thinking mode:")" $BOLD$REQUESTED_THINK$RESET"
    return 0
end

function select_batch_interactive
    get_ref_model_and_vision
    set -l cur_b (env_or_default REQUESTED_BATCH (env_or_default CONTAINER_BATCH (env_or_default LAST_BATCH "$DEFAULT_BATCH_SIZE")))
    set -l cur_ub (env_or_default REQUESTED_UBATCH (env_or_default CONTAINER_UBATCH (env_or_default LAST_UBATCH "$DEFAULT_UBATCH_SIZE")))
    set -l cur_pair "$cur_b/$cur_ub"
    set -l rec_pair "$REC_BATCH/$REC_UBATCH"

    select_preset_interactive "batch_pair" \
        (t "Batch / Micro-Batch de prefill (-b / -ub)" "Prefill Batch / Micro-Batch (-b / -ub)") \
        "$STARTLLM_BULLET Batch/Ubatch ❯ " "$cur_pair" "$rec_pair" "$rec_pair" \
        (t "ej: 2048/512 o 4096/1024" "e.g. 2048/512 or 4096/1024") \
        "4096/1024|"(t "Máxima velocidad de prefill en modelos chicos (<= 4.8 GB), mayor pico VRAM" "Peak prefill speed on small models (<= 4.8 GB), higher VRAM spike") \
        "2048/1024|"(t "Prefill rápido con pico de VRAM medio-alto" "Fast prefill with medium-high VRAM spike") \
        "2048/512|"(t "Punto dulce para modelos medianos, MoE y visión con VRAM controlada" "Sweet spot for medium, MoE & vision models with controlled VRAM") \
        "1024/256|"(t "Perfil conservador que minimiza picos de VRAM en modelos pesados" "Conservative profile minimizing VRAM spikes on heavy models"); or return 1

    set -l parts (string split -m 1 '/' -- "$INTERACTIVE_RESULT")
    set -g REQUESTED_BATCH "$parts[1]"
    set -g REQUESTED_UBATCH "$parts[2]"
    echo "$GREEN$STARTLLM_BULLET$RESET Batch/Ubatch: $BOLD$REQUESTED_BATCH / $REQUESTED_UBATCH$RESET"
    return 0
end

function select_kv_interactive
    get_ref_model_and_vision
    set -l cur_k (env_or_default REQUESTED_KV_K (env_or_default CONTAINER_KV_K (env_or_default LAST_KV_K "$DEFAULT_KV_K")))
    set -l cur_v (env_or_default REQUESTED_KV_V (env_or_default CONTAINER_KV_V (env_or_default LAST_KV_V "$DEFAULT_KV_V")))
    set -l cur_pair "$cur_k/$cur_v"
    set -l rec_pair "$REC_KV_K/$REC_KV_V"

    select_preset_interactive "kv_pair" \
        (t "Cuantización de KV Cache (K/V) — requiere Flash Attention" "KV Cache Quantization (K/V) — requires Flash Attention") \
        "$STARTLLM_BULLET KV Cache ❯ " "$cur_pair" "$rec_pair" "$rec_pair" \
        (t "ej: q8_0/q8_0, q8_0/q4_0, f16/f16" "e.g. q8_0/q8_0, q8_0/q4_0, f16/f16") \
        "q8_0/q8_0|"(t "Reduce ~50% VRAM vs f16 con pérdida casi nula (recomendado)" "Cuts ~50% VRAM vs f16 with near-zero quality loss (recommended)") \
        "q8_0/q4_0|"(t "Ahorra aún más VRAM cuantizando Values a 4-bit y Keys en 8-bit" "Saves even more VRAM with 4-bit Values and 8-bit Keys") \
        "f16/f16|"(t "Precisión completa sin cuantizar (doble de VRAM)" "Full unquantized precision (2x VRAM)") \
        "q4_0/q4_0|"(t "Máxima compresión KV para contextos muy largos en VRAM justa" "Max KV compression for very long contexts on tight VRAM"); or return 1

    set -l parts (string split -m 1 '/' -- "$INTERACTIVE_RESULT")
    set -g REQUESTED_KV_K "$parts[1]"
    set -g REQUESTED_KV_V "$parts[2]"
    echo "$GREEN$STARTLLM_BULLET$RESET KV Cache: $BOLD$REQUESTED_KV_K / $REQUESTED_KV_V$RESET"
    return 0
end

function select_flash_attn_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_FLASH_ATTN (env_or_default CONTAINER_FLASH_ATTN (env_or_default LAST_FLASH_ATTN "$DEFAULT_FLASH_ATTN")))
    select_preset_interactive "flash_attn" \
        "Flash Attention (-fa / LLAMA_ARG_FLASH_ATTN)" \
        "$STARTLLM_BULLET Flash Attn ❯ " "$cur" "$REC_FLASH_ATTN" "$REC_FLASH_ATTN" "on|off|auto" \
        "on|"(t "Activado — atención más rápida, menos VRAM y habilita KV cuantizado" "Enabled — faster attention, less VRAM, enables quantized KV") \
        "auto|"(t "Automático — llama.cpp decide según arquitectura y backend" "Auto — llama.cpp decides based on architecture and backend") \
        "off|"(t "Desactivado — solo para depurar glitches (fuerza KV en f16)" "Disabled — debugging only (forces f16 KV)"); or return 1
    set -g REQUESTED_FLASH_ATTN "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Flash Attention: $BOLD$REQUESTED_FLASH_ATTN$RESET"
    return 0
end

function select_load_mode_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_LOAD_MODE (env_or_default CONTAINER_LOAD_MODE (env_or_default LAST_LOAD_MODE "$DEFAULT_LOAD_MODE")))
    select_preset_interactive "load_mode" \
        (t "Modo de carga de pesos GGUF (-lm / LLAMA_ARG_LOAD_MODE)" "GGUF Weight Load Mode (-lm / LLAMA_ARG_LOAD_MODE)") \
        "$STARTLLM_BULLET Load Mode ❯ " "$cur" "$REC_LOAD_MODE" "$REC_LOAD_MODE" "auto|mmap|none|mlock|mmap+mlock|dio" \
        "auto|"(t "Por defecto — usa mmap automáticamente si está soportado" "Default — uses mmap automatically when supported") \
        "mmap|"(t "Mapea el GGUF directo desde NVMe (arranque casi instantáneo)" "Memory-maps GGUF directly from NVMe (near-instant startup)") \
        "none|"(t "Carga pesos directo a RAM heap sin mmap" "Loads weights directly to RAM heap without mmap") \
        "mlock|"(t "Bloquea pesos en RAM física sin swap (vigilar RAM en MoE)" "Pins weights in physical RAM without swap (watch RAM on MoE)") \
        "mmap+mlock|"(t "Mapea el archivo y fija las páginas activas en RAM física" "Memory-maps file and pins active pages in RAM") \
        "dio|"(t "Direct I/O — saltea la page cache del kernel" "Direct I/O — bypasses kernel page cache"); or return 1
    set -g REQUESTED_LOAD_MODE "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Load Mode: $BOLD$REQUESTED_LOAD_MODE$RESET"
    return 0
end

function select_threads_interactive
    get_ref_model_and_vision
    set -l cur_t (env_or_default REQUESTED_THREADS (env_or_default CONTAINER_THREADS (env_or_default LAST_THREADS "$DEFAULT_THREADS")))
    set -l cur_tb (env_or_default REQUESTED_THREADS_BATCH (env_or_default CONTAINER_THREADS_BATCH (env_or_default LAST_THREADS_BATCH "$DEFAULT_THREADS_BATCH")))
    set -l cur_pair "$cur_t/$cur_tb"
    set -l rec_pair "$REC_THREADS/$REC_THREADS_BATCH"

    select_preset_interactive "threads_pair" \
        (t "Hilos de CPU (generación / batch prefill)" "CPU Threads (generation / batch prefill)") \
        "$STARTLLM_BULLET Threads ❯ " "$cur_pair" "$rec_pair" "$rec_pair" \
        (t "ej: 6/8 o 8/12" "e.g. 6/8 or 8/12") \
        "6/8|"(t "Equilibrado — deja núcleos libres para el escritorio" "Balanced — leaves free cores for desktop responsiveness") \
        "6/10|"(t "Hilos extra en prefill para visión en CPU u offload parcial" "Extra prefill threads for CPU vision or partial offload") \
        "8/12|"(t "Alto rendimiento en generación + prefill (óptimo MoE en CPU)" "High throughput gen + prefill (optimal for CPU MoE)") \
        "8/16|"(t "Máximo uso de hilos durante prefill pesado" "Max threads during heavy prompt prefill") \
        "4/6|"(t "Modo silencioso / bajo uso de CPU" "Quiet / low CPU usage mode"); or return 1

    set -l parts (string split -m 1 '/' -- "$INTERACTIVE_RESULT")
    set -g REQUESTED_THREADS "$parts[1]"
    set -g REQUESTED_THREADS_BATCH "$parts[2]"
    echo "$GREEN$STARTLLM_BULLET$RESET Threads: $BOLD gen=$REQUESTED_THREADS / batch=$REQUESTED_THREADS_BATCH$RESET"
    return 0
end

function select_parallel_interactive
    get_ref_model_and_vision
    set -l cur_np (env_or_default REQUESTED_PARALLEL (env_or_default CONTAINER_PARALLEL (env_or_default LAST_PARALLEL "$DEFAULT_PARALLEL")))
    select_preset_interactive "parallel" \
        (t "Slots concurrentes (-np) — >1 activa KV Cache unificado" "Concurrent Slots (-np) — >1 enables unified KV Cache") \
        (t "$STARTLLM_BULLET Paralelo ❯ " "$STARTLLM_BULLET Parallel ❯ ") \
        "$cur_np" "$REC_PARALLEL" "$REC_PARALLEL" (t "ej: 1, 2, 4" "e.g. 1, 2, 4") \
        "1|"(t "1 slot — dedica 100% del contexto y KV a una sola sesión" "1 slot — dedicates 100% of context & KV to a single session") \
        "2|"(t "2 slots compartidos (kv-unified) — dos chats o agentes a la vez" "2 shared slots (kv-unified) — two concurrent chats or agents") \
        "3|"(t "3 slots compartidos — concurrencia media multi-agente" "3 shared slots — medium multi-agent concurrency") \
        "4|"(t "4 slots compartidos — alta concurrencia (requiere buen contexto)" "4 shared slots — high concurrency (pair with large context)"); or return 1
    set -g REQUESTED_PARALLEL "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET "(t "Slots paralelos:" "Parallel slots:")" $BOLD$REQUESTED_PARALLEL$RESET"
    return 0
end

function select_fit_interactive
    get_ref_model_and_vision
    set -l cur_ft (env_or_default REQUESTED_FIT_TARGET (env_or_default CONTAINER_FIT_TARGET (env_or_default LAST_FIT_TARGET "$DEFAULT_FIT_TARGET")))
    select_preset_interactive "fit_target" \
        (t "Margen libre de VRAM para Auto-Fit (--fit-target MiB)" "Auto-Fit Free VRAM Margin (--fit-target MiB)") \
        "$STARTLLM_BULLET Fit Target ❯ " "$cur_ft" "$REC_FIT_TARGET" "$REC_FIT_TARGET" (t "ej: 512, 1024, 1536" "e.g. 512, 1024, 1536") \
        "512|"(t "512 MiB reservados — maximiza VRAM para modelo/ctx" "512 MiB reserved — maximizes VRAM for model/ctx") \
        "1024|"(t "1024 MiB (1 GB) — margen seguro para escritorio y apps" "1024 MiB (1 GB) — safe margin for desktop & everyday apps") \
        "1280|"(t "1280 MiB — colchón conservador en modelos pesados" "1280 MiB — conservative buffer for heavy models") \
        "1536|"(t "1536 MiB — margen extra con video o varios monitores" "1536 MiB — extra headroom with video or multi-monitor"); or return 1
    set -g REQUESTED_FIT_TARGET "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Fit Target: $BOLD$REQUESTED_FIT_TARGET MiB$RESET"
    return 0
end

function select_fit_ctx_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_FIT_CTX (env_or_default CONTAINER_FIT_CTX (env_or_default LAST_FIT_CTX "$DEFAULT_FIT_CTX")))
    select_preset_interactive "fit_ctx" \
        (t "Piso mínimo de contexto para Auto-Fit (--fit-ctx)" "Auto-Fit Min Context Floor (--fit-ctx)") \
        "$STARTLLM_BULLET Fit Min Ctx ❯ " "$cur" "$REC_FIT_CTX" "$REC_FIT_CTX" (t "ej: 4k, 8k, 16k" "e.g. 4k, 8k, 16k") \
        "4096|"(t "4k tokens — piso mínimo por defecto de llama.cpp" "4k tokens — llama.cpp default minimum floor") \
        "8192|"(t "8k tokens — garantiza al menos 8k al autoajustar" "8k tokens — guarantees at least 8k when auto-fitting") \
        "16384|"(t "16k tokens — protege 16k incluso con VRAM justa" "16k tokens — protects 16k even on tight VRAM") \
        "32768|"(t "32k tokens — fuerza al menos 32k (puede bajar capas a CPU)" "32k tokens — enforces 32k (may offload layers to CPU)"); or return 1
    set -g REQUESTED_FIT_CTX "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Fit Min Ctx: $BOLD$REQUESTED_FIT_CTX$RESET"
    return 0
end

function select_cache_reuse_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_CACHE_REUSE (env_or_default CONTAINER_CACHE_REUSE (env_or_default LAST_CACHE_REUSE "$DEFAULT_CACHE_REUSE")))
    select_preset_interactive "cache_reuse" \
        (t "Umbral de reuso de KV Cache por prefijo (--cache-reuse)" "KV Cache Prefix Reuse Threshold (--cache-reuse)") \
        "$STARTLLM_BULLET Cache Reuse ❯ " "$cur" "$REC_CACHE_REUSE" "$REC_CACHE_REUSE" (t "ej: 0 (off), 128, 256, 512" "e.g. 0 (off), 128, 256, 512") \
        "256|"(t "256 tokens — balance óptimo para chats largos y agentes" "256 tokens — optimal balance for multi-turn chats & agents") \
        "512|"(t "512 tokens — solo reutiliza prefijos grandes" "512 tokens — only reuses large prefixes") \
        "128|"(t "128 tokens — reuso agresivo para prompts repetitivos cortos" "128 tokens — aggressive reuse for shorter repetitive prompts") \
        "0|"(t "0 — desactivado (recalcula todo el prompt cada vez)" "0 — disabled (recomputes full prompt each time)"); or return 1
    set -g REQUESTED_CACHE_REUSE "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Cache Reuse: $BOLD$REQUESTED_CACHE_REUSE$RESET"
    return 0
end

function select_cache_ram_interactive
    get_ref_model_and_vision
    set -l cur (env_or_default REQUESTED_CACHE_RAM (env_or_default CONTAINER_CACHE_RAM (env_or_default LAST_CACHE_RAM "$DEFAULT_CACHE_RAM")))
    select_preset_interactive "cache_ram" \
        (t "Tope de RAM para Prompt Cache (--cache-ram en MiB)" "System RAM Cap for Prompt Cache (--cache-ram MiB)") \
        "$STARTLLM_BULLET Cache RAM ❯ " "$cur" "$DEFAULT_CACHE_RAM" "$DEFAULT_CACHE_RAM" (t "MiB (0 = off, -1 = sin límite)" "MiB (0 = off, -1 = unlimited)") \
        "8192|"(t "8192 MiB (8 GB) — default de llama.cpp" "8192 MiB (8 GB) — llama.cpp default") \
        "4096|"(t "4096 MiB (4 GB) — deja más RAM libre para MoE en CPU" "4096 MiB (4 GB) — leaves more free RAM for CPU MoE") \
        "2048|"(t "2048 MiB (2 GB) — huella liviana en RAM" "2048 MiB (2 GB) — lightweight RAM footprint") \
        "0|"(t "0 — desactivado (sin caché de prompts en RAM)" "0 — disabled (no prompt cache in RAM)") \
        "-1|"(t "-1 — sin límite de RAM para prompt cache" "-1 — unlimited RAM for prompt cache"); or return 1
    set -g REQUESTED_CACHE_RAM "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Cache RAM: $BOLD$REQUESTED_CACHE_RAM MiB$RESET"
    return 0
end

function select_sampling_preset_interactive
    resolve_effective_values
    set -l cur_summary "custom"
    if test "$EFFECTIVE_TEMP" = "auto" -a "$EFFECTIVE_TOP_P" = "auto" -a "$EFFECTIVE_TOP_K" = "auto" -a "$EFFECTIVE_MIN_P" = "auto" -a "$EFFECTIVE_REPEAT_PENALTY" = "auto" -a "$EFFECTIVE_PRESENCE_PENALTY" = "auto"
        set cur_summary "auto"
    end

    select_preset_interactive "sampling_preset" \
        (t "Presets de Sampling del servidor" "Server Sampling Presets") \
        "$STARTLLM_BULLET Sampling ❯ " "$cur_summary" "auto" "auto" "auto|coding|balanced|creative|qwen-thinking" \
        "auto|"(t "Sin forzar — respeta WebUI, cliente API o metadata del modelo" "Unforced — respects WebUI, API client, or model metadata") \
        "coding|"(t "Código preciso (temp=0.2, top_p=0.9, top_k=20, min_p=0.05)" "Precise coding (temp=0.2, top_p=0.9, top_k=20, min_p=0.05)") \
        "balanced|"(t "Chat equilibrado (temp=0.7, top_p=0.9, top_k=40, min_p=0.05, rep=1.05)" "Balanced chat (temp=0.7, top_p=0.9, top_k=40, min_p=0.05, rep=1.05)") \
        "creative|"(t "Escritura creativa (temp=1.0, top_p=0.95, top_k=50, min_p=0.05, pres=0.3)" "Creative writing (temp=1.0, top_p=0.95, top_k=50, min_p=0.05, pres=0.3)") \
        "qwen-thinking|"(t "Recomendado Qwen Thinking (temp=0.6, top_p=0.95, top_k=20, min_p=0.0)" "Recommended Qwen Thinking (temp=0.6, top_p=0.95, top_k=20, min_p=0.0)"); or return 1

    switch "$INTERACTIVE_RESULT"
        case auto default
            set -g REQUESTED_TEMP "auto"; set -g REQUESTED_TOP_P "auto"; set -g REQUESTED_TOP_K "auto"
            set -g REQUESTED_MIN_P "auto"; set -g REQUESTED_REPEAT_PENALTY "auto"; set -g REQUESTED_PRESENCE_PENALTY "auto"
            echo "$GREEN$STARTLLM_BULLET$RESET Sampling: $BOLD auto$RESET"
        case coding
            set -g REQUESTED_TEMP "0.2"; set -g REQUESTED_TOP_P "0.9"; set -g REQUESTED_TOP_K "20"
            set -g REQUESTED_MIN_P "0.05"; set -g REQUESTED_REPEAT_PENALTY "1.0"; set -g REQUESTED_PRESENCE_PENALTY "0.0"
            echo "$GREEN$STARTLLM_BULLET$RESET Sampling preset $BOLD coding$RESET."
        case balanced
            set -g REQUESTED_TEMP "0.7"; set -g REQUESTED_TOP_P "0.9"; set -g REQUESTED_TOP_K "40"
            set -g REQUESTED_MIN_P "0.05"; set -g REQUESTED_REPEAT_PENALTY "1.05"; set -g REQUESTED_PRESENCE_PENALTY "0.0"
            echo "$GREEN$STARTLLM_BULLET$RESET Sampling preset $BOLD balanced$RESET."
        case creative
            set -g REQUESTED_TEMP "1.0"; set -g REQUESTED_TOP_P "0.95"; set -g REQUESTED_TOP_K "50"
            set -g REQUESTED_MIN_P "0.05"; set -g REQUESTED_REPEAT_PENALTY "1.05"; set -g REQUESTED_PRESENCE_PENALTY "0.3"
            echo "$GREEN$STARTLLM_BULLET$RESET Sampling preset $BOLD creative$RESET."
        case qwen-thinking
            set -g REQUESTED_TEMP "0.6"; set -g REQUESTED_TOP_P "0.95"; set -g REQUESTED_TOP_K "20"
            set -g REQUESTED_MIN_P "0.0"; set -g REQUESTED_REPEAT_PENALTY "1.0"; set -g REQUESTED_PRESENCE_PENALTY "0.0"
            echo "$GREEN$STARTLLM_BULLET$RESET Sampling preset $BOLD qwen-thinking$RESET."
    end
    return 0
end

function select_sleep_idle_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_SLEEP_IDLE (env_or_default CONTAINER_SLEEP_IDLE (env_or_default LAST_SLEEP_IDLE "$DEFAULT_SLEEP_IDLE")))
    select_preset_interactive "sleep_idle" \
        (t "Auto-sleep para liberar VRAM tras inactividad (--sleep-idle-seconds)" "Auto-Sleep to Free VRAM When Idle (--sleep-idle-seconds)") \
        "$STARTLLM_BULLET Sleep Idle ❯ " "$cur" "-1" "-1" (t "segundos, ej: 300, 10m, 1h o -1 (off)" "seconds, e.g. 300, 10m, 1h, or -1 (off)") \
        "-1|"(t "Desactivado — mantiene el modelo siempre cargado en VRAM/RAM" "Disabled — keeps model loaded in VRAM/RAM at all times") \
        "300|"(t "5 minutos (300s) — libera VRAM rápido al dejar de usarlo" "5 minutes (300s) — frees VRAM quickly when idle") \
        "600|"(t "10 minutos (600s) — equilibrado para uso normal" "10 minutes (600s) — balanced for normal usage") \
        "1800|"(t "30 minutos (1800s) — práctico para sesiones de código" "30 minutes (1800s) — handy for intermittent coding") \
        "3600|"(t "1 hora (3600s) — solo descarga tras pausas largas" "1 hour (3600s) — only unloads after long idle periods"); or return 1
    set -g REQUESTED_SLEEP_IDLE "$INTERACTIVE_RESULT"
    if test "$REQUESTED_SLEEP_IDLE" = "-1"
        echo "$GREEN$STARTLLM_BULLET$RESET "(t "Auto-sleep desactivado." "Auto-sleep disabled.")
    else
        echo "$GREEN$STARTLLM_BULLET$RESET Auto-sleep: $BOLD$REQUESTED_SLEEP_IDLE s$RESET."
    end
    return 0
end

function select_vision_tokens_interactive
    get_ref_model_and_vision
    set -l cur_it (env_or_default REQUESTED_IMAGE_MAX_TOKENS (env_or_default CONTAINER_IMAGE_MAX_TOKENS (env_or_default LAST_IMAGE_MAX_TOKENS "$DEFAULT_IMAGE_MAX_TOKENS")))
    select_preset_interactive "image_tokens" \
        (t "Tope máximo de tokens visuales por imagen (--image-max-tokens)" "Max Visual Tokens per Image (--image-max-tokens)") \
        "$STARTLLM_BULLET Max Tokens Img ❯ " "$cur_it" "$REC_IMAGE_MAX_TOKENS" "$REC_IMAGE_MAX_TOKENS" (t "ej: auto, 512, 1024, 2048" "e.g. auto, 512, 1024, 2048") \
        "auto|"(t "Resolución nativa del modelo sin tope adicional" "Model native resolution with no extra cap") \
        "512|"(t "512 tokens/img — mínimo gasto de contexto y VRAM" "512 tokens/img — minimal context & VRAM cost") \
        "1024|"(t "1024 tokens/img — buen balance entre detalle y VRAM" "1024 tokens/img — balanced detail vs VRAM") \
        "2048|"(t "2048 tokens/img — alta resolución para documentos y OCR" "2048 tokens/img — high resolution for documents & OCR"); or return 1
    set -g REQUESTED_IMAGE_MAX_TOKENS "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Max tokens/img: $BOLD$REQUESTED_IMAGE_MAX_TOKENS$RESET"
    return 0
end

function select_backend_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_BACKEND (env_or_default CONTAINER_BACKEND (env_or_default LAST_BACKEND "$DEFAULT_BACKEND")))
    select_preset_interactive "backend" \
        (t "Backend GPU en Docker" "Docker GPU Backend") \
        "$STARTLLM_BULLET Backend ❯ " "$cur" "$DEFAULT_BACKEND" "$DEFAULT_BACKEND" "rocm|vulkan" \
        "rocm|"(t "HIP/ROCm — mayor velocidad en tok/s sobre GPUs AMD" "HIP/ROCm — peak tok/s throughput on AMD GPUs") \
        "vulkan|"(t "Vulkan — liviano, portable y estabilidad a prueba de balas" "Vulkan — lightweight, portable, and rock-solid stability"); or return 1
    set -g REQUESTED_BACKEND "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET Backend: $BOLD$REQUESTED_BACKEND$RESET"
    return 0
end

function select_swa_full_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_SWA_FULL (env_or_default CONTAINER_SWA_FULL (env_or_default LAST_SWA_FULL "$DEFAULT_SWA_FULL")))
    select_preset_interactive "swa_full" \
        "Sliding Window Attention Full KV (--swa-full / --no-swa-full)" \
        "$STARTLLM_BULLET SWA Full ❯ " "$cur" "auto" "auto" "auto|on|off" \
        "auto|"(t "Default del modelo — política nativa de SWA" "Model default — native SWA policy") \
        "off|"(t "Ventana deslizante estricta (--no-swa-full) — ahorra mucha VRAM en Gemma/Qwen" "Strict sliding window (--no-swa-full) — saves huge VRAM on Gemma/Qwen") \
        "on|"(t "KV completo (--swa-full) — máximo Prompt Cache Reuse a costa de más VRAM" "Full KV (--swa-full) — max Prompt Cache Reuse at higher VRAM cost"); or return 1
    set -g REQUESTED_SWA_FULL "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET SWA Full: $BOLD$REQUESTED_SWA_FULL$RESET"
    return 0
end

function select_kv_offload_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_KV_OFFLOAD (env_or_default CONTAINER_KV_OFFLOAD (env_or_default LAST_KV_OFFLOAD "$DEFAULT_KV_OFFLOAD")))
    select_preset_interactive "kv_offload" \
        (t "Ubicación del KV Cache (--kv-offload / --no-kv-offload)" "KV Cache Location (--kv-offload / --no-kv-offload)") \
        "$STARTLLM_BULLET KV Offload ❯ " "$cur" "on" "on" "on|off" \
        "on|"(t "KV Cache en VRAM de GPU (recomendado) — máxima velocidad" "KV Cache in GPU VRAM (recommended) — peak speed") \
        "off|"(t "KV Cache en RAM del host (-nkvo) — libera VRAM para más capas GPU" "KV Cache in host RAM (-nkvo) — frees VRAM for more GPU layers"); or return 1
    set -g REQUESTED_KV_OFFLOAD "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET KV Offload: $BOLD$REQUESTED_KV_OFFLOAD$RESET"
    return 0
end

function select_poll_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_POLL (env_or_default CONTAINER_POLL (env_or_default LAST_POLL "$DEFAULT_POLL")))
    select_preset_interactive "poll" \
        "CPU Polling / Spin-Wait (--poll 0..100)" \
        "$STARTLLM_BULLET CPU Poll ❯ " "$cur" "auto" "auto" (t "auto o 0..100" "auto or 0..100") \
        "auto|"(t "Default de llama.cpp (50) — equilibrio latencia/CPU" "llama.cpp default (50) — balanced latency/CPU") \
        "100|"(t "Busy-wait máximo (100) — mínima latencia con MoE/capas en CPU" "Max busy-wait (100) — lowest latency with CPU MoE/offload") \
        "50|"(t "Intermedio (50) — cargas mixtas" "Medium (50) — mixed workloads") \
        "0|"(t "Sin spin-wait (0) — ahorra CPU/calor en 100% GPU" "No spin-wait (0) — saves CPU/heat on 100% GPU"); or return 1
    set -g REQUESTED_POLL "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET CPU Poll: $BOLD$REQUESTED_POLL$RESET"
    return 0
end

function select_prio_interactive
    load_container_config true
    load_last_state
    set -l cur (env_or_default REQUESTED_PRIO (env_or_default CONTAINER_PRIO (env_or_default LAST_PRIO "$DEFAULT_PRIO")))
    select_preset_interactive "prio" \
        (t "Prioridad de proceso/hilos CPU (--prio, requiere SYS_NICE)" "CPU Process/Thread Priority (--prio, requires SYS_NICE)") \
        (t "$STARTLLM_BULLET Prioridad ❯ " "$STARTLLM_BULLET Priority ❯ ") \
        "$cur" "auto" "auto" "auto|low|normal|medium|high|realtime (-1..3)" \
        "auto|"(t "Default del SO — sin modificar prioridad" "OS default — unchanged priority") \
        "0|"(t "Normal (0) — planificación estándar" "Normal (0) — standard scheduling") \
        "1|"(t "Media (1) — ligera preferencia frente a background" "Medium (1) — slight preference over background tasks") \
        "2|"(t "Alta (2) — reduce micro-tirones en MoE/CPU (recomendado)" "High (2) — reduces micro-stutters on CPU/MoE (recommended)") \
        "3|"(t "Realtime (3) — máxima prioridad (usar con cuidado)" "Realtime (3) — maximum priority (use with care)") \
        "-1|"(t "Baja (-1) — prioriza el escritorio" "Low (-1) — prioritizes desktop responsiveness"); or return 1
    set -g REQUESTED_PRIO "$INTERACTIVE_RESULT"
    echo "$GREEN$STARTLLM_BULLET$RESET CPU Priority: $BOLD$REQUESTED_PRIO$RESET"
    return 0
end

function apply_recommended_profile_vars --argument-names target_v
    set -g REQUESTED_CTX "$REC_CTX"
    set -g REQUESTED_NGL "$REC_NGL"
    set -g REQUESTED_CPU_MOE "$REC_CPU_MOE"
    set -g REQUESTED_N_CPU_MOE "$REC_N_CPU_MOE"
    set -g REQUESTED_MOE_CACHE_MIB "$REC_MOE_CACHE_MIB"
    set -g REQUESTED_BATCH "$REC_BATCH"
    set -g REQUESTED_UBATCH "$REC_UBATCH"
    set -g REQUESTED_KV_K "$REC_KV_K"
    set -g REQUESTED_KV_V "$REC_KV_V"
    set -g REQUESTED_FLASH_ATTN "$REC_FLASH_ATTN"
    set -g REQUESTED_THREADS "$REC_THREADS"
    set -g REQUESTED_THREADS_BATCH "$REC_THREADS_BATCH"
    set -g REQUESTED_PARALLEL "$REC_PARALLEL"
    set -g REQUESTED_FIT "$REC_FIT"
    set -g REQUESTED_FIT_TARGET "$REC_FIT_TARGET"
    set -g REQUESTED_FIT_CTX "$REC_FIT_CTX"
    set -g REQUESTED_LOAD_MODE "$REC_LOAD_MODE"
    set -g REQUESTED_CACHE_REUSE "$REC_CACHE_REUSE"
    if test -n "$target_v"
        if test -z "$REQUESTED_MMPROJ_OFFLOAD"
            set -g REQUESTED_MMPROJ_OFFLOAD "$REC_MMPROJ_OFFLOAD"
        end
        set -g REQUESTED_IMAGE_MAX_TOKENS "$REC_IMAGE_MAX_TOKENS"
    end
end

function prompt_model_recommendation_choice
    if not isatty stdin
        return 0
    end
    if test -n "$REQUESTED_CTX" -o -n "$REQUESTED_BATCH" -o -n "$REQUESTED_UBATCH" -o -n "$REQUESTED_KV_K" -o -n "$REQUESTED_PARALLEL" -o -n "$REQUESTED_CPU_MOE" -o -n "$REQUESTED_N_CPU_MOE"
        return 0
    end

    set -l target_m "$REQUESTED_MODEL"
    set -l target_v "$REQUESTED_MMPROJ"
    if test "$target_v" = "none"
        set target_v ""
    end
    compute_model_recommendations "$target_m" "$target_v"

    echo ""
    echo "$CYAN$STARTLLM_BULLET "(t "Perfil recomendado para" "Recommended profile for")" $BOLD"(model_display_name "$target_m")"$RESET$CYAN ["(format_model_badge "$target_m")" — $REC_TIER_LABEL]:$RESET"
    echo "   ctx=$BOLD$REC_CTX$RESET | batch=$BOLD$REC_BATCH/$REC_UBATCH$RESET | kv=$BOLD$REC_KV_K/$REC_KV_V$RESET | threads=$BOLD$REC_THREADS/$REC_THREADS_BATCH$RESET | cpu-moe=$BOLD$REC_CPU_MOE$RESET | fit=$BOLD$REC_FIT_TARGET MiB$RESET"
    if test -n "$target_v"
        echo "   "(t "visión" "vision")": mmproj_offload=$BOLD$REC_MMPROJ_OFFLOAD$RESET | image_max_tokens=$BOLD$REC_IMAGE_MAX_TOKENS$RESET"
    end

    set -l opts \
        "apply|$GREEN$BOLD$STARTLLM_SECTION_BULLET "(t "Aplicar perfil recomendado" "Apply recommended profile")"$RESET $YELLOW$STARTLLM_SUB_BULLET rec$RESET" \
        "tune|$CYAN$STARTLLM_SECTION_BULLET "(t "Personalizar parámetros en el menú tune" "Customize parameters in tune menu")"$RESET" \
        "keep|$MUTED$STARTLLM_SUB_BULLET "(t "Mantener los valores actuales que ya tenía" "Keep my current settings")"$RESET"

    set -l picked ""
    if command -q fzf
        set -l sel (printf '%s\n' $opts | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $STARTLLM_SECTION_BULLET "(t "Perfil para" "Profile for")" "(model_display_name "$target_m")" " \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Esc Aplicar recomendado " " ↑↓ Navigate · ↵ Select · Esc Apply recommended ") \
            --prompt (t "$STARTLLM_SECTION_BULLET Perfil ❯ " "$STARTLLM_SECTION_BULLET Profile ❯ "))
        if test $status -ne 0; or test -z "$sel"
            set picked "apply"
        else
            set picked (string split -m 1 '|' -- "$sel")[1]
        end
    else
        echo "  1) "(t "Aplicar perfil recomendado (Recomendado)" "Apply recommended profile (Recommended)")
        echo "  2) "(t "Personalizar parámetros ahora (tune)" "Customize parameters now (tune)")
        echo "  3) "(t "Mantener los valores actuales" "Keep current values")
        read -P (t "Elegí [1-3] (Enter para 1): " "Choose [1-3] (Enter for 1): ") ans
        switch "$ans"
            case '' 1; set picked "apply"
            case 2; set picked "tune"
            case 3; set picked "keep"
            case '*'; set picked "apply"
        end
    end

    switch $picked
        case apply
            apply_recommended_profile_vars "$target_v"
            echo "$GREEN$STARTLLM_BULLET$RESET "(t "Perfil recomendado aplicado." "Recommended profile applied.")
        case tune
            set -g PROMPT_TUNE true
        case keep
            echo "$BLUE$STARTLLM_BULLET$RESET "(t "Mantenemos tus valores anteriores." "Keeping your previous settings.")
    end
end

function select_ngram_interactive
    resolve_effective_values
    set -l cur_spec "$EFFECTIVE_SPEC_TYPE"
    set -l def_choice "$cur_spec"
    if not string match -q 'ngram-*' -- "$def_choice"
        set def_choice "ngram-mod"
    end

    set -l opts \
        "off|$MUTED""off           "(t "Desactivar n-grams (spec-type = none) — decodificación estándar" "Disable n-grams (spec-type = none) — standard decoding")"$RESET" \
        "ngram-mod|$BOLD$CYAN""ngram-mod     ""$RESET"(t "Pool rolling-hash en RAM — cero disco, compartido entre slots" "Rolling-hash pool in RAM — zero disk I/O, shared across slots")" $YELLOW$STARTLLM_SUB_BULLET rec$RESET" \
        "ngram-simple|$BOLD$CYAN""ngram-simple  ""$RESET"(t "Prompt lookup simple en RAM — rápido para código repetitivo" "Simple prompt lookup in RAM — fast for repetitive code edits") \
        "ngram-map-k|$BOLD$CYAN""ngram-map-k   ""$RESET"(t "Mapa clave-valor en RAM — guarda la continuación más probable" "Key-value map in RAM — tracks most likely continuation") \
        "ngram-map-k4v|$BOLD$CYAN""ngram-map-k4v ""$RESET"(t "Mapa 4-valores en RAM — hasta 4 continuaciones candidatas" "4-value map in RAM — up to 4 candidate continuations per key") \
        "ngram-cache|$BOLD$CYAN""ngram-cache   ""$RESET"(t "Caché persistente en NVMe (~/.llama/ngram-cache/) con -lcs/-lcd" "Persistent NVMe cache (~/.llama/ngram-cache/) with -lcs/-lcd")

    set -l picked ""
    if command -q fzf
        set -l sel (printf '%s\n' $opts | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $STARTLLM_BULLET N-gram Speculative Decoding " \
            --header (t "Actual" "Current")": "(ui_val "$cur_spec") \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Escribí para filtrar · Esc Cancelar " " ↑↓ Navigate · ↵ Select · Type to filter · Esc Cancel ") \
            --prompt "$STARTLLM_BULLET N-gram ❯ ")
        if test $status -ne 0; or test -z "$sel"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado. No se tocó nada." "Cancelled. Nothing changed.")"$RESET"
            return 1
        end
        set picked (string split -m 1 '|' -- "$sel")[1]
    else
        echo "$STARTLLM_BULLET "(t "Elegí modo N-gram (actual: $cur_spec):" "Choose N-gram mode (current: $cur_spec):")
        echo "  1) off"
        echo "  2) ngram-mod (RAM, rec)"
        echo "  3) ngram-simple (RAM)"
        echo "  4) ngram-map-k (RAM)"
        echo "  5) ngram-map-k4v (RAM)"
        echo "  6) ngram-cache (NVMe)"
        read -P (t "Elegí [1-6] (Enter para 2): " "Choose [1-6] (Enter for 2): ") ans
        switch "$ans"
            case 1; set picked "off"
            case '' 2; set picked "ngram-mod"
            case 3; set picked "ngram-simple"
            case 4; set picked "ngram-map-k"
            case 5; set picked "ngram-map-k4v"
            case 6; set picked "ngram-cache"
            case '*'; return 1
        end
    end

    if test "$picked" = "off"
        set -g REQUESTED_SPEC_TYPE "none"
        set -g REQUESTED_NGRAM_CACHE_STATIC "__CLEAR__"
        set -g REQUESTED_NGRAM_CACHE_DYNAMIC "__CLEAR__"
        return 0
    end

    set -g REQUESTED_SPEC_TYPE "$picked"
    set -g REQUESTED_MTP "none"

    if test "$picked" = "ngram-cache"
        set -l auto_name (resolve_ngram_cache_filename "auto" "$EFFECTIVE_MODEL")
        set -l cur_lcd (test -n "$EFFECTIVE_NGRAM_CACHE_DYNAMIC"; and echo "$EFFECTIVE_NGRAM_CACHE_DYNAMIC"; or echo "auto")
        echo ""
        echo "$STARTLLM_BULLET "(t "Caché dinámico (-lcd) en $NGRAM_CACHE_DIR (aprende entre sesiones)." "Dynamic cache (-lcd) in $NGRAM_CACHE_DIR (persists across sessions).")
        echo "   • "(t "'auto' usa un archivo propio por modelo ($auto_name)." "'auto' uses a per-model file ($auto_name) to avoid mixing tokenizers.")
        read -P (t "$STARTLLM_SUB_BULLET Archivo -lcd [auto | nombre.bin | none] (Enter para '$cur_lcd'): " "$STARTLLM_SUB_BULLET -lcd file [auto | name.bin | none] (Enter for '$cur_lcd'): ") lcd_in
        if test $status -ne 0
            return 1
        end
        if test -z "$lcd_in"
            set lcd_in "$cur_lcd"
        end
        set -l parsed_lcd (parse_ngram_cache_file "$lcd_in")
        if test $status -ne 0
            echo "$RED$STARTLLM_BULLET "(t "Nombre inválido para -lcd." "Invalid filename for -lcd.")"$RESET"
            return 1
        end
        if test -z "$parsed_lcd"
            set -g REQUESTED_NGRAM_CACHE_DYNAMIC "__CLEAR__"
        else
            set -g REQUESTED_NGRAM_CACHE_DYNAMIC "$parsed_lcd"
        end

        set -l cur_lcs (test -n "$EFFECTIVE_NGRAM_CACHE_STATIC"; and echo "$EFFECTIVE_NGRAM_CACHE_STATIC"; or echo "none")
        read -P (t "$STARTLLM_SUB_BULLET Archivo -lcs estático en $NGRAM_CACHE_DIR [nombre.bin | none] (Enter para '$cur_lcs'): " "$STARTLLM_SUB_BULLET Static -lcs file in $NGRAM_CACHE_DIR [name.bin | none] (Enter for '$cur_lcs'): ") lcs_in
        if test $status -ne 0
            return 1
        end
        if test -z "$lcs_in"
            set lcs_in "$cur_lcs"
        end
        set -l parsed_lcs (parse_ngram_cache_file "$lcs_in")
        if test $status -ne 0
            echo "$RED$STARTLLM_BULLET "(t "Nombre inválido para -lcs." "Invalid filename for -lcs.")"$RESET"
            return 1
        end
        if test -z "$parsed_lcs"
            set -g REQUESTED_NGRAM_CACHE_STATIC "__CLEAR__"
        else
            set -g REQUESTED_NGRAM_CACHE_STATIC "$parsed_lcs"
        end
    end

    read -P (t "$STARTLLM_BULLET ¿Ajustar tamaños n/m/min-hits ahora? (actual: n=$EFFECTIVE_NGRAM_N, m=$EFFECTIVE_NGRAM_M, hits=$EFFECTIVE_NGRAM_MIN_HITS) [s/N]: " "$STARTLLM_BULLET Tune n/m/min-hits sizes now? (current: n=$EFFECTIVE_NGRAM_N, m=$EFFECTIVE_NGRAM_M, hits=$EFFECTIVE_NGRAM_MIN_HITS) [y/N]: ") ask_nm
    if string match -qi -r '^(s|y)' -- "$ask_nm"
        prompt_custom_value "ngram_n" "$EFFECTIVE_NGRAM_N" (t "$STARTLLM_BULLET --spec-ngram-size-n ('auto' o entero)" "$STARTLLM_BULLET --spec-ngram-size-n ('auto' or int)") "auto, 4, 12"
        if test $status -eq 0; set -g REQUESTED_NGRAM_N "$INTERACTIVE_RESULT"; end
        prompt_custom_value "ngram_m" "$EFFECTIVE_NGRAM_M" (t "$STARTLLM_BULLET --spec-ngram-size-m ('auto' o entero)" "$STARTLLM_BULLET --spec-ngram-size-m ('auto' or int)") "auto, 48, 64"
        if test $status -eq 0; set -g REQUESTED_NGRAM_M "$INTERACTIVE_RESULT"; end
        prompt_custom_value "ngram_min_hits" "$EFFECTIVE_NGRAM_MIN_HITS" (t "$STARTLLM_BULLET --spec-ngram-min-hits ('auto' o entero)" "$STARTLLM_BULLET --spec-ngram-min-hits ('auto' or int)") "auto, 1, 2"
        if test $status -eq 0; set -g REQUESTED_NGRAM_MIN_HITS "$INTERACTIVE_RESULT"; end
    end
    return 0
end
