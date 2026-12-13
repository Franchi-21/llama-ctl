function think_mode_to_env --argument-names mode
    switch $mode
        case default auto ''
            echo ""
            echo ""
            echo ""
        case off none false 0 no
            echo "off"
            echo "0"
            echo "default"
        case low 1
            echo "on"
            echo "1024"
            echo "low"
        case medium med 2
            echo "on"
            echo "2048"
            echo "medium"
        case high max 3 yes
            echo "on"
            echo "-1"
            echo "high"
        case '*'
            return 1
    end
end

function parse_pos_int --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if string match -qr '^[0-9]+$' -- "$cleaned"
        set cleaned (string replace -r '^0+' '' -- "$cleaned")
        if test -z "$cleaned"; or test "$cleaned" -le 0
            return 1
        end
        echo "$cleaned"
        return 0
    end
    return 1
end

function parse_nonneg_int --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if string match -qr '^[0-9]+$' -- "$cleaned"
        set cleaned (string replace -r '^0+' '' -- "$cleaned")
        if test -z "$cleaned"
            set cleaned "0"
        end
        echo "$cleaned"
        return 0
    end
    return 1
end

function parse_on_off --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch $cleaned
        case on true 1 yes si s
            echo "on"
            return 0
        case off false 0 no none
            echo "off"
            return 0
        case '*'
            return 1
    end
end

function parse_on_off_auto --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch $cleaned
        case on true 1 yes
            echo "on"
            return 0
        case off false 0 no
            echo "off"
            return 0
        case auto default ''
            echo "auto"
            return 0
        case '*'
            return 1
    end
end

function parse_auto_float --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "auto" -o "$cleaned" = "default" -o "$cleaned" = "none"
        echo "auto"
        return 0
    end
    if string match -qr '^-?[0-9]+(\.[0-9]+)?$' -- "$cleaned"
        echo "$cleaned"
        return 0
    end
    return 1
end

function parse_auto_nonneg_int --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "auto" -o "$cleaned" = "default" -o "$cleaned" = "none"
        echo "auto"
        return 0
    end
    parse_nonneg_int "$cleaned"
    return $status
end

function parse_auto_pos_int --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "auto" -o "$cleaned" = "default" -o "$cleaned" = "none"
        echo "auto"
        return 0
    end
    parse_pos_int "$cleaned"
    return $status
end

function parse_ngram_cache_file --argument-names raw
    set -l cleaned (string trim -- "$raw")
    set -l low (string lower -- "$cleaned")
    if test -z "$cleaned" -o "$low" = "none" -o "$low" = "off" -o "$low" = "clear" -o "$low" = "false"
        echo ""
        return 0
    end
    if test "$low" = "auto" -o "$low" = "model"
        echo "auto"
        return 0
    end
    set cleaned (string replace -r '^/ngram-cache/' '' -- "$cleaned")
    set cleaned (string replace -r '^.*/' '' -- "$cleaned")
    if test -z "$cleaned"; or string match -q '*..*' -- "$cleaned"
        return 1
    end
    echo "$cleaned"
    return 0
end

function parse_ctx_value --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if string match -qr '^[0-9]+$' -- "$cleaned"
        parse_pos_int "$cleaned"
        return $status
    end
    if string match -qr '^[0-9]+k$' -- "$cleaned"
        set -l num (string replace -r 'k$' '' -- "$cleaned")
        set num (string replace -r '^0+' '' -- "$num")
        if test -z "$num"; or test "$num" -le 0
            return 1
        end
        math "$num * 1024"
        return 0
    end
    return 1
end

function parse_ngl_value --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "all"
        echo "99"
        return 0
    end
    parse_nonneg_int "$cleaned"
    return $status
end

function parse_think_value --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch $cleaned
        case '' default auto
            echo "default"
            return 0
        case off none false 0 no
            echo "off"
            return 0
        case low 1
            echo "low"
            return 0
        case medium med 2
            echo "medium"
            return 0
        case high max 3 yes
            echo "high"
            return 0
        case '*'
            return 1
    end
end

function parse_backend_value --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch $cleaned
        case rocm hip
            echo "rocm"
            return 0
        case vulkan vk
            echo "vulkan"
            return 0
        case '*'
            return 1
    end
end

function parse_kv_type --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch $cleaned
        case f32 f16 bf16 f8_e4m3 q8_0 q4_0 q4_1 iq4_nl q5_0 q5_1
            echo "$cleaned"
            return 0
        case '*'
            return 1
    end
end

function parse_kv_pair --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    set -l parts (string split -m 1 '/' -- "$cleaned")
    if test (count $parts) -eq 1
        set -l t (parse_kv_type "$parts[1]"); or return 1
        echo "$t/$t"
        return 0
    else if test (count $parts) -eq 2
        set -l tk (parse_kv_type "$parts[1]"); or return 1
        set -l tv (parse_kv_type "$parts[2]"); or return 1
        echo "$tk/$tv"
        return 0
    end
    return 1
end

function parse_batch_pair --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    set -l parts (string split -m 1 '/' -- "$cleaned")
    if test (count $parts) -eq 1
        set -l b (parse_pos_int "$parts[1]"); or return 1
        set -l ub 512
        if test "$b" -lt "$ub"
            set ub "$b"
        end
        echo "$b/$ub"
        return 0
    else if test (count $parts) -eq 2
        set -l b (parse_pos_int "$parts[1]"); or return 1
        set -l ub (parse_pos_int "$parts[2]"); or return 1
        if test "$ub" -gt "$b"
            set b "$ub"
        end
        echo "$b/$ub"
        return 0
    end
    return 1
end

function parse_threads_pair --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    set -l parts (string split -m 1 '/' -- "$cleaned")
    if test (count $parts) -eq 1
        set -l t (parse_pos_int "$parts[1]"); or return 1
        echo "$t/$t"
        return 0
    else if test (count $parts) -eq 2
        set -l t (parse_pos_int "$parts[1]"); or return 1
        set -l tb (parse_pos_int "$parts[2]"); or return 1
        echo "$t/$tb"
        return 0
    end
    return 1
end

function parse_load_mode --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch $cleaned
        case auto none mmap mlock 'mmap+mlock' dio
            echo "$cleaned"
            return 0
        case no-mmap nommap
            echo "none"
            return 0
        case '*'
            return 1
    end
end

function parse_spec_type --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch $cleaned
        case none off false ''
            echo "none"
            return 0
        case draft-mtp draft-simple draft-eagle3 draft-dflash draft-dspark draft-dflash2 draft-lilicorr ngram-simple ngram-map-k ngram-map-k4v ngram-mod ngram-cache
            echo "$cleaned"
            return 0
        case mtp
            echo "draft-mtp"
            return 0
        case '*'
            return 1
    end
end

function parse_cache_ram --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "-1" -o "$cleaned" = "unlimited" -o "$cleaned" = "inf"
        echo "-1"
        return 0
    end
    if test "$cleaned" = "off" -o "$cleaned" = "none"
        echo "0"
        return 0
    end
    parse_nonneg_int "$cleaned"
    return $status
end

function parse_n_predict --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "-1" -o "$cleaned" = "inf" -o "$cleaned" = "unlimited" -o "$cleaned" = "auto" -o "$cleaned" = "default"
        echo "-1"
        return 0
    end
    parse_pos_int "$cleaned"
    return $status
end

function parse_sleep_idle --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "-1" -o "$cleaned" = "off" -o "$cleaned" = "none" -o "$cleaned" = "disable"
        echo "-1"
        return 0
    end
    if string match -qr '^[0-9]+m$' -- "$cleaned"
        set -l mins (string replace -r 'm$' '' -- "$cleaned")
        math "$mins * 60"
        return 0
    end
    if string match -qr '^[0-9]+h$' -- "$cleaned"
        set -l hrs (string replace -r 'h$' '' -- "$cleaned")
        math "$hrs * 3600"
        return 0
    end
    parse_nonneg_int "$cleaned"
    return $status
end

function parse_image_tokens_value --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "auto" -o "$cleaned" = "default"
        echo "auto"
        return 0
    end
    parse_pos_int "$cleaned"
    return $status
end

function parse_moe_mode --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch "$cleaned"
        case off none false no 0
            echo "off"
            return 0
        case cpu-moe all on true yes
            echo "cpu-moe"
            return 0
    end
    set -l num (string replace -r '^n:' '' -- "$cleaned")
    if string match -qr '^[0-9]+$' -- "$num"
        if test "$num" -eq 0
            echo "off"
        else
            echo "n:$num"
        end
        return 0
    end
    return 1
end

function parse_sampling_preset --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch "$cleaned"
        case auto default coding balanced creative qwen-thinking
            echo "$cleaned"
            return 0
        case '*'
            return 1
    end
end

function parse_poll_value --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    if test "$cleaned" = "auto" -o "$cleaned" = "default"
        echo "auto"
        return 0
    end
    set -l n (parse_nonneg_int "$cleaned"); or return 1
    if test "$n" -le 100
        echo "$n"
        return 0
    end
    return 1
end

function parse_rope_scaling --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch "$cleaned"
        case auto default ''
            echo "auto"
            return 0
        case none linear yarn
            echo "$cleaned"
            return 0
        case '*'
            return 1
    end
end

function parse_reasoning_format --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch "$cleaned"
        case auto default ''
            echo "auto"
            return 0
        case deepseek deepseek-legacy none
            echo "$cleaned"
            return 0
        case '*'
            return 1
    end
end

function parse_prio_value --argument-names raw
    set -l cleaned (string trim -- "$raw" | string lower)
    switch "$cleaned"
        case auto default
            echo "auto"
            return 0
        case low -1
            echo "-1"
            return 0
        case normal 0
            echo "0"
            return 0
        case medium med 1
            echo "1"
            return 0
        case high 2
            echo "2"
            return 0
        case realtime rt 3
            echo "3"
            return 0
        case '*'
            return 1
    end
end

function parse_value_by_kind --argument-names kind raw
    switch $kind
        case ctx fit_ctx
            parse_ctx_value "$raw"
        case ngl mtp_ngl
            parse_ngl_value "$raw"
        case moe_mode
            parse_moe_mode "$raw"
        case sampling_preset
            parse_sampling_preset "$raw"
        case spec_type
            parse_spec_type "$raw"
        case mtp_n_max
            parse_pos_int "$raw"
        case mtp_n_min
            parse_auto_nonneg_int "$raw"
        case mtp_p_min
            parse_auto_float "$raw"
        case ngram_n ngram_m ngram_min_hits
            parse_auto_pos_int "$raw"
        case ngram_cache_static ngram_cache_dynamic
            parse_ngram_cache_file "$raw"
        case think
            parse_think_value "$raw"
        case reasoning_format
            parse_reasoning_format "$raw"
        case rope_scaling
            parse_rope_scaling "$raw"
        case backend
            parse_backend_value "$raw"
        case cpu_moe fit context_shift jinja metrics slots kv_offload cpu_strict warmup repack webui
            parse_on_off "$raw"
        case flash_attn swa_full backend_sampling hip_graphs hipblaslt hsa_sdma vk_host_mem vk_coopmat
            parse_on_off_auto "$raw"
        case poll
            parse_poll_value "$raw"
        case prio
            parse_prio_value "$raw"
        case n_cpu_moe moe_cache_mib cache_reuse fit_target
            parse_nonneg_int "$raw"
        case load_mode
            parse_load_mode "$raw"
        case cache_ram
            parse_cache_ram "$raw"
        case slot_similarity temp top_p min_p repeat_penalty presence_penalty frequency_penalty dry_multiplier xtc_prob dynatemp_range
            parse_auto_float "$raw"
        case top_k
            parse_auto_nonneg_int "$raw"
        case n_predict
            parse_n_predict "$raw"
        case sleep_idle
            parse_sleep_idle "$raw"
        case batch ubatch threads threads_batch parallel timeout
            parse_pos_int "$raw"
        case batch_pair
            parse_batch_pair "$raw"
        case kv_k kv_v
            parse_kv_type "$raw"
        case kv_pair
            parse_kv_pair "$raw"
        case threads_pair
            parse_threads_pair "$raw"
        case image_tokens image_min_tokens
            parse_image_tokens_value "$raw"
        case port
            set -l p (parse_pos_int "$raw"); or return 1
            if test "$p" -le 65535
                echo "$p"
                return 0
            end
            return 1
        case override_tensor chat_template extra_args
            set -l c (string trim -- "$raw")
            if test "$c" = "none" -o "$c" = "off" -o "$c" = "clear" -o "$c" = "auto"
                echo ""
                return 0
            end
            echo "$c"
            return 0
        case '*'
            return 1
    end
end
