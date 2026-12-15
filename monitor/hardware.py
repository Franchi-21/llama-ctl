"""GPU, CPU, RAM, disk, and process telemetry readers."""

from __future__ import annotations

import glob
import os
import re
import subprocess
import time
from pathlib import Path
from typing import Any

try:
    import psutil
except ImportError:
    psutil = None

from . import formatting


def _parse_active_dpm_clock(path: Path) -> str | None:
    if not path.is_file():
        return None
    try:
        for line in path.read_text(errors="ignore").splitlines():
            if "*" in line:
                m = re.search(r"(\d+\s*Mhz)", line, re.IGNORECASE)
                if m:
                    return m.group(1)
    except OSError:
        pass
    return None


def read_gpu_stats() -> dict[str, Any]:
    """Read detailed GPU metrics (AMD/Intel sysfs DRM or nvidia-smi)."""
    stats: dict[str, Any] = {
        "available": False,
        "vendor": "GPU",
        "vram_used_mib": 0,
        "vram_total_mib": 0,
        "gtt_used_mib": 0,
        "gtt_total_mib": 0,
        "vram_used_gb": 0.0,
        "vram_total_gb": 0.0,
        "gtt_used_gb": 0.0,
        "gtt_total_gb": 0.0,
        "busy_pct": None,
        "temp_c": None,
        "temp_junction_c": None,
        "temp_mem_c": None,
        "fan_rpm": None,
        "power_w": None,
        "power_cap_w": None,
        "sclk": None,
        "mclk": None,
    }

    for total_path in sorted(glob.glob("/sys/class/drm/card*/device/mem_info_vram_total")):
        dev_dir = Path(total_path).parent
        try:
            total_b = int(Path(total_path).read_text().strip())
            if total_b < 512 * 1024 * 1024:
                continue
            used_p = dev_dir / "mem_info_vram_used"
            used_b = int(used_p.read_text().strip()) if used_p.is_file() else 0
            stats["available"] = True
            stats["vram_total_mib"] = int(round(total_b / (1024**2)))
            stats["vram_used_mib"] = int(round(used_b / (1024**2)))
            stats["vram_total_gb"] = total_b / (1024**3)
            stats["vram_used_gb"] = used_b / (1024**3)

            gtt_tot_p = dev_dir / "mem_info_gtt_total"
            gtt_use_p = dev_dir / "mem_info_gtt_used"
            if gtt_tot_p.is_file():
                gt_b = int(gtt_tot_p.read_text().strip())
                stats["gtt_total_mib"] = int(round(gt_b / (1024**2)))
                stats["gtt_total_gb"] = gt_b / (1024**3)
            if gtt_use_p.is_file():
                gu_b = int(gtt_use_p.read_text().strip())
                stats["gtt_used_mib"] = int(round(gu_b / (1024**2)))
                stats["gtt_used_gb"] = gu_b / (1024**3)

            busy_p = dev_dir / "gpu_busy_percent"
            if busy_p.is_file():
                stats["busy_pct"] = float(busy_p.read_text().strip())

            stats["sclk"] = _parse_active_dpm_clock(dev_dir / "pp_dpm_sclk")
            stats["mclk"] = _parse_active_dpm_clock(dev_dir / "pp_dpm_mclk")

            vendor_p = dev_dir / "vendor"
            if vendor_p.is_file():
                vid = vendor_p.read_text().strip().lower()
                if vid == "0x1002":
                    stats["vendor"] = "AMD GPU"
                elif vid == "0x8086":
                    stats["vendor"] = "Intel GPU"

            for hwmon in sorted(dev_dir.glob("hwmon/hwmon*")):
                for idx_n, field in ((1, "temp_c"), (2, "temp_junction_c"), (3, "temp_mem_c")):
                    tp = hwmon / f"temp{idx_n}_input"
                    if tp.is_file() and stats[field] is None:
                        try:
                            stats[field] = int(tp.read_text().strip()) / 1000.0
                        except ValueError:
                            pass
                fan_p = hwmon / "fan1_input"
                if fan_p.is_file() and stats["fan_rpm"] is None:
                    try:
                        stats["fan_rpm"] = int(fan_p.read_text().strip())
                    except ValueError:
                        pass
                p1 = hwmon / "power1_average"
                if not p1.is_file():
                    p1 = hwmon / "power1_input"
                if p1.is_file() and stats["power_w"] is None:
                    try:
                        stats["power_w"] = int(p1.read_text().strip()) / 1_000_000.0
                    except ValueError:
                        pass
                pcap = hwmon / "power1_cap"
                if pcap.is_file() and stats["power_cap_w"] is None:
                    try:
                        stats["power_cap_w"] = int(pcap.read_text().strip()) / 1_000_000.0
                    except ValueError:
                        pass
            return stats
        except Exception:
            continue

    try:
        out = subprocess.check_output(
            [
                "nvidia-smi",
                "--query-gpu=name,memory.used,memory.total,utilization.gpu,temperature.gpu,power.draw,power.limit",
                "--format=csv,noheader,nounits",
            ],
            stderr=subprocess.DEVNULL,
            timeout=0.6,
            text=True,
        ).strip()
        if out:
            cols = [c.strip() for c in out.splitlines()[0].split(",")]
            if len(cols) >= 6:
                stats["available"] = True
                stats["vendor"] = cols[0] or "NVIDIA GPU"
                stats["vram_used_mib"] = int(round(float(cols[1])))
                stats["vram_total_mib"] = int(round(float(cols[2])))
                stats["vram_used_gb"] = float(cols[1]) / 1024.0
                stats["vram_total_gb"] = float(cols[2]) / 1024.0
                stats["busy_pct"] = float(cols[3])
                stats["temp_c"] = float(cols[4])
                try:
                    stats["power_w"] = float(cols[5])
                except ValueError:
                    pass
                if len(cols) >= 7:
                    try:
                        stats["power_cap_w"] = float(cols[6])
                    except ValueError:
                        pass
                return stats
    except Exception:
        pass

    return stats


def read_cpu_ram_stats(prev_disk: tuple[float, int, int] | None = None) -> tuple[dict[str, Any], tuple[float, int, int] | None]:
    now = time.monotonic()
    new_disk = prev_disk
    disk_r_mbs = 0.0
    disk_w_mbs = 0.0

    if psutil is not None:
        vm = psutil.virtual_memory()
        sw = psutil.swap_memory()
        per_cpu = psutil.cpu_percent(interval=None, percpu=True)
        cpu_avg = sum(per_cpu) / len(per_cpu) if per_cpu else psutil.cpu_percent(interval=None)
        freq = psutil.cpu_freq()
        try:
            dio = psutil.disk_io_counters()
            if dio is not None:
                if prev_disk is not None:
                    dt = max(now - prev_disk[0], 1e-3)
                    disk_r_mbs = max(0.0, (dio.read_bytes - prev_disk[1]) / (1024**2) / dt)
                    disk_w_mbs = max(0.0, (dio.write_bytes - prev_disk[2]) / (1024**2) / dt)
                new_disk = (now, dio.read_bytes, dio.write_bytes)
        except Exception:
            pass
        return (
            {
                "cpu_pct": cpu_avg,
                "per_cpu": per_cpu,
                "cpu_freq_mhz": freq.current if freq else None,
                "cores_phys": psutil.cpu_count(logical=False) or 0,
                "cores_log": psutil.cpu_count(logical=True) or 0,
                "ram_used_gb": vm.used / (1024**3),
                "ram_total_gb": vm.total / (1024**3),
                "ram_pct": vm.percent,
                "swap_used_gb": sw.used / (1024**3),
                "swap_total_gb": sw.total / (1024**3),
                "swap_pct": sw.percent,
                "disk_r_mbs": disk_r_mbs,
                "disk_w_mbs": disk_w_mbs,
            },
            new_disk,
        )

    mem_total = mem_avail = 0
    try:
        for line in Path("/proc/meminfo").read_text().splitlines():
            if line.startswith("MemTotal:"):
                mem_total = int(line.split()[1]) * 1024
            elif line.startswith("MemAvailable:"):
                mem_avail = int(line.split()[1]) * 1024
    except OSError:
        pass
    used = max(mem_total - mem_avail, 0)
    pct = (used / mem_total * 100.0) if mem_total else 0.0
    return (
        {
            "cpu_pct": 0.0,
            "per_cpu": [],
            "cpu_freq_mhz": None,
            "cores_phys": os.cpu_count() or 0,
            "cores_log": os.cpu_count() or 0,
            "ram_used_gb": used / (1024**3),
            "ram_total_gb": mem_total / (1024**3),
            "ram_pct": pct,
            "swap_used_gb": 0.0,
            "swap_total_gb": 0.0,
            "swap_pct": 0.0,
            "disk_r_mbs": 0.0,
            "disk_w_mbs": 0.0,
        },
        new_disk,
    )


def read_vram_processes() -> list[dict[str, Any]]:
    """List system processes using VRAM/GTT by exact name (DRM fdinfo + nvidia-smi)."""
    procs: list[dict[str, Any]] = []

    # 1. Linux DRM fdinfo (AMD amdgpu / Intel xe/i915)
    seen_clients: set[tuple[int, str]] = set()
    by_pid: dict[int, dict[str, Any]] = {}
    try:
        for pid_dir in Path("/proc").iterdir():
            if not pid_dir.name.isdigit():
                continue
            pid = int(pid_dir.name)
            fdinfo_dir = pid_dir / "fdinfo"
            if not fdinfo_dir.is_dir():
                continue
            try:
                fd_entries = list(fdinfo_dir.iterdir())
            except PermissionError:
                continue
            except OSError:
                continue

            for fdi in fd_entries:
                try:
                    txt = fdi.read_text(errors="ignore")
                except OSError:
                    continue
                if "drm-memory-vram:" not in txt and "drm-memory-gtt:" not in txt:
                    continue
                cid_m = re.search(r"drm-client-id:\s*(\S+)", txt)
                cid = cid_m.group(1) if cid_m else fdi.name
                if (pid, cid) in seen_clients:
                    continue
                seen_clients.add((pid, cid))

                vram_mib = 0.0
                gtt_mib = 0.0
                vm = re.search(r"drm-memory-vram:\s*([0-9.]+)\s*([A-Za-z]+)", txt)
                if vm:
                    vram_mib = formatting._parse_size_to_mib(vm.group(1), vm.group(2))
                gm = re.search(r"drm-memory-gtt:\s*([0-9.]+)\s*([A-Za-z]+)", txt)
                if gm:
                    gtt_mib = formatting._parse_size_to_mib(gm.group(1), gm.group(2))

                if vram_mib < 0.5 and gtt_mib < 0.5:
                    continue

                if pid not in by_pid:
                    try:
                        name = (pid_dir / "comm").read_text(errors="ignore").strip()
                    except OSError:
                        name = f"pid-{pid}"
                    try:
                        cmd = (pid_dir / "cmdline").read_bytes().replace(b"\x00", b" ").decode("utf-8", "ignore").strip()
                    except OSError:
                        cmd = ""
                    by_pid[pid] = {
                        "pid": pid,
                        "name": name,
                        "cmd": cmd[:60],
                        "vram_mib": 0.0,
                        "gtt_mib": 0.0,
                    }
                by_pid[pid]["vram_mib"] += vram_mib
                by_pid[pid]["gtt_mib"] += gtt_mib
    except Exception:
        pass

    # 1b. Linux KFD sysfs (ROCm/HIP processes such as llama-server in Docker)
    kfd_proc = Path("/sys/class/kfd/kfd/proc")
    if kfd_proc.is_dir():
        try:
            for pdir in kfd_proc.iterdir():
                if not pdir.name.isdigit():
                    continue
                pid = int(pdir.name)
                kfd_vram_b = 0
                for vf in pdir.glob("vram_*"):
                    try:
                        kfd_vram_b += int(vf.read_text().strip())
                    except Exception:
                        pass
                kfd_mib = kfd_vram_b / (1024.0 * 1024.0)
                if kfd_mib < 0.5:
                    continue
                if pid not in by_pid:
                    proc_dir = Path(f"/proc/{pid}")
                    try:
                        name = (proc_dir / "comm").read_text(errors="ignore").strip()
                    except OSError:
                        name = f"pid-{pid}"
                    try:
                        cmd = (proc_dir / "cmdline").read_bytes().replace(b"\x00", b" ").decode("utf-8", "ignore").strip()
                    except OSError:
                        cmd = ""
                    by_pid[pid] = {
                        "pid": pid,
                        "name": name,
                        "cmd": cmd[:60],
                        "vram_mib": 0.0,
                        "gtt_mib": 0.0,
                    }
                by_pid[pid]["vram_mib"] = max(by_pid[pid]["vram_mib"], kfd_mib)
        except Exception:
            pass

    if by_pid:
        procs = sorted(by_pid.values(), key=lambda x: (x["vram_mib"], x["gtt_mib"]), reverse=True)
        return procs[:15]

    # 2. Fallback NVIDIA
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-compute-apps=pid,process_name,used_memory", "--format=csv,noheader,nounits"],
            stderr=subprocess.DEVNULL,
            timeout=0.6,
            text=True,
        ).strip()
        for line in out.splitlines():
            cols = [c.strip() for c in line.split(",")]
            if len(cols) >= 3:
                procs.append(
                    {
                        "pid": int(cols[0]),
                        "name": Path(cols[1]).name,
                        "cmd": cols[1][:60],
                        "vram_mib": float(cols[2]),
                        "gtt_mib": 0.0,
                    }
                )
        procs.sort(key=lambda x: x["vram_mib"], reverse=True)
    except Exception:
        pass
    return procs[:15]


def read_top_ram_cpu_processes() -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Return (top_ram, top_cpu) with name, PID, RSS MiB, RAM %, CPU %, and thread count."""
    if psutil is None:
        return [], []
    rows: list[dict[str, Any]] = []
    for p in psutil.process_iter(["pid", "name", "memory_info", "memory_percent", "cpu_percent", "num_threads"]):
        try:
            info = p.info
            mem = info.get("memory_info")
            rss_mib = (mem.rss / (1024**2)) if mem else 0.0
            rows.append(
                {
                    "pid": info["pid"],
                    "name": info.get("name") or f"pid-{info['pid']}",
                    "rss_mib": rss_mib,
                    "ram_pct": float(info.get("memory_percent") or 0.0),
                    "cpu_pct": float(info.get("cpu_percent") or 0.0),
                    "threads": int(info.get("num_threads") or 0),
                }
            )
        except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
            continue
    top_ram = sorted(rows, key=lambda x: x["rss_mib"], reverse=True)[:12]
    top_cpu = sorted(rows, key=lambda x: x["cpu_pct"], reverse=True)[:12]
    return top_ram, top_cpu
