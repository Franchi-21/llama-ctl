function yaml_escape --argument-names val
    set -l out (string replace -a '\\' '\\\\' -- "$val")
    set out (string replace -a '"' '\\"' -- "$out")
    echo "$out"
end

function resolve_clearable --argument-names req_val cont_val last_val def_val
    if test "$req_val" = "__CLEAR__"
        echo ""
    else if test -n "$req_val"
        echo "$req_val"
    else if test -n "$cont_val"
        echo "$cont_val"
    else if test -n "$last_val"
        echo "$last_val"
    else
        echo "$def_val"
    end
end

function resolve_ngram_cache_filename --argument-names raw_name model_file
    if test -z "$raw_name"
        echo ""
        return 0
    end
    if test "$raw_name" = "auto"
        set -l base (model_display_name "$model_file")
        if test -z "$base"
            set base "default"
        end
        set base (string replace -ra '[^A-Za-z0-9._-]+' '_' -- "$base")
        echo "$base.ngram.bin"
        return 0
    end
    echo "$raw_name"
end

function load_container_config --argument-names non_interactive
    for k in \
        CONTAINER_CTX CONTAINER_NGL CONTAINER_MODEL CONTAINER_MMPROJ CONTAINER_MMPROJ_OFFLOAD \
        CONTAINER_MTP CONTAINER_SPEC_TYPE CONTAINER_MTP_NGL CONTAINER_MTP_N_MAX CONTAINER_MTP_N_MIN CONTAINER_MTP_P_MIN \
        CONTAINER_NGRAM_N CONTAINER_NGRAM_M CONTAINER_NGRAM_MIN_HITS \
        CONTAINER_NGRAM_CACHE_STATIC CONTAINER_NGRAM_CACHE_DYNAMIC \
        CONTAINER_THINK CONTAINER_REASONING_FORMAT CONTAINER_CPU_MOE CONTAINER_N_CPU_MOE CONTAINER_MOE_CACHE_MIB \
        CONTAINER_OVERRIDE_TENSOR CONTAINER_BACKEND CONTAINER_ROUTER CONTAINER_BATCH \
        CONTAINER_UBATCH CONTAINER_THREADS CONTAINER_THREADS_BATCH CONTAINER_POLL CONTAINER_PRIO CONTAINER_CPU_STRICT CONTAINER_PARALLEL \
        CONTAINER_KV_K CONTAINER_KV_V CONTAINER_FLASH_ATTN CONTAINER_SWA_FULL CONTAINER_KV_OFFLOAD CONTAINER_FIT CONTAINER_FIT_TARGET \
        CONTAINER_FIT_CTX CONTAINER_LOAD_MODE CONTAINER_REPACK CONTAINER_ROPE_SCALING CONTAINER_CACHE_REUSE CONTAINER_CACHE_RAM \
        CONTAINER_CONTEXT_SHIFT CONTAINER_SLOT_SIMILARITY CONTAINER_TEMP CONTAINER_TOP_P \
        CONTAINER_TOP_K CONTAINER_MIN_P CONTAINER_REPEAT_PENALTY CONTAINER_PRESENCE_PENALTY CONTAINER_FREQUENCY_PENALTY CONTAINER_DRY_MULTIPLIER CONTAINER_XTC_PROB CONTAINER_DYNATEMP_RANGE CONTAINER_BACKEND_SAMPLING CONTAINER_WARMUP CONTAINER_WEBUI \
        CONTAINER_N_PREDICT CONTAINER_JINJA CONTAINER_CHAT_TEMPLATE CONTAINER_IMAGE_MAX_TOKENS CONTAINER_IMAGE_MIN_TOKENS \
        CONTAINER_TIMEOUT CONTAINER_PORT CONTAINER_SLEEP_IDLE CONTAINER_METRICS CONTAINER_SLOTS \
        CONTAINER_HIP_GRAPHS CONTAINER_HIPBLASLT CONTAINER_HSA_SDMA CONTAINER_VK_HOST_MEM CONTAINER_VK_COOPMAT \
        CONTAINER_EXTRA_ARGS
        set -g $k ""
    end
    set -g CONTAINER_NEEDS_UPGRADE false

    set -l inspect_fmt '{{.Config.Image}}|{{with index .HostConfig.PortBindings "8080/tcp"}}{{(index . 0).HostPort}}{{end}}|{{range .Config.Env}}ENV:{{println .}}{{end}}{{range .Config.Cmd}}CMD:{{println .}}{{end}}'
    set -l inspect_out
    if test "$non_interactive" = "true"
        set inspect_out (run_docker_non_interactive inspect -f "$inspect_fmt" "$CONTAINER_NAME" 2>/dev/null)
    else
        set inspect_out (run_docker inspect -f "$inspect_fmt" "$CONTAINER_NAME" 2>/dev/null)
    end
    if test $status -ne 0
        return 1
    end

    set -l first_line $inspect_out[1]
    set -l hdr_parts (string split -m 2 '|' -- "$first_line")
    set -l image_name $hdr_parts[1]
    if string match -q '*server-vulkan*' -- "$image_name"
        set -g CONTAINER_BACKEND "vulkan"
    else
        set -g CONTAINER_BACKEND "rocm"
    end
    if test (count $hdr_parts) -ge 2 -a -n "$hdr_parts[2]"
        set -g CONTAINER_PORT "$hdr_parts[2]"
    end

    set -l all_lines
    if test (count $hdr_parts) -ge 3 -a -n "$hdr_parts[3]"
        set all_lines $hdr_parts[3] $inspect_out[2..-1]
    else
        set all_lines $inspect_out[2..-1]
    end

    set -l raw_reasoning ""
    set -l raw_budget ""
    set -l raw_effort ""
    set -l raw_kwargs ""
    set -l has_cors false
    set -l has_log_verbosity false
    set -l has_preset false
    set -l has_mmproj_offload false
    set -l cmd_tokens

    for raw_line in $all_lines
        if string match -q 'CMD:*' -- "$raw_line"
            set cmd_tokens $cmd_tokens (string replace -r '^CMD:' '' -- "$raw_line")
            continue
        end
        set -l line (string replace -r '^ENV:' '' -- "$raw_line")

        if string match -qr '^LLAMA_ARG_CTX_SIZE=[0-9]+$' -- "$line"
            set -g CONTAINER_CTX (string replace -r '^LLAMA_ARG_CTX_SIZE=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_N_GPU_LAYERS=[0-9]+$' -- "$line"
            set -g CONTAINER_NGL (string replace -r '^LLAMA_ARG_N_GPU_LAYERS=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_MODEL=.+$' -- "$line"
            set -g CONTAINER_MODEL (string replace -r '^LLAMA_ARG_MODEL=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_MMPROJ=.+$' -- "$line"
            set -g CONTAINER_MMPROJ (string replace -r '^LLAMA_ARG_MMPROJ=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_SPEC_DRAFT_MODEL=.+$' -- "$line"
            set -g CONTAINER_MTP (string replace -r '^LLAMA_ARG_SPEC_DRAFT_MODEL=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_SPEC_TYPE=.+$' -- "$line"
            set -g CONTAINER_SPEC_TYPE (string replace -r '^LLAMA_ARG_SPEC_TYPE=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_N_GPU_LAYERS_DRAFT=[0-9]+$' -- "$line"
            set -g CONTAINER_MTP_NGL (string replace -r '^LLAMA_ARG_N_GPU_LAYERS_DRAFT=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_SPEC_DRAFT_N_MAX=[0-9]+$' -- "$line"
            set -g CONTAINER_MTP_N_MAX (string replace -r '^LLAMA_ARG_SPEC_DRAFT_N_MAX=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_MMPROJ_OFFLOAD=.+$' -- "$line"
            set has_mmproj_offload true
            set -l off_val (string replace -r '^LLAMA_ARG_MMPROJ_OFFLOAD=' '' -- "$line")
            if test "$off_val" = "0" -o "$off_val" = "false" -o "$off_val" = "off"
                set -g CONTAINER_MMPROJ_OFFLOAD "off"
            else
                set -g CONTAINER_MMPROJ_OFFLOAD "on"
            end
        else if string match -qr '^LLAMA_ARG_MODELS_PRESET=.+$' -- "$line"
            set has_preset true
        else if string match -qr '^LLAMA_ARG_CPU_MOE=.+$' -- "$line"
            set -l v (string replace -r '^LLAMA_ARG_CPU_MOE=' '' -- "$line")
            if test "$v" = "1" -o "$v" = "true" -o "$v" = "on"
                set -g CONTAINER_CPU_MOE "on"
            else
                set -g CONTAINER_CPU_MOE "off"
            end
        else if string match -qr '^LLAMA_ARG_N_CPU_MOE=[0-9]+$' -- "$line"
            set -g CONTAINER_N_CPU_MOE (string replace -r '^LLAMA_ARG_N_CPU_MOE=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_MOE_CACHE_MIB=[0-9]+$' -- "$line"
            set -g CONTAINER_MOE_CACHE_MIB (string replace -r '^LLAMA_ARG_MOE_CACHE_MIB=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_OVERRIDE_TENSOR=.+$' -- "$line"
            set -g CONTAINER_OVERRIDE_TENSOR (string replace -r '^LLAMA_ARG_OVERRIDE_TENSOR=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_BATCH=[0-9]+$' -- "$line"
            set -g CONTAINER_BATCH (string replace -r '^LLAMA_ARG_BATCH=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_UBATCH=[0-9]+$' -- "$line"
            set -g CONTAINER_UBATCH (string replace -r '^LLAMA_ARG_UBATCH=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_THREADS=[0-9]+$' -- "$line"
            set -g CONTAINER_THREADS (string replace -r '^LLAMA_ARG_THREADS=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_THREADS_BATCH=[0-9]+$' -- "$line"
            set -g CONTAINER_THREADS_BATCH (string replace -r '^LLAMA_ARG_THREADS_BATCH=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_N_PARALLEL=[0-9]+$' -- "$line"
            set -g CONTAINER_PARALLEL (string replace -r '^LLAMA_ARG_N_PARALLEL=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_CACHE_TYPE_K=.+$' -- "$line"
            set -g CONTAINER_KV_K (string replace -r '^LLAMA_ARG_CACHE_TYPE_K=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_CACHE_TYPE_V=.+$' -- "$line"
            set -g CONTAINER_KV_V (string replace -r '^LLAMA_ARG_CACHE_TYPE_V=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_FLASH_ATTN=.+$' -- "$line"
            set -g CONTAINER_FLASH_ATTN (string replace -r '^LLAMA_ARG_FLASH_ATTN=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_FIT=.+$' -- "$line"
            set -g CONTAINER_FIT (string replace -r '^LLAMA_ARG_FIT=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_FIT_TARGET=[0-9]+$' -- "$line"
            set -g CONTAINER_FIT_TARGET (string replace -r '^LLAMA_ARG_FIT_TARGET=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_FIT_CTX=[0-9]+$' -- "$line"
            set -g CONTAINER_FIT_CTX (string replace -r '^LLAMA_ARG_FIT_CTX=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_LOAD_MODE=.+$' -- "$line"
            set -g CONTAINER_LOAD_MODE (string replace -r '^LLAMA_ARG_LOAD_MODE=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_CACHE_REUSE=[0-9]+$' -- "$line"
            set -g CONTAINER_CACHE_REUSE (string replace -r '^LLAMA_ARG_CACHE_REUSE=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_CACHE_RAM=-?[0-9]+$' -- "$line"
            set -g CONTAINER_CACHE_RAM (string replace -r '^LLAMA_ARG_CACHE_RAM=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_CONTEXT_SHIFT=.+$' -- "$line"
            set -l v (string replace -r '^LLAMA_ARG_CONTEXT_SHIFT=' '' -- "$line")
            if test "$v" = "1" -o "$v" = "true" -o "$v" = "on"
                set -g CONTAINER_CONTEXT_SHIFT "on"
            else
                set -g CONTAINER_CONTEXT_SHIFT "off"
            end
        else if string match -qr '^LLAMA_ARG_TEMPERATURE=.+$' -- "$line"
            set -g CONTAINER_TEMP (string replace -r '^LLAMA_ARG_TEMPERATURE=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_TOP_P=.+$' -- "$line"
            set -g CONTAINER_TOP_P (string replace -r '^LLAMA_ARG_TOP_P=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_TOP_K=.+$' -- "$line"
            set -g CONTAINER_TOP_K (string replace -r '^LLAMA_ARG_TOP_K=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_MIN_P=.+$' -- "$line"
            set -g CONTAINER_MIN_P (string replace -r '^LLAMA_ARG_MIN_P=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_REPEAT_PENALTY=.+$' -- "$line"
            set -g CONTAINER_REPEAT_PENALTY (string replace -r '^LLAMA_ARG_REPEAT_PENALTY=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_PRESENCE_PENALTY=.+$' -- "$line"
            set -g CONTAINER_PRESENCE_PENALTY (string replace -r '^LLAMA_ARG_PRESENCE_PENALTY=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_N_PREDICT=-?[0-9]+$' -- "$line"
            set -g CONTAINER_N_PREDICT (string replace -r '^LLAMA_ARG_N_PREDICT=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_JINJA=.+$' -- "$line"
            set -l v (string replace -r '^LLAMA_ARG_JINJA=' '' -- "$line")
            if test "$v" = "0" -o "$v" = "false" -o "$v" = "off"
                set -g CONTAINER_JINJA "off"
            else
                set -g CONTAINER_JINJA "on"
            end
        else if string match -qr '^LLAMA_ARG_CHAT_TEMPLATE=.+$' -- "$line"
            set -g CONTAINER_CHAT_TEMPLATE (string replace -r '^LLAMA_ARG_CHAT_TEMPLATE=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_IMAGE_MAX_TOKENS=[0-9]+$' -- "$line"
            set -g CONTAINER_IMAGE_MAX_TOKENS (string replace -r '^LLAMA_ARG_IMAGE_MAX_TOKENS=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_TIMEOUT=[0-9]+$' -- "$line"
            set -g CONTAINER_TIMEOUT (string replace -r '^LLAMA_ARG_TIMEOUT=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_ENDPOINT_METRICS=.+$' -- "$line"
            set -l v (string replace -r '^LLAMA_ARG_ENDPOINT_METRICS=' '' -- "$line")
            if test "$v" = "1" -o "$v" = "true" -o "$v" = "on"
                set -g CONTAINER_METRICS "on"
            else
                set -g CONTAINER_METRICS "off"
            end
        else if string match -qr '^LLAMA_ARG_ENDPOINT_SLOTS=.+$' -- "$line"
            set -l v (string replace -r '^LLAMA_ARG_ENDPOINT_SLOTS=' '' -- "$line")
            if test "$v" = "0" -o "$v" = "false" -o "$v" = "off"
                set -g CONTAINER_SLOTS "off"
            else
                set -g CONTAINER_SLOTS "on"
            end
        else if string match -qr '^LLAMA_ARG_REASONING=.+$' -- "$line"
            set raw_reasoning (string replace -r '^LLAMA_ARG_REASONING=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_THINK_BUDGET=.+$' -- "$line"
            set raw_budget (string replace -r '^LLAMA_ARG_THINK_BUDGET=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_REASONING_EFFORT=.+$' -- "$line"
            set raw_effort (string replace -r '^LLAMA_ARG_REASONING_EFFORT=' '' -- "$line")
        else if string match -qr '^LLAMA_ARG_CHAT_TEMPLATE_KWARGS=.+$' -- "$line"
            set raw_kwargs (string replace -r '^LLAMA_ARG_CHAT_TEMPLATE_KWARGS=' '' -- "$line")
            set -g CONTAINER_NEEDS_UPGRADE true
        else if string match -qr '^LLAMA_ARG_CORS_ORIGINS=.+$' -- "$line"
            set has_cors true
        else if string match -qr '^LLAMA_ARG_LOG_VERBOSITY=.+$' -- "$line"
            set has_log_verbosity true
        else if string match -qr '^GGML_HIP_GRAPHS=.+$' -- "$line"
            set -l v (string replace -r '^GGML_HIP_GRAPHS=' '' -- "$line")
            set -g CONTAINER_HIP_GRAPHS (test "$v" = "1" -o "$v" = "true"; and echo "on"; or echo "off")
        else if string match -qr '^ROCBLAS_USE_HIPBLASLT=.+$' -- "$line"
            set -l v (string replace -r '^ROCBLAS_USE_HIPBLASLT=' '' -- "$line")
            set -g CONTAINER_HIPBLASLT (test "$v" = "1" -o "$v" = "true"; and echo "on"; or echo "off")
        else if string match -qr '^HSA_ENABLE_SDMA=.+$' -- "$line"
            set -l v (string replace -r '^HSA_ENABLE_SDMA=' '' -- "$line")
            set -g CONTAINER_HSA_SDMA (test "$v" = "1" -o "$v" = "true"; and echo "on"; or echo "off")
        else if string match -qr '^GGML_VK_PREFER_HOST_MEMORY=.+$' -- "$line"
            set -l v (string replace -r '^GGML_VK_PREFER_HOST_MEMORY=' '' -- "$line")
            set -g CONTAINER_VK_HOST_MEM (test "$v" = "1" -o "$v" = "true"; and echo "on"; or echo "off")
        else if string match -qr '^GGML_VK_DISABLE_COOPMAT=.+$' -- "$line"
            set -l v (string replace -r '^GGML_VK_DISABLE_COOPMAT=' '' -- "$line")
            set -g CONTAINER_VK_COOPMAT (test "$v" = "1" -o "$v" = "true"; and echo "off"; or echo "on")
        end
    end

    # Parse CLI arguments passed via Docker command:
    set -l extra_list
    set -l ci 1
    set -l cn (count $cmd_tokens)
    while test $ci -le $cn
        set -l tok $cmd_tokens[$ci]
        set -l nxt_i (math "$ci + 1")
        if test "$tok" = "--threads-batch" -o "$tok" = "-tb"; and test $nxt_i -le $cn
            set -g CONTAINER_THREADS_BATCH "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--sleep-idle-seconds"; and test $nxt_i -le $cn
            set -g CONTAINER_SLEEP_IDLE "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--slot-prompt-similarity" -o "$tok" = "-sps"; and test $nxt_i -le $cn
            set -g CONTAINER_SLOT_SIMILARITY "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--spec-ngram-size-n"; and test $nxt_i -le $cn
            set -g CONTAINER_NGRAM_N "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--spec-ngram-size-m"; and test $nxt_i -le $cn
            set -g CONTAINER_NGRAM_M "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--spec-ngram-min-hits"; and test $nxt_i -le $cn
            set -g CONTAINER_NGRAM_MIN_HITS "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--lookup-cache-static" -o "$tok" = "-lcs"; and test $nxt_i -le $cn
            set -g CONTAINER_NGRAM_CACHE_STATIC (string replace -r '^/ngram-cache/' '' -- "$cmd_tokens[$nxt_i]")
            set ci $nxt_i
        else if test "$tok" = "--lookup-cache-dynamic" -o "$tok" = "-lcd"; and test $nxt_i -le $cn
            set -g CONTAINER_NGRAM_CACHE_DYNAMIC (string replace -r '^/ngram-cache/' '' -- "$cmd_tokens[$nxt_i]")
            set ci $nxt_i
        else if test "$tok" = "--swa-full"
            set -g CONTAINER_SWA_FULL "on"
        else if test "$tok" = "--no-swa-full"
            set -g CONTAINER_SWA_FULL "off"
        else if test "$tok" = "--no-kv-offload" -o "$tok" = "-nkvo"
            set -g CONTAINER_KV_OFFLOAD "off"
        else if test "$tok" = "--poll"; and test $nxt_i -le $cn
            set -g CONTAINER_POLL "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--prio"; and test $nxt_i -le $cn
            set -g CONTAINER_PRIO "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--cpu-strict"; and test $nxt_i -le $cn
            set -l csv "$cmd_tokens[$nxt_i]"
            set -g CONTAINER_CPU_STRICT (test "$csv" = "1" -o "$csv" = "true"; and echo "on"; or echo "off")
            set ci $nxt_i
        else if test "$tok" = "--spec-draft-device" -o "$tok" = "-devd" -o "$tok" = "--device-draft"; and test $nxt_i -le $cn
            set ci $nxt_i
        else if test "$tok" = "--spec-draft-n-min" -o "$tok" = "--draft-min"; and test $nxt_i -le $cn
            set -g CONTAINER_MTP_N_MIN "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--spec-draft-p-min" -o "$tok" = "--draft-p-min"; and test $nxt_i -le $cn
            set -g CONTAINER_MTP_P_MIN "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--reasoning-format"; and test $nxt_i -le $cn
            set -g CONTAINER_REASONING_FORMAT "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--frequency-penalty"; and test $nxt_i -le $cn
            set -g CONTAINER_FREQUENCY_PENALTY "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--dry-multiplier"; and test $nxt_i -le $cn
            set -g CONTAINER_DRY_MULTIPLIER "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--backend-sampling" -o "$tok" = "-bs"
            set -g CONTAINER_BACKEND_SAMPLING "on"
        else if test "$tok" = "--no-warmup"
            set -g CONTAINER_WARMUP "off"
        else if test "$tok" = "--no-repack" -o "$tok" = "-nr"
            set -g CONTAINER_REPACK "off"
        else if test "$tok" = "--no-webui"
            set -g CONTAINER_WEBUI "off"
        else if test "$tok" = "--rope-scaling"; and test $nxt_i -le $cn
            set -g CONTAINER_ROPE_SCALING "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--xtc-probability"; and test $nxt_i -le $cn
            set -g CONTAINER_XTC_PROB "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--dynatemp-range"; and test $nxt_i -le $cn
            set -g CONTAINER_DYNATEMP_RANGE "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test "$tok" = "--image-min-tokens"; and test $nxt_i -le $cn
            set -g CONTAINER_IMAGE_MIN_TOKENS "$cmd_tokens[$nxt_i]"
            set ci $nxt_i
        else if test -n "$tok"
            set extra_list $extra_list "$tok"
        end
        set ci (math "$ci + 1")
    end
    if test (count $extra_list) -gt 0
        set -g CONTAINER_EXTRA_ARGS (string join ' ' -- $extra_list)
    end

    # Implicit defaults when optional container variables are unset
    if test -z "$CONTAINER_SPEC_TYPE"
        set -g CONTAINER_SPEC_TYPE "none"
    end
    if test -z "$CONTAINER_MTP_NGL"
        set -g CONTAINER_MTP_NGL "$DEFAULT_MTP_NGL"
    end
    if test -z "$CONTAINER_MTP_N_MAX"
        set -g CONTAINER_MTP_N_MAX "$DEFAULT_MTP_N_MAX"
    end
    if test -z "$CONTAINER_MTP_N_MIN"
        set -g CONTAINER_MTP_N_MIN "$DEFAULT_MTP_N_MIN"
    end
    if test -z "$CONTAINER_MTP_P_MIN"
        set -g CONTAINER_MTP_P_MIN "$DEFAULT_MTP_P_MIN"
    end
    if test -z "$CONTAINER_SWA_FULL"
        set -g CONTAINER_SWA_FULL "$DEFAULT_SWA_FULL"
    end
    if test -z "$CONTAINER_KV_OFFLOAD"
        set -g CONTAINER_KV_OFFLOAD "$DEFAULT_KV_OFFLOAD"
    end
    if test -z "$CONTAINER_POLL"
        set -g CONTAINER_POLL "$DEFAULT_POLL"
    end
    if test -z "$CONTAINER_PRIO"
        set -g CONTAINER_PRIO "$DEFAULT_PRIO"
    end
    if test -z "$CONTAINER_CPU_STRICT"
        set -g CONTAINER_CPU_STRICT "$DEFAULT_CPU_STRICT"
    end
    for gpk in CONTAINER_HIP_GRAPHS CONTAINER_HIPBLASLT CONTAINER_HSA_SDMA CONTAINER_VK_HOST_MEM CONTAINER_VK_COOPMAT
        if test -z "$$gpk"
            set -g $gpk "auto"
        end
    end
    if test -z "$CONTAINER_NGRAM_N"
        set -g CONTAINER_NGRAM_N "$DEFAULT_NGRAM_N"
    end
    if test -z "$CONTAINER_NGRAM_M"
        set -g CONTAINER_NGRAM_M "$DEFAULT_NGRAM_M"
    end
    if test -z "$CONTAINER_NGRAM_MIN_HITS"
        set -g CONTAINER_NGRAM_MIN_HITS "$DEFAULT_NGRAM_MIN_HITS"
    end
    if test -z "$CONTAINER_CPU_MOE"
        set -g CONTAINER_CPU_MOE "off"
    end
    if test -z "$CONTAINER_N_CPU_MOE"
        set -g CONTAINER_N_CPU_MOE "0"
    end
    if test -z "$CONTAINER_MOE_CACHE_MIB"
        set -g CONTAINER_MOE_CACHE_MIB "0"
    end
    if test -z "$CONTAINER_IMAGE_MAX_TOKENS"
        set -g CONTAINER_IMAGE_MAX_TOKENS "auto"
    end
    if test -z "$CONTAINER_SLOT_SIMILARITY"
        set -g CONTAINER_SLOT_SIMILARITY "auto"
    end
    if test -z "$CONTAINER_SLEEP_IDLE"
        set -g CONTAINER_SLEEP_IDLE "-1"
    end
    if test -z "$CONTAINER_METRICS"
        set -g CONTAINER_METRICS "off"
    end
    if test -z "$CONTAINER_SLOTS"
        set -g CONTAINER_SLOTS "on"
    end
    if test -z "$CONTAINER_N_PREDICT"
        set -g CONTAINER_N_PREDICT "-1"
    end
    for sk in CONTAINER_TEMP CONTAINER_TOP_P CONTAINER_TOP_K CONTAINER_MIN_P CONTAINER_REPEAT_PENALTY CONTAINER_PRESENCE_PENALTY CONTAINER_FREQUENCY_PENALTY CONTAINER_DRY_MULTIPLIER CONTAINER_XTC_PROB CONTAINER_DYNATEMP_RANGE CONTAINER_REASONING_FORMAT CONTAINER_BACKEND_SAMPLING CONTAINER_ROPE_SCALING CONTAINER_IMAGE_MIN_TOKENS
        if test -z "$$sk"
            set -g $sk "auto"
        end
    end
    for onk in CONTAINER_WARMUP CONTAINER_REPACK CONTAINER_WEBUI
        if test -z "$$onk"
            set -g $onk "on"
        end
    end

    if test "$has_cors" = "false" -o "$has_log_verbosity" = "false"
        set -g CONTAINER_NEEDS_UPGRADE true
    end
    if test "$has_mmproj_offload" = "false"; and test -n "$CONTAINER_MMPROJ"
        set -g CONTAINER_MMPROJ_OFFLOAD "on"
    end
    if test "$has_preset" = "true"; and test -z "$CONTAINER_MODEL"
        set -g CONTAINER_ROUTER "true"
    else
        set -g CONTAINER_ROUTER "false"
    end

    if test -z "$raw_reasoning" -a -z "$raw_budget" -a -z "$raw_effort" -a -z "$raw_kwargs"
        set -g CONTAINER_THINK "default"
    else if test "$raw_reasoning" = "off"; or test "$raw_budget" = "0"; or string match -q '*enable_thinking":false*' -- "$raw_kwargs"
        set -g CONTAINER_THINK "off"
    else if test "$raw_effort" = "low"; or test "$raw_budget" = "1024"; or string match -q '*reasoning_effort":"low"*' -- "$raw_kwargs"
        set -g CONTAINER_THINK "low"
    else if test "$raw_effort" = "medium"; or test "$raw_budget" = "2048"; or string match -q '*reasoning_effort":"medium"*' -- "$raw_kwargs"
        set -g CONTAINER_THINK "medium"
    else if test "$raw_effort" = "high"; or test "$raw_budget" = "-1"; or string match -q '*reasoning_effort":"high"*' -- "$raw_kwargs"
        set -g CONTAINER_THINK "high"
    else if test "$raw_reasoning" = "auto"
        set -g CONTAINER_THINK "default"
    end
    return 0
end

function resolve_effective_values
    load_last_state

    # Model
    if test -n "$REQUESTED_MODEL"
        set -g EFFECTIVE_MODEL "$REQUESTED_MODEL"
    else if test -n "$CONTAINER_MODEL"
        set -g EFFECTIVE_MODEL (string replace -r '^/models/' '' -- "$CONTAINER_MODEL")
    else if test -n "$LAST_MODEL_FILE"
        set -g EFFECTIVE_MODEL "$LAST_MODEL_FILE"
    else
        set -g EFFECTIVE_MODEL "$DEFAULT_MODEL_FILE"
    end

    # Router mode
    if test -n "$REQUESTED_ROUTER"
        set -g EFFECTIVE_ROUTER "$REQUESTED_ROUTER"
    else if test -n "$CONTAINER_ROUTER"
        set -g EFFECTIVE_ROUTER "$CONTAINER_ROUTER"
    else if test -n "$LAST_ROUTER_MODE"
        set -g EFFECTIVE_ROUTER "$LAST_ROUTER_MODE"
    else
        set -g EFFECTIVE_ROUTER "$DEFAULT_ROUTER_MODE"
    end

    # MMPROJ (vision)
    if test -n "$REQUESTED_MMPROJ"
        if test "$REQUESTED_MMPROJ" = "none"
            set -g EFFECTIVE_MMPROJ ""
        else
            set -g EFFECTIVE_MMPROJ "$REQUESTED_MMPROJ"
        end
    else if test -n "$REQUESTED_MODEL"
        set -l prev_v (string replace -r '^/models/vision_models/' '' -- "$CONTAINER_MMPROJ")
        if test -z "$prev_v"
            set prev_v "$LAST_MMPROJ_FILE"
        end
        if test -n "$prev_v"; and test (match_mmproj_score "$EFFECTIVE_MODEL" "$prev_v") -gt 0
            set -g EFFECTIVE_MMPROJ "$prev_v"
        else
            set -g EFFECTIVE_MMPROJ ""
        end
    else if test -n "$CONTAINER_MMPROJ"
        set -g EFFECTIVE_MMPROJ (string replace -r '^/models/vision_models/' '' -- "$CONTAINER_MMPROJ")
    else if test -n "$LAST_MMPROJ_FILE"; and test -z "$CONTAINER_MODEL"
        set -g EFFECTIVE_MMPROJ "$LAST_MMPROJ_FILE"
    else
        set -g EFFECTIVE_MMPROJ "$DEFAULT_MMPROJ_FILE"
    end

    # MTP (speculative draft model)
    if test -n "$REQUESTED_MTP"
        if test "$REQUESTED_MTP" = "none"
            set -g EFFECTIVE_MTP ""
        else
            set -g EFFECTIVE_MTP "$REQUESTED_MTP"
        end
    else if test -n "$REQUESTED_MODEL"
        set -l prev_mtp (string replace -r '^/models/mtps/' '' -- "$CONTAINER_MTP")
        if test -z "$prev_mtp"
            set prev_mtp "$LAST_MTP_FILE"
        end
        if test -n "$prev_mtp"; and test (match_mtp_score "$EFFECTIVE_MODEL" "$prev_mtp") -gt 0
            set -g EFFECTIVE_MTP "$prev_mtp"
        else
            set -g EFFECTIVE_MTP ""
        end
    else if test -n "$CONTAINER_MTP"
        set -g EFFECTIVE_MTP (string replace -r '^/models/mtps/' '' -- "$CONTAINER_MTP")
    else if test -n "$LAST_MTP_FILE"; and test -z "$CONTAINER_MODEL"
        set -g EFFECTIVE_MTP "$LAST_MTP_FILE"
    else
        set -g EFFECTIVE_MTP "$DEFAULT_MTP_FILE"
    end

    set -g EFFECTIVE_SPEC_TYPE (env_or_default REQUESTED_SPEC_TYPE (env_or_default CONTAINER_SPEC_TYPE (env_or_default LAST_SPEC_TYPE "$DEFAULT_SPEC_TYPE")))
    if test -n "$EFFECTIVE_MTP"; and test "$EFFECTIVE_SPEC_TYPE" = "none" -o -z "$EFFECTIVE_SPEC_TYPE"
        set -g EFFECTIVE_SPEC_TYPE "draft-mtp"
    else if test -z "$EFFECTIVE_MTP"; and test "$EFFECTIVE_SPEC_TYPE" = "draft-mtp"
        set -g EFFECTIVE_SPEC_TYPE "none"
    end
    if string match -q 'ngram-*' -- "$EFFECTIVE_SPEC_TYPE"
        set -g EFFECTIVE_MTP ""
    end
    set -g EFFECTIVE_MTP_NGL (env_or_default REQUESTED_MTP_NGL (env_or_default CONTAINER_MTP_NGL (env_or_default LAST_MTP_NGL "$DEFAULT_MTP_NGL")))
    set -g EFFECTIVE_MTP_N_MAX (env_or_default REQUESTED_MTP_N_MAX (env_or_default CONTAINER_MTP_N_MAX (env_or_default LAST_MTP_N_MAX "$DEFAULT_MTP_N_MAX")))
    set -g EFFECTIVE_MTP_N_MIN (env_or_default REQUESTED_MTP_N_MIN (env_or_default CONTAINER_MTP_N_MIN (env_or_default LAST_MTP_N_MIN "$DEFAULT_MTP_N_MIN")))
    set -g EFFECTIVE_MTP_P_MIN (env_or_default REQUESTED_MTP_P_MIN (env_or_default CONTAINER_MTP_P_MIN (env_or_default LAST_MTP_P_MIN "$DEFAULT_MTP_P_MIN")))
    set -g EFFECTIVE_NGRAM_N (env_or_default REQUESTED_NGRAM_N (env_or_default CONTAINER_NGRAM_N (env_or_default LAST_NGRAM_N "$DEFAULT_NGRAM_N")))
    set -g EFFECTIVE_NGRAM_M (env_or_default REQUESTED_NGRAM_M (env_or_default CONTAINER_NGRAM_M (env_or_default LAST_NGRAM_M "$DEFAULT_NGRAM_M")))
    set -g EFFECTIVE_NGRAM_MIN_HITS (env_or_default REQUESTED_NGRAM_MIN_HITS (env_or_default CONTAINER_NGRAM_MIN_HITS (env_or_default LAST_NGRAM_MIN_HITS "$DEFAULT_NGRAM_MIN_HITS")))
    set -l raw_lcs (resolve_clearable "$REQUESTED_NGRAM_CACHE_STATIC" "$CONTAINER_NGRAM_CACHE_STATIC" "$LAST_NGRAM_CACHE_STATIC" "$DEFAULT_NGRAM_CACHE_STATIC")
    set -l raw_lcd (resolve_clearable "$REQUESTED_NGRAM_CACHE_DYNAMIC" "$CONTAINER_NGRAM_CACHE_DYNAMIC" "$LAST_NGRAM_CACHE_DYNAMIC" "$DEFAULT_NGRAM_CACHE_DYNAMIC")
    set -g EFFECTIVE_NGRAM_CACHE_STATIC (resolve_ngram_cache_filename "$raw_lcs" "$EFFECTIVE_MODEL")
    set -g EFFECTIVE_NGRAM_CACHE_DYNAMIC (resolve_ngram_cache_filename "$raw_lcd" "$EFFECTIVE_MODEL")
    if test "$EFFECTIVE_SPEC_TYPE" = "none" -o -z "$EFFECTIVE_SPEC_TYPE"
        if test -n "$EFFECTIVE_NGRAM_CACHE_STATIC" -o -n "$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
            set -g EFFECTIVE_SPEC_TYPE "ngram-cache"
        end
    end

    set -g EFFECTIVE_MMPROJ_OFFLOAD (env_or_default REQUESTED_MMPROJ_OFFLOAD (env_or_default CONTAINER_MMPROJ_OFFLOAD (env_or_default LAST_MMPROJ_OFFLOAD "$DEFAULT_MMPROJ_OFFLOAD")))
    set -g EFFECTIVE_CTX_SIZE (env_or_default REQUESTED_CTX (env_or_default CONTAINER_CTX (env_or_default LAST_CTX_SIZE "$DEFAULT_CTX_SIZE")))
    set -g EFFECTIVE_NGL (env_or_default REQUESTED_NGL (env_or_default CONTAINER_NGL (env_or_default LAST_NGL "$DEFAULT_NGL")))
    set -g EFFECTIVE_THINK (env_or_default REQUESTED_THINK (env_or_default CONTAINER_THINK (env_or_default LAST_THINK "$DEFAULT_THINK")))
    set -g EFFECTIVE_REASONING_FORMAT (env_or_default REQUESTED_REASONING_FORMAT (env_or_default CONTAINER_REASONING_FORMAT (env_or_default LAST_REASONING_FORMAT "$DEFAULT_REASONING_FORMAT")))
    set -g EFFECTIVE_CPU_MOE (env_or_default REQUESTED_CPU_MOE (env_or_default CONTAINER_CPU_MOE (env_or_default LAST_CPU_MOE "$DEFAULT_CPU_MOE")))
    set -g EFFECTIVE_N_CPU_MOE (env_or_default REQUESTED_N_CPU_MOE (env_or_default CONTAINER_N_CPU_MOE (env_or_default LAST_N_CPU_MOE "$DEFAULT_N_CPU_MOE")))
    set -g EFFECTIVE_MOE_CACHE_MIB (env_or_default REQUESTED_MOE_CACHE_MIB (env_or_default CONTAINER_MOE_CACHE_MIB (env_or_default LAST_MOE_CACHE_MIB "$DEFAULT_MOE_CACHE_MIB")))
    set -g EFFECTIVE_OVERRIDE_TENSOR (resolve_clearable "$REQUESTED_OVERRIDE_TENSOR" "$CONTAINER_OVERRIDE_TENSOR" "$LAST_OVERRIDE_TENSOR" "$DEFAULT_OVERRIDE_TENSOR")
    set -g EFFECTIVE_BACKEND (env_or_default REQUESTED_BACKEND (env_or_default ENV_BACKEND (env_or_default CONTAINER_BACKEND (env_or_default LAST_BACKEND "$DEFAULT_BACKEND"))))
    set -g EFFECTIVE_BATCH (env_or_default REQUESTED_BATCH (env_or_default CONTAINER_BATCH (env_or_default LAST_BATCH "$DEFAULT_BATCH_SIZE")))
    set -g EFFECTIVE_UBATCH (env_or_default REQUESTED_UBATCH (env_or_default CONTAINER_UBATCH (env_or_default LAST_UBATCH "$DEFAULT_UBATCH_SIZE")))
    set -g EFFECTIVE_THREADS (env_or_default REQUESTED_THREADS (env_or_default CONTAINER_THREADS (env_or_default LAST_THREADS "$DEFAULT_THREADS")))
    set -g EFFECTIVE_THREADS_BATCH (env_or_default REQUESTED_THREADS_BATCH (env_or_default CONTAINER_THREADS_BATCH (env_or_default LAST_THREADS_BATCH "$DEFAULT_THREADS_BATCH")))
    set -g EFFECTIVE_POLL (env_or_default REQUESTED_POLL (env_or_default CONTAINER_POLL (env_or_default LAST_POLL "$DEFAULT_POLL")))
    set -g EFFECTIVE_PRIO (env_or_default REQUESTED_PRIO (env_or_default CONTAINER_PRIO (env_or_default LAST_PRIO "$DEFAULT_PRIO")))
    set -g EFFECTIVE_CPU_STRICT (env_or_default REQUESTED_CPU_STRICT (env_or_default CONTAINER_CPU_STRICT (env_or_default LAST_CPU_STRICT "$DEFAULT_CPU_STRICT")))
    set -g EFFECTIVE_PARALLEL (env_or_default REQUESTED_PARALLEL (env_or_default CONTAINER_PARALLEL (env_or_default LAST_PARALLEL "$DEFAULT_PARALLEL")))
    set -g EFFECTIVE_KV_K (env_or_default REQUESTED_KV_K (env_or_default CONTAINER_KV_K (env_or_default LAST_KV_K "$DEFAULT_KV_K")))
    set -g EFFECTIVE_KV_V (env_or_default REQUESTED_KV_V (env_or_default CONTAINER_KV_V (env_or_default LAST_KV_V "$DEFAULT_KV_V")))
    set -g EFFECTIVE_FLASH_ATTN (env_or_default REQUESTED_FLASH_ATTN (env_or_default CONTAINER_FLASH_ATTN (env_or_default LAST_FLASH_ATTN "$DEFAULT_FLASH_ATTN")))
    set -g EFFECTIVE_SWA_FULL (env_or_default REQUESTED_SWA_FULL (env_or_default CONTAINER_SWA_FULL (env_or_default LAST_SWA_FULL "$DEFAULT_SWA_FULL")))
    set -g EFFECTIVE_KV_OFFLOAD (env_or_default REQUESTED_KV_OFFLOAD (env_or_default CONTAINER_KV_OFFLOAD (env_or_default LAST_KV_OFFLOAD "$DEFAULT_KV_OFFLOAD")))
    set -g EFFECTIVE_FIT (env_or_default REQUESTED_FIT (env_or_default CONTAINER_FIT (env_or_default LAST_FIT "$DEFAULT_FIT")))
    set -g EFFECTIVE_FIT_TARGET (env_or_default REQUESTED_FIT_TARGET (env_or_default CONTAINER_FIT_TARGET (env_or_default LAST_FIT_TARGET "$DEFAULT_FIT_TARGET")))
    set -g EFFECTIVE_FIT_CTX (env_or_default REQUESTED_FIT_CTX (env_or_default CONTAINER_FIT_CTX (env_or_default LAST_FIT_CTX "$DEFAULT_FIT_CTX")))
    set -g EFFECTIVE_LOAD_MODE (env_or_default REQUESTED_LOAD_MODE (env_or_default CONTAINER_LOAD_MODE (env_or_default LAST_LOAD_MODE "$DEFAULT_LOAD_MODE")))
    set -g EFFECTIVE_REPACK (env_or_default REQUESTED_REPACK (env_or_default CONTAINER_REPACK (env_or_default LAST_REPACK "$DEFAULT_REPACK")))
    set -g EFFECTIVE_ROPE_SCALING (env_or_default REQUESTED_ROPE_SCALING (env_or_default CONTAINER_ROPE_SCALING (env_or_default LAST_ROPE_SCALING "$DEFAULT_ROPE_SCALING")))
    set -g EFFECTIVE_CACHE_REUSE (env_or_default REQUESTED_CACHE_REUSE (env_or_default CONTAINER_CACHE_REUSE (env_or_default LAST_CACHE_REUSE "$DEFAULT_CACHE_REUSE")))
    set -g EFFECTIVE_CACHE_RAM (env_or_default REQUESTED_CACHE_RAM (env_or_default CONTAINER_CACHE_RAM (env_or_default LAST_CACHE_RAM "$DEFAULT_CACHE_RAM")))
    set -g EFFECTIVE_CONTEXT_SHIFT (env_or_default REQUESTED_CONTEXT_SHIFT (env_or_default CONTAINER_CONTEXT_SHIFT (env_or_default LAST_CONTEXT_SHIFT "$DEFAULT_CONTEXT_SHIFT")))
    set -g EFFECTIVE_SLOT_SIMILARITY (env_or_default REQUESTED_SLOT_SIMILARITY (env_or_default CONTAINER_SLOT_SIMILARITY (env_or_default LAST_SLOT_SIMILARITY "$DEFAULT_SLOT_SIMILARITY")))
    set -g EFFECTIVE_TEMP (env_or_default REQUESTED_TEMP (env_or_default CONTAINER_TEMP (env_or_default LAST_TEMP "$DEFAULT_TEMP")))
    set -g EFFECTIVE_TOP_P (env_or_default REQUESTED_TOP_P (env_or_default CONTAINER_TOP_P (env_or_default LAST_TOP_P "$DEFAULT_TOP_P")))
    set -g EFFECTIVE_TOP_K (env_or_default REQUESTED_TOP_K (env_or_default CONTAINER_TOP_K (env_or_default LAST_TOP_K "$DEFAULT_TOP_K")))
    set -g EFFECTIVE_MIN_P (env_or_default REQUESTED_MIN_P (env_or_default CONTAINER_MIN_P (env_or_default LAST_MIN_P "$DEFAULT_MIN_P")))
    set -g EFFECTIVE_REPEAT_PENALTY (env_or_default REQUESTED_REPEAT_PENALTY (env_or_default CONTAINER_REPEAT_PENALTY (env_or_default LAST_REPEAT_PENALTY "$DEFAULT_REPEAT_PENALTY")))
    set -g EFFECTIVE_PRESENCE_PENALTY (env_or_default REQUESTED_PRESENCE_PENALTY (env_or_default CONTAINER_PRESENCE_PENALTY (env_or_default LAST_PRESENCE_PENALTY "$DEFAULT_PRESENCE_PENALTY")))
    set -g EFFECTIVE_FREQUENCY_PENALTY (env_or_default REQUESTED_FREQUENCY_PENALTY (env_or_default CONTAINER_FREQUENCY_PENALTY (env_or_default LAST_FREQUENCY_PENALTY "$DEFAULT_FREQUENCY_PENALTY")))
    set -g EFFECTIVE_DRY_MULTIPLIER (env_or_default REQUESTED_DRY_MULTIPLIER (env_or_default CONTAINER_DRY_MULTIPLIER (env_or_default LAST_DRY_MULTIPLIER "$DEFAULT_DRY_MULTIPLIER")))
    set -g EFFECTIVE_XTC_PROB (env_or_default REQUESTED_XTC_PROB (env_or_default CONTAINER_XTC_PROB (env_or_default LAST_XTC_PROB "$DEFAULT_XTC_PROB")))
    set -g EFFECTIVE_DYNATEMP_RANGE (env_or_default REQUESTED_DYNATEMP_RANGE (env_or_default CONTAINER_DYNATEMP_RANGE (env_or_default LAST_DYNATEMP_RANGE "$DEFAULT_DYNATEMP_RANGE")))
    set -g EFFECTIVE_BACKEND_SAMPLING (env_or_default REQUESTED_BACKEND_SAMPLING (env_or_default CONTAINER_BACKEND_SAMPLING (env_or_default LAST_BACKEND_SAMPLING "$DEFAULT_BACKEND_SAMPLING")))
    set -g EFFECTIVE_WARMUP (env_or_default REQUESTED_WARMUP (env_or_default CONTAINER_WARMUP (env_or_default LAST_WARMUP "$DEFAULT_WARMUP")))
    set -g EFFECTIVE_WEBUI (env_or_default REQUESTED_WEBUI (env_or_default CONTAINER_WEBUI (env_or_default LAST_WEBUI "$DEFAULT_WEBUI")))
    set -g EFFECTIVE_N_PREDICT (env_or_default REQUESTED_N_PREDICT (env_or_default CONTAINER_N_PREDICT (env_or_default LAST_N_PREDICT "$DEFAULT_N_PREDICT")))
    set -g EFFECTIVE_JINJA (env_or_default REQUESTED_JINJA (env_or_default CONTAINER_JINJA (env_or_default LAST_JINJA "$DEFAULT_JINJA")))
    set -g EFFECTIVE_CHAT_TEMPLATE (resolve_clearable "$REQUESTED_CHAT_TEMPLATE" "$CONTAINER_CHAT_TEMPLATE" "$LAST_CHAT_TEMPLATE" "$DEFAULT_CHAT_TEMPLATE")
    set -g EFFECTIVE_IMAGE_MAX_TOKENS (env_or_default REQUESTED_IMAGE_MAX_TOKENS (env_or_default CONTAINER_IMAGE_MAX_TOKENS (env_or_default LAST_IMAGE_MAX_TOKENS "$DEFAULT_IMAGE_MAX_TOKENS")))
    set -g EFFECTIVE_IMAGE_MIN_TOKENS (env_or_default REQUESTED_IMAGE_MIN_TOKENS (env_or_default CONTAINER_IMAGE_MIN_TOKENS (env_or_default LAST_IMAGE_MIN_TOKENS "$DEFAULT_IMAGE_MIN_TOKENS")))
    set -g EFFECTIVE_PORT (env_or_default REQUESTED_PORT (env_or_default CONTAINER_PORT (env_or_default LAST_PORT "$DEFAULT_PORT")))
    set -g EFFECTIVE_TIMEOUT (env_or_default REQUESTED_TIMEOUT (env_or_default CONTAINER_TIMEOUT (env_or_default LAST_TIMEOUT "$DEFAULT_TIMEOUT")))
    set -g EFFECTIVE_SLEEP_IDLE (env_or_default REQUESTED_SLEEP_IDLE (env_or_default CONTAINER_SLEEP_IDLE (env_or_default LAST_SLEEP_IDLE "$DEFAULT_SLEEP_IDLE")))
    set -g EFFECTIVE_METRICS (env_or_default REQUESTED_METRICS (env_or_default CONTAINER_METRICS (env_or_default LAST_METRICS "$DEFAULT_METRICS")))
    set -g EFFECTIVE_SLOTS (env_or_default REQUESTED_SLOTS (env_or_default CONTAINER_SLOTS (env_or_default LAST_SLOTS "$DEFAULT_SLOTS")))
    set -g EFFECTIVE_HIP_GRAPHS (env_or_default REQUESTED_HIP_GRAPHS (env_or_default CONTAINER_HIP_GRAPHS (env_or_default LAST_HIP_GRAPHS "$DEFAULT_HIP_GRAPHS")))
    set -g EFFECTIVE_HIPBLASLT (env_or_default REQUESTED_HIPBLASLT (env_or_default CONTAINER_HIPBLASLT (env_or_default LAST_HIPBLASLT "$DEFAULT_HIPBLASLT")))
    set -g EFFECTIVE_HSA_SDMA (env_or_default REQUESTED_HSA_SDMA (env_or_default CONTAINER_HSA_SDMA (env_or_default LAST_HSA_SDMA "$DEFAULT_HSA_SDMA")))
    set -g EFFECTIVE_VK_HOST_MEM (env_or_default REQUESTED_VK_HOST_MEM (env_or_default CONTAINER_VK_HOST_MEM (env_or_default LAST_VK_HOST_MEM "$DEFAULT_VK_HOST_MEM")))
    set -g EFFECTIVE_VK_COOPMAT (env_or_default REQUESTED_VK_COOPMAT (env_or_default CONTAINER_VK_COOPMAT (env_or_default LAST_VK_COOPMAT "$DEFAULT_VK_COOPMAT")))
    set -g EFFECTIVE_EXTRA_ARGS (resolve_clearable "$REQUESTED_EXTRA_ARGS" "$CONTAINER_EXTRA_ARGS" "$LAST_EXTRA_ARGS" "$DEFAULT_EXTRA_ARGS")

    if test "$EFFECTIVE_CPU_MOE" = "on"
        set -g EFFECTIVE_N_CPU_MOE 0
    else if test "$EFFECTIVE_N_CPU_MOE" -gt 0 -a -n "$EFFECTIVE_MODEL"
        set -l moe_meta (string split ' ' -- (get_gguf_moe_info "$EFFECTIVE_MODEL"))
        if test (count $moe_meta) -ge 1 -a "$moe_meta[1]" -gt 0 -a "$EFFECTIVE_N_CPU_MOE" -gt "$moe_meta[1]"
            echo "$YELLOW$STARTLLM_BULLET "(t "--n-cpu-moe ($EFFECTIVE_N_CPU_MOE) supera el tope de capas de este modelo ($moe_meta[1]); ajustando a $moe_meta[1]." "--n-cpu-moe ($EFFECTIVE_N_CPU_MOE) exceeds this model's layer cap ($moe_meta[1]); clamping to $moe_meta[1].")"$RESET" >&2
            set -g EFFECTIVE_N_CPU_MOE "$moe_meta[1]"
        end
    end
end

function container_needs_recreate
    if test "$CONTAINER_NEEDS_UPGRADE" = "true"
        return 0
    end
    for pair in \
        "$EFFECTIVE_ROUTER|$CONTAINER_ROUTER" \
        "$EFFECTIVE_BACKEND|$CONTAINER_BACKEND" \
        "$EFFECTIVE_PORT|$CONTAINER_PORT" \
        "$EFFECTIVE_NGL|$CONTAINER_NGL" \
        "$EFFECTIVE_SPEC_TYPE|$CONTAINER_SPEC_TYPE" \
        "$EFFECTIVE_MTP_NGL|$CONTAINER_MTP_NGL" \
        "$EFFECTIVE_MTP_N_MAX|$CONTAINER_MTP_N_MAX" \
        "$EFFECTIVE_MTP_N_MIN|$CONTAINER_MTP_N_MIN" \
        "$EFFECTIVE_MTP_P_MIN|$CONTAINER_MTP_P_MIN" \
        "$EFFECTIVE_NGRAM_N|$CONTAINER_NGRAM_N" \
        "$EFFECTIVE_NGRAM_M|$CONTAINER_NGRAM_M" \
        "$EFFECTIVE_NGRAM_MIN_HITS|$CONTAINER_NGRAM_MIN_HITS" \
        "$EFFECTIVE_NGRAM_CACHE_STATIC|$CONTAINER_NGRAM_CACHE_STATIC" \
        "$EFFECTIVE_NGRAM_CACHE_DYNAMIC|$CONTAINER_NGRAM_CACHE_DYNAMIC" \
        "$EFFECTIVE_THINK|$CONTAINER_THINK" \
        "$EFFECTIVE_REASONING_FORMAT|$CONTAINER_REASONING_FORMAT" \
        "$EFFECTIVE_CPU_MOE|$CONTAINER_CPU_MOE" \
        "$EFFECTIVE_N_CPU_MOE|$CONTAINER_N_CPU_MOE" \
        "$EFFECTIVE_MOE_CACHE_MIB|$CONTAINER_MOE_CACHE_MIB" \
        "$EFFECTIVE_OVERRIDE_TENSOR|$CONTAINER_OVERRIDE_TENSOR" \
        "$EFFECTIVE_BATCH|$CONTAINER_BATCH" \
        "$EFFECTIVE_UBATCH|$CONTAINER_UBATCH" \
        "$EFFECTIVE_THREADS|$CONTAINER_THREADS" \
        "$EFFECTIVE_THREADS_BATCH|$CONTAINER_THREADS_BATCH" \
        "$EFFECTIVE_POLL|$CONTAINER_POLL" \
        "$EFFECTIVE_PRIO|$CONTAINER_PRIO" \
        "$EFFECTIVE_CPU_STRICT|$CONTAINER_CPU_STRICT" \
        "$EFFECTIVE_PARALLEL|$CONTAINER_PARALLEL" \
        "$EFFECTIVE_KV_K|$CONTAINER_KV_K" \
        "$EFFECTIVE_KV_V|$CONTAINER_KV_V" \
        "$EFFECTIVE_FLASH_ATTN|$CONTAINER_FLASH_ATTN" \
        "$EFFECTIVE_SWA_FULL|$CONTAINER_SWA_FULL" \
        "$EFFECTIVE_KV_OFFLOAD|$CONTAINER_KV_OFFLOAD" \
        "$EFFECTIVE_FIT|$CONTAINER_FIT" \
        "$EFFECTIVE_FIT_TARGET|$CONTAINER_FIT_TARGET" \
        "$EFFECTIVE_FIT_CTX|$CONTAINER_FIT_CTX" \
        "$EFFECTIVE_LOAD_MODE|$CONTAINER_LOAD_MODE" \
        "$EFFECTIVE_REPACK|$CONTAINER_REPACK" \
        "$EFFECTIVE_ROPE_SCALING|$CONTAINER_ROPE_SCALING" \
        "$EFFECTIVE_CACHE_REUSE|$CONTAINER_CACHE_REUSE" \
        "$EFFECTIVE_CACHE_RAM|$CONTAINER_CACHE_RAM" \
        "$EFFECTIVE_CONTEXT_SHIFT|$CONTAINER_CONTEXT_SHIFT" \
        "$EFFECTIVE_SLOT_SIMILARITY|$CONTAINER_SLOT_SIMILARITY" \
        "$EFFECTIVE_TEMP|$CONTAINER_TEMP" \
        "$EFFECTIVE_TOP_P|$CONTAINER_TOP_P" \
        "$EFFECTIVE_TOP_K|$CONTAINER_TOP_K" \
        "$EFFECTIVE_MIN_P|$CONTAINER_MIN_P" \
        "$EFFECTIVE_REPEAT_PENALTY|$CONTAINER_REPEAT_PENALTY" \
        "$EFFECTIVE_PRESENCE_PENALTY|$CONTAINER_PRESENCE_PENALTY" \
        "$EFFECTIVE_FREQUENCY_PENALTY|$CONTAINER_FREQUENCY_PENALTY" \
        "$EFFECTIVE_DRY_MULTIPLIER|$CONTAINER_DRY_MULTIPLIER" \
        "$EFFECTIVE_XTC_PROB|$CONTAINER_XTC_PROB" \
        "$EFFECTIVE_DYNATEMP_RANGE|$CONTAINER_DYNATEMP_RANGE" \
        "$EFFECTIVE_BACKEND_SAMPLING|$CONTAINER_BACKEND_SAMPLING" \
        "$EFFECTIVE_WARMUP|$CONTAINER_WARMUP" \
        "$EFFECTIVE_WEBUI|$CONTAINER_WEBUI" \
        "$EFFECTIVE_N_PREDICT|$CONTAINER_N_PREDICT" \
        "$EFFECTIVE_JINJA|$CONTAINER_JINJA" \
        "$EFFECTIVE_CHAT_TEMPLATE|$CONTAINER_CHAT_TEMPLATE" \
        "$EFFECTIVE_TIMEOUT|$CONTAINER_TIMEOUT" \
        "$EFFECTIVE_SLEEP_IDLE|$CONTAINER_SLEEP_IDLE" \
        "$EFFECTIVE_METRICS|$CONTAINER_METRICS" \
        "$EFFECTIVE_SLOTS|$CONTAINER_SLOTS" \
        "$EFFECTIVE_HIP_GRAPHS|$CONTAINER_HIP_GRAPHS" \
        "$EFFECTIVE_HIPBLASLT|$CONTAINER_HIPBLASLT" \
        "$EFFECTIVE_HSA_SDMA|$CONTAINER_HSA_SDMA" \
        "$EFFECTIVE_VK_HOST_MEM|$CONTAINER_VK_HOST_MEM" \
        "$EFFECTIVE_VK_COOPMAT|$CONTAINER_VK_COOPMAT" \
        "$EFFECTIVE_EXTRA_ARGS|$CONTAINER_EXTRA_ARGS"
        set -l ab (string split -m 1 '|' -- "$pair")
        if test "$ab[1]" != "$ab[2]"
            return 0
        end
    end

    if test "$EFFECTIVE_ROUTER" != "true"
        if test "/models/$EFFECTIVE_MODEL" != "$CONTAINER_MODEL"
            return 0
        end
        set -l expected_mm ""
        if test -n "$EFFECTIVE_MMPROJ"
            set expected_mm "/models/vision_models/$EFFECTIVE_MMPROJ"
        end
        if test "$expected_mm" != "$CONTAINER_MMPROJ"
            return 0
        end
        set -l expected_mtp ""
        if test -n "$EFFECTIVE_MTP"
            set expected_mtp "/models/mtps/$EFFECTIVE_MTP"
        end
        if test "$expected_mtp" != "$CONTAINER_MTP"
            return 0
        end
        if test -n "$EFFECTIVE_MMPROJ"
            if test "$EFFECTIVE_MMPROJ_OFFLOAD" != "$CONTAINER_MMPROJ_OFFLOAD"
                return 0
            end
            if test "$EFFECTIVE_IMAGE_MAX_TOKENS" != "$CONTAINER_IMAGE_MAX_TOKENS"
                return 0
            end
            if test "$EFFECTIVE_IMAGE_MIN_TOKENS" != "$CONTAINER_IMAGE_MIN_TOKENS"
                return 0
            end
        end
        if test "$EFFECTIVE_CTX_SIZE" != "$CONTAINER_CTX"
            return 0
        end
    else
        if test "$REQUESTED_ROUTER" = "true"
            return 0
        end
    end
    return 1
end

function generate_router_presets
    set -l models (list_base_models)
    if test (count $models) -eq 0
        echo "$RED$STARTLLM_BULLET "(t "No hay modelos en $MODEL_DIR para generar presets de router." "No models found in $MODEL_DIR to generate router presets.")"$RESET"
        return 1
    end
    set -l visions (list_vision_models)
    set -l mtps (list_mtp_models)

    begin
        printf "version = 1\n\n[*]\n"
        printf "n-gpu-layers = %s\n" "$EFFECTIVE_NGL"
        printf "flash-attn = %s\n" "$EFFECTIVE_FLASH_ATTN"
        printf "cache-type-k = %s\n" "$EFFECTIVE_KV_K"
        printf "cache-type-v = %s\n" "$EFFECTIVE_KV_V"
        printf "batch-size = %s\n" "$EFFECTIVE_BATCH"
        printf "ubatch-size = %s\n" "$EFFECTIVE_UBATCH"
        printf "threads = %s\n" "$EFFECTIVE_THREADS"
        printf "threads-batch = %s\n" "$EFFECTIVE_THREADS_BATCH"
        printf "fit = %s\n" "$EFFECTIVE_FIT"
        printf "fit-target = %s\n" "$EFFECTIVE_FIT_TARGET"
        printf "fit-ctx = %s\n" "$EFFECTIVE_FIT_CTX"
        printf "load-mode = %s\n" "$EFFECTIVE_LOAD_MODE"
        printf "cache-reuse = %s\n" "$EFFECTIVE_CACHE_REUSE"
        printf "cache-ram = %s\n" "$EFFECTIVE_CACHE_RAM"
        if test "$EFFECTIVE_CONTEXT_SHIFT" = "on"
            printf "context-shift = true\n"
        end
        if test "$EFFECTIVE_JINJA" = "off"
            printf "no-jinja = true\n"
        end
        if test -n "$EFFECTIVE_CHAT_TEMPLATE"
            printf "chat-template = %s\n" "$EFFECTIVE_CHAT_TEMPLATE"
        end
        if test "$EFFECTIVE_TEMP" != "auto"
            printf "temp = %s\n" "$EFFECTIVE_TEMP"
        end
        if test "$EFFECTIVE_TOP_P" != "auto"
            printf "top-p = %s\n" "$EFFECTIVE_TOP_P"
        end
        if test "$EFFECTIVE_TOP_K" != "auto"
            printf "top-k = %s\n" "$EFFECTIVE_TOP_K"
        end
        if test "$EFFECTIVE_MIN_P" != "auto"
            printf "min-p = %s\n" "$EFFECTIVE_MIN_P"
        end
        if test "$EFFECTIVE_REPEAT_PENALTY" != "auto"
            printf "repeat-penalty = %s\n" "$EFFECTIVE_REPEAT_PENALTY"
        end
        if test "$EFFECTIVE_PRESENCE_PENALTY" != "auto"
            printf "presence-penalty = %s\n" "$EFFECTIVE_PRESENCE_PENALTY"
        end
        if test "$EFFECTIVE_FREQUENCY_PENALTY" != "auto"
            printf "frequency-penalty = %s\n" "$EFFECTIVE_FREQUENCY_PENALTY"
        end
        if test "$EFFECTIVE_DRY_MULTIPLIER" != "auto"
            printf "dry-multiplier = %s\n" "$EFFECTIVE_DRY_MULTIPLIER"
        end
        if test "$EFFECTIVE_BACKEND_SAMPLING" = "on"
            printf "backend-sampling = true\n"
        end
        if test "$EFFECTIVE_WARMUP" = "off"
            printf "no-warmup = true\n"
        end
        if test "$EFFECTIVE_REPACK" = "off"
            printf "no-repack = true\n"
        end
        if test "$EFFECTIVE_ROPE_SCALING" != "auto"
            printf "rope-scaling = %s\n" "$EFFECTIVE_ROPE_SCALING"
        end
        if test "$EFFECTIVE_XTC_PROB" != "auto"
            printf "xtc-probability = %s\n" "$EFFECTIVE_XTC_PROB"
        end
        if test "$EFFECTIVE_DYNATEMP_RANGE" != "auto"
            printf "dynatemp-range = %s\n" "$EFFECTIVE_DYNATEMP_RANGE"
        end
        if test "$EFFECTIVE_REASONING_FORMAT" != "auto"
            printf "reasoning-format = %s\n" "$EFFECTIVE_REASONING_FORMAT"
        end
        if test "$EFFECTIVE_N_PREDICT" != "-1"
            printf "n-predict = %s\n" "$EFFECTIVE_N_PREDICT"
        end
        if test "$EFFECTIVE_THINK" != "default"
            set -l tvals (think_mode_to_env "$EFFECTIVE_THINK")
            printf "reasoning = %s\nreasoning-budget = %s\nreasoning-effort = %s\n" \
                "$tvals[1]" "$tvals[2]" "$tvals[3]"
        end
    end > "$ROUTER_PRESET_FILE"

    echo ""
    echo "$CYAN$STARTLLM_SECTION_BULLET$RESET "(t "Generando presets para modo Router ($ROUTER_PRESET_FILE):" "Generating Router mode presets ($ROUTER_PRESET_FILE):")

    for m in $models
        if not validate_model_files "$m" >/dev/null 2>&1
            echo "   $STARTLLM_SUB_BULLET $YELLOW$STARTLLM_BULLET "(t "Omitido (partes incompletas):" "Skipped (incomplete shards):")" $m$RESET"
            continue
        end
        set -l sec_name (model_display_name "$m")
        set -l paired_v ""
        if test "$m" = "$EFFECTIVE_MODEL"; and test -n "$EFFECTIVE_MMPROJ"
            set paired_v "$EFFECTIVE_MMPROJ"
        else
            set -l best_score 0
            set -l best_count 0
            for v in $visions
                set -l sc (match_mmproj_score "$m" "$v")
                if test "$sc" -gt "$best_score"
                    set best_score "$sc"
                    set paired_v "$v"
                    set best_count 1
                else if test "$sc" -eq "$best_score"; and test "$sc" -gt 0
                    set best_count (math "$best_count + 1")
                end
            end
            if test "$best_score" -lt 20 -a "$best_count" -gt 1
                set paired_v ""
            end
        end

        compute_model_recommendations "$m" "$paired_v"
        set -l ctx_for_m "$REC_CTX"
        if test -n "$REQUESTED_CTX"
            set ctx_for_m "$REQUESTED_CTX"
        end
        set -l ub_for_m "$REC_UBATCH"
        if test -n "$REQUESTED_UBATCH"
            set ub_for_m "$REQUESTED_UBATCH"
        end

        begin
            printf "\n[%s]\nmodel = /models/%s\nctx-size = %s\nubatch-size = %s\n" \
                "$sec_name" "$m" "$ctx_for_m" "$ub_for_m"
            if test "$REC_CPU_MOE" = "on"
                printf "cpu-moe = true\n"
                printf "threads = %s\nthreads-batch = %s\n" "$REC_THREADS" "$REC_THREADS_BATCH"
            end
            set -l paired_mtp ""
            if test "$m" = "$EFFECTIVE_MODEL"; and test -n "$EFFECTIVE_MTP"
                set paired_mtp "$EFFECTIVE_MTP"
            else
                set -l best_ms 0
                for mp in $mtps
                    set -l ms (match_mtp_score "$m" "$mp")
                    if test "$ms" -gt "$best_ms"
                        set best_ms "$ms"
                        set paired_mtp "$mp"
                    end
                end
                if test "$best_ms" -lt 20
                    set paired_mtp ""
                end
            end
            if test -n "$paired_mtp"
                printf "spec-type = draft-mtp\n"
                printf "model-draft = /models/mtps/%s\n" "$paired_mtp"
                printf "n-gpu-layers-draft = %s\n" "$EFFECTIVE_MTP_NGL"
                if test "$EFFECTIVE_MTP_NGL" = "0"
                    printf "spec-draft-device = none\n"
                end
                printf "spec-draft-n-max = %s\n" "$EFFECTIVE_MTP_N_MAX"
            end
            if test -n "$paired_v"
                printf "mmproj = /models/vision_models/%s\n" "$paired_v"
                if test "$EFFECTIVE_MMPROJ_OFFLOAD" = "off"; or test "$REC_MMPROJ_OFFLOAD" = "off"
                    printf "no-mmproj-offload = true\n"
                end
                if test "$EFFECTIVE_IMAGE_MAX_TOKENS" != "auto"
                    printf "image-max-tokens = %s\n" "$EFFECTIVE_IMAGE_MAX_TOKENS"
                else if test "$REC_IMAGE_MAX_TOKENS" != "auto"
                    printf "image-max-tokens = %s\n" "$REC_IMAGE_MAX_TOKENS"
                end
            end
        end >> "$ROUTER_PRESET_FILE"

        set -l extra_info ""
        if test "$REC_CPU_MOE" = "on"
            set extra_info ", cpu-moe=on"
        end
        if test -n "$paired_v"
            echo "   • $BOLD$sec_name$RESET ["(format_model_badge "$m")"] -> ctx=$ctx_for_m, ubatch=$ub_for_m$extra_info, "(t "visión" "vision")"=$CYAN$paired_v$RESET"
        else
            echo "   • $BOLD$sec_name$RESET ["(format_model_badge "$m")"] -> ctx=$ctx_for_m, ubatch=$ub_for_m$extra_info, "(t "solo texto" "text only")
        end
    end
    echo ""
    return 0
end

function write_compose_override
    set -l cli_args
    if test -n "$EFFECTIVE_THREADS_BATCH"
        set cli_args $cli_args "--threads-batch" "$EFFECTIVE_THREADS_BATCH"
    end
    if test "$EFFECTIVE_SLEEP_IDLE" != "-1" -a -n "$EFFECTIVE_SLEEP_IDLE"
        set cli_args $cli_args "--sleep-idle-seconds" "$EFFECTIVE_SLEEP_IDLE"
    end
    if test "$EFFECTIVE_SLOT_SIMILARITY" != "auto" -a -n "$EFFECTIVE_SLOT_SIMILARITY"
        set cli_args $cli_args "--slot-prompt-similarity" "$EFFECTIVE_SLOT_SIMILARITY"
    end
    if test "$EFFECTIVE_SWA_FULL" = "on"
        set cli_args $cli_args "--swa-full"
    else if test "$EFFECTIVE_SWA_FULL" = "off"
        set cli_args $cli_args "--no-swa-full"
    end
    if test "$EFFECTIVE_KV_OFFLOAD" = "off"
        set cli_args $cli_args "--no-kv-offload"
    end
    if test "$EFFECTIVE_POLL" != "auto" -a -n "$EFFECTIVE_POLL"
        set cli_args $cli_args "--poll" "$EFFECTIVE_POLL"
    end
    if test "$EFFECTIVE_PRIO" != "auto" -a -n "$EFFECTIVE_PRIO"
        set cli_args $cli_args "--prio" "$EFFECTIVE_PRIO"
    end
    if test "$EFFECTIVE_CPU_STRICT" = "on"
        set cli_args $cli_args "--cpu-strict" "1"
    end
    if test "$EFFECTIVE_REASONING_FORMAT" != "auto" -a -n "$EFFECTIVE_REASONING_FORMAT"
        set cli_args $cli_args "--reasoning-format" "$EFFECTIVE_REASONING_FORMAT"
    end
    if test "$EFFECTIVE_FREQUENCY_PENALTY" != "auto" -a -n "$EFFECTIVE_FREQUENCY_PENALTY"
        set cli_args $cli_args "--frequency-penalty" "$EFFECTIVE_FREQUENCY_PENALTY"
    end
    if test "$EFFECTIVE_DRY_MULTIPLIER" != "auto" -a -n "$EFFECTIVE_DRY_MULTIPLIER"
        set cli_args $cli_args "--dry-multiplier" "$EFFECTIVE_DRY_MULTIPLIER"
    end
    if test "$EFFECTIVE_BACKEND_SAMPLING" = "on"
        set cli_args $cli_args "--backend-sampling"
    end
    if test "$EFFECTIVE_WARMUP" = "off"
        set cli_args $cli_args "--no-warmup"
    end
    if test "$EFFECTIVE_REPACK" = "off"
        set cli_args $cli_args "--no-repack"
    end
    if test "$EFFECTIVE_WEBUI" = "off"
        set cli_args $cli_args "--no-webui"
    end
    if test "$EFFECTIVE_ROPE_SCALING" != "auto" -a -n "$EFFECTIVE_ROPE_SCALING"
        set cli_args $cli_args "--rope-scaling" "$EFFECTIVE_ROPE_SCALING"
    end
    if test "$EFFECTIVE_XTC_PROB" != "auto" -a -n "$EFFECTIVE_XTC_PROB"
        set cli_args $cli_args "--xtc-probability" "$EFFECTIVE_XTC_PROB"
    end
    if test "$EFFECTIVE_DYNATEMP_RANGE" != "auto" -a -n "$EFFECTIVE_DYNATEMP_RANGE"
        set cli_args $cli_args "--dynatemp-range" "$EFFECTIVE_DYNATEMP_RANGE"
    end
    if test "$EFFECTIVE_ROUTER" != "true" -a -n "$EFFECTIVE_MMPROJ" -a "$EFFECTIVE_IMAGE_MIN_TOKENS" != "auto" -a -n "$EFFECTIVE_IMAGE_MIN_TOKENS"
        set cli_args $cli_args "--image-min-tokens" "$EFFECTIVE_IMAGE_MIN_TOKENS"
    end
    if test "$EFFECTIVE_ROUTER" != "true" -a -n "$EFFECTIVE_MTP"
        if test "$EFFECTIVE_MTP_NGL" = "0"
            set cli_args $cli_args "--spec-draft-device" "none"
        end
        if test "$EFFECTIVE_MTP_N_MIN" != "auto" -a -n "$EFFECTIVE_MTP_N_MIN"
            set cli_args $cli_args "--spec-draft-n-min" "$EFFECTIVE_MTP_N_MIN"
        end
        if test "$EFFECTIVE_MTP_P_MIN" != "auto" -a -n "$EFFECTIVE_MTP_P_MIN"
            set cli_args $cli_args "--spec-draft-p-min" "$EFFECTIVE_MTP_P_MIN"
        end
    end
    if test "$EFFECTIVE_ROUTER" != "true"; and string match -q 'ngram-*' -- "$EFFECTIVE_SPEC_TYPE"
        if test "$EFFECTIVE_NGRAM_N" != "auto" -a -n "$EFFECTIVE_NGRAM_N"
            set cli_args $cli_args "--spec-ngram-size-n" "$EFFECTIVE_NGRAM_N"
        end
        if test "$EFFECTIVE_NGRAM_M" != "auto" -a -n "$EFFECTIVE_NGRAM_M"
            set cli_args $cli_args "--spec-ngram-size-m" "$EFFECTIVE_NGRAM_M"
        end
        if test "$EFFECTIVE_NGRAM_MIN_HITS" != "auto" -a -n "$EFFECTIVE_NGRAM_MIN_HITS"
            set cli_args $cli_args "--spec-ngram-min-hits" "$EFFECTIVE_NGRAM_MIN_HITS"
        end
        if test -n "$EFFECTIVE_NGRAM_CACHE_STATIC"
            set cli_args $cli_args "--lookup-cache-static" "/ngram-cache/$EFFECTIVE_NGRAM_CACHE_STATIC"
        end
        if test -n "$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
            set cli_args $cli_args "--lookup-cache-dynamic" "/ngram-cache/$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
        end
    end
    if test -n "$EFFECTIVE_EXTRA_ARGS"
        for tok in (string split -n ' ' -- "$EFFECTIVE_EXTRA_ARGS")
            set cli_args $cli_args "$tok"
        end
    end

    begin
        printf "services:\n  llm:\n"
        if test (count $cli_args) -gt 0
            printf "    command:\n"
            for a in $cli_args
                printf "      - \"%s\"\n" (yaml_escape "$a")
            end
        end

        if test "$EFFECTIVE_ROUTER" = "true"
            printf "    volumes:\n      - \"%s:/etc/llama/presets.ini:ro\"\n" (yaml_escape "$ROUTER_PRESET_FILE")
            printf "    environment:\n"
            printf "      LLAMA_ARG_MODELS_PRESET: \"/etc/llama/presets.ini\"\n"
            printf "      LLAMA_ARG_MODELS_MAX: \"1\"\n"
            printf "      LLAMA_ARG_MODELS_MEMORY_MARGIN: \"%s\"\n" "$EFFECTIVE_FIT_TARGET"
            printf "      LLAMA_ARG_MODELS_AUTOLOAD: \"1\"\n"
        else
            set -l model_alias (model_display_name "$EFFECTIVE_MODEL")
            printf "    environment:\n"
            printf "      LLAMA_ARG_MODEL: \"/models/%s\"\n" (yaml_escape "$EFFECTIVE_MODEL")
            printf "      LLAMA_ARG_ALIAS: \"%s\"\n" (yaml_escape "$model_alias")
            printf "      LLAMA_ARG_CTX_SIZE: \"%s\"\n" "$EFFECTIVE_CTX_SIZE"

            if test -n "$EFFECTIVE_MMPROJ"
                set -l offload_num "1"
                if test "$EFFECTIVE_MMPROJ_OFFLOAD" = "off"
                    set offload_num "0"
                end
                printf "      LLAMA_ARG_MMPROJ: \"/models/vision_models/%s\"\n" (yaml_escape "$EFFECTIVE_MMPROJ")
                printf "      LLAMA_ARG_MMPROJ_OFFLOAD: \"%s\"\n" "$offload_num"
                if test "$EFFECTIVE_IMAGE_MAX_TOKENS" != "auto"
                    printf "      LLAMA_ARG_IMAGE_MAX_TOKENS: \"%s\"\n" "$EFFECTIVE_IMAGE_MAX_TOKENS"
                end
            else
                printf "      LLAMA_ARG_MMPROJ_AUTO: \"0\"\n"
            end

            if test "$EFFECTIVE_CPU_MOE" = "on"
                printf "      LLAMA_ARG_CPU_MOE: \"1\"\n"
            else if test "$EFFECTIVE_N_CPU_MOE" -gt 0
                printf "      LLAMA_ARG_N_CPU_MOE: \"%s\"\n" "$EFFECTIVE_N_CPU_MOE"
            end
            if test "$EFFECTIVE_MOE_CACHE_MIB" -gt 0
                printf "      LLAMA_ARG_MOE_CACHE_MIB: \"%s\"\n" "$EFFECTIVE_MOE_CACHE_MIB"
            end
            if test -n "$EFFECTIVE_OVERRIDE_TENSOR"
                printf "      LLAMA_ARG_OVERRIDE_TENSOR: \"%s\"\n" (yaml_escape "$EFFECTIVE_OVERRIDE_TENSOR")
            end
            if test "$EFFECTIVE_SPEC_TYPE" != "none" -a -n "$EFFECTIVE_SPEC_TYPE"
                printf "      LLAMA_ARG_SPEC_TYPE: \"%s\"\n" "$EFFECTIVE_SPEC_TYPE"
                if test -n "$EFFECTIVE_MTP"
                    printf "      LLAMA_ARG_SPEC_DRAFT_MODEL: \"/models/mtps/%s\"\n" (yaml_escape "$EFFECTIVE_MTP")
                    printf "      LLAMA_ARG_N_GPU_LAYERS_DRAFT: \"%s\"\n" "$EFFECTIVE_MTP_NGL"
                    printf "      LLAMA_ARG_SPEC_DRAFT_N_MAX: \"%s\"\n" "$EFFECTIVE_MTP_N_MAX"
                end
            end
        end

        if test "$EFFECTIVE_THINK" != "default"
            set -l tvals (think_mode_to_env "$EFFECTIVE_THINK")
            if test $status -eq 0
                printf "      LLAMA_ARG_REASONING: \"%s\"\n" "$tvals[1]"
                printf "      LLAMA_ARG_THINK_BUDGET: \"%s\"\n" "$tvals[2]"
                printf "      LLAMA_ARG_REASONING_EFFORT: \"%s\"\n" "$tvals[3]"
            end
        end

        if test "$EFFECTIVE_TEMP" != "auto"
            printf "      LLAMA_ARG_TEMPERATURE: \"%s\"\n" "$EFFECTIVE_TEMP"
        end
        if test "$EFFECTIVE_TOP_P" != "auto"
            printf "      LLAMA_ARG_TOP_P: \"%s\"\n" "$EFFECTIVE_TOP_P"
        end
        if test "$EFFECTIVE_TOP_K" != "auto"
            printf "      LLAMA_ARG_TOP_K: \"%s\"\n" "$EFFECTIVE_TOP_K"
        end
        if test "$EFFECTIVE_MIN_P" != "auto"
            printf "      LLAMA_ARG_MIN_P: \"%s\"\n" "$EFFECTIVE_MIN_P"
        end
        if test "$EFFECTIVE_REPEAT_PENALTY" != "auto"
            printf "      LLAMA_ARG_REPEAT_PENALTY: \"%s\"\n" "$EFFECTIVE_REPEAT_PENALTY"
        end
        if test "$EFFECTIVE_PRESENCE_PENALTY" != "auto"
            printf "      LLAMA_ARG_PRESENCE_PENALTY: \"%s\"\n" "$EFFECTIVE_PRESENCE_PENALTY"
        end
        if test "$EFFECTIVE_N_PREDICT" != "-1"
            printf "      LLAMA_ARG_N_PREDICT: \"%s\"\n" "$EFFECTIVE_N_PREDICT"
        end
        if test -n "$EFFECTIVE_CHAT_TEMPLATE"
            printf "      LLAMA_ARG_CHAT_TEMPLATE: \"%s\"\n" (yaml_escape "$EFFECTIVE_CHAT_TEMPLATE")
        end
        if test "$EFFECTIVE_HIP_GRAPHS" = "on"
            printf "      GGML_HIP_GRAPHS: \"1\"\n"
        else if test "$EFFECTIVE_HIP_GRAPHS" = "off"
            printf "      GGML_HIP_GRAPHS: \"0\"\n"
        end
        if test "$EFFECTIVE_HIPBLASLT" = "on"
            printf "      ROCBLAS_USE_HIPBLASLT: \"1\"\n"
        else if test "$EFFECTIVE_HIPBLASLT" = "off"
            printf "      ROCBLAS_USE_HIPBLASLT: \"0\"\n"
        end
        if test "$EFFECTIVE_HSA_SDMA" = "on"
            printf "      HSA_ENABLE_SDMA: \"1\"\n"
        else if test "$EFFECTIVE_HSA_SDMA" = "off"
            printf "      HSA_ENABLE_SDMA: \"0\"\n"
        end
        if test "$EFFECTIVE_VK_HOST_MEM" = "on"
            printf "      GGML_VK_PREFER_HOST_MEMORY: \"1\"\n"
        else if test "$EFFECTIVE_VK_HOST_MEM" = "off"
            printf "      GGML_VK_PREFER_HOST_MEMORY: \"0\"\n"
        end
        if test "$EFFECTIVE_VK_COOPMAT" = "off"
            printf "      GGML_VK_DISABLE_COOPMAT: \"1\"\n"
        else if test "$EFFECTIVE_VK_COOPMAT" = "on"
            printf "      GGML_VK_DISABLE_COOPMAT: \"0\"\n"
        end
    end > "$OVERRIDE_FILE"
    return 0
end

function cleanup_legacy_container_if_needed
    if not run_docker inspect "$CONTAINER_NAME" >/dev/null 2>&1
        if run_docker inspect "$LEGACY_CONTAINER_NAME" >/dev/null 2>&1
            echo "$CYAN$STARTLLM_BULLET$RESET "(t "Limpiando contenedor anterior '$LEGACY_CONTAINER_NAME' para migrar a '$CONTAINER_NAME'..." "Cleaning up legacy container '$LEGACY_CONTAINER_NAME' to migrate to '$CONTAINER_NAME'...")
            run_docker rm -f "$LEGACY_CONTAINER_NAME" >/dev/null 2>&1
        end
    end
end

function run_compose
    if test "$EFFECTIVE_ROUTER" = "true"
        generate_router_presets; or return 1
    end
    write_compose_override; or return 1

    set -l kv_uni "0"
    if test "$EFFECTIVE_PARALLEL" -gt 1
        set kv_uni "1"
    end
    set -l ctx_shift_num "0"
    if test "$EFFECTIVE_CONTEXT_SHIFT" = "on"
        set ctx_shift_num "1"
    end
    set -l jinja_num "1"
    if test "$EFFECTIVE_JINJA" = "off"
        set jinja_num "0"
    end
    set -l slots_num "1"
    if test "$EFFECTIVE_SLOTS" = "off"
        set slots_num "0"
    end
    set -l metrics_num "1"
    if test "$EFFECTIVE_METRICS" = "off"
        set metrics_num "0"
    end

    set -l cors_val (env_or_default CORS_ORIGINS "$DEFAULT_CORS_ORIGINS")
    set -l hsa_gfx_val (env_or_default HSA_OVERRIDE_GFX_VERSION "$DEFAULT_HSA_OVERRIDE_GFX_VERSION")

    set -l env_vars MODELS_DIR="$MODEL_DIR" NGRAM_CACHE_DIR="$NGRAM_CACHE_DIR" PORT="$EFFECTIVE_PORT" BACKEND="$EFFECTIVE_BACKEND" \
        BATCH_SIZE="$EFFECTIVE_BATCH" UBATCH_SIZE="$EFFECTIVE_UBATCH" \
        THREADS="$EFFECTIVE_THREADS" \
        N_PARALLEL="$EFFECTIVE_PARALLEL" KV_UNIFIED="$kv_uni" \
        CACHE_TYPE_K="$EFFECTIVE_KV_K" CACHE_TYPE_V="$EFFECTIVE_KV_V" \
        FLASH_ATTN="$EFFECTIVE_FLASH_ATTN" FIT="$EFFECTIVE_FIT" \
        FIT_TARGET="$EFFECTIVE_FIT_TARGET" FIT_CTX="$EFFECTIVE_FIT_CTX" \
        LOAD_MODE="$EFFECTIVE_LOAD_MODE" \
        CACHE_REUSE="$EFFECTIVE_CACHE_REUSE" CACHE_RAM="$EFFECTIVE_CACHE_RAM" \
        CONTEXT_SHIFT="$ctx_shift_num" JINJA="$jinja_num" ENDPOINT_SLOTS="$slots_num" ENDPOINT_METRICS="$metrics_num" \
        TIMEOUT="$EFFECTIVE_TIMEOUT" CORS_ORIGINS="$cors_val" \
        N_GPU_LAYERS="$EFFECTIVE_NGL" HSA_OVERRIDE_GFX_VERSION="$hsa_gfx_val"

    if test "$DOCKER_NEEDS_SUDO" = "true"
        sudo env $env_vars docker compose -f "$COMPOSE_FILE" -f "$OVERRIDE_FILE" $argv
    else
        env $env_vars docker compose -f "$COMPOSE_FILE" -f "$OVERRIDE_FILE" $argv
    end
    set -l rc $status
    if test $rc -eq 0
        save_last_state
    end
    return $rc
end

function format_active_params
    if test "$EFFECTIVE_ROUTER" = "true"
        echo (t "modo" "mode")": $BOLD router$RESET, backend: $BOLD$EFFECTIVE_BACKEND$RESET, ngl: $BOLD$EFFECTIVE_NGL$RESET, kv: $BOLD$EFFECTIVE_KV_K/$EFFECTIVE_KV_V$RESET, fa: $BOLD$EFFECTIVE_FLASH_ATTN$RESET, think: $BOLD$EFFECTIVE_THINK$RESET"
    else
        set -l vis_label (t "solo texto" "text only")
        if test -n "$EFFECTIVE_MMPROJ"
            set vis_label "$EFFECTIVE_MMPROJ (GPU:$EFFECTIVE_MMPROJ_OFFLOAD, img_max:$EFFECTIVE_IMAGE_MAX_TOKENS)"
        end
        set -l moe_label ""
        if test "$EFFECTIVE_CPU_MOE" = "on"
            set moe_label ", moe: $BOLD cpu-moe$RESET"
        else if test "$EFFECTIVE_N_CPU_MOE" -gt 0
            set moe_label ", moe: $BOLD n-cpu-moe=$EFFECTIVE_N_CPU_MOE$RESET"
        end
        if test "$EFFECTIVE_MOE_CACHE_MIB" -gt 0
            set moe_label "$moe_label (cache:$EFFECTIVE_MOE_CACHE_MIB MiB)"
        end
        set -l mtp_label ""
        if test -n "$EFFECTIVE_MTP"
            set mtp_label ", mtp: $BOLD$EFFECTIVE_MTP$RESET (ngld:$EFFECTIVE_MTP_NGL, n:$EFFECTIVE_MTP_N_MAX)"
        else if test "$EFFECTIVE_SPEC_TYPE" != "none" -a -n "$EFFECTIVE_SPEC_TYPE"
            set -l ng_extra ""
            if test "$EFFECTIVE_NGRAM_N" != "auto" -a -n "$EFFECTIVE_NGRAM_N"
                set ng_extra "$ng_extra n:$EFFECTIVE_NGRAM_N"
            end
            if test "$EFFECTIVE_NGRAM_M" != "auto" -a -n "$EFFECTIVE_NGRAM_M"
                set ng_extra "$ng_extra m:$EFFECTIVE_NGRAM_M"
            end
            if test -n "$EFFECTIVE_NGRAM_CACHE_STATIC"
                set ng_extra "$ng_extra lcs:$EFFECTIVE_NGRAM_CACHE_STATIC"
            end
            if test -n "$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
                set ng_extra "$ng_extra lcd:$EFFECTIVE_NGRAM_CACHE_DYNAMIC"
            end
            if test -n "$ng_extra"
                set mtp_label ", spec: $BOLD$EFFECTIVE_SPEC_TYPE$RESET ("(string trim -- "$ng_extra")")"
            else
                set mtp_label ", spec: $BOLD$EFFECTIVE_SPEC_TYPE$RESET"
            end
        end
        set -l idle_label ""
        if test "$EFFECTIVE_SLEEP_IDLE" != "-1"
            set idle_label ", idle: $BOLD$EFFECTIVE_SLEEP_IDLE"s"$RESET"
        end
        echo (t "modelo" "model")": $BOLD"(model_display_name "$EFFECTIVE_MODEL")"$RESET, "(t "visión" "vision")": $BOLD$vis_label$RESET$mtp_label, ctx: $BOLD$EFFECTIVE_CTX_SIZE$RESET, ngl: $BOLD$EFFECTIVE_NGL$RESET$moe_label, b/ub: $BOLD$EFFECTIVE_BATCH/$EFFECTIVE_UBATCH$RESET, kv: $BOLD$EFFECTIVE_KV_K/$EFFECTIVE_KV_V$RESET, fa: $BOLD$EFFECTIVE_FLASH_ATTN$RESET, t: $BOLD$EFFECTIVE_THREADS/$EFFECTIVE_THREADS_BATCH$RESET, np: $BOLD$EFFECTIVE_PARALLEL$RESET, think: $BOLD$EFFECTIVE_THINK$RESET$idle_label, backend: $BOLD$EFFECTIVE_BACKEND$RESET"
    end
end

function container_exists
    run_docker inspect "$CONTAINER_NAME" >/dev/null 2>&1
end

function container_running
    set running (run_docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null)
    test "$running" = "true"
end

function wait_for_health
    if not command -q curl
        return 0
    end

    set -l spin_frames "⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏"
    set -l load_msg ""
    if test "$EFFECTIVE_ROUTER" = "true"
        set load_msg (t "Levantando servidor Router en $EFFECTIVE_BACKEND..." "Starting Router server on $EFFECTIVE_BACKEND...")
    else
        set load_msg (t "Cargando "(model_display_name "$EFFECTIVE_MODEL")" en GPU ($EFFECTIVE_BACKEND)..." "Loading "(model_display_name "$EFFECTIVE_MODEL")" onto GPU ($EFFECTIVE_BACKEND)...")
    end

    if not isatty stdout
        echo "⏳ $load_msg"
    end

    for i in (seq 1 60)
        if isatty stdout
            set -l f_idx (math "(($i - 1) % 10) + 1")
            printf "\r  %s%s%s %s %s(%ds)%s" "$CYAN" "$spin_frames[$f_idx]" "$RESET" "$load_msg" "$MUTED" (math "($i - 1) * 2") "$RESET"
        end
        set running (run_docker_non_interactive inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null)
        if test $status -eq 0 -a "$running" != "true"
            if isatty stdout
                printf "\r\033[K"
            end
            echo "$RED$STARTLLM_BULLET "(t "El contenedor se frenó al arrancar. Últimos logs:" "Container stopped during startup. Recent logs:")"$RESET"
            run_docker logs --tail=40 "$CONTAINER_NAME"
            return 1
        end

        if curl -fsS "http://localhost:$EFFECTIVE_PORT/health" >/dev/null 2>&1
            if isatty stdout
                printf "\r\033[K"
            end
            echo "$GREEN$STARTLLM_BULLET "(t "¡Golazo al ángulo! Servidor arriba y listo." "Server is up and ready!")"$RESET"
            return 0
        end
        sleep 2
    end

    if isatty stdout
        printf "\r\033[K"
    end
    echo "$YELLOW$STARTLLM_BULLET "(t "El contenedor sigue corriendo pero todavía está cargando. Revisá con: llama-ctl logs" "Container is still loading. Check progress with: llama-ctl logs")"$RESET"
    return 0
end
