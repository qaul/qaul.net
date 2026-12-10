#!/usr/bin/env python3
"""Measure how many simulated devices this computer can carry.

measure.sh runs this once per size, as root, on a region meshnet-lab has
already applied (villages with no Internet, from make_measure.py).

  run     start the daemons and sample the computer every 5 s: free memory,
          CPU, each qauld's memory and CPU. Wait until every device knows
          everyone in its village ("formed"), hold --steady seconds, then read
          the ping times every device measures to its radio neighbours.
          Writes one JSON. If free memory falls under 10 %, every qauld is
          stopped at once, to keep the computer usable.

  table   print one row per size from those JSON files, and the largest size
          that stayed within the limits below.

A size counts as too much for the computer if any of these fails:
  every device formed within --form-limit;
  at least 20 % of memory still free at its lowest;
  CPU on average at most 80 % busy while the network formed;
  90 % of neighbour pings within 10 ms while steady.
A healthy lab answers in 0.5 to 2 ms, so 10 ms means qaul is waiting for the
CPU. These limits are a first choice, not a rule from qaul's design.

Exit status of run: 0 within the limits, 3 too much (including a daemon
that never answered), 2 stopped for memory; anything else is a failure of
the script itself.

Usage:
    ./measure.py run --roles topologies/measure-200.roles.json --json results/x.json
    ./measure.py table results/measure-*-20261209T120000Z.json
"""

import argparse
import concurrent.futures
import json
import os
import signal
import socket
import statistics
import subprocess
import sys
import threading
import time

from worldlib import load_roles, sphere_members
from lib.network import start_qaul
from lib.node import Node

SAMPLE_S = 5
POLL_S = 10
MEMORY_FLOOR = 0.10            # stop every qauld below this share of free memory
LIMITS = {"mem_free_pct": 20, "cpu_forming_pct": 80, "ping_p90_ms": 10}
TICK = os.sysconf("SC_CLK_TCK")


# ---------------------------------------------------------------- the computer

def meminfo() -> dict:
    out = {}
    with open("/proc/meminfo") as f:
        for line in f:
            key, value = line.split(":", 1)
            if key in ("MemTotal", "MemAvailable"):
                out[key] = int(value.split()[0]) * 1024
    return out


def cpu_times() -> tuple[int, int]:
    """(busy, total) jiffies since boot, all CPUs."""
    with open("/proc/stat") as f:
        fields = [int(x) for x in f.readline().split()[1:]]
    idle = fields[3] + (fields[4] if len(fields) > 4 else 0)
    total = sum(fields[:8])
    return total - idle, total


def qauld_pids(node_ids: list[str]) -> dict[str, int]:
    pids = {}
    for nid in node_ids:
        try:
            with open(f"/tmp/qaul-{nid}.pid") as f:
                pids[nid] = int(f.read().strip())
        except (OSError, ValueError):
            pass
    return pids


def process(pid: int) -> tuple[int, int] | None:
    """(resident bytes, CPU ticks) of one process, or None if it is gone."""
    try:
        with open(f"/proc/{pid}/status") as f:
            rss = next(int(l.split()[1]) * 1024 for l in f if l.startswith("VmRSS:"))
        with open(f"/proc/{pid}/stat") as f:
            after = f.read().rsplit(")", 1)[1].split()
        return rss, int(after[11]) + int(after[12])     # utime + stime
    except (OSError, StopIteration, IndexError, ValueError):
        return None


class Sampler(threading.Thread):
    """Samples the computer every SAMPLE_S seconds until stopped."""

    def __init__(self, node_ids: list[str]):
        super().__init__(daemon=True)
        self.node_ids = node_ids
        self.samples: list[dict] = []
        self.done = threading.Event()
        self.memory_low = threading.Event()

    def run(self) -> None:
        last = None
        while not self.done.is_set():
            t = time.time()
            mem = meminfo()
            busy, total = cpu_times()
            rss, ticks, alive = [], 0, 0
            for pid in qauld_pids(self.node_ids).values():
                p = process(pid)
                if p:
                    rss.append(p[0])
                    ticks += p[1]
                    alive += 1
            s = {"t": t, "mem_total": mem["MemTotal"], "mem_free": mem["MemAvailable"],
                 "load1": os.getloadavg()[0], "qauld": alive,
                 "rss_median": statistics.median(rss) if rss else None,
                 "rss_max": max(rss) if rss else None, "rss_sum": sum(rss),
                 "cpu_busy_pct": None, "qaul_cores": None}
            if last:
                dt = t - last["t"]
                if total > last["total"]:
                    s["cpu_busy_pct"] = round(100 * (busy - last["busy"]) / (total - last["total"]), 1)
                if dt > 0 and ticks >= last["ticks"]:
                    s["qaul_cores"] = round((ticks - last["ticks"]) / TICK / dt, 2)
            last = {"t": t, "busy": busy, "total": total, "ticks": ticks}
            self.samples.append(s)
            if mem["MemAvailable"] < MEMORY_FLOOR * mem["MemTotal"]:
                subprocess.run(["pkill", "-SIGKILL", "-x", "qauld"], capture_output=True)
                self.memory_low.set()
                return
            self.done.wait(SAMPLE_S)


# ------------------------------------------------------------------ the network

def each(node_ids, fn, workers=32) -> dict:
    """fn(Node) on every node in parallel; a node that fails is left out."""
    out = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=min(workers, len(node_ids) or 1)) as pool:
        futures = {pool.submit(fn, Node(nid)): nid for nid in node_ids}
        for fut in concurrent.futures.as_completed(futures):
            try:
                out[futures[fut]] = fut.result()
            except Exception:
                pass
    return out


def lan_rtts_ms(node_ids) -> list[float]:
    """Every ping time devices report to their radio neighbours, in ms."""
    out = []
    for neighbours in each(node_ids, lambda n: n.router_neighbours()).values():
        for n in neighbours.get("lan") or []:
            if isinstance(n.get("rtt"), (int, float)) and n["rtt"] > 0:
                out.append(n["rtt"] / 1000)
    return out


def pct(values, q):
    if not values:
        return None
    values = sorted(values)
    return values[min(len(values) - 1, int(q * len(values)))]


def run(args) -> int:
    roles = load_roles(args.roles)
    node_ids = sorted(roles["nodes"])
    village = sphere_members(roles)
    info = {"devices": len(node_ids), "villages": len(roles["spheres"]),
            "host": socket.gethostname(), "cores": os.cpu_count(),
            "mem_total": meminfo()["MemTotal"], "load_before": os.getloadavg()[0],
            "roles": os.path.basename(args.roles), "limits": LIMITS,
            "form_limit_s": args.form_limit, "steady_s": args.steady}

    sampler = Sampler(node_ids)
    t_start = time.time()
    sampler.start()
    result = {**info, "t_start": t_start, "stopped": None}
    try:
        print(f"starting {len(node_ids)} devices")
        start_qaul()
        # Up = answering with its own account. Polled here rather than with
        # lib.network's waits, so a memory stop ends the wait at once.
        own: dict[str, str] = {}
        deadline = time.time() + args.up_limit
        while len(own) < len(node_ids) and time.time() < deadline:
            if sampler.memory_low.is_set():
                raise RuntimeError("stopped while starting")
            pending = [n for n in node_ids if n not in own]
            own.update(each(pending, lambda n: n.local_user_id()))
            if len(own) < len(node_ids):
                time.sleep(2)
        if len(own) < len(node_ids):
            missing = [roles["nodes"][n]["name"] for n in node_ids if n not in own]
            raise RuntimeError(f"{len(missing)} device(s) never answered in "
                               f"{args.up_limit} s: {', '.join(missing[:5])}")
        result["t_up"] = time.time()
        print(f"  all answering after {result['t_up'] - t_start:.0f} s")
        want = {nid: {own[m] for m in village[nid]} for nid in node_ids}

        formed: dict[str, float] = {}
        progress = []
        deadline = t_start + args.form_limit
        while len(formed) < len(node_ids) and time.time() < deadline:
            if sampler.memory_low.is_set():
                break
            pending = [n for n in node_ids if n not in formed]
            known = each(pending, lambda n: set(n.known_user_ids()))
            now = time.time()
            for nid, users in known.items():
                if want[nid] <= users:
                    formed[nid] = now - t_start
            progress.append({"t": round(now - t_start, 1), "formed": len(formed)})
            print(f"  +{now - t_start:4.0f} s  {len(formed)}/{len(node_ids)} formed", flush=True)
            if len(formed) < len(node_ids):
                time.sleep(POLL_S)
        result["t_formed"] = time.time() if len(formed) == len(node_ids) else None
        result["formed_s"] = {roles["nodes"][n]["name"]: round(s, 1) for n, s in formed.items()}
        result["not_formed"] = sorted(roles["nodes"][n]["name"] for n in node_ids if n not in formed)
        result["progress"] = progress

        if not sampler.memory_low.is_set():
            print(f"steady for {args.steady} s")
            rtts = lan_rtts_ms(node_ids)
            sampler.done.wait(args.steady)
            rtts += lan_rtts_ms(node_ids)
            result["t_steady_end"] = time.time()
            result["ping_ms"] = rtts
    except KeyboardInterrupt:
        result["stopped"] = "interrupted"
        print("interrupted")
    except Exception as e:
        # A daemon that never answered is itself a sign the size is too much;
        # the JSON keeps what was sampled up to here.
        result["error"] = f"{type(e).__name__}: {e}"
        print(f"stopped: {result['error']}")
    finally:
        sampler.done.set()
        sampler.join(timeout=SAMPLE_S + 2)
        result["samples"] = sampler.samples
        if sampler.memory_low.is_set():
            result["stopped"] = "memory ran low"
        result["summary"] = summarise(result)
        with open(args.json, "w") as f:
            json.dump(result, f, indent=1)
        print(row_header())
        print(row(result))
        print(f"wrote {args.json}")

    if result["stopped"] == "interrupted":
        return 130
    if result["stopped"]:
        return 2
    return 0 if result["summary"]["ok"] else 3


# --------------------------------------------------------------------- summary

def summarise(r: dict) -> dict:
    samples = r.get("samples") or []
    t_up = r.get("t_up") or r["t_start"]
    t_form_end = r.get("t_formed") or (r["t_start"] + r["form_limit_s"])
    forming = [s for s in samples if r["t_start"] < s["t"] <= t_form_end]
    steady = [s for s in samples if r.get("t_formed") and s["t"] > r["t_formed"]]

    def mean(rows, key):
        vals = [s[key] for s in rows if s.get(key) is not None]
        return round(statistics.mean(vals), 1) if vals else None

    rtts = r.get("ping_ms") or []
    formed = r.get("formed_s") or {}
    times = sorted(formed.values())
    mem_free_pct = [100 * s["mem_free"] / s["mem_total"] for s in samples]
    last = (steady or samples or [{}])[-1]
    out = {
        "up_s": round(t_up - r["t_start"], 1) if r.get("t_up") else None,
        "formed_all_s": round(times[-1], 1) if times and not r.get("not_formed") else None,
        "formed_half_s": round(times[len(times) // 2], 1) if times else None,
        "not_formed": len(r.get("not_formed") or []),
        "rss_median_mb": round(last["rss_median"] / 2**20) if last.get("rss_median") else None,
        "rss_max_mb": round(max(s["rss_max"] for s in samples if s.get("rss_max")) / 2**20)
                      if any(s.get("rss_max") for s in samples) else None,
        "qaul_memory_gb": round(last.get("rss_sum", 0) / 2**30, 2),
        "mem_free_min_pct": round(min(mem_free_pct), 1) if mem_free_pct else None,
        "cpu_forming_pct": mean(forming, "cpu_busy_pct"),
        "cpu_steady_pct": mean(steady, "cpu_busy_pct"),
        "qaul_cores_steady": mean(steady, "qaul_cores"),
        "load_steady": mean(steady, "load1"),
        "ping_median_ms": round(statistics.median(rtts), 2) if rtts else None,
        "ping_p90_ms": round(pct(rtts, 0.9), 2) if rtts else None,
        "ping_max_ms": round(max(rtts), 2) if rtts else None,
        "pings": len(rtts),
    }
    why = []
    if r.get("stopped"):
        why.append(r["stopped"])
    elif r.get("error"):
        why.append(r["error"].split(": ", 1)[-1][:120])
    elif out["formed_all_s"] is None:
        why.append(f"{out['not_formed'] or 'some'} device(s) not formed in {r['form_limit_s']} s")
    if out["mem_free_min_pct"] is not None and out["mem_free_min_pct"] < LIMITS["mem_free_pct"]:
        why.append(f"memory free fell to {out['mem_free_min_pct']} %")
    if out["cpu_forming_pct"] is not None and out["cpu_forming_pct"] > LIMITS["cpu_forming_pct"]:
        why.append(f"CPU {out['cpu_forming_pct']} % busy while forming")
    if out["ping_p90_ms"] is None and not (r.get("stopped") or r.get("error")):
        why.append("no ping times read")
    elif out["ping_p90_ms"] is not None and out["ping_p90_ms"] > LIMITS["ping_p90_ms"]:
        why.append(f"ping p90 {out['ping_p90_ms']} ms")
    out["ok"] = not why
    out["why"] = why
    return out


def fmt(v, unit="", width=0):
    text = "-" if v is None else f"{v}{unit}"
    return f"{text:>{width}}"


def row_header() -> str:
    return (f"{'devices':>7}  {'formed in':>9}  {'memory/device':>13}  {'memory free':>11}  "
            f"{'CPU forming':>11}  {'CPU steady':>10}  {'ping median/p90':>15}  verdict")


def row(r: dict) -> str:
    s = r["summary"]
    ping = f"{fmt(s['ping_median_ms'])} / {fmt(s['ping_p90_ms'])} ms"
    if s["ok"]:
        verdict = "ok"
    elif r.get("stopped"):
        verdict = "stopped: " + "; ".join(s["why"])
    else:
        verdict = "too much: " + "; ".join(s["why"])
    return (f"{r['devices']:>7}  {fmt(s['formed_all_s'], ' s', 9)}  "
            f"{fmt(s['rss_median_mb'], ' MB', 13)}  {fmt(s['mem_free_min_pct'], ' %', 11)}  "
            f"{fmt(s['cpu_forming_pct'], ' %', 11)}  {fmt(s['cpu_steady_pct'], ' %', 10)}  "
            f"{ping:>15}  {verdict}")


def table(args) -> int:
    results = []
    for path in args.files:
        with open(path) as f:
            results.append(json.load(f))
    if not results:
        print("no results")
        return 1
    results.sort(key=lambda r: r["devices"])
    first = results[0]
    print(f"\nThis computer: {first['host']}, {first['cores']} cores, "
          f"{first['mem_total'] / 2**30:.1f} GB memory\n")
    print(row_header())
    for r in results:
        print(row(r))
    ok = [r["devices"] for r in results if r["summary"]["ok"]]
    print()
    if not ok:
        print(f"It can carry fewer than {results[0]['devices']} devices.")
    elif ok[-1] == results[-1]["devices"]:
        print(f"It can carry at least {ok[-1]} devices. To try more: sudo ./measure.sh "
              f"{ok[-1] + 100} {ok[-1] + 200}")
    else:
        print(f"It can carry about {ok[-1]} devices.")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run")
    r.add_argument("--roles", required=True)
    r.add_argument("--json", required=True)
    r.add_argument("--form-limit", type=int, default=600, help="seconds to form (default 600)")
    r.add_argument("--steady", type=int, default=120, help="seconds held after forming (default 120)")
    r.add_argument("--up-limit", type=int, default=300, help="seconds for every daemon to answer")
    t = sub.add_parser("table")
    t.add_argument("files", nargs="+")
    args = ap.parse_args()
    # A plain kill ends the run the way Ctrl-C does, so the JSON is still written.
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    return run(args) if args.cmd == "run" else table(args)


if __name__ == "__main__":
    sys.exit(main())
