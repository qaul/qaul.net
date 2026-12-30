#!/usr/bin/env python3
"""Per-node router_v2 overhead, by message kind, from a lab archive.

Reads the `router_v2 TRAFFIC` lines libqaul writes every 5 s at debug level
(router_v2/traffic.rs), so the lab must run with libqaul::router_v2=debug. Each line holds a node's cumulative totals since start-up, one
cell per direction, transport and kind:

    out.lan.update_relay=<msgs>,<bytes>,<mappings>,<entries>
    in.internet.profile_request.transit=...

so the traffic of any window is the difference of two lines. Nothing is
recomputed from message sizes: every byte was counted as it was queued for, or
handed up by, a transport.

What is counted: §8.1's five routing message types, with ROUTING_UPDATE split
into origin and relay (§7.1), and §11.3's six management bodies, split into a
node's own and those it only forwards (transit). Bytes are application bytes:
the §8.2 header plus payload, or the encoded management envelope. Not counted:
chat, the feed, libp2p pings/identify/mDNS, and libp2p's own per-message cost.

That last cost dominates small messages, so a labelled ESTIMATE of wire bytes is
added: app bytes + messages x a fixed per-message cost. The defaults come from
the 2026-11-07 capture (REPORT-v1-vs-v2.md, "Why v2 costs more on the wire"):
933 wire bytes per frame over TCP for a 28-byte payload, both ends together,
so 905 per message on LAN; about 575 over QUIC from a 10 s capture, so ~548 on
the Internet. They are estimates from one node's capture, not measurements of
this run. BLE gets no estimate.

Phases are cut from what the archive already holds:
  bring-up        first line to the first Internet dial (LAN only)
  formation       the dial (world-check t0) to the check's verdict
  join-<step>     stagger runs: one community's dial to the next's
  quiet           run.sh -q: the steady-state window
  settled         a scale run (site.sh): the last computer's verdict to the
                  messages, the baseline for...
  messages        ...scale_traffic.py's messages, every computer's together
  <scenario>:<p>  scenario.py's phases (baseline, fault, recovery, ...)
  <scenario>:event  every phase after the baseline, as one window
  whole           first line to last line
Each node's window uses its own lines at or before each boundary, so a
boundary is placed to within one 5 s line; rates use the lines' own times.

For a scenario, each node's traffic in a phase is compared with what it would
have sent at its baseline rate: extra = traffic - rate x duration. The quiet
window is the baseline when the run has one, else the scenario's own baseline.

Groups: role (member, gateway, server, remote) x link (lan, internet, ble), so
a gateway's LAN side and Internet side are reported apart. Per kind: median,
p90 and max over the group's nodes, zeros included, naming the max node.

--nodes adds a table of every node for each phase, and --csv writes the same
rows (one per node and phase) for a spreadsheet.

Usage:
    lab/overhead.py ../runs/<archive> [--phase NAME ...] [--top 10] [--nodes]
                    [--wire-lan 905] [--wire-internet 548] [--csv out.csv] [--json out.json]
"""

import argparse
import csv
import glob
import gzip
import json
import math
import os
import re
import sys
from collections import defaultdict

ROUTING = ["update_origin", "update_relay", "index_dump", "node_manifest", "manifest_delta",
           "manifest_request", "routing_unparsed"]
MANAGEMENT = ["profile_request", "profile_response", "delegation_subscribe",
              "delegation_subscribe_ack", "delegation_revoke", "delegation_revoke_ack",
              "management_unparsed"]
CATEGORY = {"update_origin": "steady", "update_relay": "steady",
            "index_dump": "resync", "node_manifest": "resync", "manifest_delta": "resync",
            "manifest_request": "resync", "routing_unparsed": "unparsed",
            "management_unparsed": "unparsed"}
CATEGORIES = ["steady", "resync", "mgmt-own", "mgmt-transit", "unparsed"]
LINKS = ["lan", "internet", "ble"]
ROLES = ["member", "gateway", "server", "remote"]

# a node whose in+out moved less than this against its baseline is not listed
MIN_CHANGE_B = 100
# libqaul writes a TRAFFIC line this often (traffic.rs TRAFFIC_LOG_INTERVAL_MS)
LINE_INTERVAL_S = 5.0
# things find_phases() wants said in the header
NOTES: list = []

LINE = re.compile(r"router_v2 TRAFFIC v=(\d+) ms=(\d+)(.*)$")
FIELD = re.compile(r"(\S+)=(\d+),(\d+),(\d+),(\d+)")


# ---------------------------------------------------------------- reading


def parse_label(label: str):
    """'out.lan.profile_request.transit' -> ('out', 'lan', 'profile_request', True)"""
    parts = label.split(".")
    transit = parts[-1] == "transit"
    if transit:
        parts = parts[:-1]
    if len(parts) != 3:
        return None
    return parts[0], parts[1], parts[2], transit


def read_series(path: str) -> list:
    """[(epoch_s, {label: (msgs, bytes, mappings, entries)})] in log order."""
    opener = gzip.open if path.endswith(".gz") else open
    out = []
    with opener(path, "rt", errors="replace") as f:
        for line in f:
            if "router_v2 TRAFFIC" not in line:
                continue
            m = LINE.search(line.rstrip("\n"))
            if not m:
                continue
            if m.group(1) != "1":
                sys.exit(f"{path}: TRAFFIC line format v={m.group(1)}, this script reads v=1")
            cells = {f.group(1): tuple(int(f.group(i)) for i in range(2, 6))
                     for f in FIELD.finditer(m.group(3))}
            out.append((int(m.group(2)) / 1000.0, cells))
    return out


def resets(series: list) -> list:
    """Times at which some cumulative counter went down: the node restarted."""
    at = []
    for (_, a), (t, b) in zip(series, series[1:]):
        if any(b.get(k, (0,) * 4)[i] < v[i] for k, v in a.items() for i in range(4)):
            at.append(t)
    return at


def load_archive(archive: str) -> tuple[dict, dict]:
    roles_path = os.path.join(archive, "roles.json")
    if not os.path.exists(roles_path):
        sys.exit(f"{archive}: no roles.json")
    with open(roles_path) as f:
        roles = json.load(f)
    nodes = {}
    for nid, info in roles["nodes"].items():
        paths = [os.path.join(archive, "far", info["name"], "qauld.err"),  # hybrid: the real one
                 os.path.join(archive, nid, "qauld.err.gz")]
        for p in paths:
            if os.path.exists(p):
                series = read_series(p)
                if series:
                    nodes[nid] = {"name": info["name"], "role": info["role"],
                                  "community": info.get("community"), "series": series,
                                  "resets": resets(series), "source": p}
                    break
    return roles, nodes


# ---------------------------------------------------------------- phases


def results(archive: str, prefix: str) -> list:
    out = []
    for p in sorted(glob.glob(os.path.join(archive, "results", f"{prefix}-*.json"))):
        with open(p) as f:
            out.append(json.load(f))
    return out


def find_phases(archive: str, nodes: dict) -> list:
    """[(name, start, end)] in epoch seconds, in time order."""
    first = min(n["series"][0][0] for n in nodes.values())
    last = max(n["series"][-1][0] for n in nodes.values())
    phases = []
    checks = results(archive, "world-check")
    staggers = results(archive, "stagger")
    check_end = None
    if checks:  # a scale run has one per computer: the last verdict ends forming
        check_end = max(c["t0"] + c.get("judged_at_s", 0) for c in checks)
    first_dial = None
    if staggers:
        s = staggers[-1]
        steps = s["events"]
        first_dial = steps[0]["t_abs"]
        for i, e in enumerate(steps):
            end = steps[i + 1]["t_abs"] if i + 1 < len(steps) else (check_end or last)
            phases.append((f"join-{e['step']}", e["t_abs"], end))
    elif checks:
        first_dial = min(c["t0"] for c in checks)
        phases.append(("formation", first_dial, check_end))
    if first_dial and first_dial - first >= 2 * LINE_INTERVAL_S:
        phases.insert(0, ("bring-up", first, first_dial))
    elif first_dial:
        NOTES.append(f"bring-up (LAN only) lasted {first_dial - first:.0f}s, under two "
                     f"{LINE_INTERVAL_S:.0f}s lines: it is inside the first formation/join window")
    for q in results(archive, "quiet"):
        phases.append(("quiet", q["t_start"], q["t_end"]))
    msgs = results(archive, "site-messages")
    if msgs:
        m_start = min(m["start"] for m in msgs)
        m_end = max(m["end"] for m in msgs)
        if check_end and m_start > check_end:
            phases.append(("settled", check_end, m_start))
        phases.append(("messages", m_start, m_end))
    for sc in results(archive, "scenario"):
        ev = sc["events"]
        t_end = sc.get("t_end")
        if not t_end:  # archives from before scenario.py recorded it
            offset = ev[0]["t_abs"] - ev[0]["t"]
            t_end = offset + (sc["samples"][-1]["t"] if sc.get("samples") else ev[-1]["t"])
        for i, e in enumerate(ev):
            end = ev[i + 1]["t_abs"] if i + 1 < len(ev) else t_end
            phases.append((f"{sc['scenario']}:{e['phase']}", e["t_abs"], end))
        if len(ev) > 2:  # every phase after the baseline, as one window
            phases.append((f"{sc['scenario']}:event", ev[1]["t_abs"], t_end))
    phases.append(("whole", first, last))
    return sorted(phases, key=lambda p: (p[0] == "whole", p[1], p[0].endswith(":event")))


def window(node: dict, start: float, end: float):
    """(seconds, {label: delta}) between the node's last lines at or before
    start and end, or None if it has no span there or restarted inside it."""
    s = node["series"]
    at_start = next((x for x in reversed(s) if x[0] <= start), s[0])
    at_end = next((x for x in reversed(s) if x[0] <= end), None)
    if at_end is None or at_end[0] <= at_start[0]:
        return None
    if any(at_start[0] < r <= at_end[0] for r in node["resets"]):
        return None
    zero = (0, 0, 0, 0)
    delta = {}
    for label, v in at_end[1].items():
        d = tuple(a - b for a, b in zip(v, at_start[1].get(label, zero)))
        if any(d):
            delta[label] = d
    return at_end[0] - at_start[0], delta


# ---------------------------------------------------------------- arithmetic


def pct(xs: list, p: float) -> float:
    if not xs:
        return 0.0
    xs = sorted(xs)
    return xs[max(0, math.ceil(p / 100 * len(xs)) - 1)]


def median(xs: list) -> float:
    if not xs:
        return 0.0
    xs = sorted(xs)
    n = len(xs)
    return xs[n // 2] if n % 2 else (xs[n // 2 - 1] + xs[n // 2]) / 2


def category(kind: str, transit: bool) -> str:
    if kind in CATEGORY:
        return CATEGORY[kind]
    return "mgmt-transit" if transit else "mgmt-own"


def links_of(node: dict) -> set:
    return {parse_label(k)[1] for k in node["series"][-1][1] if parse_label(k)}


def wire_cost(link: str, args) -> float | None:
    return {"lan": args.wire_lan, "internet": args.wire_internet}.get(link)


def node_view(delta: dict, link: str, args) -> dict:
    """One node's numbers on one link: per (kind, transit) and per category,
    each {out_b, in_b, out_m, in_m, out_maps, out_entries}, plus the wire estimate."""
    rows = defaultdict(lambda: defaultdict(int))
    cats = defaultdict(lambda: defaultdict(int))
    wire = 0.0
    per = wire_cost(link, args)
    for label, (m, b, mp, e) in delta.items():
        parsed = parse_label(label)
        if not parsed or parsed[1] != link:
            continue
        d, _, kind, transit = parsed
        for target in (rows[(kind, transit)], cats[category(kind, transit)], cats["TOTAL"]):
            target[f"{d}_b"] += b
            target[f"{d}_m"] += m
            if d == "out":
                target["out_maps"] += mp
                target["out_entries"] += e
        if per is not None:
            wire += b + m * per
    return {"rows": rows, "cats": cats, "wire": wire if per is not None else None}


# ---------------------------------------------------------------- report


def fmt_rate(x: float) -> str:
    if x >= 10_000:
        return f"{x / 1000:.0f}k"
    if x >= 1000:
        return f"{x / 1000:.1f}k"
    if x >= 10:
        return f"{x:.0f}"
    return f"{x:.2f}" if x else "0"


def fmt_kb(x: float) -> str:
    return f"{x / 1000:,.1f}"


def group_table(members: list, views: dict, durs: dict, nodes: dict, link: str, args) -> list:
    """Lines of the per-kind table for one (role, link) group."""
    lines = []
    hdr = (f"    {'kind':<30} {'out B/s  med    p90    max':<36} {'in B/s  med    p90    max':<36}"
           f" {'msg/s out':>9} {'in':>6} {'maps/s':>7} {'entr/s':>7}")
    lines.append(hdr)

    def row(name, get):
        out_b = {n: get(n, "out_b") / durs[n] for n in members}
        in_b = {n: get(n, "in_b") / durs[n] for n in members}
        if not any(out_b.values()) and not any(in_b.values()):
            return
        def trio(d):
            mx = max(d, key=d.get)
            return (f"{fmt_rate(median(list(d.values()))):>7} {fmt_rate(pct(list(d.values()), 90)):>6} "
                    f"{fmt_rate(d[mx]):>6} {nodes[mx]['name'][:13]:<13}")
        om = median([get(n, "out_m") / durs[n] for n in members])
        im = median([get(n, "in_m") / durs[n] for n in members])
        mp = median([get(n, "out_maps") / durs[n] for n in members])
        en = median([get(n, "out_entries") / durs[n] for n in members])
        lines.append(f"    {name:<30} {trio(out_b)}  {trio(in_b)}  {fmt_rate(om):>8} "
                     f"{fmt_rate(im):>6} {fmt_rate(mp):>7} {fmt_rate(en):>7}")

    for kind in ROUTING + MANAGEMENT:
        for transit in (False, True):
            if transit and kind in ROUTING:
                continue
            label = kind + (" (transit)" if transit else "")
            row(label, lambda n, f, k=(kind, transit): views[n]["rows"].get(k, {}).get(f, 0))
    lines.append("    " + "-" * 30)
    for cat in CATEGORIES + ["TOTAL"]:
        row(cat, lambda n, f, c=cat: views[n]["cats"].get(c, {}).get(f, 0))
    if wire_cost(link, args) is not None:
        w = {n: views[n]["wire"] / durs[n] for n in members}
        mx = max(w, key=w.get)
        lines.append(f"    {'est. wire, in+out (ESTIMATE)':<30} {fmt_rate(median(list(w.values()))):>7} "
                     f"{fmt_rate(pct(list(w.values()), 90)):>6} {fmt_rate(w[mx]):>6} "
                     f"{nodes[mx]['name'][:13]:<13}   = app bytes + msgs x {wire_cost(link, args):.0f} B")
    return lines


def phase_report(name, start, end, nodes, args, t_ref):
    lines = [f"\n========== {name}: +{start - t_ref:.0f}s to +{end - t_ref:.0f}s "
             f"({end - start:.0f}s) =========="]
    wins = {}
    for nid, node in nodes.items():
        w = window(node, start, end)
        if w and w[0] >= 1:
            wins[nid] = w
    skipped = [nodes[n]["name"] for n in nodes if n not in wins]
    lines.append(f"  {len(wins)} nodes with data" +
                 (f"; no span or a restart inside: {', '.join(sorted(skipped))}" if skipped else ""))
    out = {"name": name, "start": start, "end": end,
           "nodes": {n: {"secs": w[0], "cells": w[1]} for n, w in wins.items()}}
    for role in ROLES:
        for link in LINKS:
            members = [n for n in wins if nodes[n]["role"] == role and link in links_of(nodes[n])]
            if not members:
                continue
            views = {n: node_view(wins[n][1], link, args) for n in members}
            durs = {n: wins[n][0] for n in members}
            lines.append(f"\n  -- {role} / {link} side: {len(members)} nodes, per node")
            lines += group_table(members, views, durs, nodes, link, args)
    return lines, out, wins


def effect_report(name, start, end, wins, base_rates, nodes, args, top):
    """Traffic over the baseline rate, per node, for one fault/recovery window."""
    lines = [f"\n  -- {name}: traffic above each node's baseline rate"]
    extra = {}  # nid -> {label: (extra_msgs, extra_bytes)}
    for nid, (secs, delta) in wins.items():
        if nid not in base_rates:
            continue
        rates = base_rates[nid]
        labels = set(delta) | set(rates)
        ex = {}
        for label in labels:
            got = delta.get(label, (0, 0, 0, 0))
            r = rates.get(label, (0, 0, 0, 0))
            ex[label] = (got[0] - r[0] * secs, got[1] - r[1] * secs)
        extra[nid] = ex
    if not extra:
        lines.append("    (no node has both a baseline and this window)")
        return lines, {}

    # network-wide, sent side only: every message is sent once and received once
    by_kind = defaultdict(lambda: [0.0, 0.0])
    for ex in extra.values():
        for label, (m, b) in ex.items():
            p = parse_label(label)
            if p and p[0] == "out":
                key = p[2] + (" (transit)" if p[3] else "")
                by_kind[key][0] += m
                by_kind[key][1] += b
    tot_b = sum(v[1] for v in by_kind.values())
    tot_m = sum(v[0] for v in by_kind.values())
    lines.append(f"    network-wide, sent: {fmt_kb(tot_b)} KB and {tot_m:,.0f} messages above baseline")
    for key, (m, b) in sorted(by_kind.items(), key=lambda kv: -abs(kv[1][1])):
        if abs(b) >= 1:
            lines.append(f"      {key:<30} {fmt_kb(b):>10} KB {m:>10,.0f} msgs")

    # per group, in + out at each node; a node that went quiet is negative
    per_node = {n: sum(b for _, b in ex.values()) for n, ex in extra.items()}
    for role in ROLES:
        g = [n for n in per_node if nodes[n]["role"] == role]
        if g:
            up = max(g, key=lambda n: per_node[n])
            down = min(g, key=lambda n: per_node[n])
            lines.append(f"    {role:<8} ({len(g):>3}) per node, in+out KB: median "
                         f"{fmt_kb(median([per_node[n] for n in g]))}, most "
                         f"{fmt_kb(per_node[up])} ({nodes[up]['name']}), least "
                         f"{fmt_kb(per_node[down])} ({nodes[down]['name']})")

    changed = [n for n in per_node if abs(per_node[n]) >= MIN_CHANGE_B]
    if not changed:
        lines.append(f"    no node changed by {MIN_CHANGE_B} B or more")
        return lines, {n: {k: list(v) for k, v in ex.items()} for n, ex in extra.items()}
    lines.append(f"    most affected nodes, by size of change (in+out KB vs baseline; "
                 f"largest kinds):")
    for n in sorted(changed, key=lambda n: -abs(per_node[n]))[:top]:
        kinds = defaultdict(float)
        for label, (_, b) in extra[n].items():
            p = parse_label(label)
            if p:
                kinds[f"{p[0]}.{p[1]}.{p[2]}" + (".transit" if p[3] else "")] += b
        best = [kv for kv in sorted(kinds.items(), key=lambda kv: -abs(kv[1]))[:3]
                if abs(kv[1]) >= MIN_CHANGE_B / 10]
        lines.append(f"      {nodes[n]['name']:<8} {nodes[n]['role']:<8} {per_node[n] / 1000:>+9.1f}   "
                     + ", ".join(f"{k} {v / 1000:+.1f}" for k, v in best))
    return lines, {n: {k: list(v) for k, v in ex.items()} for n, ex in extra.items()}


# ---------------------------------------------------------------- per node


CSV_COLUMNS = ["phase", "node", "id", "role", "community", "secs", "out_B_s", "in_B_s",
               "out_msg_s", "in_msg_s", "steady_B_s", "resync_B_s", "mgmt_own_B_s",
               "mgmt_transit_B_s", "unparsed_B_s", "inet_out_B_s", "inet_in_B_s",
               "wire_est_B_s", "extra_KB", "extra_largest_kind", "extra_largest_KB"]


def node_rows(phase: str, wins: dict, nodes: dict, args, extra: dict | None) -> list:
    """One row per node in a phase: rates summed over its links; in a scenario
    phase also its change against the baseline (in+out, KB)."""
    rows = []
    for nid, (secs, delta) in wins.items():
        node = nodes[nid]
        r = defaultdict(float)
        for label, (m, b, _, _) in delta.items():
            p = parse_label(label)
            if not p:
                continue
            d, link, kind, transit = p
            r[f"{d}_B_s"] += b / secs
            r[f"{d}_msg_s"] += m / secs
            c = category(kind, transit)
            r[{"steady": "steady_B_s", "resync": "resync_B_s", "mgmt-own": "mgmt_own_B_s",
               "mgmt-transit": "mgmt_transit_B_s", "unparsed": "unparsed_B_s"}[c]] += b / secs
            if link == "internet":
                r[f"inet_{d}_B_s"] += b / secs
            per = wire_cost(link, args)
            if per is not None:
                r["wire_est_B_s"] += (b + m * per) / secs
        row = {"phase": phase, "node": node["name"], "id": nid, "role": node["role"],
               "community": node["community"] or "", "secs": round(secs, 1)}
        row.update({k: round(v, 2) for k, v in r.items()})
        if extra is not None and nid in extra:
            ex = extra[nid]
            row["extra_KB"] = round(sum(b for _, b in ex.values()) / 1000, 2)
            kinds = defaultdict(float)
            for label, (_, b) in ex.items():
                p = parse_label(label)
                if p:
                    kinds[p[2] + (" (transit)" if p[3] else "")] += b
            if kinds:
                k, v = max(kinds.items(), key=lambda kv: abs(kv[1]))
                row["extra_largest_kind"], row["extra_largest_KB"] = k, round(v / 1000, 2)
        rows.append(row)
    rank = {"server": 0, "remote": 1}
    rows.sort(key=lambda r: (rank.get(r["role"], 2), r["community"], r["role"] != "gateway",
                             r["node"]))
    return rows


def node_table(rows: list, with_extra: bool) -> list:
    """The per-node lines: B/s and msg/s out and in; resync and transit
    management in+out; a gateway's Internet side; the wire ESTIMATE."""
    lines = ["\n  -- every node (* gateway): app B/s, msg/s; resync and transit B/s in+out; "
             "Internet side B/s; wire ESTIMATE B/s in+out"
             + ("; change vs baseline, KB in+out" if with_extra else ""),
             f"    {'node':<7} {'out':>5} {'in':>5}  {'msg out':>7} {'in':>4}  {'resync':>6} "
             f"{'transit':>7}  {'inet out/in':>11}  {'wire≈':>6}"
             + (f"  {'change':>7}  largest kind" if with_extra else "")]
    group = None
    for r in rows:
        g = r["role"] if r["role"] in ("server", "remote") else r["community"]
        if g != group:
            lines.append(f"    {g}")
            group = g
        inet = (f"{r.get('inet_out_B_s', 0):.0f}/{r.get('inet_in_B_s', 0):.0f}"
                if r.get("inet_out_B_s") or r.get("inet_in_B_s") else "")
        line = (f"    {r['node'] + ('*' if r['role'] == 'gateway' else ''):<7} "
                f"{r.get('out_B_s', 0):>5.0f} {r.get('in_B_s', 0):>5.0f}  "
                f"{r.get('out_msg_s', 0):>7.1f} {r.get('in_msg_s', 0):>4.1f}  "
                f"{r.get('resync_B_s', 0):>6.1f} {r.get('mgmt_transit_B_s', 0):>7.1f}  "
                f"{inet:>11}  {fmt_rate(r.get('wire_est_B_s', 0)):>6}")
        if with_extra:
            line += f"  {r.get('extra_KB', 0):>+7.1f}"
            if r.get("extra_largest_kind"):
                line += f"  {r['extra_largest_kind']} {r['extra_largest_KB']:+.1f}"
        lines.append(line)
    return lines


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("archive")
    ap.add_argument("--phase", action="append",
                    help="only these phases (repeatable; a prefix such as 'walkaway-one:' works)")
    ap.add_argument("--top", type=int, default=10, help="most affected nodes to list")
    ap.add_argument("--wire-lan", type=float, default=905.0,
                    help="ESTIMATE: wire bytes per message on LAN (TCP), beyond its payload")
    ap.add_argument("--wire-internet", type=float, default=548.0,
                    help="ESTIMATE: wire bytes per message on Internet links (QUIC)")
    ap.add_argument("--nodes", action="store_true",
                    help="also print every node's numbers for each phase")
    ap.add_argument("--csv", help="write every node's numbers for each phase to this CSV file")
    ap.add_argument("--json")
    args = ap.parse_args()

    roles, nodes = load_archive(args.archive)
    if not nodes:
        sys.exit(f"{args.archive}: no node log has a 'router_v2 TRAFFIC' line "
                 "(was the lab running a qauld built with router_v2/traffic.rs, and "
                 "with RUST_LOG including libqaul::router_v2=debug?)")
    missing = sorted(roles["nodes"][n]["name"] for n in roles["nodes"] if n not in nodes)
    restarted = sorted(n["name"] for n in nodes.values() if n["resets"])
    phases = find_phases(args.archive, nodes)
    checks = results(args.archive, "world-check")
    t_ref = checks[-1]["t0"] if checks else min(n["series"][0][0] for n in nodes.values())

    print(f"archive {os.path.basename(os.path.normpath(args.archive))}: {roles['name']}, "
          f"{len(nodes)} nodes with TRAFFIC lines")
    if missing:
        print(f"  no TRAFFIC lines: {', '.join(missing)}")
    if restarted:
        print(f"  restarted during the run (windows across a restart are skipped): "
              f"{', '.join(restarted)}")
    print("  application bytes as queued/received; libp2p's own per-message cost only in the "
          "labelled ESTIMATE rows")
    print(f"  times are relative to the {'dial (world-check t0)' if checks else 'first line'}")
    print("  phases: " + ", ".join(f"{p[0]} ({p[2] - p[1]:.0f}s)" for p in phases))
    for note in NOTES:
        print(f"  note: {note}")

    wanted = [p for p in phases if not args.phase or any(p[0].startswith(w) for w in args.phase)]
    quiet = next((p for p in phases if p[0] == "quiet"), None)
    dump = {"archive": args.archive, "wire_estimate": {"lan": args.wire_lan,
                                                       "internet": args.wire_internet},
            "phases": [], "effects": {}}

    csv_rows = []
    for name, start, end in wanted:
        lines, out, wins = phase_report(name, start, end, nodes, args, t_ref)
        print("\n".join(lines))
        dump["phases"].append(out)

        extra = None
        scen, _, part = name.partition(":")
        base = None
        if part and part != "baseline":
            base = quiet or next((p for p in phases if p[0] == f"{scen}:baseline"), None)
        elif name == "messages":
            base = next((p for p in phases if p[0] == "settled"), None)
        if base is not None:
            base_rates = {}
            for nid, node in nodes.items():
                w = window(node, base[1], base[2])
                if w and w[0] >= 1:
                    base_rates[nid] = {k: tuple(x / w[0] for x in v) for k, v in w[1].items()}
            lines, extra = effect_report(f"{name} vs the {base[0]} window", start, end, wins,
                                         base_rates, nodes, args, args.top)
            print("\n".join(lines))
            dump["effects"][name] = {"baseline": base[0], "extra": extra}

        if args.nodes or args.csv:
            rows = node_rows(name, wins, nodes, args, extra)
            csv_rows += rows
            if args.nodes:
                print("\n".join(node_table(rows, extra is not None)))

    if args.csv:
        with open(args.csv, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=CSV_COLUMNS, restval="")
            w.writeheader()
            w.writerows(csv_rows)
        print(f"\nwrote {args.csv} ({len(csv_rows)} rows)")

    if args.json:
        with open(args.json, "w") as f:
            json.dump(dump, f)
        print(f"\nwrote {args.json}")


if __name__ == "__main__":
    main()
