"""State collector and time-series buffers for live monitor snapshots."""

from __future__ import annotations

import collections
import re
import time
from pathlib import Path
from typing import Any

from . import constants, hardware, memory, parsers


class MetricsCollector:
    def __init__(self, base_url: str, models_dir: Path, state_file: Path) -> None:
        self.base_url = base_url.rstrip("/")
        self.models_dir = models_dir
        self.state_file = state_file

        self.gguf_cache_key = ""
        self.gguf_meta: dict[str, Any] = {}
        self.prev_disk: tuple[float, int, int] | None = None

        self.prev_pred_tok: float | None = None
        self.prev_pred_sec: float | None = None
        self.prev_prompt_tok: float | None = None
        self.prev_prompt_sec: float | None = None
        self.prev_ts: float | None = None

        self.live_gen_tps = 0.0
        self.live_prompt_tps = 0.0
        self.peak_gen_tps = 0.0
        self.peak_prompt_tps = 0.0
        self.last_active_gen_tps = 0.0

        self.hist_gen: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_prompt: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_gpu_busy: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_vram_pct: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_cpu_pct: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_temp: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_power: collections.deque[float] = collections.deque(maxlen=120)

        # Detected generation turn history
        self._turn_active = False
        self._turn_start = 0.0
        self._turn_p_tok = 0.0
        self._turn_g_tok = 0.0
        self._turn_p_sec = 0.0
        self._turn_g_sec = 0.0
        self.turn_history: collections.deque[dict[str, Any]] = collections.deque(maxlen=25)

        # Cache for heavier data sources (docker logs / fdinfo / processes)
        self._last_heavy_ts = 0.0
        self.llm_breakdown: dict[str, Any] = {"available": False, "items": [], "vram_total_mib": 0.0, "ram_total_mib": 0.0}
        self.vram_procs: list[dict[str, Any]] = []
        self.top_ram_procs: list[dict[str, Any]] = []
        self.top_cpu_procs: list[dict[str, Any]] = []

        if hardware.psutil is not None:
            hardware.psutil.cpu_percent(interval=None, percpu=True)

    def reset_history(self) -> None:
        self.peak_gen_tps = 0.0
        self.peak_prompt_tps = 0.0
        self.last_active_gen_tps = 0.0
        for dq in (
            self.hist_gen,
            self.hist_prompt,
            self.hist_gpu_busy,
            self.hist_vram_pct,
            self.hist_cpu_pct,
            self.hist_temp,
            self.hist_power,
            self.turn_history,
        ):
            dq.clear()

    def _resolve_model_path(self, state: dict[str, str], props: dict[str, Any] | None) -> Path | None:
        candidates: list[str] = []
        if props and props.get("model_path"):
            candidates.append(re.sub(r"^/models/", "", str(props["model_path"])))
        if state.get("LAST_MODEL_FILE"):
            candidates.append(state["LAST_MODEL_FILE"])
        for rel in candidates:
            p = Path(rel)
            if p.is_file():
                return p
            full = self.models_dir / rel
            if full.is_file():
                return full
        return None

    def _get_gguf_meta(self, model_path: Path | None) -> dict[str, Any]:
        if model_path is None:
            return {}
        key = str(model_path)
        if key != self.gguf_cache_key:
            self.gguf_meta = parsers.read_gguf_metadata(model_path)
            self.gguf_cache_key = key
        return self.gguf_meta

    def collect(self, force_heavy: bool = False) -> dict[str, Any]:
        now = time.monotonic()
        state = parsers.parse_state_file(self.state_file)
        health = parsers.http_get_json(f"{self.base_url}/health")
        props = parsers.http_get_json(f"{self.base_url}/props")
        slots = parsers.http_get_json(f"{self.base_url}/slots")
        raw_metrics = parsers.http_get_text(f"{self.base_url}/metrics")
        metrics = parsers.parse_prometheus_metrics(raw_metrics)

        if health is None:
            srv_status = "OFFLINE"
        elif isinstance(health, dict) and health.get("status") == "loading model":
            srv_status = "LOADING"
        else:
            srv_status = "ONLINE"

        slots_list = slots if isinstance(slots, list) else []
        any_processing = any(bool(s.get("is_processing")) for s in slots_list if isinstance(s, dict))

        pred_tok = metrics.get("llamacpp:tokens_predicted_total", 0.0)
        pred_sec = metrics.get("llamacpp:tokens_predicted_seconds_total", 0.0)
        prompt_tok = metrics.get("llamacpp:prompt_tokens_total", 0.0)
        prompt_sec = metrics.get("llamacpp:prompt_seconds_total", 0.0)

        gen_delta_tok = 0.0
        prompt_delta_tok = 0.0
        gen_delta_sec = 0.0
        prompt_delta_sec = 0.0

        if self.prev_pred_tok is not None and self.prev_ts is not None:
            dt = max(now - self.prev_ts, 1e-3)
            gen_delta_tok = max(0.0, pred_tok - self.prev_pred_tok)
            gen_delta_sec = max(0.0, pred_sec - (self.prev_pred_sec or 0.0))
            prompt_delta_tok = max(0.0, prompt_tok - (self.prev_prompt_tok or 0.0))
            prompt_delta_sec = max(0.0, prompt_sec - (self.prev_prompt_sec or 0.0))

            if gen_delta_tok > 0:
                self.live_gen_tps = (gen_delta_tok / gen_delta_sec) if gen_delta_sec > 1e-4 else (gen_delta_tok / dt)
                self.last_active_gen_tps = self.live_gen_tps
                self.peak_gen_tps = max(self.peak_gen_tps, self.live_gen_tps)
            else:
                self.live_gen_tps = 0.0

            if prompt_delta_tok > 0:
                self.live_prompt_tps = (
                    (prompt_delta_tok / prompt_delta_sec) if prompt_delta_sec > 1e-4 else (prompt_delta_tok / dt)
                )
                self.peak_prompt_tps = max(self.peak_prompt_tps, self.live_prompt_tps)
            elif not any_processing:
                self.live_prompt_tps = 0.0

        self.prev_pred_tok = pred_tok
        self.prev_pred_sec = pred_sec
        self.prev_prompt_tok = prompt_tok
        self.prev_prompt_sec = prompt_sec
        self.prev_ts = now

        if srv_status == "ONLINE":
            if gen_delta_tok > 0:
                activity = "GENERATING"
            elif prompt_delta_tok > 0 or any_processing:
                activity = "PREFILL"
            else:
                activity = "IDLE"
        else:
            activity = srv_status

        # Turn tracking
        if activity in ("PREFILL", "GENERATING"):
            if not self._turn_active:
                self._turn_active = True
                self._turn_start = now
                self._turn_p_tok = 0.0
                self._turn_g_tok = 0.0
                self._turn_p_sec = 0.0
                self._turn_g_sec = 0.0
            self._turn_p_tok += prompt_delta_tok
            self._turn_g_tok += gen_delta_tok
            self._turn_p_sec += prompt_delta_sec
            self._turn_g_sec += gen_delta_sec
        elif self._turn_active:
            dur = max(now - self._turn_start, 0.1)
            if self._turn_g_tok > 0 or self._turn_p_tok > 0:
                self.turn_history.appendleft(
                    {
                        "time": time.strftime("%H:%M:%S"),
                        "p_tok": int(self._turn_p_tok),
                        "g_tok": int(self._turn_g_tok),
                        "p_tps": (self._turn_p_tok / self._turn_p_sec) if self._turn_p_sec > 1e-4 else 0.0,
                        "g_tps": (self._turn_g_tok / self._turn_g_sec) if self._turn_g_sec > 1e-4 else (self._turn_g_tok / dur),
                        "dur": dur,
                    }
                )
            self._turn_active = False

        gpu = hardware.read_gpu_stats()
        sys_info, self.prev_disk = hardware.read_cpu_ram_stats(self.prev_disk)

        vram_pct = (gpu["vram_used_gb"] / gpu["vram_total_gb"] * 100.0) if gpu["vram_total_gb"] > 0 else 0.0
        self.hist_gen.append(self.live_gen_tps)
        self.hist_prompt.append(self.live_prompt_tps)
        self.hist_gpu_busy.append(float(gpu["busy_pct"] or 0.0))
        self.hist_vram_pct.append(vram_pct)
        self.hist_cpu_pct.append(float(sys_info["cpu_pct"] or 0.0))
        self.hist_temp.append(float(gpu["temp_c"] or 0.0))
        self.hist_power.append(float(gpu["power_w"] or 0.0))

        # Refresh heavy tables every 2.5s (VRAM/RAM/CPU processes and llama-server buffers)
        if force_heavy or (now - self._last_heavy_ts) >= 2.5:
            self._last_heavy_ts = now
            self.llm_breakdown = memory.parse_llm_memory_breakdown(constants.CONTAINER_NAME)
            self.vram_procs = hardware.read_vram_processes()
            self.top_ram_procs, self.top_cpu_procs = hardware.read_top_ram_cpu_processes()
            # Under Vulkan inside Docker, /proc/<pid>/fdinfo is owned by root (PermissionError).
            # Inject llama-server using real startup buffers (or GPU delta).
            if not any("llama-server" in (p.get("name") or "") for p in self.vram_procs):
                llama_proc = next((p for p in self.top_ram_procs if "llama-server" in (p.get("name") or "")), None)
                if llama_proc is not None:
                    llm_vram = float(self.llm_breakdown.get("vram_total_mib") or 0.0)
                    src_note = "IA-Local (Docker · buffers reales de arranque)"
                    if llm_vram < 1.0 and gpu.get("vram_used_mib"):
                        other_vram = sum(float(p.get("vram_mib") or 0.0) for p in self.vram_procs)
                        llm_vram = max(0.0, float(gpu["vram_used_mib"]) - other_vram)
                        src_note = "IA-Local (Docker · estimado por delta VRAM)"
                    if llm_vram >= 1.0:
                        self.vram_procs.append(
                            {
                                "pid": llama_proc["pid"],
                                "name": llama_proc["name"],
                                "cmd": src_note,
                                "vram_mib": llm_vram,
                                "gtt_mib": 0.0,
                            }
                        )
                        self.vram_procs.sort(key=lambda x: (x["vram_mib"], x["gtt_mib"]), reverse=True)

        model_path = self._resolve_model_path(state, props)
        gguf = self._get_gguf_meta(model_path)

        return {
            "state": state,
            "props": props or {},
            "slots": slots_list,
            "metrics": metrics,
            "has_metrics": raw_metrics is not None,
            "activity": activity,
            "gguf": gguf,
            "model_path": model_path,
            "gpu": gpu,
            "sys": sys_info,
            "llm_breakdown": self.llm_breakdown,
            "vram_procs": self.vram_procs,
            "top_ram_procs": self.top_ram_procs,
            "top_cpu_procs": self.top_cpu_procs,
        }
