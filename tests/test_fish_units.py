#!/usr/bin/env python3
"""Unit tests for llama-ctl Fish libraries (i18n, parsers, models, theme, profiles, docker)."""

from __future__ import annotations

import os
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


def write_synthetic_gguf(path: Path, block_count: int, expert_count: int, expert_used: int) -> None:
    """Create a minimal valid GGUF v3 header containing MoE metadata keys."""
    def pack_str(s: str) -> bytes:
        b = s.encode("utf-8")
        return struct.pack("<Q", len(b)) + b

    kvs = [
        ("qwen3moe.block_count", 4, struct.pack("<I", block_count)),
        ("qwen3moe.expert_count", 4, struct.pack("<I", expert_count)),
        ("qwen3moe.expert_used_count", 4, struct.pack("<I", expert_used)),
    ]
    with path.open("wb") as f:
        f.write(b"GGUF")
        f.write(struct.pack("<IQQ", 3, 0, len(kvs)))
        for k, vt, val_bytes in kvs:
            f.write(pack_str(k))
            f.write(struct.pack("<I", vt))
            f.write(val_bytes)


class FishTestBase(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp_dir = Path(self._tmp.name)
        self.fake_home = self.tmp_dir / "home"
        self.models_dir = self.fake_home / ".llama" / "models"
        (self.models_dir / "vision_models").mkdir(parents=True)
        (self.models_dir / "mtps").mkdir(parents=True)
        (self.fake_home / ".llama" / "profiles").mkdir(parents=True)
        (self.fake_home / ".llama" / "themes").mkdir(parents=True)
        (self.fake_home / ".llama" / "ngram-cache").mkdir(parents=True)
        self.work_dir = self.tmp_dir / "work"
        self.work_dir.mkdir()

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def run_fish(
        self,
        body: str,
        extra_env: dict[str, str] | None = None,
        stdin_text: str | None = None,
    ) -> subprocess.CompletedProcess[str]:
        preamble = f"""
set -g SCRIPT_DIR "{REPO_ROOT}"
source "$SCRIPT_DIR/lib/config.fish"
set -g STATE_FILE "{self.work_dir}/.last_state.toml"
set -g OVERRIDE_FILE "{self.work_dir}/docker-compose.override.yml"
set -g ROUTER_PRESET_FILE "{self.work_dir}/router-presets.ini"
source "$SCRIPT_DIR/lib/i18n.fish"
source "$SCRIPT_DIR/lib/theme.fish"
source "$SCRIPT_DIR/lib/parsers.fish"
source "$SCRIPT_DIR/lib/models.fish"
source "$SCRIPT_DIR/lib/docker.fish"
source "$SCRIPT_DIR/lib/profiles.fish"
source "$SCRIPT_DIR/lib/ui.fish"
"""
        env = os.environ.copy()
        env["HOME"] = str(self.fake_home)
        env["LLAMA_DIR"] = str(self.fake_home / ".llama")
        env["MODELS_DIR"] = str(self.models_dir)
        env["STARTLLM_LANG"] = "en"
        env["GPU_VRAM_GB"] = "12.0"
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            ["fish", "-c", preamble + "\n" + body],
            input=stdin_text,
            capture_output=True,
            text=True,
            env=env,
        )


class TestI18nFish(FishTestBase):
    def test_normalize_and_translate_and_save(self) -> None:
        res = self.run_fish(
            """
echo "N1="(normalize_lang "English")
echo "N2="(normalize_lang "español")
normalize_lang "fr" >/dev/null 2>&1; echo "BAD=$status"
save_startllm_lang es
echo "T_ES="(t "Hola" "Hello")
echo "D_ES="(lang_display_name "$STARTLLM_LANG")
save_startllm_lang en
echo "T_EN="(t "Hola" "Hello")
echo "D_EN="(lang_display_name "$STARTLLM_LANG")
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        lines = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(lines["N1"], "en")
        self.assertEqual(lines["N2"], "es")
        self.assertEqual(lines["BAD"], "1")
        self.assertEqual(lines["T_ES"], "Hola")
        self.assertEqual(lines["D_ES"], "Español (es)")
        self.assertEqual(lines["T_EN"], "Hello")
        self.assertEqual(lines["D_EN"], "English (en)")
        self.assertEqual((self.fake_home / ".llama" / "llama-ctl.lang").read_text().strip(), "en")


class TestParsersFish(FishTestBase):
    def test_valid_parsers(self) -> None:
        res = self.run_fish(
            """
echo "ctx_k="(parse_ctx_value "32k")
echo "ctx_n="(parse_ctx_value "008192")
echo "ngl_all="(parse_ngl_value "all")
echo "ngl_0="(parse_ngl_value "0")
echo "think="(parse_think_value "med")
echo "bk1="(parse_backend_value "hip")
echo "bk2="(parse_backend_value "vk")
echo "kv1="(parse_kv_pair "q8_0")
echo "kv2="(parse_kv_pair "q8_0/q4_0")
echo "batch1="(parse_batch_pair "1024")
echo "batch2="(parse_batch_pair "256/512")
echo "threads1="(parse_threads_pair "8")
echo "threads2="(parse_threads_pair "6/12")
echo "lm="(parse_load_mode "no-mmap")
echo "spec="(parse_spec_type "mtp")
echo "cram_inf="(parse_cache_ram "unlimited")
echo "cram_off="(parse_cache_ram "off")
echo "npred="(parse_n_predict "inf")
echo "idle_m="(parse_sleep_idle "5m")
echo "idle_h="(parse_sleep_idle "2h")
echo "idle_off="(parse_sleep_idle "off")
echo "moe1="(parse_moe_mode "all")
echo "moe2="(parse_moe_mode "n:16")
echo "moe0="(parse_moe_mode "0")
echo "poll="(parse_poll_value "50")
echo "prio="(parse_prio_value "high")
echo "rope="(parse_rope_scaling "yarn")
echo "rfmt="(parse_reasoning_format "deepseek")
echo "ngram_c="(parse_ngram_cache_file "/ngram-cache/foo.bin")
echo "port="(parse_value_by_kind port "8081")
echo "clear_extra="(parse_value_by_kind extra_args "clear")
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["ctx_k"], "32768")
        self.assertEqual(out["ctx_n"], "8192")
        self.assertEqual(out["ngl_all"], "99")
        self.assertEqual(out["ngl_0"], "0")
        self.assertEqual(out["think"], "medium")
        self.assertEqual(out["bk1"], "rocm")
        self.assertEqual(out["bk2"], "vulkan")
        self.assertEqual(out["kv1"], "q8_0/q8_0")
        self.assertEqual(out["kv2"], "q8_0/q4_0")
        self.assertEqual(out["batch1"], "1024/512")
        self.assertEqual(out["batch2"], "512/512")
        self.assertEqual(out["threads1"], "8/8")
        self.assertEqual(out["threads2"], "6/12")
        self.assertEqual(out["lm"], "none")
        self.assertEqual(out["spec"], "draft-mtp")
        self.assertEqual(out["cram_inf"], "-1")
        self.assertEqual(out["cram_off"], "0")
        self.assertEqual(out["npred"], "-1")
        self.assertEqual(out["idle_m"], "300")
        self.assertEqual(out["idle_h"], "7200")
        self.assertEqual(out["idle_off"], "-1")
        self.assertEqual(out["moe1"], "cpu-moe")
        self.assertEqual(out["moe2"], "n:16")
        self.assertEqual(out["moe0"], "off")
        self.assertEqual(out["poll"], "50")
        self.assertEqual(out["prio"], "2")
        self.assertEqual(out["rope"], "yarn")
        self.assertEqual(out["rfmt"], "deepseek")
        self.assertEqual(out["ngram_c"], "foo.bin")
        self.assertEqual(out["port"], "8081")
        self.assertEqual(out["clear_extra"], "")

    def test_invalid_parser_inputs_rejected(self) -> None:
        res = self.run_fish(
            """
set -l bads 0
parse_ctx_value "0k" >/dev/null 2>&1; and set bads (math $bads + 1)
parse_pos_int "0" >/dev/null 2>&1; and set bads (math $bads + 1)
parse_backend_value "cuda" >/dev/null 2>&1; and set bads (math $bads + 1)
parse_kv_type "q99" >/dev/null 2>&1; and set bads (math $bads + 1)
parse_poll_value "101" >/dev/null 2>&1; and set bads (math $bads + 1)
parse_value_by_kind port "70000" >/dev/null 2>&1; and set bads (math $bads + 1)
parse_ngram_cache_file "bad..name.bin" >/dev/null 2>&1; and set bads (math $bads + 1)
parse_think_value "ultra" >/dev/null 2>&1; and set bads (math $bads + 1)
echo "UNEXPECTED_PASSES=$bads"
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("UNEXPECTED_PASSES=0", res.stdout)


class TestModelsFish(FishTestBase):
    def test_split_gguf_moe_and_resolution(self) -> None:
        # Single model + synthetic GGUF MoE header
        moe_file = self.models_dir / "Qwen3-30B-A3B-Q4_K_M.gguf"
        write_synthetic_gguf(moe_file, block_count=48, expert_count=128, expert_used=8)

        # Complete 2-part split model in subfolder
        sub = self.models_dir / "Gemma4"
        sub.mkdir()
        (sub / "gemma-4-12b-00001-of-00002.gguf").write_bytes(b"0" * 1024)
        (sub / "gemma-4-12b-00002-of-00002.gguf").write_bytes(b"0" * 1024)

        # Incomplete 2-part split model
        (self.models_dir / "broken-00001-of-00002.gguf").write_bytes(b"0" * 512)

        # Vision + MTP
        (self.models_dir / "vision_models" / "mmproj-gemma-4-12b-f16.gguf").write_bytes(b"0" * 256)
        (self.models_dir / "mtps" / "mtp-qwen3-30b-a3b.gguf").write_bytes(b"0" * 256)

        res = self.run_fish(
            """
echo "MODELS="(string join ',' -- (list_base_models))
echo "VISIONS="(string join ',' -- (list_vision_models))
echo "MTPS="(string join ',' -- (list_mtp_models))
echo "DISP="(model_display_name "Gemma4/gemma-4-12b-00001-of-00002.gguf")
echo "RES_PART2="(resolve_model_input "Gemma4/gemma-4-12b-00002-of-00002.gguf")
echo "RES_DIR="(resolve_model_input "Gemma4")
validate_model_files "Gemma4/gemma-4-12b-00001-of-00002.gguf"; echo "VAL_OK=$status"
validate_model_files "broken-00001-of-00002.gguf" 2>/dev/null; echo "VAL_BROKEN=$status"
is_moe_model "Qwen3-30B-A3B-Q4_K_M.gguf"; echo "MOE_YES=$status"
is_moe_model "gemma-4-12b.gguf"; echo "MOE_NO=$status"
echo "GGUF_META="(get_gguf_moe_info "Qwen3-30B-A3B-Q4_K_M.gguf")
echo "MM_SCORE="(match_mmproj_score "gemma-4-12b.gguf" "mmproj-gemma-4-12b-f16.gguf")
echo "MTP_SCORE="(match_mtp_score "Qwen3-30B-A3B-Q4_K_M.gguf" "mtp-qwen3-30b-a3b.gguf")
echo "MTP_RES="(resolve_mtp_input "qwen3-30b")
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertIn("Qwen3-30B-A3B-Q4_K_M.gguf", out["MODELS"])
        self.assertIn("Gemma4/gemma-4-12b-00001-of-00002.gguf", out["MODELS"])
        self.assertNotIn("00002-of-00002", out["MODELS"])
        self.assertEqual(out["VISIONS"], "mmproj-gemma-4-12b-f16.gguf")
        self.assertEqual(out["MTPS"], "mtp-qwen3-30b-a3b.gguf")
        self.assertEqual(out["DISP"], "gemma-4-12b")
        self.assertEqual(out["RES_PART2"], "Gemma4/gemma-4-12b-00001-of-00002.gguf")
        self.assertEqual(out["RES_DIR"], "Gemma4/gemma-4-12b-00001-of-00002.gguf")
        self.assertEqual(out["VAL_OK"], "0")
        self.assertEqual(out["VAL_BROKEN"], "1")
        self.assertEqual(out["MOE_YES"], "0")
        self.assertEqual(out["MOE_NO"], "1")
        self.assertEqual(out["GGUF_META"], "48 128 8")
        self.assertEqual(out["MM_SCORE"], "30")
        self.assertEqual(out["MTP_SCORE"], "40")
        self.assertEqual(out["MTP_RES"], "mtp-qwen3-30b-a3b.gguf")


class TestThemeAndProfilesFish(FishTestBase):
    def test_theme_resolution_and_save(self) -> None:
        user_theme = self.fake_home / ".llama" / "themes" / "custom.toml"
        user_theme.write_text('name = "custom"\n[style]\nbullet = "*"\n', encoding="utf-8")
        res = self.run_fish(
            """
echo "ALIAS="(basename (resolve_theme_file "none"))
echo "USER="(basename (resolve_theme_file "custom"))
save_startllm_theme "dracula"
echo "ACTIVE=$STARTLLM_THEME"
echo "BULLET=$STARTLLM_BULLET"
resolve_theme_file "nonexistent-theme-xyz" >/dev/null 2>&1; echo "BAD=$status"
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["ALIAS"], "terminal.toml")
        self.assertEqual(out["USER"], "custom.toml")
        self.assertEqual(out["ACTIVE"], "dracula")
        self.assertEqual(out["BULLET"], "◆")
        self.assertEqual(out["BAD"], "1")

    def test_profile_lifecycle_and_sequential_copy(self) -> None:
        res = self.run_fish(
            """
validate_profile_name "good_name-1.0" >/dev/null; echo "V_OK=$status"
validate_profile_name "../escape" >/dev/null; echo "V_TRAV=$status"
validate_profile_name "bad name" >/dev/null; echo "V_SPACE=$status"

set -g EFFECTIVE_MODEL "Qwen3.5-4B-Q6_K.gguf"
set -g EFFECTIVE_CTX_SIZE "65536"
set -g EFFECTIVE_BACKEND "vulkan"
set -g EFFECTIVE_PORT "8085"
set -g EFFECTIVE_NGL "99"
set -g EFFECTIVE_THINK "medium"
save_named_profile "coding" "Daily coding profile" >/dev/null
echo "SAVE=$status"
copy_profile_sequence "coding" "2" "" >/dev/null
echo "COPY2=$status"
echo "LIST="(string join ',' -- (list_profile_names))
echo "NEXT="(next_sequential_profile_name "coding")

apply_profile_to_requested "coding-2" true
echo "REQ_CTX=$REQUESTED_CTX"
echo "REQ_BK=$REQUESTED_BACKEND"
echo "REQ_PORT=$REQUESTED_PORT"
echo "REQ_THINK=$REQUESTED_THINK"
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["V_OK"], "0")
        self.assertEqual(out["V_TRAV"], "1")
        self.assertEqual(out["V_SPACE"], "1")
        self.assertEqual(out["SAVE"], "0")
        self.assertEqual(out["COPY2"], "0")
        self.assertEqual(sorted(out["LIST"].split(",")), ["coding", "coding-1", "coding-2"])
        self.assertEqual(out["NEXT"], "coding-3")
        self.assertEqual(out["REQ_CTX"], "65536")
        self.assertEqual(out["REQ_BK"], "vulkan")
        self.assertEqual(out["REQ_PORT"], "8085")
        self.assertEqual(out["REQ_THINK"], "medium")

    def test_profile_clone_prompt_sentinel_non_tty_uses_suggested(self) -> None:
        res = self.run_fish(
            """
set -g EFFECTIVE_MODEL "Qwen3.5-4B-Q6_K.gguf"
set -g EFFECTIVE_CTX_SIZE "65536"
set -g EFFECTIVE_BACKEND "vulkan"
set -g EFFECTIVE_PORT "8085"
set -g EFFECTIVE_NGL "99"
set -g EFFECTIVE_THINK "medium"
save_named_profile "coding" "Daily coding profile" >/dev/null
copy_profile_sequence "coding" "__PROMPT__" ""
echo "RC=$status"
echo "LIST="(string join ',' -- (list_profile_names))
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["RC"], "0")
        self.assertEqual(sorted(out["LIST"].split(",")), ["coding", "coding-1"])


    def test_sequential_naming_padding_and_collisions(self) -> None:
        pdir = self.fake_home / ".llama" / "profiles"
        for n in ("exp-09", "exp-99", "model_01", "coding", "coding-1", "coding-3", "gap-1", "gap-3"):
            (pdir / f"{n}.toml").write_text("x = 1\n", encoding="utf-8")
        res = self.run_fish(
            """
echo "PAD9="(next_sequential_profile_name "exp-09")
echo "PAD99="(next_sequential_profile_name "exp-99")
echo "UNDER="(next_sequential_profile_name "model_01")
echo "FROM1="(next_sequential_profile_name "coding-1")
echo "GAP="(next_sequential_profile_name "gap-1")
echo "BASE="(next_sequential_profile_name "coding")
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["PAD9"], "exp-10")
        self.assertEqual(out["PAD99"], "exp-100")
        self.assertEqual(out["UNDER"], "model_02")
        self.assertEqual(out["FROM1"], "coding-2")
        self.assertEqual(out["GAP"], "gap-2")
        self.assertEqual(out["BASE"], "coding-2")

    def test_copy_edge_cases_and_validation(self) -> None:
        res = self.run_fish(
            """
set -g EFFECTIVE_MODEL "Qwen3.5-4B-Q6_K.gguf"
set -g EFFECTIVE_CTX_SIZE "65536"
set -g EFFECTIVE_BACKEND "vulkan"
set -g EFFECTIVE_PORT "8085"
set -g EFFECTIVE_NGL "99"
set -g EFFECTIVE_THINK "medium"
save_named_profile "coding" "Daily coding profile" >/dev/null

copy_profile_sequence "coding" "0" "" >/dev/null 2>&1; echo "ZERO=$status"
copy_profile_sequence "coding" "51" "" >/dev/null 2>&1; echo "BIG=$status"
copy_profile_sequence "coding" "bad name" "" >/dev/null 2>&1; echo "BADNAME=$status"
copy_profile_sequence "nope" "1" "" >/dev/null 2>&1; echo "MISSING=$status"

# Existing destination falls back to sequential name when non-interactive
save_named_profile "other" "Other profile" >/dev/null
copy_profile_sequence "coding" "other" "" >/dev/null
echo "EXISTING_RC=$status"
echo "OTHER_DESC="(read_profile_meta (profile_file_path "other") "PROFILE_DESC")

# Custom description override via HAS_PROFILE_DESC
set -g HAS_PROFILE_DESC true
copy_profile_sequence "coding" "custom-desc" "My custom clone" >/dev/null
set -g HAS_PROFILE_DESC false
echo "CUSTOM_DESC="(read_profile_meta (profile_file_path "custom-desc") "PROFILE_DESC")
echo "LIST="(string join ',' -- (list_profile_names))
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["ZERO"], "1")
        self.assertEqual(out["BIG"], "1")
        self.assertEqual(out["BADNAME"], "1")
        self.assertEqual(out["MISSING"], "1")
        self.assertEqual(out["EXISTING_RC"], "0")
        self.assertEqual(out["OTHER_DESC"], "Other profile")
        self.assertEqual(out["CUSTOM_DESC"], "My custom clone")
        names = sorted(out["LIST"].split(","))
        self.assertEqual(names, ["coding", "custom-desc", "other", "other-1"])

    def test_apply_profile_force_replace_semantics(self) -> None:
        res = self.run_fish(
            """
set -g EFFECTIVE_MODEL "Qwen3.5-4B-Q6_K.gguf"
set -g EFFECTIVE_CTX_SIZE "65536"
set -g EFFECTIVE_BACKEND "vulkan"
set -g EFFECTIVE_PORT "8085"
set -g EFFECTIVE_NGL "99"
set -g EFFECTIVE_THINK "medium"
save_named_profile "coding" "Daily coding" >/dev/null

set -g REQUESTED_CTX "1111"
set -g REQUESTED_MODEL "other.gguf"
apply_profile_to_requested "coding" false
echo "KEEP_CTX=$REQUESTED_CTX"
echo "KEEP_MODEL=$REQUESTED_MODEL"

apply_profile_to_requested "coding" true
echo "RESET_CTX=$REQUESTED_CTX"
echo "RESET_MODEL=$REQUESTED_MODEL"
echo "RESET_THINK=$REQUESTED_THINK"
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["KEEP_CTX"], "1111")
        self.assertEqual(out["KEEP_MODEL"], "other.gguf")
        self.assertEqual(out["RESET_CTX"], "65536")
        self.assertEqual(out["RESET_MODEL"], "Qwen3.5-4B-Q6_K.gguf")
        self.assertEqual(out["RESET_THINK"], "medium")


class TestDockerFish(FishTestBase):
    def test_write_compose_override_and_router_presets(self) -> None:
        (self.models_dir / "Qwen3.5-4B-Q6_K.gguf").write_bytes(b"0" * 1024)
        (self.models_dir / "vision_models" / "mmproj-qwen3.5-4b.gguf").write_bytes(b"0" * 256)
        (self.models_dir / "mtps" / "mtp-qwen3.5-4b.gguf").write_bytes(b"0" * 256)

        res = self.run_fish(
            """
set -g REQUESTED_MODEL "Qwen3.5-4B-Q6_K.gguf"
set -g REQUESTED_MMPROJ "mmproj-qwen3.5-4b.gguf"
set -g REQUESTED_MTP "mtp-qwen3.5-4b.gguf"
set -g REQUESTED_CTX "32768"
set -g REQUESTED_THINK "low"
set -g REQUESTED_HIP_GRAPHS "on"
set -g REQUESTED_VK_COOPMAT "off"
set -g REQUESTED_EXTRA_ARGS "--metrics --log-timestamps"
resolve_effective_values
write_compose_override
echo "OVERRIDE_RC=$status"
generate_router_presets >/dev/null
echo "ROUTER_RC=$status"
echo "NGRAM_AUTO="(resolve_ngram_cache_filename "auto" "Qwen3.5-4B-Q6_K.gguf")
echo "YAML_ESC="(yaml_escape 'a"b\\c')
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["OVERRIDE_RC"], "0")
        self.assertEqual(out["ROUTER_RC"], "0")
        self.assertEqual(out["NGRAM_AUTO"], "Qwen3.5-4B-Q6_K.ngram.bin")
        self.assertEqual(out["YAML_ESC"], r'a\"b\\c')

        override_text = (self.work_dir / "docker-compose.override.yml").read_text(encoding="utf-8")
        for expected in (
            "services:",
            "llm:",
            'LLAMA_ARG_MODEL: "/models/Qwen3.5-4B-Q6_K.gguf"',
            'LLAMA_ARG_CTX_SIZE: "32768"',
            'LLAMA_ARG_MMPROJ: "/models/vision_models/mmproj-qwen3.5-4b.gguf"',
            'LLAMA_ARG_SPEC_TYPE: "draft-mtp"',
            'LLAMA_ARG_SPEC_DRAFT_MODEL: "/models/mtps/mtp-qwen3.5-4b.gguf"',
            'LLAMA_ARG_REASONING: "on"',
            'LLAMA_ARG_THINK_BUDGET: "1024"',
            'GGML_HIP_GRAPHS: "1"',
            'GGML_VK_DISABLE_COOPMAT: "1"',
            '"--metrics"',
        ):
            self.assertIn(expected, override_text)

        presets_text = (self.work_dir / "router-presets.ini").read_text(encoding="utf-8")
        self.assertIn("version = 1", presets_text)
        self.assertIn("[*]", presets_text)
        self.assertIn("[Qwen3.5-4B-Q6_K]", presets_text)
        self.assertIn("model = /models/Qwen3.5-4B-Q6_K.gguf", presets_text)
        self.assertIn("mmproj = /models/vision_models/mmproj-qwen3.5-4b.gguf", presets_text)

    def test_load_container_config_and_needs_recreate(self) -> None:
        # Override run_docker to return a realistic `docker inspect` payload
        res = self.run_fish(
            """
function run_docker
    printf '%s\n' \
        'ghcr.io/ggml-org/llama.cpp:server-vulkan|8082|ENV:LLAMA_ARG_MODEL=/models/Qwen3.5-4B-Q6_K.gguf' \
        'ENV:LLAMA_ARG_CTX_SIZE=32768' \
        'ENV:LLAMA_ARG_N_GPU_LAYERS=99' \
        'ENV:LLAMA_ARG_BATCH=2048' \
        'ENV:LLAMA_ARG_UBATCH=512' \
        'ENV:LLAMA_ARG_THREADS=6' \
        'ENV:LLAMA_ARG_N_PARALLEL=1' \
        'ENV:LLAMA_ARG_CACHE_TYPE_K=q8_0' \
        'ENV:LLAMA_ARG_CACHE_TYPE_V=q8_0' \
        'ENV:LLAMA_ARG_FLASH_ATTN=on' \
        'ENV:LLAMA_ARG_FIT=on' \
        'ENV:LLAMA_ARG_FIT_TARGET=1024' \
        'ENV:LLAMA_ARG_FIT_CTX=4096' \
        'ENV:LLAMA_ARG_LOAD_MODE=auto' \
        'ENV:LLAMA_ARG_CACHE_REUSE=256' \
        'ENV:LLAMA_ARG_CACHE_RAM=8192' \
        'ENV:LLAMA_ARG_CONTEXT_SHIFT=0' \
        'ENV:LLAMA_ARG_JINJA=1' \
        'ENV:LLAMA_ARG_TIMEOUT=600' \
        'ENV:LLAMA_ARG_ENDPOINT_METRICS=1' \
        'ENV:LLAMA_ARG_ENDPOINT_SLOTS=1' \
        'ENV:LLAMA_ARG_CORS_ORIGINS=localhost' \
        'ENV:LLAMA_ARG_LOG_VERBOSITY=4' \
        'ENV:LLAMA_ARG_REASONING=off' \
        'ENV:LLAMA_ARG_THINK_BUDGET=0' \
        'ENV:LLAMA_ARG_REASONING_EFFORT=default' \
        'CMD:--threads-batch' \
        'CMD:8'
    return 0
end

load_container_config false
echo "LOAD_RC=$status"
echo "C_BK=$CONTAINER_BACKEND"
echo "C_PORT=$CONTAINER_PORT"
echo "C_CTX=$CONTAINER_CTX"
echo "C_THINK=$CONTAINER_THINK"
echo "C_TB=$CONTAINER_THREADS_BATCH"
resolve_effective_values
container_needs_recreate; echo "RECREATE_SAME=$status"
set -g REQUESTED_CTX "65536"
resolve_effective_values
container_needs_recreate; echo "RECREATE_DIFF=$status"
"""
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        out = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
        self.assertEqual(out["LOAD_RC"], "0")
        self.assertEqual(out["C_BK"], "vulkan")
        self.assertEqual(out["C_PORT"], "8082")
        self.assertEqual(out["C_CTX"], "32768")
        self.assertEqual(out["C_THINK"], "off")
        self.assertEqual(out["C_TB"], "8")
        self.assertEqual(out["RECREATE_SAME"], "1")  # 1 = false (no recreate needed)
        self.assertEqual(out["RECREATE_DIFF"], "0")  # 0 = true (recreate needed)


if __name__ == "__main__":
    unittest.main()
