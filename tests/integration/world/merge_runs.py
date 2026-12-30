#!/usr/bin/env python3
"""Join the archives of one run over several computers into one (SCALE.md).

Every computer's `site.sh finish` packs its own archive: its devices' logs,
its results and its roles file. This puts them back together, so the tools
that read one archive (sphere_scan.py, ../lab/overhead.py) read the whole
world, and it checks what no single computer could:

  - every archive is from the same world, with the same roles file, and
    each from a different computer; computers with no archive are named;
  - every computer ran the same commit, with a qauld built after its last
    change to rust/;
  - their clocks agreed (NTP state and offset, as each recorded it), and
    they dialled at the same agreed time;
  - a far end each computer inferred from its own side (the peer id its
    gateways saw on the other end of a link between computers) is that
    node's real id, from the other computer's archive.

Then one line per computer: links up, gateway directories complete, members
who know users outside their sphere, sphere crossings and rejected routing
messages; each computer's load; and, from scale_report.py, the messages
(both ends of every pair joined) and the data use: bytes over the real
Internet and qaul's routing data per device, while the world formed, once it
had settled, and during the messages.

The archives come from other people's computers, so a .tgz is unpacked with
tarfile's "data" filter (no links out, no absolute paths, no devices) and
nothing in it is run.

Usage:
    ./merge_runs.py ARCHIVE_OR_TGZ... [--out DIR]
"""

import argparse
import glob
import hashlib
import json
import os
import re
import shutil
import sys
import tarfile

import scale_report
from siteinfo import load_summary

HERE = os.path.dirname(os.path.abspath(__file__))
RUNS = os.path.join(os.path.dirname(HERE), "runs")
SITE_FILES = ("run.txt", "counters.txt", "counters.json", "sphere-scan.json",
              "decode-failures.txt", "archived_at")


def read_kv(path: str) -> dict:
    out = {}
    if os.path.isfile(path):
        with open(path) as f:
            for line in f:
                if "=" in line:
                    k, v = line.rstrip("\n").split("=", 1)
                    out.setdefault(k, v)
    return out


def sha(path: str) -> str:
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()[:12]


def unpack(path: str, parts: str) -> str:
    """A .tgz -> the archive directory inside it, unpacked under parts/."""
    dest = os.path.join(parts, re.sub(r"\.(tgz|tar\.gz)$", "", os.path.basename(path)))
    if os.path.isdir(dest):
        shutil.rmtree(dest)
    os.makedirs(dest)
    with tarfile.open(path) as t:
        tops = {m.name.split("/", 1)[0] for m in t.getmembers()}
        if len(tops) != 1:
            raise SystemExit(f"{path}: expected one archive directory inside, found {sorted(tops)}")
        t.extractall(dest, filter="data")
    return os.path.join(dest, tops.pop())


def offset_seconds(text: str) -> float | None:
    """chrony's "0.000012 seconds fast of NTP time" or timesyncd's "+1.234ms"."""
    m = re.match(r"\s*([\d.]+) seconds (fast|slow)", text or "")
    if m:
        return float(m.group(1)) * (1 if m.group(2) == "fast" else -1)
    m = re.match(r"\s*([+-]?[\d.]+)(us|µs|ms|s)\b", text or "")
    if m:
        return float(m.group(1)) * {"us": 1e-6, "µs": 1e-6, "ms": 1e-3, "s": 1.0}[m.group(2)]
    return None


def load(archive: str) -> dict:
    run = read_kv(os.path.join(archive, "run.txt"))
    if not run.get("SITE"):
        raise SystemExit(f"{archive}: not from site.sh (run.txt has no SITE)")
    roles_path = os.path.join(archive, "roles.json")
    if not os.path.isfile(roles_path):
        raise SystemExit(f"{archive}: no roles.json")
    with open(roles_path) as f:
        roles = json.load(f)
    checks = []
    for p in glob.glob(os.path.join(archive, "results", "world-check-*.json")):
        with open(p) as f:
            c = json.load(f)
        if c.get("side") == run["SITE"]:
            checks.append((os.path.getmtime(p), c))
    nodes = sorted(d for d in os.listdir(archive)
                   if os.path.isfile(os.path.join(archive, d, "qauld.err.gz")))
    decode = None  # "ID COUNT" per device with any, then "total N" (site.sh finish)
    path = os.path.join(archive, "decode-failures.txt")
    if os.path.isfile(path):
        with open(path) as f:
            decode = next((l.split()[1] for l in f if l.startswith("total ")), None)
    load_files = sorted(glob.glob(os.path.join(archive, "results", "site-load-*.txt")))
    load_sum = load_summary(load_files[-1]) if load_files else None
    msgs, snaps = scale_report.load_site_files(os.path.join(archive, "results"))
    scan = None
    if os.path.isfile(os.path.join(archive, "sphere-scan.json")):
        with open(os.path.join(archive, "sphere-scan.json")) as f:
            scan = json.load(f)
    return {"path": archive, "run": run, "roles": roles, "roles_sha": sha(roles_path),
            "check": max(checks, key=lambda x: x[0])[1] if checks else None,
            "nodes": nodes, "decode": int(decode) if decode is not None else None,
            "scan": scan, "load": load_sum, "messages": msgs, "bytes": snaps}


def node_ids(archive: str, nid: str) -> dict:
    return read_kv(os.path.join(archive, nid, "ids.txt"))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("archives", nargs="+", help="each computer's archive: a directory or its .tgz")
    ap.add_argument("--out", help=f"where to write the merged archive (default {RUNS}/<world>-merged-<start>)")
    args = ap.parse_args()

    parts = os.path.join(RUNS, ".merge-parts")
    dirs = []
    for a in args.archives:
        if os.path.isdir(a):
            dirs.append(os.path.abspath(a))
        elif a.endswith((".tgz", ".tar.gz")):
            dirs.append(unpack(a, parts))
        else:
            raise SystemExit(f"{a}: not a directory or a .tgz")
    runs = [load(d) for d in dirs]

    problems, warnings = [], []
    world = {r["run"].get("WORLD") for r in runs}
    if len(world) != 1:
        raise SystemExit(f"the archives are from different worlds: {sorted(world)}")
    world = world.pop()
    if len({r["roles_sha"] for r in runs}) != 1:
        raise SystemExit("the archives' roles files differ: the computers generated "
                         "different worlds (different commits?)")
    roles = runs[0]["roles"]
    by_site = {}
    for r in runs:
        s = r["run"]["SITE"]
        if s in by_site:
            raise SystemExit(f"two archives from {s}: {by_site[s]['path']} and {r['path']}")
        by_site[s] = r
    missing_sites = [s for s in roles["sites"] if s not in by_site]
    if missing_sites:
        warnings.append(f"no archive from {', '.join(missing_sites)}")

    # Each computer's devices are its own and nobody else's.
    seen = {}
    for s, r in by_site.items():
        want = {nid for nid, m in roles["nodes"].items() if m["site"] == s}
        stray = sorted(set(r["nodes"]) - want)
        if stray:
            problems.append(f"{s}: logs of devices that belong elsewhere: {', '.join(stray[:8])}")
        lost = sorted(want - set(r["nodes"]))
        if lost:
            problems.append(f"{s}: no log from {len(lost)} of its devices: "
                            + ", ".join(roles["nodes"][n]["name"] for n in lost[:8]))
        for nid in r["nodes"]:
            if nid in seen:
                problems.append(f"device {nid} is in both {seen[nid]} and {s}")
            seen[nid] = s

    # Same code everywhere, clocks right, one agreed dial time. Two computers'
    # builds of one commit never match byte for byte (rustc embeds the paths
    # it built from), so the binaries can't be compared: each must only be
    # newer than the last change to rust/ (site.sh records QAULD_STALE).
    # Each checkout abbreviates the hash to its own length (321892b7 on one,
    # 321892b71 on another), so the same commit means: every hash is a prefix
    # of the longest, and none has uncommitted changes.
    revs = {s: r["run"].get("GIT_REV", "?") for s, r in by_site.items()}
    bare = {s: v.removesuffix("-dirty") for s, v in revs.items()}
    longest = max(bare.values(), key=len)
    if any(not longest.startswith(v) for v in bare.values()):
        problems.append("not the same commit everywhere: "
                        + ", ".join(f"{s} {v}" for s, v in revs.items()))
    dirty = [s for s, v in revs.items() if v.endswith("-dirty")]
    if dirty:
        problems.append(f"uncommitted changes in the checkout of: {', '.join(dirty)}")
    for s, r in by_site.items():
        if r["run"].get("QAULD_STALE") == "1":
            problems.append(f"{s}: qauld was built before the last change to rust/ "
                            f"(built {r['run'].get('QAULD_BUILT', '?')})")
    for s, r in by_site.items():
        if r["run"].get("NTP_SYNCED") != "yes":
            warnings.append(f"{s}: clock not known to be synced ({r['run'].get('NTP_SYNCED', '?')})")
        off = offset_seconds(r["run"].get("CLOCK_OFFSET", ""))
        if off is not None and abs(off) > 0.5:
            warnings.append(f"{s}: clock {off:+.3f} s off NTP when it came up")
    t0s = {s: r["check"]["t0"] for s, r in by_site.items() if r["check"]}
    if len({round(t) for t in t0s.values()}) > 1:
        problems.append("the computers dialled at different agreed times: "
                        + ", ".join(f"{s} {t:.0f}" for s, t in t0s.items()))

    # A far end, as one computer saw it, against its real id.
    far_checked = 0
    for s, r in by_site.items():
        for far_name, peer in ((r["check"] or {}).get("wiring", {}).get("far_peers") or {}).items():
            nid = roles["by_name"].get(far_name)
            owner = roles["nodes"][nid]["site"] if nid else None
            if owner not in by_site:
                continue
            real = node_ids(by_site[owner]["path"], nid).get("node_id")
            if real is None:
                continue
            far_checked += 1
            if real != peer:
                problems.append(f"{s} saw {far_name} as {peer[:16]}..., but {far_name} on "
                                f"{owner} is {real[:16]}...")

    started = sorted(r["run"].get("STARTED", "") for r in runs)
    stamp = re.sub(r"[-:]", "", started[0]).replace(".", "")[:15] + "Z" if started[0] else "unknown"
    out = os.path.abspath(args.out or os.path.join(RUNS, f"{world}-merged-{stamp}"))
    if os.path.exists(out):
        raise SystemExit(f"{out} exists already; remove it or give --out")
    os.makedirs(os.path.join(out, "results"))
    for s, r in by_site.items():
        for nid in r["nodes"]:
            shutil.copytree(os.path.join(r["path"], nid), os.path.join(out, nid))
        os.makedirs(os.path.join(out, "sites", s))
        for f in SITE_FILES:
            if os.path.isfile(os.path.join(r["path"], f)):
                shutil.copy2(os.path.join(r["path"], f), os.path.join(out, "sites", s, f))
        for p in glob.glob(os.path.join(r["path"], "results", "*")):
            dest = os.path.join(out, "results", os.path.basename(p))
            if os.path.exists(dest) and sha(dest) != sha(p):
                dest = os.path.join(out, "results", f"{s}--{os.path.basename(p)}")
            shutil.copy2(p, dest)
    shutil.copy2(os.path.join(runs[0]["path"], "roles.json"), os.path.join(out, "roles.json"))
    with open(os.path.join(out, "run.txt"), "w") as f:
        f.write(f"TAG={world}-merged\nSTARTED={started[0]}\nNODES={len(seen)}\nARM=v2\n"
                f"HYBRID=1\nWORLD={world}\nSITES={','.join(by_site)}\n")

    # One line per computer.
    rows = []
    for s in roles["sites"]:
        r = by_site.get(s)
        if r is None:
            rows.append({"site": s, "missing": True})
            continue
        c = r["check"] or {}
        w = c.get("wiring") or {}
        dirs_ = c.get("directory") or {}
        done = c.get("directory_complete_at_s") or {}
        rows.append({
            "site": s, "devices": len(r["nodes"]), "of": roles["sites"][s]["nodes"],
            "commit": r["run"].get("GIT_REV", "?"), "qauld": r["run"].get("QAULD_SHA", "?"),
            "links": f"{w.get('links_up', '?')}/{w.get('links_planned', '?')}",
            "missing_links": w.get("missing_links") or [],
            "directory": f"{sum(1 for d in dirs_.values() if d.get('complete'))}/{len(dirs_)}",
            "directory_last_s": max(done.values()) if done and len(done) == len(dirs_) else None,
            "leaks": len((c.get("containment") or {}).get("members_with_foreign_users") or {}),
            "crossings": len(c.get("sphere_crossings") or []),
            "scan_ok": (r["scan"] or {}).get("ok"),
            "rejected": r["decode"],
            "check_ok": c.get("ok"),
            "clock": r["run"].get("CLOCK_OFFSET", "?"),
            "load": r["load"],
        })
    # Messages: both halves of every pair. A computer without its half, when
    # another has one, ran dial with -m 0 or stopped before the messages.
    files = {s: r["messages"] for s, r in by_site.items() if r["messages"]}
    pairs, minfo = scale_report.join_pairs(files, problems)
    if files:
        for s in by_site:
            if s not in files:
                warnings.append(f"{s}: no message results (dial -m 0, or stopped before them)")
        with open(os.path.join(out, "results", "messages.json"), "w") as f:
            json.dump({"info": minfo, "pairs": pairs}, f, indent=1)
    checks = [r["check"] for r in by_site.values() if r["check"]]

    summary = {"world": world, "out": out, "sites": rows, "problems": problems,
               "warnings": warnings, "far_ends_checked": far_checked}
    if pairs:
        d, n, wrong = scale_report.message_verdict(pairs, minfo["messages"])
        summary["messages"] = {"delivered": d, "sent": n, "pairs_wrong": wrong}
    with open(os.path.join(out, "summary.json"), "w") as f:
        json.dump(summary, f, indent=1)

    print(f"{world}: {len(seen)} devices from {len(by_site)} of {len(roles['sites'])} computers "
          f"-> {out}")
    print(f"{'computer':<9} {'devices':>9}  {'commit':<14} {'links':>9}  {'directories':>11}  "
          f"{'complete by':>11}  {'leaks':>5}  {'spheres':<7}  {'rejected':>8}  check")
    for x in rows:
        if x.get("missing"):
            print(f"{x['site']:<9} {'no archive':>9}")
            continue
        when = f"+{x['directory_last_s']:.0f} s" if x["directory_last_s"] is not None else "-"
        spheres = "ok" if not x["crossings"] and x["scan_ok"] is not False else "MERGED"
        print(f"{x['site']:<9} {x['devices']:>4}/{x['of']:<4}  {x['commit']:<14} {x['links']:>9}  "
              f"{x['directory']:>11}  {when:>11}  {x['leaks']:>5}  {spheres:<7}  "
              f"{x['rejected'] if x['rejected'] is not None else '?':>8}  "
              f"{'passed' if x['check_ok'] else 'FAILED' if x['check_ok'] is False else '-'}")
        for m in x["missing_links"][:6]:
            print(f"{'':<11}missing: {m}")
    loads = [x for x in rows if not x.get("missing") and x.get("load")]
    if loads:
        print(f"\nload on each computer, from up to finish (site.sh's recorder, every 30 s):")
        print(f"{'computer':<9} {'cores':>5}  {'load max':>8}  {'memory free, least':>19}  "
              f"{'qaul, most':>10}  {'a device':>8}")
        for x in loads:
            l = x["load"]
            print(f"{x['site']:<9} {l['cores'] or '?':>5}  {l['load_max']:>8.1f}  "
                  f"{str(l['mem_avail_min_gb']) + ' of ' + str(l['mem_total_gb']) + ' GB':>19}  "
                  f"{str(l['qaul_max_gb']) + ' GB':>10}  "
                  f"{str(l['qaul_per_device_mb'] or '?') + ' MB':>8}")
    clocks = {s: r["run"].get("CLOCK_OFFSET", "?") for s, r in by_site.items()}
    for line in scale_report.message_lines(pairs, minfo, clocks):
        print(line)
    for line in scale_report.internet_lines({s: r["bytes"] for s, r in by_site.items()}):
        print(line)
    windows = scale_report.windows_of(checks, minfo)
    if windows:
        print(f"\nreading qaul's traffic counters from {len(seen)} logs ...", flush=True)
        for line in scale_report.per_device_lines(out, windows):
            print(line)
    print(f"\nfar ends checked against their real ids: {far_checked}")
    if pairs:
        d, n, wrong = scale_report.message_verdict(pairs, minfo["messages"])
        print(f"messages: {d} of {n} arrived"
              + (f"; {wrong} pair(s) went wrong (listed above)" if wrong else ""))
    for w in warnings:
        print(f"warning: {w}")
    for p in problems:
        print(f"PROBLEM: {p}")
    print(f"\nnext: ./sphere_scan.py {out}   and   ../lab/overhead.py {out}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
