"""Live HTTP micro-benchmark used by `llama-ctl bench` and the TUI."""

from __future__ import annotations

import json
import time
import urllib.request
from typing import Any

from rich import box
from rich.console import Console
from rich.table import Table

from . import hardware, parsers, theme


def run_live_benchmark(base_url: str) -> list[dict[str, Any]]:
    """Run 2 live benchmark prompts (short and long) against /v1/chat/completions."""
    tests = [
        {
            "name": theme.tr("Corto (latencia + decode)", "Short (latency + decode)"),
            "prompt": theme.tr(
                "Explicá en exactamente 6 puntos cortos qué es Flash Attention en LLMs.",
                "Explain in exactly 6 short bullet points what Flash Attention is in LLMs.",
            ),
            "max_tokens": 160,
        },
        {
            "name": theme.tr("Largo (prefill + decode)", "Long (prefill + decode)"),
            "prompt": theme.tr(
                "Analizá el siguiente bloque técnico repetido y resumí los 3 conceptos clave en 5 líneas:\n"
                + ("KV Cache cuantizado en Q8_0 reduce el ancho de banda de memoria y permite ventanas largas en VRAM. " * 60),
                "Analyze the following repeated technical block and summarize the 3 key concepts in 5 lines:\n"
                + ("Q8_0 quantized KV Cache reduces memory bandwidth and enables long context windows in VRAM. " * 60),
            ),
            "max_tokens": 160,
        },
    ]
    results: list[dict[str, Any]] = []
    endpoint = f"{base_url.rstrip('/')}/v1/chat/completions"

    for t in tests:
        payload = json.dumps(
            {
                "messages": [{"role": "user", "content": t["prompt"]}],
                "max_tokens": t["max_tokens"],
                "temperature": 0.1,
                "stream": False,
            }
        ).encode("utf-8")
        req = urllib.request.Request(
            endpoint,
            data=payload,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        t0 = time.monotonic()
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                data = json.loads(resp.read().decode("utf-8", errors="replace"))
            elapsed = max(time.monotonic() - t0, 1e-3)
            timings = data.get("timings") or {}
            usage = data.get("usage") or {}
            p_tok = int(timings.get("prompt_n") or usage.get("prompt_tokens") or 0)
            g_tok = int(timings.get("predicted_n") or usage.get("completion_tokens") or 0)
            p_tps = float(timings.get("prompt_per_second") or 0.0)
            g_tps = float(timings.get("predicted_per_second") or (g_tok / elapsed if g_tok else 0.0))
            p_ms = float(timings.get("prompt_ms") or 0.0)
            results.append(
                {
                    "name": t["name"],
                    "ok": True,
                    "prompt_tok": p_tok,
                    "gen_tok": g_tok,
                    "prompt_tps": p_tps,
                    "gen_tps": g_tps,
                    "ttft_ms": p_ms,
                    "elapsed_s": elapsed,
                    "error": "",
                }
            )
        except Exception as exc:
            results.append(
                {
                    "name": t["name"],
                    "ok": False,
                    "prompt_tok": 0,
                    "gen_tok": 0,
                    "prompt_tps": 0.0,
                    "gen_tps": 0.0,
                    "ttft_ms": 0.0,
                    "elapsed_s": time.monotonic() - t0,
                    "error": str(exc),
                }
            )
    return results


def print_cli_benchmark(base_url: str) -> int:
    console = Console()
    health = parsers.http_get_json(f"{base_url.rstrip('/')}/health")
    if health is None:
        console.print(
            f"[bold {theme.ACTIVE_THEME.red}]{theme.ACTIVE_THEME.bullet} "
            + theme.tr(
                f"No pude conectar con {base_url}/health. Levantá el servidor primero con: llama-ctl",
                f"Could not connect to {base_url}/health. Start the server first with: llama-ctl",
            )
            + "[/]"
        )
        return 1

    console.print(
        f"[bold {theme.ACTIVE_THEME.cyan}]{theme.ACTIVE_THEME.section_bullet} "
        + theme.tr(
            f"Corriendo benchmark HTTP en vivo contra {base_url}...",
            f"Running live HTTP benchmark against {base_url}...",
        )
        + "[/]"
    )
    gpu_before = hardware.read_gpu_stats()
    results = run_live_benchmark(base_url)
    gpu_after = hardware.read_gpu_stats()

    tbl = Table(
        title=f"{theme.ACTIVE_THEME.section_bullet} " + theme.tr("Resultados de Benchmark en Vivo (llama-server)", "Live Benchmark Results (llama-server)"),
        box=box.ROUNDED,
        header_style=f"bold {theme.ACTIVE_THEME.cyan}",
    )
    tbl.add_column(theme.tr("Prueba", "Test"), style=f"bold {theme.ACTIVE_THEME.white}")
    tbl.add_column("Prompt", justify="right")
    tbl.add_column("Gen", justify="right")
    tbl.add_column("TTFT", justify="right")
    tbl.add_column("Prefill tok/s", justify="right", style=f"bold {theme.ACTIVE_THEME.yellow}")
    tbl.add_column("Gen tok/s", justify="right", style=f"bold {theme.ACTIVE_THEME.green}")
    tbl.add_column("Total", justify="right")

    for r in results:
        if r["ok"]:
            tbl.add_row(
                r["name"],
                f"{r['prompt_tok']} tok",
                f"{r['gen_tok']} tok",
                f"{r['ttft_ms']:.0f} ms",
                f"{r['prompt_tps']:.1f}",
                f"{r['gen_tps']:.1f}",
                f"{r['elapsed_s']:.2f} s",
            )
        else:
            tbl.add_row(r["name"], "-", "-", "-", "-", f"[{theme.ACTIVE_THEME.red}]ERROR: {r['error'][:35]}[/]", f"{r['elapsed_s']:.1f} s")

    console.print(tbl)
    if gpu_after["available"]:
        extra = f"VRAM: {gpu_after['vram_used_gb']:.2f}/{gpu_after['vram_total_gb']:.1f} GB"
        if gpu_after["temp_c"] is not None:
            extra += f" · Temp: {gpu_after['temp_c']:.0f}°C"
        if gpu_after["power_w"] is not None:
            extra += f" · Power: {gpu_after['power_w']:.0f}W"
        before_lbl = theme.tr("antes", "before")
        console.print(f"[dim]GPU ({gpu_after['vendor']}): {extra} ({before_lbl}: {gpu_before['vram_used_gb']:.2f} GB)[/]")
    return 0
