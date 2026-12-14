#!/usr/bin/env python3
"""End-to-end CLI tests for llama-ctl.fish and install.sh using stubbed docker/curl."""

from __future__ import annotations

import os
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

DOCKER_STUB = """#!/usr/bin/env bash
set -euo pipefail
LOG_FILE="${FAKE_DOCKER_LOG:?}"
STATE_FILE="${FAKE_DOCKER_STATE:?}"
echo "$*" >> "$LOG_FILE"

cmd="${1:-}"
case "$cmd" in
  info)
    exit 0
    ;;
  inspect)
    if [ -f "$STATE_FILE" ]; then
      if [[ "$*" == *"{{.State.Running}}"* ]]; then
        grep -q '^running=true$' "$STATE_FILE" && echo "true" || echo "false"
        exit 0
      fi
      if [[ "$*" == *"{{.Config.Image}}"* ]]; then
        printf '%s\n' \
          'ghcr.io/ggml-org/llama.cpp:server-rocm|8081|ENV:LLAMA_ARG_MODEL=/models/Qwen3.5-4B-Q6_K.gguf' \
          'ENV:LLAMA_ARG_CTX_SIZE=131072' \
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
        exit 0
      fi
      exit 0
    fi
    exit 1
    ;;
  compose)
    if [[ "$*" == *" up "* ]]; then
      echo "running=true" > "$STATE_FILE"
    elif [[ "$*" == *" down"* ]]; then
      rm -f "$STATE_FILE"
    fi
    exit 0
    ;;
  start|restart)
    echo "running=true" > "$STATE_FILE"
    exit 0
    ;;
  stop)
    echo "running=false" > "$STATE_FILE"
    exit 0
    ;;
  ps)
    echo "NAMES   STATUS   IMAGE   PORTS"
    exit 0
    ;;
  logs)
    echo "llama-server ready"
    exit 0
    ;;
  *)
    exit 0
    ;;
esac
"""

CURL_STUB = """#!/usr/bin/env bash
echo '{"status":"ok"}'
exit 0
"""


class TestCliEndToEnd(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp_dir = Path(self._tmp.name)

        # Copy runtime files into an isolated workspace so repo root stays untouched
        self.app_dir = self.tmp_dir / "llama-ctl"
        self.app_dir.mkdir()
        for rel in ("llama-ctl.fish", "docker-compose.yml", "install.sh", "llm_metrics.py"):
            shutil.copy2(REPO_ROOT / rel, self.app_dir / rel)
        shutil.copytree(REPO_ROOT / "lib", self.app_dir / "lib")
        shutil.copytree(REPO_ROOT / "themes", self.app_dir / "themes")
        shutil.copytree(REPO_ROOT / "completions", self.app_dir / "completions")

        self.fake_home = self.tmp_dir / "home"
        self.models_dir = self.fake_home / ".llama" / "models"
        (self.models_dir / "vision_models").mkdir(parents=True)
        (self.models_dir / "mtps").mkdir(parents=True)
        (self.models_dir / "Qwen3.5-4B-Q6_K.gguf").write_bytes(b"0" * 2048)

        self.fake_bin = self.tmp_dir / "bin"
        self.fake_bin.mkdir()
        for name, content in (("docker", DOCKER_STUB), ("curl", CURL_STUB)):
            p = self.fake_bin / name
            p.write_text(content, encoding="utf-8")
            p.chmod(p.stat().st_mode | stat.S_IXUSR)

        self.docker_log = self.tmp_dir / "docker.log"
        self.docker_state = self.tmp_dir / "docker.state"

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def run_cli(
        self,
        *args: str,
        stdin_text: str | None = None,
        extra_env: dict[str, str] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        env["HOME"] = str(self.fake_home)
        env["LLAMA_DIR"] = str(self.fake_home / ".llama")
        env["MODELS_DIR"] = str(self.models_dir)
        env["PATH"] = f"{self.fake_bin}:{env.get('PATH', '')}"
        env["FAKE_DOCKER_LOG"] = str(self.docker_log)
        env["FAKE_DOCKER_STATE"] = str(self.docker_state)
        env["GPU_VRAM_GB"] = "12.0"
        if extra_env:
            env.update(extra_env)
        run_kwargs: dict = {
            "capture_output": True,
            "text": True,
            "env": env,
            "timeout": 15,
        }
        if stdin_text is not None:
            run_kwargs["input"] = stdin_text
        else:
            run_kwargs["stdin"] = subprocess.DEVNULL
        return subprocess.run(
            ["fish", str(self.app_dir / "llama-ctl.fish"), *args],
            **run_kwargs,
        )

    def test_help_and_error_handling(self) -> None:
        r_help = self.run_cli("help", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_help.returncode, 0, r_help.stderr)
        self.assertIn("llama-ctl", r_help.stdout)
        self.assertIn("Core & Tuning", r_help.stdout)

        for topic in (
            "up", "tune", "load", "edit", "copy", "profiles", "profile",
            "monitor", "bench", "lang", "theme", "status", "logs",
            "restart", "stop", "rm", "update",
        ):
            with self.subTest(topic=topic):
                rt = self.run_cli("help", topic, extra_env={"STARTLLM_LANG": "en"})
                self.assertEqual(rt.returncode, 0, f"help {topic} failed: {rt.stderr}")

        r_bad_help = self.run_cli("help", "doesnotexist", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_bad_help.returncode, 1)

        r_bad_cmd = self.run_cli("notacommand", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_bad_cmd.returncode, 1)

        r_bad_flag = self.run_cli("--unknown-flag", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_bad_flag.returncode, 1)

    def test_lang_and_theme_commands(self) -> None:
        r_en = self.run_cli("lang", "en")
        self.assertEqual(r_en.returncode, 0, r_en.stderr)
        self.assertIn("English (en)", r_en.stdout)

        r_es = self.run_cli("lang", "es")
        self.assertEqual(r_es.returncode, 0, r_es.stderr)
        self.assertIn("Español (es)", r_es.stdout)

        r_bad_lang = self.run_cli("lang", "de")
        self.assertEqual(r_bad_lang.returncode, 1)

        r_tls = self.run_cli("theme", "ls")
        self.assertEqual(r_tls.returncode, 0, r_tls.stderr)
        self.assertIn("tokyo-night", r_tls.stdout)
        self.assertIn("dracula", r_tls.stdout)

        r_tset = self.run_cli("theme", "nord")
        self.assertEqual(r_tset.returncode, 0, r_tset.stderr)
        self.assertIn("nord", r_tset.stdout)

        r_tbad = self.run_cli("theme", "no-such-theme")
        self.assertEqual(r_tbad.returncode, 1)

    def test_profiles_e2e_commands(self) -> None:
        r_empty = self.run_cli("profiles", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_empty.returncode, 0)
        self.assertIn("No saved profiles", r_empty.stdout)

        # Save a profile (stdin supplies optional description)
        r_save = self.run_cli("profile", "save", "dev", stdin_text="Dev profile\n", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_save.returncode, 0, r_save.stderr)
        self.assertTrue((self.fake_home / ".llama" / "profiles" / "dev.toml").is_file())

        r_list = self.run_cli("profiles", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_list.returncode, 0)
        self.assertIn("dev", r_list.stdout)

        r_show = self.run_cli("profile", "show", "dev", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_show.returncode, 0)
        self.assertIn("Dev profile", r_show.stdout)

        r_copy = self.run_cli("copy", "dev", "2", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_copy.returncode, 0, r_copy.stderr)
        self.assertTrue((self.fake_home / ".llama" / "profiles" / "dev-1.toml").is_file())
        self.assertTrue((self.fake_home / ".llama" / "profiles" / "dev-2.toml").is_file())

        r_rm = self.run_cli("profile", "rm", "dev-2", stdin_text="y\n", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_rm.returncode, 0, r_rm.stderr)
        self.assertFalse((self.fake_home / ".llama" / "profiles" / "dev-2.toml").exists())

    def test_docker_lifecycle_commands(self) -> None:
        # 1. up --no-monitor (creates container, override yaml, and .last_state.toml)
        r_up = self.run_cli("up", "--no-monitor", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_up.returncode, 0, f"stdout:\n{r_up.stdout}\nstderr:\n{r_up.stderr}")
        self.assertTrue((self.app_dir / "docker-compose.override.yml").is_file())
        self.assertTrue((self.app_dir / ".last_state.toml").is_file())
        self.assertIn("Server ready", r_up.stdout)

        # 2. status
        r_status = self.run_cli("status", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_status.returncode, 0, r_status.stderr)
        self.assertIn("GET /health", r_status.stdout)

        # 3. restart --no-monitor
        r_restart = self.run_cli("restart", "--no-monitor", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_restart.returncode, 0, r_restart.stderr)

        # 4. stop
        r_stop = self.run_cli("stop", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_stop.returncode, 0, r_stop.stderr)

        # 5. update
        r_upd = self.run_cli("update", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_upd.returncode, 0, r_upd.stderr)

        # 6. rm
        r_rm = self.run_cli("rm", extra_env={"STARTLLM_LANG": "en"})
        self.assertEqual(r_rm.returncode, 0, r_rm.stderr)
        self.assertFalse(self.docker_state.exists())

        # Verify docker commands were actually invoked
        log_text = self.docker_log.read_text(encoding="utf-8")
        self.assertIn("compose -f", log_text)
        self.assertIn("stop IA-Local", log_text)
        self.assertIn("down", log_text)

    def test_install_sh_help_and_dry_run(self) -> None:
        r_help = subprocess.run(
            ["bash", str(self.app_dir / "install.sh"), "--help"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(r_help.returncode, 0, r_help.stderr)
        self.assertIn("--dry-run", r_help.stdout)

        env = os.environ.copy()
        env["HOME"] = str(self.fake_home)
        r_dry = subprocess.run(
            [
                "bash",
                str(self.app_dir / "install.sh"),
                "--dry-run",
                "--skip-deps",
                "--lang",
                "en",
                "--models-dir",
                str(self.models_dir),
                "--yes",
            ],
            capture_output=True,
            text=True,
            env=env,
        )
        self.assertEqual(r_dry.returncode, 0, r_dry.stderr)
        self.assertIn("DRY-RUN mode", r_dry.stdout)
        self.assertIn("Installation complete.", r_dry.stdout)

        # Real install (skip-deps) into a custom base directory creates the full structure
        custom_dir = self.tmp_dir / "custom-llama"
        r_real = subprocess.run(
            [
                "bash",
                str(self.app_dir / "install.sh"),
                "--skip-deps",
                "--lang",
                "en",
                "--dir",
                str(custom_dir),
                "--yes",
            ],
            capture_output=True,
            text=True,
            env=env,
        )
        self.assertEqual(r_real.returncode, 0, r_real.stderr)
        for sub in (
            "models",
            "models/vision_models",
            "models/mtps",
            "profiles",
            "themes",
            "ngram-cache",
        ):
            self.assertTrue((custom_dir / sub).is_dir(), f"Missing {sub} under custom dir")
        self.assertEqual((custom_dir / "llama-ctl.lang").read_text().strip(), "en")
        env_text = (self.app_dir / ".env").read_text(encoding="utf-8")
        self.assertIn(f"LLAMA_DIR={custom_dir}", env_text)
        self.assertIn(f"MODELS_DIR={custom_dir}/models", env_text)
        self.assertIn(f"NGRAM_CACHE_DIR={custom_dir}/ngram-cache", env_text)

        # Re-running detects the existing structure cleanly
        r_again = subprocess.run(
            [
                "bash",
                str(self.app_dir / "install.sh"),
                "--skip-deps",
                "--lang",
                "en",
                "--dir",
                str(custom_dir),
                "--yes",
            ],
            capture_output=True,
            text=True,
            env=env,
        )
        self.assertEqual(r_again.returncode, 0, r_again.stderr)
        self.assertIn("Base structure already exists", r_again.stdout)


if __name__ == "__main__":
    unittest.main()
