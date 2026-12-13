#!/usr/bin/env python3
"""Static syntax and asset validation tests for llama-ctl."""

from __future__ import annotations

import py_compile
import re
import subprocess
import tomllib
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


class TestSyntaxAndAssets(unittest.TestCase):
    def test_fish_syntax_all_scripts(self) -> None:
        fish_files = sorted(REPO_ROOT.rglob("*.fish"))
        self.assertGreater(len(fish_files), 0, "Expected .fish files in repository")
        for fpath in fish_files:
            with self.subTest(file=str(fpath.relative_to(REPO_ROOT))):
                res = subprocess.run(
                    ["fish", "-n", str(fpath)],
                    capture_output=True,
                    text=True,
                )
                self.assertEqual(
                    res.returncode,
                    0,
                    f"fish -n failed for {fpath}:\n{res.stderr}",
                )

    def test_bash_syntax_install_sh(self) -> None:
        install_sh = REPO_ROOT / "install.sh"
        res = subprocess.run(
            ["bash", "-n", str(install_sh)],
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, f"bash -n failed:\n{res.stderr}")

    def test_python_syntax_all_scripts(self) -> None:
        py_files = [
            REPO_ROOT / "lib" / "state_toml.py",
            REPO_ROOT / "lib" / "theme" / "loader.py",
            REPO_ROOT / "llm_metrics.py",
        ]
        for fpath in py_files:
            with self.subTest(file=str(fpath.relative_to(REPO_ROOT))):
                py_compile.compile(str(fpath), doraise=True)

    def test_builtin_themes_valid_toml_and_loader(self) -> None:
        themes_dir = REPO_ROOT / "themes"
        theme_files = sorted(themes_dir.glob("*.toml"))
        self.assertGreaterEqual(len(theme_files), 7)
        loader = REPO_ROOT / "lib" / "theme" / "loader.py"

        for tpath in theme_files:
            with self.subTest(theme=tpath.name):
                with tpath.open("rb") as f:
                    data = tomllib.load(f)
                self.assertIn("name", data)
                self.assertIn("cli", data)
                self.assertIn("fzf", data)
                self.assertIn("style", data)

                for mode in ("--env", "--preview"):
                    res = subprocess.run(
                        ["python3", str(loader), mode, str(tpath)],
                        capture_output=True,
                        text=True,
                    )
                    self.assertEqual(
                        res.returncode,
                        0,
                        f"loader.py {mode} failed on {tpath.name}: {res.stderr}",
                    )
                    self.assertTrue(res.stdout.strip())

    def test_docker_files_structure(self) -> None:
        dockerfile = (REPO_ROOT / "Dockerfile").read_text(encoding="utf-8")
        self.assertIn("FROM ghcr.io/ggml-org/llama.cpp:", dockerfile)
        self.assertIn("EXPOSE 8080", dockerfile)
        self.assertIn("ENTRYPOINT", dockerfile)

        compose = (REPO_ROOT / "docker-compose.yml").read_text(encoding="utf-8")
        for expected in (
            "services:",
            "llm:",
            "container_name: IA-Local",
            "ghcr.io/ggml-org/llama.cpp:server-${BACKEND:-rocm}",
            "/dev/kfd:/dev/kfd",
            "/dev/dri:/dev/dri",
            ":/models:ro",
            ":/ngram-cache:rw",
            "healthcheck:",
        ):
            self.assertIn(expected, compose)

        env_example = (REPO_ROOT / ".env.example").read_text(encoding="utf-8")
        env_keys = set(re.findall(r"^([A-Z0-9_]+)=", env_example, flags=re.MULTILINE))
        for required_key in (
            "BACKEND",
            "MODELS_DIR",
            "NGRAM_CACHE_DIR",
            "PORT",
            "N_GPU_LAYERS",
            "BATCH_SIZE",
            "UBATCH_SIZE",
            "THREADS",
        ):
            self.assertIn(required_key, env_keys)


if __name__ == "__main__":
    unittest.main()
