function is_split_gguf_part --argument-names rel_path
    string match -qir -- '-[0-9]+-of-[0-9]+\.gguf$' "$rel_path"
end

function split_gguf_first_part_path --argument-names rel_path
    set -l groups (string match -ir -- '^(.*)-([0-9]+)-of-([0-9]+)(\.gguf)$' "$rel_path")
    if test (count $groups) -ge 5
        set -l prefix $groups[2]
        set -l idx_raw $groups[3]
        set -l total_raw $groups[4]
        set -l ext $groups[5]
        set -l width (string length -- "$idx_raw")
        set -l first_idx (printf "%0*d" "$width" 1)
        echo "$prefix-$first_idx-of-$total_raw$ext"
        return 0
    end
    echo "$rel_path"
    return 1
end

function is_split_gguf_first_part --argument-names rel_path
    set -l groups (string match -ir -- '^(.*)-([0-9]+)-of-([0-9]+)(\.gguf)$' "$rel_path")
    if test (count $groups) -lt 5
        return 1
    end
    set -l idx_num (string replace -r '^0+' '' -- "$groups[3]")
    test "$idx_num" = "1"
end

function model_split_count --argument-names rel_path
    set -l groups (string match -ir -- '^(.*)-([0-9]+)-of-([0-9]+)(\.gguf)$' "$rel_path")
    if test (count $groups) -ge 5
        set -l total_num (string replace -r '^0+' '' -- "$groups[4]")
        if test -n "$total_num"
            echo "$total_num"
            return 0
        end
    end
    echo "1"
end

function model_split_parts --argument-names rel_path
    set -l groups (string match -ir -- '^(.*)-([0-9]+)-of-([0-9]+)(\.gguf)$' "$rel_path")
    if test (count $groups) -ge 5
        set -l prefix $groups[2]
        set -l idx_raw $groups[3]
        set -l total_raw $groups[4]
        set -l ext $groups[5]
        set -l width (string length -- "$idx_raw")
        set -l total_num (string replace -r '^0+' '' -- "$total_raw")
        if test -n "$total_num"; and test "$total_num" -ge 1
            for n in (seq 1 "$total_num")
                set -l padded (printf "%0*d" "$width" "$n")
                echo "$prefix-$padded-of-$total_raw$ext"
            end
            return 0
        end
    end
    echo "$rel_path"
end

function validate_model_files --argument-names rel_path
    set -l parts (model_split_parts "$rel_path")
    set -l missing
    for p in $parts
        if not test -f "$MODEL_DIR/$p"
            set missing $missing "$p"
        end
    end
    if test (count $missing) -gt 0
        if test (count $parts) -gt 1
            echo "$RED$STARTLLM_BULLET "(t "Modelo dividido incompleto ('$rel_path'). Faltan partes en $MODEL_DIR:" "Incomplete split model ('$rel_path'). Missing shards in $MODEL_DIR:")"$RESET" >&2
            for mp in $missing
                echo "   • $mp" >&2
            end
        else
            echo "$RED$STARTLLM_BULLET "(t "No encontré el modelo '$rel_path' en $MODEL_DIR." "Model '$rel_path' not found in $MODEL_DIR.")"$RESET" >&2
        end
        return 1
    end
    return 0
end

function model_display_name --argument-names rel_path
    set -l base (basename -- "$rel_path")
    set base (string replace -ir -- '-[0-9]+-of-[0-9]+\.gguf$' '' "$base")
    set base (string replace -ir -- '\.gguf$' '' "$base")
    echo "$base"
end

function is_moe_model --argument-names rel_path
    set -l low (string lower -- "$rel_path")
    if string match -qr -- '(^|[-_.])a[0-9]+(\.[0-9]+)?b([^a-z0-9]|$)|moe|mixtral|[0-9]+x[0-9]+b|deepseek-v[23]|deepseek-r1|glm-4\.5|gpt-oss' "$low"
        return 0
    end
    return 1
end

function list_base_models
    if not test -d "$MODEL_DIR"
        return 0
    end

    set -l raw_files
    if command -q fd
        set raw_files (fd --type f --extension gguf --exclude vision_models --exclude mtps . "$MODEL_DIR" 2>/dev/null)
    else
        set raw_files (find "$MODEL_DIR" \( -path "$VISION_DIR" -o -path "$MTP_DIR" \) -prune -o -type f -iname "*.gguf" -print 2>/dev/null)
    end

    set -l prefix "$MODEL_DIR/"
    set -l results
    for abs_path in $raw_files
        set -l rel (string replace -- "$prefix" '' "$abs_path")
        set -l base (basename -- "$rel")
        if string match -qir -- '^(mmproj|mtp[_-])' "$base"
            continue
        end
        if is_split_gguf_part "$rel"
            if not is_split_gguf_first_part "$rel"
                continue
            end
        end
        set results $results "$rel"
    end

    if test (count $results) -gt 0
        printf '%s\n' $results | sort -f
    end
end

function list_vision_models
    if not test -d "$VISION_DIR"
        return 0
    end
    if command -q fd
        fd --max-depth 1 --type f --extension gguf . "$VISION_DIR" 2>/dev/null | xargs -r -n1 basename | sort -f
    else
        find "$VISION_DIR" -maxdepth 1 -type f -iname "*.gguf" -printf "%f\n" 2>/dev/null | sort -f
    end
end

function list_mtp_models
    if not test -d "$MTP_DIR"
        return 0
    end
    if command -q fd
        fd --max-depth 1 --type f --extension gguf . "$MTP_DIR" 2>/dev/null | xargs -r -n1 basename | sort -f
    else
        find "$MTP_DIR" -maxdepth 1 -type f -iname "*.gguf" -printf "%f\n" 2>/dev/null | sort -f
    end
end

function resolve_mtp_input --argument-names raw
    set -l cleaned (string trim -- "$raw")
    set cleaned (string replace -r -- '^/models/mtps/' '' "$cleaned")
    set cleaned (string replace -r -- '^mtps/' '' "$cleaned")
    if test -z "$cleaned"
        return 1
    end
    if test -f "$MTP_DIR/$cleaned"
        echo "$cleaned"
        return 0
    end
    set -l mtps (list_mtp_models)
    set -l cleaned_low (string lower -- "$cleaned")
    for m in $mtps
        set -l low (string lower -- "$m")
        set -l noext (string replace -ir -- '\.gguf$' '' "$low")
        if test "$cleaned_low" = "$low" -o "$cleaned_low" = "$noext"
            echo "$m"
            return 0
        end
    end
    set -l partial
    for m in $mtps
        if string match -q -- "*$cleaned_low*" (string lower -- "$m")
            set partial $partial "$m"
        end
    end
    if test (count $partial) -eq 1
        echo "$partial[1]"
        return 0
    end
    return 1
end

function match_mtp_score --argument-names model_name mtp_name
    set -l m_low (string lower -- "$model_name")
    set -l p_low (string lower -- "$mtp_name")
    set -l score 0

    for fam in qwen4 qwen3.8 qwen3.5 qwen3 qwen gemma-4 gemma deepseek llama mistral
        if string match -q "*$fam*" -- "$m_low"; and string match -q "*$fam*" -- "$p_low"
            set score (math "$score + 10")
            break
        end
    end

    set -l m_size (string match -r '([0-9]+b)' -- "$m_low")
    set -l p_size (string match -r '([0-9]+b)' -- "$p_low")
    if test (count $m_size) -ge 1 -a (count $p_size) -ge 1
        if test "$m_size[1]" = "$p_size[1]"
            set score (math "$score + 20")
        else
            set score 0
        end
    end

    set -l m_act (string match -r '(a[0-9]+(\.[0-9]+)?b)' -- "$m_low")
    set -l p_act (string match -r '(a[0-9]+(\.[0-9]+)?b)' -- "$p_low")
    if test (count $m_act) -ge 1 -a (count $p_act) -ge 1
        if test "$m_act[1]" = "$p_act[1]"
            set score (math "$score + 10")
        else
            set score 0
        end
    end
    echo "$score"
end

function resolve_model_input --argument-names raw
    set -l cleaned (string trim -- "$raw")
    set cleaned (string replace -r -- '^/models/' '' "$cleaned")
    set cleaned (string replace -r -- '^/+|/+$' '' "$cleaned")
    if test -z "$cleaned"
        return 1
    end

    # 1. Exact file (or any part of a split GGUF)
    if test -f "$MODEL_DIR/$cleaned"
        if is_split_gguf_part "$cleaned"
            set -l first_part (split_gguf_first_part_path "$cleaned")
            if test -f "$MODEL_DIR/$first_part"
                echo "$first_part"
                return 0
            end
        end
        echo "$cleaned"
        return 0
    end

    set -l models (list_base_models)

    # 2. Subfolder name inside MODEL_DIR (e.g. UD-IQ3_XXS)
    if test -d "$MODEL_DIR/$cleaned"
        set -l in_dir
        for m in $models
            if string match -q -- "$cleaned/*" "$m"
                set in_dir $in_dir "$m"
            end
        end
        if test (count $in_dir) -eq 1
            echo "$in_dir[1]"
            return 0
        else if test (count $in_dir) -gt 1
            echo "$YELLOW$STARTLLM_BULLET "(t "La carpeta '$cleaned' tiene varios modelos; especificá cuál:" "Folder '$cleaned' contains multiple models; specify one:")"$RESET" >&2
            for m in $in_dir
                echo "   • $m" >&2
            end
            return 1
        end
    end

    # 3. Exact match by display name or basename (case-insensitive)
    set -l cleaned_low (string lower -- "$cleaned")
    for m in $models
        set -l disp_low (string lower -- (model_display_name "$m"))
        set -l base_low (string lower -- (basename -- "$m"))
        set -l rel_low (string lower -- "$m")
        if test "$cleaned_low" = "$disp_low" -o "$cleaned_low" = "$base_low" -o "$cleaned_low" = "$rel_low"
            echo "$m"
            return 0
        end
    end

    # 4. Unique substring match (case-insensitive)
    set -l partial
    for m in $models
        set -l rel_low (string lower -- "$m")
        if string match -q -- "*$cleaned_low*" "$rel_low"
            set partial $partial "$m"
        end
    end
    if test (count $partial) -eq 1
        echo "$partial[1]"
        return 0
    else if test (count $partial) -gt 1
        echo "$YELLOW$STARTLLM_BULLET "(t "'$raw' coincide con varios modelos:" "'$raw' matches multiple models:")"$RESET" >&2
        for m in $partial
            echo "   • $m" >&2
        end
        return 1
    end

    return 1
end

function file_size_gb --argument-names filepath
    if not test -f "$filepath"
        echo "0"
        return 0
    end
    set -l bytes (stat -c %s "$filepath" 2>/dev/null)
    if test -z "$bytes"
        echo "0"
        return 0
    end
    math -s 2 "$bytes / 1073741824"
end

function model_total_bytes --argument-names rel_path
    set -l total 0
    for p in (model_split_parts "$rel_path")
        set -l fp "$MODEL_DIR/$p"
        if test -f "$fp"
            set -l b (stat -c %s "$fp" 2>/dev/null)
            if test -n "$b"
                set total (math "$total + $b")
            end
        end
    end
    echo "$total"
end

function model_size_gb --argument-names rel_path
    set -l bytes (model_total_bytes "$rel_path")
    if test -z "$bytes" -o "$bytes" -le 0
        echo "0"
        return 0
    end
    math -s 2 "$bytes / 1073741824"
end

function format_bytes_label --argument-names bytes
    if test -z "$bytes" -o "$bytes" -le 0
        echo "?"
        return 0
    end
    if test "$bytes" -ge 1073741824
        set -l gb (math -s 1 "$bytes / 1073741824")
        echo "$gb GB"
    else
        set -l mb (math -s 0 "$bytes / 1048576")
        echo "$mb MB"
    end
end

function format_size_label --argument-names filepath
    if not test -f "$filepath"
        echo "?"
        return 0
    end
    set -l bytes (stat -c %s "$filepath" 2>/dev/null)
    format_bytes_label "$bytes"
end

function format_model_size_label --argument-names rel_path
    set -l bytes (model_total_bytes "$rel_path")
    format_bytes_label "$bytes"
end

function format_model_badge --argument-names rel_path
    set -l sz (format_model_size_label "$rel_path")
    set -l parts_n (model_split_count "$rel_path")
    set -l badge "$sz"
    if test "$parts_n" -gt 1
        set -l present 0
        for p in (model_split_parts "$rel_path")
            if test -f "$MODEL_DIR/$p"
                set present (math "$present + 1")
            end
        end
        if test "$present" -eq "$parts_n"
            set badge "$badge · $parts_n "(t "partes" "parts")
        else
            set badge "$badge · ! $present/$parts_n "(t "partes" "parts")
        end
    end
    if is_moe_model "$rel_path"
        set badge "$badge · MoE"
    end
    echo "$badge"
end

function match_mmproj_score --argument-names model_name mmproj_name
    set -l m_low (string lower -- "$model_name")
    set -l v_low (string lower -- "$mmproj_name")
    set -l score 0

    for fam in qwen4 qwen3.5 qwen3 qwen gemma-4 gemma llama mistral ministral
        if string match -q "*$fam*" -- "$m_low"; and string match -q "*$fam*" -- "$v_low"
            set score (math "$score + 10")
            break
        end
    end

    set -l m_size (string match -r '(e?[0-9]+b)' -- "$m_low")
    set -l v_size (string match -r '(e?[0-9]+b)' -- "$v_low")
    if test (count $m_size) -ge 1 -a (count $v_size) -ge 1
        if test "$m_size[1]" = "$v_size[1]"
            set score (math "$score + 20")
        else
            set score 0
        end
    end
    echo "$score"
end

function compute_model_recommendations --argument-names model_file mmproj_file
    set -l m_gb (model_size_gb "$model_file")
    set -l m_cgb (math -s 0 "$m_gb * 100")

    set -g REC_NGL 99
    set -g REC_PARALLEL 1
    set -g REC_FIT "on"
    set -g REC_FIT_TARGET 1024
    set -g REC_FIT_CTX 4096
    set -g REC_FLASH_ATTN "on"
    set -g REC_LOAD_MODE "auto"
    set -g REC_CACHE_REUSE 256
    set -g REC_CPU_MOE "off"
    set -g REC_N_CPU_MOE 0
    set -g REC_MOE_CACHE_MIB 0

    if test "$m_cgb" -ge 1150; and is_moe_model "$model_file"
        set -g REC_TIER_LABEL (t "MoE grande (>11.5 GB · expertos en CPU/RAM)" "Large MoE (>11.5 GB · experts in CPU/RAM)")
        set -g REC_CTX 32768
        set -g REC_BATCH 2048
        set -g REC_UBATCH 512
        set -g REC_KV_K "q8_0"
        set -g REC_KV_V "q8_0"
        set -g REC_THREADS 8
        set -g REC_THREADS_BATCH 12
        set -g REC_CPU_MOE "on"
        set -g REC_N_CPU_MOE 0
        set -g REC_MOE_CACHE_MIB 0
        set -g REC_FIT_TARGET 1024
        set -g REC_MMPROJ_OFFLOAD "off"
        if test -n "$mmproj_file"
            set -g REC_IMAGE_MAX_TOKENS "512"
        else
            set -g REC_IMAGE_MAX_TOKENS "auto"
        end
    else if test "$m_cgb" -ge 1150
        set -g REC_TIER_LABEL (t "denso gigante (>11.5 GB · offload GPU+RAM)" "giant dense (>11.5 GB · GPU+RAM offload)")
        set -g REC_CTX 8192
        set -g REC_BATCH 1024
        set -g REC_UBATCH 256
        set -g REC_KV_K "q8_0"
        set -g REC_KV_V "q4_0"
        set -g REC_THREADS 8
        set -g REC_THREADS_BATCH 12
        set -g REC_FIT_TARGET 1280
        set -g REC_MMPROJ_OFFLOAD "off"
        if test -n "$mmproj_file"
            set -g REC_IMAGE_MAX_TOKENS "512"
        else
            set -g REC_IMAGE_MAX_TOKENS "auto"
        end
    else if test "$m_cgb" -lt 480
        set -g REC_TIER_LABEL (t "liviano (<4.8 GB)" "lightweight (<4.8 GB)")
        set -g REC_CTX 131072
        set -g REC_BATCH 4096
        set -g REC_UBATCH 1024
        set -g REC_KV_K "q8_0"
        set -g REC_KV_V "q8_0"
        set -g REC_THREADS 6
        set -g REC_THREADS_BATCH 8
        set -g REC_MMPROJ_OFFLOAD "on"
        set -g REC_IMAGE_MAX_TOKENS "auto"
    else if test "$m_cgb" -lt 780
        set -g REC_TIER_LABEL (t "mediano (4.8-7.8 GB)" "medium (4.8-7.8 GB)")
        set -g REC_CTX 32768
        set -g REC_BATCH 2048
        set -g REC_UBATCH 512
        set -g REC_KV_K "q8_0"
        set -g REC_KV_V "q8_0"
        set -g REC_THREADS 6
        set -g REC_THREADS_BATCH 10
        if test -n "$mmproj_file"; and test "$m_cgb" -ge 670
            set -g REC_MMPROJ_OFFLOAD "off"
        else
            set -g REC_MMPROJ_OFFLOAD "on"
        end
        if test -n "$mmproj_file"
            set -g REC_IMAGE_MAX_TOKENS "1024"
        else
            set -g REC_IMAGE_MAX_TOKENS "auto"
        end
    else
        set -g REC_TIER_LABEL (t "pesado (7.8-11.5 GB)" "heavy (7.8-11.5 GB)")
        set -g REC_CTX 16384
        set -g REC_BATCH 1024
        set -g REC_UBATCH 256
        set -g REC_KV_K "q8_0"
        set -g REC_KV_V "q4_0"
        set -g REC_THREADS 8
        set -g REC_THREADS_BATCH 12
        set -g REC_FIT_TARGET 1280
        set -g REC_MMPROJ_OFFLOAD "off"
        if test -n "$mmproj_file"
            set -g REC_IMAGE_MAX_TOKENS "512"
        else
            set -g REC_IMAGE_MAX_TOKENS "auto"
        end
    end
end

function kv_type_factor --argument-names kv_type
    switch $kv_type
        case f32
            echo "4.0"
        case f16 bf16
            echo "2.0"
        case f8_e4m3 q8_0
            echo "1.0"
        case q5_0 q5_1
            echo "0.68"
        case '*'
            echo "0.55"
    end
end

function check_vram_threshold
    if test "$EFFECTIVE_ROUTER" = "true"
        return 0
    end
    if test "$EFFECTIVE_NGL" -le 0
        return 0
    end

    set -l model_gb (model_size_gb "$EFFECTIVE_MODEL")
    if test "$model_gb" = "0"
        return 0
    end

    set -l mmproj_gb "0"
    if test -n "$EFFECTIVE_MMPROJ"; and test "$EFFECTIVE_MMPROJ_OFFLOAD" = "on"
        set mmproj_gb (file_size_gb "$VISION_DIR/$EFFECTIVE_MMPROJ")
    end

    set -l mtp_gb "0"
    if test -n "$EFFECTIVE_MTP"; and test "$EFFECTIVE_MTP_NGL" -gt 0
        set mtp_gb (file_size_gb "$MTP_DIR/$EFFECTIVE_MTP")
    end

    set -l offload_ratio 1
    if test "$EFFECTIVE_NGL" -lt 40
        set offload_ratio (math -s 2 "$EFFECTIVE_NGL / 40")
    end

    # When offloading MoE experts to CPU, only ~20% (attention, embeddings, shared) stays in VRAM + moe-cache
    set -l gpu_weights_gb (math -s 2 "$model_gb * $offload_ratio")
    set -l moe_offload_active false
    if test "$EFFECTIVE_CPU_MOE" = "on"
        set moe_offload_active true
        set -l cache_gb (math -s 2 "$EFFECTIVE_MOE_CACHE_MIB / 1024")
        set gpu_weights_gb (math -s 2 "($model_gb * 0.20) + $cache_gb")
    else if test "$EFFECTIVE_N_CPU_MOE" -gt 0; or test -n "$EFFECTIVE_OVERRIDE_TENSOR"
        set moe_offload_active true
        set -l cache_gb (math -s 2 "$EFFECTIVE_MOE_CACHE_MIB / 1024")
        set gpu_weights_gb (math -s 2 "($model_gb * 0.35) + $cache_gb")
    end

    set -l fk (kv_type_factor "$EFFECTIVE_KV_K")
    set -l fv (kv_type_factor "$EFFECTIVE_KV_V")
    set -l kv_scale (math -s 2 "($fk + $fv) / 2.0")
    set -l kv_gb (math -s 2 "($EFFECTIVE_CTX_SIZE / 32768) * (0.85 + ($gpu_weights_gb * 0.12)) * $kv_scale")

    set -l ubatch_extra 0
    if test "$EFFECTIVE_UBATCH" -ge 1024
        set ubatch_extra 0.45
    end
    set -l fit_margin_gb (math -s 2 "$EFFECTIVE_FIT_TARGET / 1024")
    set -l safe_limit_gb (math -s 2 "$GPU_VRAM_TOTAL_GB - $fit_margin_gb")
    set -l est_vram (math -s 2 "$gpu_weights_gb + $mmproj_gb + $mtp_gb + $kv_gb + 0.75 + $ubatch_extra")

    set -l est_cgb (math -s 0 "$est_vram * 100")
    set -l lim_cgb (math -s 0 "$safe_limit_gb * 100")
    set -l model_cgb (math -s 0 "$model_gb * 100")

    set -l exceeds 0
    if test "$est_cgb" -gt "$lim_cgb"
        set exceeds 1
    end
    set -l heavy_high_ctx 0
    if test "$moe_offload_active" = "false"; and test "$model_cgb" -ge 550; and test "$EFFECTIVE_CTX_SIZE" -ge 65536
        set heavy_high_ctx 1
    end

    if test "$exceeds" -ne 1; and test "$heavy_high_ctx" -ne 1
        return 0
    end

    compute_model_recommendations "$EFFECTIVE_MODEL" "$EFFECTIVE_MMPROJ"
    set -l rec_ctx "$REC_CTX"
    set -l is_moe false
    if is_moe_model "$EFFECTIVE_MODEL"
        set is_moe true
    end

    echo ""
    echo "$YELLOW$STARTLLM_BULLET  "(t "Alerta de VRAM (GPU ~$GPU_VRAM_TOTAL_GB GB | margen fit=$EFFECTIVE_FIT_TARGET MiB):" "VRAM Warning (GPU ~$GPU_VRAM_TOTAL_GB GB | fit margin=$EFFECTIVE_FIT_TARGET MiB):")"$RESET"
    echo "   "(t "Modelo" "Model")": $BOLD"(model_display_name "$EFFECTIVE_MODEL")"$RESET ($model_gb GB) | "(t "Contexto" "Context")": $BOLD$EFFECTIVE_CTX_SIZE$RESET | KV: $BOLD$EFFECTIVE_KV_K/$EFFECTIVE_KV_V$RESET | ubatch: $BOLD$EFFECTIVE_UBATCH$RESET"
    if test "$moe_offload_active" = "true"
        echo "   MoE Offload: cpu-moe=$EFFECTIVE_CPU_MOE, n-cpu-moe=$EFFECTIVE_N_CPU_MOE, moe-cache=$EFFECTIVE_MOE_CACHE_MIB MiB"
    end
    echo "   "(t "Consumo estimado en GPU:" "Estimated GPU VRAM:")" $BOLD~$est_vram GB$RESET ("(t "límite seguro:" "safe limit:")" $safe_limit_gb GB)."
    if test "$is_moe" = "true"; and test "$moe_offload_active" = "false"
        echo "   $YELLOW$STARTLLM_SUB_BULLET "(t "Es un modelo MoE pesado: activar --cpu-moe deja atención + KV en GPU y expertos en CPU/RAM." "Heavy MoE model: enabling --cpu-moe keeps attention + KV on GPU and experts in CPU/RAM.")"$RESET"
    else
        echo "   $YELLOW$STARTLLM_SUB_BULLET "(t "Te recomiendo bajar el contexto (ej. a $rec_ctx) o ajustar KV/ubatch/MoE." "Recommended: lower context (e.g. $rec_ctx) or adjust KV/ubatch/MoE.")"$RESET"
    end

    if not isatty stdin
        return 0
    end

    set -l choices
    if test "$is_moe" = "true"; and test "$moe_offload_active" = "false"
        set choices $choices "cpu_moe|"(t "Activar --cpu-moe + perfil MoE recomendado (atención/KV en GPU, expertos en CPU/RAM)" "Enable --cpu-moe + recommended MoE profile (attention/KV on GPU, experts in CPU/RAM)")
    end
    set choices $choices "lower_rec|"(t "Aplicar perfil recomendado (ctx=$rec_ctx, ubatch=$REC_UBATCH, kv=$REC_KV_K/$REC_KV_V, cpu_moe=$REC_CPU_MOE)" "Apply recommended profile (ctx=$rec_ctx, ubatch=$REC_UBATCH, kv=$REC_KV_K/$REC_KV_V, cpu_moe=$REC_CPU_MOE)")
    if test "$EFFECTIVE_KV_V" != "q4_0"
        set choices $choices "kv_q4|"(t "Bajar KV Cache V a q4_0 (K=q8_0 / V=q4_0) manteniendo contexto actual" "Lower KV Cache V to q4_0 (K=q8_0 / V=q4_0) keeping current context")
    end
    if test -n "$EFFECTIVE_MMPROJ"; and test "$EFFECTIVE_MMPROJ_OFFLOAD" = "on"
        set choices $choices "cpu_mmproj|"(t "Mandar proyector visión (mmproj) a CPU (--no-mmproj-offload)" "Move vision projector (mmproj) to CPU (--no-mmproj-offload)")
    end
    if test -n "$EFFECTIVE_MTP"; and test "$EFFECTIVE_MTP_NGL" -gt 0
        set choices $choices "cpu_mtp|"(t "Mandar MTP draft a CPU (--mtp-ngl 0) para liberar ~$mtp_gb GB de VRAM" "Move MTP draft to CPU (--mtp-ngl 0) to free ~$mtp_gb GB VRAM")
    end
    set choices $choices \
        "pick_ctx|"(t "Elegir otro tamaño de contexto manualmente" "Pick another context size manually") \
        "tune|"(t "Abrir menú completo de tuning (tune)" "Open full tuning menu (tune)") \
        "proceed|"(t "Continuar igual bajo mi responsabilidad" "Proceed anyway at my own risk") \
        "cancel|"(t "Cancelar" "Cancel")

    set -l opt_lines
    set -l opt_keys
    for entry in $choices
        set -l parts (string split -m 1 '|' -- "$entry")
        set opt_keys $opt_keys $parts[1]
        set opt_lines $opt_lines $parts[2]
    end

    set -l picked_key ""
    if command -q fzf
        set -l tagged
        set -l i 1
        for k in $opt_keys
            set tagged $tagged (printf "%s|%s" "$k" "$opt_lines[$i]")
            set i (math "$i + 1")
        end
        set -l sel (printf '%s\n' $tagged | startllm_fzf --delimiter '|' --with-nth=2 \
            --border-label " $STARTLLM_SECTION_BULLET "(t "Alerta de VRAM" "VRAM Warning")" (~$GPU_VRAM_TOTAL_GB GB) " \
            --header (t "El modelo + contexto podría desbordar la VRAM disponible (~$GPU_VRAM_TOTAL_GB GB)" "Model + context may exceed available VRAM (~$GPU_VRAM_TOTAL_GB GB)") \
            --footer (t " ↑↓ Navegar · ↵ Elegir · Escribí para filtrar · Esc Cancelar " " ↑↓ Navigate · ↵ Select · Type to filter · Esc Cancel ") \
            --prompt (t "$STARTLLM_BULLET Acción ❯ " "$STARTLLM_BULLET Action ❯ "))
        if test $status -ne 0; or test -z "$sel"
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado." "Cancelled.")"$RESET"
            return 1
        end
        set picked_key (string split -m 1 '|' -- "$sel")[1]
    else
        set -l i 1
        for line in $opt_lines
            echo "  $i) $line"
            set i (math "$i + 1")
        end
        read -P (t "Elegí [1-"(count $opt_lines)"] (Enter para 1): " "Choose [1-"(count $opt_lines)"] (Enter for 1): ") ans
        if test $status -ne 0
            return 1
        end
        if test -z "$ans"
            set ans 1
        end
        if string match -qr '^[0-9]+$' -- "$ans"; and test "$ans" -ge 1; and test "$ans" -le (count $opt_keys)
            set picked_key "$opt_keys[$ans]"
        else
            echo "$RED$STARTLLM_BULLET "(t "Opción inválida." "Invalid option.")"$RESET"
            return 1
        end
    end

    switch $picked_key
        case cpu_moe
            set -g EFFECTIVE_CPU_MOE "on"
            set -g EFFECTIVE_N_CPU_MOE 0
            set -g EFFECTIVE_CTX_SIZE "$rec_ctx"
            set -g EFFECTIVE_BATCH "$REC_BATCH"
            set -g EFFECTIVE_UBATCH "$REC_UBATCH"
            set -g EFFECTIVE_THREADS "$REC_THREADS"
            set -g EFFECTIVE_THREADS_BATCH "$REC_THREADS_BATCH"
            echo "$GREEN$STARTLLM_BULLET$RESET "(t "Activado --cpu-moe con perfil MoE" "Enabled --cpu-moe with MoE profile")" (ctx=$EFFECTIVE_CTX_SIZE, threads=$EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH)."
        case lower_rec
            set -g EFFECTIVE_CTX_SIZE "$rec_ctx"
            set -g EFFECTIVE_BATCH "$REC_BATCH"
            set -g EFFECTIVE_UBATCH "$REC_UBATCH"
            set -g EFFECTIVE_KV_K "$REC_KV_K"
            set -g EFFECTIVE_KV_V "$REC_KV_V"
            set -g EFFECTIVE_CPU_MOE "$REC_CPU_MOE"
            set -g EFFECTIVE_N_CPU_MOE "$REC_N_CPU_MOE"
            set -g EFFECTIVE_THREADS "$REC_THREADS"
            set -g EFFECTIVE_THREADS_BATCH "$REC_THREADS_BATCH"
            echo "$GREEN$STARTLLM_BULLET$RESET "(t "Aplicado perfil recomendado" "Applied recommended profile")" (ctx=$EFFECTIVE_CTX_SIZE, ubatch=$EFFECTIVE_UBATCH, cpu_moe=$EFFECTIVE_CPU_MOE)."
        case kv_q4
            set -g EFFECTIVE_KV_K "q8_0"
            set -g EFFECTIVE_KV_V "q4_0"
            echo "$GREEN$STARTLLM_BULLET$RESET "(t "KV Cache ajustado a" "KV Cache set to")" $BOLD q8_0 / q4_0$RESET."
        case cpu_mmproj
            set -g EFFECTIVE_MMPROJ_OFFLOAD "off"
            echo "$GREEN$STARTLLM_BULLET$RESET "(t "Visión (mmproj) configurada en CPU (--no-mmproj-offload)." "Vision (mmproj) set to CPU (--no-mmproj-offload).")
        case cpu_mtp
            set -g EFFECTIVE_MTP_NGL 0
            echo "$GREEN$STARTLLM_BULLET$RESET "(t "MTP draft configurado en CPU (--mtp-ngl 0)." "MTP draft set to CPU (--mtp-ngl 0).")
        case pick_ctx
            select_ctx_interactive; or return 1
            set -g EFFECTIVE_CTX_SIZE "$REQUESTED_CTX"
        case tune
            run_tune_menu; or return 1
            resolve_effective_values
        case proceed
            echo "$CYAN$STARTLLM_BULLET$RESET "(t "Seguimos igual con $EFFECTIVE_CTX_SIZE tokens." "Proceeding with $EFFECTIVE_CTX_SIZE tokens.")
        case cancel
            echo "$MUTED$STARTLLM_SUB_BULLET "(t "Cancelado." "Cancelled.")"$RESET"
            return 1
    end
    return 0
end

function get_gguf_moe_info --argument-names rel_path
    set -l abs_path "$MODEL_DIR/$rel_path"
    if test -z "$rel_path"; or not test -f "$abs_path"; or not command -q python3
        echo "0 0 0"
        return 0
    end
    python3 -c '
import struct, sys
p = sys.argv[1]
SIZES = {0:1, 1:1, 2:2, 3:2, 4:4, 5:4, 6:4, 7:1, 10:8, 11:8, 12:8}
def r_str(f):
    n = struct.unpack("<Q", f.read(8))[0]
    return f.read(n)
def skip_val(f, t):
    if t == 8:
        n = struct.unpack("<Q", f.read(8))[0]
        f.seek(n, 1)
    elif t == 9:
        et, cnt = struct.unpack("<IQ", f.read(12))
        if et in SIZES:
            f.seek(SIZES[et] * cnt, 1)
        else:
            for _ in range(cnt):
                skip_val(f, et)
    else:
        f.seek(SIZES[t], 1)
def r_int(f, t):
    fmts = {0:"<B", 1:"<b", 2:"<H", 3:"<h", 4:"<I", 5:"<i", 10:"<Q", 11:"<q"}
    if t in fmts:
        return struct.unpack(fmts[t], f.read(SIZES[t]))[0]
    skip_val(f, t)
    return 0
try:
    with open(p, "rb") as f:
        if f.read(4) != b"GGUF":
            raise ValueError()
        ver, _nt, nkv = struct.unpack("<IQQ", f.read(20))
        if ver < 2 or ver > 3:
            raise ValueError()
        bc = ec = euc = 0
        for _ in range(nkv):
            k = r_str(f).decode("utf-8", "ignore")
            vt = struct.unpack("<I", f.read(4))[0]
            if k.endswith(".block_count"):
                bc = r_int(f, vt)
            elif k.endswith(".expert_count"):
                ec = r_int(f, vt)
            elif k.endswith(".expert_used_count"):
                euc = r_int(f, vt)
            else:
                skip_val(f, vt)
            if bc and ec and euc:
                break
        print(f"{bc} {ec} {euc}")
except Exception:
    print("0 0 0")
' "$abs_path" 2>/dev/null
end
