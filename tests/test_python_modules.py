#!/usr/bin/env python3
"""Unit tests for Python helper modules (state_toml.py, theme/loader.py, llm_metrics.py)."""

from __future__ import annotations

import os
import struct
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
STATE_TOML = REPO_ROOT / "lib" / "state_toml.py"
THEME_LOADER = REPO_ROOT / "lib" / "theme" / "loader.py"
LLM_METRICS = REPO_ROOT / "llm_metrics.py"


class TestStateToml(unittest.TestCase):
    def test_write_read_get_roundtrip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "profiles" / "coding.toml"
            payload = "\n".join(
                [
                    "PROFILE_NAME=coding",
                    'PROFILE_DESC=Fast "coding" profile\\dev',
                    "PROFILE_UPDATED=2026-12-13 18:00",
                    "LAST_MODEL_FILE=Qwen3.5-4B-Q6_K.gguf",
                    "LAST_CTX_SIZE=65536",
                    "LAST_BACKEND=vulkan",
                    "LAST_EXTRA_ARGS=--log-colors --verbose",
                ]
            ) + "\n"
            res = subprocess.run(
                ["python3", str(STATE_TOML), "--write", str(target)],
                input=payload,
                capture_output=True,
                text=True,
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertTrue(target.is_file())

            # Validate genuine TOML structure
            with target.open("rb") as f:
                parsed = tomllib.load(f)
            self.assertEqual(parsed["profile"]["name"], "coding")
            self.assertEqual(parsed["profile"]["description"], 'Fast "coding" profile\\dev')
            self.assertEqual(parsed["model"]["model_file"], "Qwen3.5-4B-Q6_K.gguf")
            self.assertEqual(parsed["vram"]["ctx_size"], "65536")
            self.assertEqual(parsed["server"]["backend"], "vulkan")

            # Test --read
            read_res = subprocess.run(
                ["python3", str(STATE_TOML), "--read", str(target)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(read_res.returncode, 0)
            kv = dict(line.split("=", 1) for line in read_res.stdout.splitlines() if "=" in line)
            self.assertEqual(kv["LAST_MODEL_FILE"], "Qwen3.5-4B-Q6_K.gguf")
            self.assertEqual(kv["LAST_CTX_SIZE"], "65536")
            self.assertEqual(kv["LAST_BACKEND"], "vulkan")
            self.assertEqual(kv["LAST_EXTRA_ARGS"], "--log-colors --verbose")

            # Test --get
            get_res = subprocess.run(
                ["python3", str(STATE_TOML), "--get", str(target), "PROFILE_DESC"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(get_res.returncode, 0)
            self.assertEqual(get_res.stdout.strip(), 'Fast "coding" profile\\dev')

    def test_clone_with_and_without_desc(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "src.toml"
            dst1 = Path(tmp) / "dst1.toml"
            dst2 = Path(tmp) / "dst2.toml"
            subprocess.run(
                ["python3", str(STATE_TOML), "--write", str(src)],
                input="PROFILE_NAME=src\nPROFILE_DESC=Original\nLAST_CTX_SIZE=32768\n",
                check=True,
                text=True,
            )

            res1 = subprocess.run(
                ["python3", str(STATE_TOML), "--clone", str(src), str(dst1), "dst1", "2026-12-13 18:10"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(res1.returncode, 0, res1.stderr)
            with dst1.open("rb") as f:
                d1 = tomllib.load(f)
            self.assertEqual(d1["profile"]["name"], "dst1")
            self.assertEqual(d1["profile"]["description"], "Original")
            self.assertEqual(d1["vram"]["ctx_size"], "32768")

            res2 = subprocess.run(
                [
                    "python3",
                    str(STATE_TOML),
                    "--clone",
                    str(src),
                    str(dst2),
                    "dst2",
                    "2026-12-13 18:11",
                    "--desc",
                    "Custom clone",
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(res2.returncode, 0, res2.stderr)
            with dst2.open("rb") as f:
                d2 = tomllib.load(f)
            self.assertEqual(d2["profile"]["description"], "Custom clone")

    def test_flat_manual_toml_and_missing_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            manual = Path(tmp) / "manual.toml"
            manual.write_text('model_file = "test.gguf"\nctx_size = 16384\nrouter_mode = true\n', encoding="utf-8")
            res = subprocess.run(
                ["python3", str(STATE_TOML), "--read", str(manual)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(res.returncode, 0)
            kv = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
            self.assertEqual(kv["LAST_MODEL_FILE"], "test.gguf")
            self.assertEqual(kv["LAST_CTX_SIZE"], "16384")
            self.assertEqual(kv["LAST_ROUTER_MODE"], "true")

            # Missing file: --read returns 0 with empty output; --get returns 1
            missing = Path(tmp) / "nope.toml"
            r_miss = subprocess.run(["python3", str(STATE_TOML), "--read", str(missing)], capture_output=True, text=True)
            self.assertEqual(r_miss.returncode, 0)
            self.assertEqual(r_miss.stdout, "")
            g_miss = subprocess.run(["python3", str(STATE_TOML), "--get", str(missing), "LAST_CTX_SIZE"], capture_output=True, text=True)
            self.assertEqual(g_miss.returncode, 1)


class TestStateSchemaConsistency(unittest.TestCase):
    def test_schema_covers_emitted_loaded_and_applied_keys(self) -> None:
        import importlib.util
        import re

        spec = importlib.util.spec_from_file_location("state_toml_under_test", STATE_TOML)
        mod = importlib.util.module_from_spec(spec)
        assert spec.loader is not None
        spec.loader.exec_module(mod)
        schema_keys = {
            env_key
            for _, fields in mod.SCHEMA
            for _, env_key in fields
            if env_key.startswith("LAST_")
        }

        config_text = (REPO_ROOT / "lib" / "config.fish").read_text(encoding="utf-8")
        emit_block = config_text.split("function emit_state_kv", 1)[1].split("function save_last_state", 1)[0]
        emitted = set(re.findall(r"LAST_[A-Z0-9_]+", emit_block))

        match = re.search(r"\^LAST_\(([^)]+)\)\$", config_text)
        self.assertIsNotNone(match, "Could not find load_state_from_file allowlist regex")
        loaded = {"LAST_" + k for k in match.group(1).split("|")}

        profiles_text = (REPO_ROOT / "lib" / "profiles.fish").read_text(encoding="utf-8")
        apply_block = profiles_text.split("function apply_profile_to_requested", 1)[1].split("function open_profile_in_editor", 1)[0]
        applied = set(re.findall(r"LAST_[A-Z0-9_]+", apply_block))

        self.assertEqual(schema_keys, emitted)
        self.assertEqual(schema_keys, loaded)
        self.assertEqual(schema_keys, applied)


class TestThemeLoader(unittest.TestCase):
    def test_partial_theme_falls_back_to_defaults(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tfile = Path(tmp) / "mini.toml"
            tfile.write_text('name = "mini"\n[cli]\ncyan = "#112233"\n', encoding="utf-8")
            res = subprocess.run(
                ["python3", str(THEME_LOADER), "--env", str(tfile)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            kv = dict(line.split("=", 1) for line in res.stdout.splitlines() if "=" in line)
            self.assertEqual(kv["THEME_NAME"], "mini")
            self.assertEqual(kv["CLI_CYAN"], "112233")
            self.assertEqual(kv["CLI_BLUE"], "7aa2f7")  # default fallback
            self.assertEqual(kv["STYLE_BULLET"], "•")

    def test_rejects_non_toml_and_invalid_toml(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bad_ext = Path(tmp) / "theme.json"
            bad_ext.write_text("{}", encoding="utf-8")
            res1 = subprocess.run(["python3", str(THEME_LOADER), "--env", str(bad_ext)], capture_output=True, text=True)
            self.assertEqual(res1.returncode, 1)

            bad_toml = Path(tmp) / "broken.toml"
            bad_toml.write_text("name = [unclosed", encoding="utf-8")
            res2 = subprocess.run(["python3", str(THEME_LOADER), "--env", str(bad_toml)], capture_output=True, text=True)
            self.assertEqual(res2.returncode, 1)


class TestLlmMetrics(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        sys.path.insert(0, str(REPO_ROOT))
        try:
            import llm_metrics  # type: ignore

            cls.mod = llm_metrics
        finally:
            sys.path.pop(0)

    def test_cli_help_flag(self) -> None:
        res = subprocess.run(
            ["python3", str(LLM_METRICS), "--help"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("--port", res.stdout)
        self.assertIn("--bench", res.stdout)

    def test_color_and_formatting_helpers(self) -> None:
        m = self.mod
        self.assertTrue(m._is_hex6("#7dcfff"))
        self.assertTrue(m._is_hex6("7dcfff"))
        self.assertFalse(m._is_hex6("xyz"))
        self.assertEqual(m._norm_rich_color("#aabbcc:bold", "white"), "#aabbcc")
        self.assertEqual(m._norm_rich_color("brblack", "white"), "bright_black")
        self.assertEqual(m._norm_rich_color("", "cyan"), "cyan")

        self.assertEqual(m.fmt_int(131072), "131.072")
        self.assertEqual(m.fmt_mib(512.0), "512.0 MiB")
        self.assertEqual(m.fmt_mib(2048.0), "2.00 GB")
        self.assertAlmostEqual(m._parse_size_to_mib("1024", "KiB"), 1.0)
        self.assertAlmostEqual(m._parse_size_to_mib("2", "GiB"), 2048.0)
        self.assertIn("bold", m.color_for_pct(95))
        self.assertIn("bold", m.color_for_tps(45))
        self.assertEqual(len(m.make_bar(50.0, width=10).plain), 10)

    def test_llama_dir_theme_and_lang_resolution(self) -> None:
        m = self.mod
        with tempfile.TemporaryDirectory() as tmp:
            custom_base = Path(tmp) / "my-llama"
            (custom_base / "themes").mkdir(parents=True)
            (custom_base / "llama-ctl.lang").write_text("en\n", encoding="utf-8")
            (custom_base / "llama-ctl.theme").write_text("custom-t\n", encoding="utf-8")
            (custom_base / "themes" / "custom-t.toml").write_text(
                'name = "custom-t"\n[cli]\ncyan = "#123456"\n[style]\nbullet = "*"\n',
                encoding="utf-8",
            )

            with mock.patch.dict(os.environ, {"LLAMA_DIR": str(custom_base)}, clear=False):
                os.environ.pop("LLAMA_CTL_LANG", None)
                os.environ.pop("STARTLLM_LANG", None)
                self.assertEqual(m._resolve_llama_dir(), custom_base)
                self.assertEqual(m.detect_lang(), "en")
                theme = m.load_monitor_theme()
                self.assertEqual(theme.name, "custom-t")
                self.assertEqual(theme.cyan, "#123456")
                self.assertEqual(theme.bullet, "*")
                self.assertFalse(theme.is_ansi)

                ansi_theme = m.load_monitor_theme("none")
                self.assertTrue(ansi_theme.is_ansi)

    def test_parse_state_file_and_prometheus(self) -> None:
        m = self.mod
        with tempfile.TemporaryDirectory() as tmp:
            st = Path(tmp) / "state.toml"
            st.write_text(
                '[profile]\nname = "dev"\ndescription = "Test"\n\n[model]\nmodel_file = "a.gguf"\n\n[vram]\nctx_size = "32768"\n',
                encoding="utf-8",
            )
            parsed = m.parse_state_file(st)
            self.assertEqual(parsed["PROFILE_NAME"], "dev")
            self.assertEqual(parsed["PROFILE_DESC"], "Test")
            self.assertEqual(parsed["LAST_MODEL_FILE"], "a.gguf")
            self.assertEqual(parsed["LAST_CTX_SIZE"], "32768")
            self.assertEqual(m.parse_state_file(Path(tmp) / "missing.toml"), {})

        prom_raw = """
# HELP llamacpp:tokens_predicted_total Total tokens
llamacpp:tokens_predicted_total 420
llamacpp:kv_cache_usage_ratio{slot="0"} 0.25
bad_metric not_a_number
"""
        metrics = m.parse_prometheus_metrics(prom_raw)
        self.assertEqual(metrics["llamacpp:tokens_predicted_total"], 420.0)
        self.assertAlmostEqual(metrics["llamacpp:kv_cache_usage_ratio"], 0.25)
        self.assertNotIn("bad_metric", metrics)
        self.assertEqual(m.parse_prometheus_metrics(None), {})

    def test_read_gguf_metadata_and_dpm_clock(self) -> None:
        m = self.mod

        def pack_str(s: str) -> bytes:
            b = s.encode("utf-8")
            return struct.pack("<Q", len(b)) + b

        with tempfile.TemporaryDirectory() as tmp:
            gguf = Path(tmp) / "Qwen3-30B-Q4_K_M-00001-of-00002.gguf"
            shard2 = Path(tmp) / "Qwen3-30B-Q4_K_M-00002-of-00002.gguf"
            kvs = [
                ("general.name", 8, pack_str("Qwen3-30B-Test")),
                ("general.architecture", 8, pack_str("qwen3moe")),
                ("general.size_label", 8, pack_str("30B-A3B")),
                ("qwen3moe.block_count", 4, struct.pack("<I", 48)),
                ("qwen3moe.expert_count", 4, struct.pack("<I", 128)),
                ("qwen3moe.expert_used_count", 4, struct.pack("<I", 8)),
                ("qwen3moe.context_length", 4, struct.pack("<I", 131072)),
                ("qwen3moe.embedding_length", 4, struct.pack("<I", 2048)),
                ("qwen3moe.attention.head_count", 4, struct.pack("<I", 32)),
                ("qwen3moe.attention.head_count_kv", 4, struct.pack("<I", 4)),
            ]
            with gguf.open("wb") as f:
                f.write(b"GGUF")
                f.write(struct.pack("<IQQ", 3, 0, len(kvs)))
                for k, vt, vb in kvs:
                    f.write(pack_str(k))
                    f.write(struct.pack("<I", vt))
                    f.write(vb)
            shard2.write_bytes(b"0" * 1024)

            meta = m.read_gguf_metadata(gguf)
            self.assertEqual(meta["name"], "Qwen3-30B-Test")
            self.assertEqual(meta["arch"], "qwen3moe")
            self.assertEqual(meta["size_label"], "30B-A3B")
            self.assertEqual(meta["quant"], "Q4_K_M")
            self.assertEqual(meta["layers"], 48)
            self.assertEqual(meta["experts"], 128)
            self.assertEqual(meta["experts_used"], 8)
            self.assertEqual(meta["ctx_train"], 131072)
            self.assertEqual(meta["shards"], 2)

            dpm = Path(tmp) / "pp_dpm_sclk"
            dpm.write_text("0: 500Mhz \n1: 2450Mhz *\n", encoding="utf-8")
            self.assertEqual(m._parse_active_dpm_clock(dpm), "2450Mhz")

    def test_parse_llm_memory_breakdown(self) -> None:
        m = self.mod
        fake_logs = "\n".join(
            [
                "llama_model_load_from_file: loading model",
                "load_tensors: offloaded 49/49 layers to GPU",
                "load_tensors: ROCm0 model buffer size = 4096.00 MiB",
                "load_tensors: CPU_Mapped model buffer size = 1024.00 MiB",
                "llama_kv_cache_unified: ROCm0 KV buffer size = 512.00 MiB",
                "llama_context: ROCm0 compute buffer size = 256.00 MiB",
            ]
        )
        with mock.patch.object(m, "run_docker_cmd", return_value=fake_logs):
            res = m.parse_llm_memory_breakdown("IA-Local")
        self.assertTrue(res["available"])
        self.assertEqual(res["offloaded_layers"], 49)
        self.assertEqual(res["total_layers"], 49)
        self.assertGreaterEqual(res["vram_total_mib"], 4864.0)
        self.assertGreaterEqual(res["ram_total_mib"], 1024.0)
        self.assertGreaterEqual(len(res["items"]), 4)


if __name__ == "__main__":
    unittest.main()
