#!/usr/bin/env python3
"""Lightweight TOML state & profile reader/writer for llama-ctl (stdlib only)."""

import os
import sys
import tomllib

SCHEMA: list[tuple[str, list[tuple[str, str]]]] = [
    (
        "profile",
        [
            ("name", "PROFILE_NAME"),
            ("description", "PROFILE_DESC"),
            ("updated", "PROFILE_UPDATED"),
        ],
    ),
    (
        "model",
        [
            ("model_file", "LAST_MODEL_FILE"),
            ("mmproj_file", "LAST_MMPROJ_FILE"),
            ("mmproj_offload", "LAST_MMPROJ_OFFLOAD"),
            ("image_max_tokens", "LAST_IMAGE_MAX_TOKENS"),
            ("image_min_tokens", "LAST_IMAGE_MIN_TOKENS"),
            ("router_mode", "LAST_ROUTER_MODE"),
        ],
    ),
    (
        "speculative",
        [
            ("mtp_file", "LAST_MTP_FILE"),
            ("spec_type", "LAST_SPEC_TYPE"),
            ("mtp_ngl", "LAST_MTP_NGL"),
            ("mtp_n_max", "LAST_MTP_N_MAX"),
            ("mtp_n_min", "LAST_MTP_N_MIN"),
            ("mtp_p_min", "LAST_MTP_P_MIN"),
            ("ngram_n", "LAST_NGRAM_N"),
            ("ngram_m", "LAST_NGRAM_M"),
            ("ngram_min_hits", "LAST_NGRAM_MIN_HITS"),
            ("ngram_cache_static", "LAST_NGRAM_CACHE_STATIC"),
            ("ngram_cache_dynamic", "LAST_NGRAM_CACHE_DYNAMIC"),
        ],
    ),
    (
        "moe",
        [
            ("cpu_moe", "LAST_CPU_MOE"),
            ("n_cpu_moe", "LAST_N_CPU_MOE"),
            ("moe_cache_mib", "LAST_MOE_CACHE_MIB"),
            ("override_tensor", "LAST_OVERRIDE_TENSOR"),
        ],
    ),
    (
        "vram",
        [
            ("ctx_size", "LAST_CTX_SIZE"),
            ("ngl", "LAST_NGL"),
            ("kv_k", "LAST_KV_K"),
            ("kv_v", "LAST_KV_V"),
            ("flash_attn", "LAST_FLASH_ATTN"),
            ("swa_full", "LAST_SWA_FULL"),
            ("kv_offload", "LAST_KV_OFFLOAD"),
            ("fit", "LAST_FIT"),
            ("fit_target", "LAST_FIT_TARGET"),
            ("fit_ctx", "LAST_FIT_CTX"),
            ("load_mode", "LAST_LOAD_MODE"),
            ("repack", "LAST_REPACK"),
            ("rope_scaling", "LAST_ROPE_SCALING"),
        ],
    ),
    (
        "performance",
        [
            ("batch", "LAST_BATCH"),
            ("ubatch", "LAST_UBATCH"),
            ("threads", "LAST_THREADS"),
            ("threads_batch", "LAST_THREADS_BATCH"),
            ("poll", "LAST_POLL"),
            ("prio", "LAST_PRIO"),
            ("cpu_strict", "LAST_CPU_STRICT"),
            ("parallel", "LAST_PARALLEL"),
            ("cache_reuse", "LAST_CACHE_REUSE"),
            ("cache_ram", "LAST_CACHE_RAM"),
            ("context_shift", "LAST_CONTEXT_SHIFT"),
            ("slot_similarity", "LAST_SLOT_SIMILARITY"),
            ("backend_sampling", "LAST_BACKEND_SAMPLING"),
        ],
    ),
    (
        "generation",
        [
            ("think", "LAST_THINK"),
            ("reasoning_format", "LAST_REASONING_FORMAT"),
            ("temp", "LAST_TEMP"),
            ("top_p", "LAST_TOP_P"),
            ("top_k", "LAST_TOP_K"),
            ("min_p", "LAST_MIN_P"),
            ("repeat_penalty", "LAST_REPEAT_PENALTY"),
            ("presence_penalty", "LAST_PRESENCE_PENALTY"),
            ("frequency_penalty", "LAST_FREQUENCY_PENALTY"),
            ("dry_multiplier", "LAST_DRY_MULTIPLIER"),
            ("xtc_prob", "LAST_XTC_PROB"),
            ("dynatemp_range", "LAST_DYNATEMP_RANGE"),
            ("n_predict", "LAST_N_PREDICT"),
            ("jinja", "LAST_JINJA"),
            ("chat_template", "LAST_CHAT_TEMPLATE"),
        ],
    ),
    (
        "server",
        [
            ("backend", "LAST_BACKEND"),
            ("hip_graphs", "LAST_HIP_GRAPHS"),
            ("hipblaslt", "LAST_HIPBLASLT"),
            ("hsa_sdma", "LAST_HSA_SDMA"),
            ("vk_host_mem", "LAST_VK_HOST_MEM"),
            ("vk_coopmat", "LAST_VK_COOPMAT"),
            ("port", "LAST_PORT"),
            ("timeout", "LAST_TIMEOUT"),
            ("sleep_idle", "LAST_SLEEP_IDLE"),
            ("warmup", "LAST_WARMUP"),
            ("webui", "LAST_WEBUI"),
            ("metrics", "LAST_METRICS"),
            ("slots", "LAST_SLOTS"),
            ("extra_args", "LAST_EXTRA_ARGS"),
        ],
    ),
]


def toml_str(val: str) -> str:
    escaped = (
        str(val)
        .replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", " ")
        .replace("\r", "")
        .replace("\t", "\\t")
    )
    return f'"{escaped}"'


def val_to_str(val) -> str:
    if val is None:
        return ""
    if isinstance(val, bool):
        return "true" if val else "false"
    return str(val)


def load_flat(path: str) -> dict[str, str]:
    with open(path, "rb") as f:
        data = tomllib.load(f)
    if not isinstance(data, dict):
        return {}

    flat: dict[str, str] = {}
    for section, fields in SCHEMA:
        sec_tbl = data.get(section)
        if isinstance(sec_tbl, dict):
            for field, env_key in fields:
                if field in sec_tbl:
                    flat[env_key] = val_to_str(sec_tbl[field])
        # Also allow flat root-level keys for manual TOML files
        for field, env_key in fields:
            if env_key not in flat and env_key in data:
                flat[env_key] = val_to_str(data[env_key])
            elif env_key not in flat and field in data and not isinstance(data[field], dict):
                flat[env_key] = val_to_str(data[field])
    return flat


def write_toml(path: str, kv: dict[str, str]) -> None:
    lines: list[str] = []
    has_profile = any(k in kv for k in ("PROFILE_NAME", "PROFILE_DESC", "PROFILE_UPDATED"))
    for section, fields in SCHEMA:
        if section == "profile" and not has_profile:
            continue
        sec_lines: list[str] = [f"[{section}]"]
        for field, env_key in fields:
            val = kv.get(env_key, "")
            sec_lines.append(f"{field} = {toml_str(val)}")
        lines.append("\n".join(sec_lines))

    parent = os.path.dirname(os.path.abspath(path))
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n\n".join(lines) + "\n")


def cmd_read(path: str) -> int:
    if not os.path.isfile(path):
        return 0
    flat = load_flat(path)
    for _, fields in SCHEMA:
        for _, env_key in fields:
            if env_key in flat:
                print(f"{env_key}={flat[env_key]}")
    return 0


def cmd_get(path: str, key: str) -> int:
    if not os.path.isfile(path):
        return 1
    flat = load_flat(path)
    if key in flat:
        print(flat[key])
        return 0
    return 1


def cmd_write(path: str) -> int:
    kv: dict[str, str] = {}
    for raw in sys.stdin:
        line = raw.rstrip("\r\n")
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        kv[k.strip()] = v
    write_toml(path, kv)
    return 0


def cmd_clone(args: list[str]) -> int:
    if len(args) < 4:
        return 1
    src, dst, dst_name, updated = args[0], args[1], args[2], args[3]
    custom_desc = None
    if len(args) >= 6 and args[4] == "--desc":
        custom_desc = args[5]
    kv = load_flat(src)
    kv["PROFILE_NAME"] = dst_name
    kv["PROFILE_UPDATED"] = updated
    if custom_desc is not None:
        kv["PROFILE_DESC"] = custom_desc
    elif "PROFILE_DESC" not in kv:
        kv["PROFILE_DESC"] = ""
    write_toml(dst, kv)
    return 0


def main() -> int:
    if len(sys.argv) < 3:
        return 1
    mode = sys.argv[1]
    try:
        if mode == "--read":
            return cmd_read(sys.argv[2])
        if mode == "--get" and len(sys.argv) >= 4:
            return cmd_get(sys.argv[2], sys.argv[3])
        if mode == "--write":
            return cmd_write(sys.argv[2])
        if mode == "--clone":
            return cmd_clone(sys.argv[2:])
        return 1
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
