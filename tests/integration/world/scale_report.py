"""The message and data-use tables of a scale run; merge_runs.py prints them.

Messages: every computer's results/site-messages-*.json holds its halves of
the pairs (scale_traffic.py). Here the sending half (from the sender's
computer) and the receiving half (from the recipient's) of each pair are
joined: whether the invitation arrived, whether the recipient joined, which
messages arrived and how long each took (the recipient's received_at minus
the sender's sent_at, two clocks when the ends are on two computers).

Data use, two ways, over three windows: forming (the dial to the last
computer's verdict), settled (from there to the messages) and messages:
  - bytes over the real Internet, from each computer's own counters
    (results/site-bytes-*.txt: a home computer's ways out, the public
    computer's links to its servers); everything qaul sent, chat included;
  - qaul's routing and management data per device, from the TRAFFIC lines
    every device logs (../lab/overhead.py reads them); chat is not in these.
"""

import json
import os
import statistics
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "lab"))
import overhead  # noqa: E402


def med(xs):
    return statistics.median(xs) if xs else None


def p90(xs):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(0.9 * len(xs)))] if xs else None


def ms(x):
    return "-" if x is None else f"{x:,.0f}"


# ---------------------------------------------------------------- messages


def join_pairs(files: dict, problems: list) -> tuple[list, dict]:
    """files: site -> its site-messages document. -> (pairs, info)."""
    if not files:
        return [], {}
    first = next(iter(files.values()))
    plan = [(p["id"], p["sender"], p["recipient"]) for p in first["pairs"]]
    for s, d in files.items():
        if [(p["id"], p["sender"], p["recipient"]) for p in d["pairs"]] != plan:
            problems.append(f"{s} worked out a different list of pairs (other seed or roles?)")
    tags = {d["tag"] for d in files.values()}
    if len(tags) > 1:
        problems.append(f"the computers sent under different tags: {sorted(tags)}")
    tag, n = first["tag"], first["messages"]
    out = []
    for p in first["pairs"]:
        snd = files.get(p["sender_site"], {}).get("send", {}).get(p["id"])
        rcv = files.get(p["recipient_site"], {}).get("recv", {}).get(p["id"])
        x = dict(p)
        got = (rcv or {}).get("received") or {}
        lat = []
        for j in range(n):
            m = got.get(f"{tag}-{p['id']}-m{j}")
            lat.append(m["received_at"] - m["sent_at"]
                       if m and m.get("received_at") and m.get("sent_at") else None)
        x["latency_ms"] = lat
        x["sent"] = len((snd or {}).get("sent") or [])
        x["delivered"] = sum(v is not None for v in lat)
        x["lookup_s"] = (snd or {}).get("lookup_s")
        x["joined_s"] = (snd or {}).get("joined_s")
        if snd and rcv and snd.get("invited_ms") and rcv.get("invite_received_at"):
            x["invite_ms"] = rcv["invite_received_at"] - snd["invited_ms"]
        # where it stopped, as both ends saw it
        if snd is None:
            x["stopped"] = f"no result from {p['sender_site']}"
        elif snd.get("failed_at") == "lookup":
            x["stopped"] = "recipient's name not found here"
        elif snd.get("failed_at") in ("invite", "error"):
            x["stopped"] = f"sender: {snd.get('error', snd['failed_at'])}"
        elif rcv is None:
            x["stopped"] = f"no result from {p['recipient_site']}"
        elif rcv.get("failed_at") == "invite":
            x["stopped"] = "invitation never arrived"
        elif rcv.get("failed_at") == "accept":
            x["stopped"] = f"recipient could not accept: {rcv.get('error', '')}"
        elif snd.get("failed_at") == "join":
            x["stopped"] = "accepted, but the sender never saw them join"
        elif x["delivered"] < max(x["sent"], 1):
            x["stopped"] = f"{x['delivered']} of {x['sent']} messages arrived"
        else:
            x["stopped"] = None
        out.append(x)
    return out, {"tag": tag, "messages": n,
                 "start": min(d["start"] for d in files.values()),
                 "end": max(d["end"] for d in files.values())}


def message_lines(pairs: list, info: dict, clocks: dict) -> list:
    if not pairs:
        return []
    L = [f"\nmessages: {len(pairs)} pairs, {info['messages']} messages each "
         f"({info['end'] - info['start']:.0f} s); times in ms, the recipient's received_at "
         "minus the sender's sent_at"]
    n = info["messages"]
    L.append(f"{'kind':<15} {'pairs':>5} {'joined':>6} {'arrived':>9}  {'first msg':>9}  "
             f"{'later: median':>13} {'p90':>6} {'max':>6}  {'invite':>6}  {'join s':>6}")
    kinds = []
    for p in pairs:
        if p["kind"] not in kinds:
            kinds.append(p["kind"])

    def row(label, ps):
        first = [p["latency_ms"][0] for p in ps if p["latency_ms"] and p["latency_ms"][0] is not None]
        later = [v for p in ps for v in p["latency_ms"][1:] if v is not None]
        inv = [p["invite_ms"] for p in ps if p.get("invite_ms") is not None]
        join = [p["joined_s"] for p in ps if p.get("joined_s") is not None]
        meant = n * len(ps)  # a pair that never got to send still counts
        dl = sum(p["delivered"] for p in ps)
        return (f"{label:<15} {len(ps):>5} {len(join):>6} {f'{dl}/{meant}':>9}  {ms(med(first)):>9}  "
                f"{ms(med(later)):>13} {ms(p90(later)):>6} {ms(max(later) if later else None):>6}  "
                f"{ms(med(inv)):>6}  {(f'{med(join):.0f}' if join else '-'):>6}")

    for k in kinds:
        ps = [p for p in pairs if p["kind"] == k and p["expect"] != "not"]
        if ps:
            L.append(row(k, ps))
    across = [p for p in pairs if p["kind"] == "across"]
    if across:
        L.append("\nacross computers, by direction:")
        dirs = []
        for p in across:
            d = (p["sender_site"], p["recipient_site"])
            if d not in dirs:
                dirs.append(d)
        for a, b in dirs:
            L.append(row(f"{a} > {b}", [p for p in across
                                         if (p["sender_site"], p["recipient_site"]) == (a, b)]))
    for p in pairs:
        if p["expect"] == "not":
            ok = p["delivered"] == 0
            L.append(f"\n{p['kind']} {p['id']} {p['sender_name']} -> {p['recipient_name']}: "
                     + (f"nothing arrived ({p['stopped']}), as expected" if ok
                        else f"UNEXPECTED: {p['delivered']} messages arrived"))
    bad = [p for p in pairs if p["expect"] != "not" and p["stopped"]]
    if bad:
        L.append(f"\nnot delivered in full ({len(bad)}):")
        for p in bad:
            L.append(f"  {p['id']} {p['kind']:<10} {p['sender_name']} ({p['sender_site']}) -> "
                     f"{p['recipient_name']} ({p['recipient_site']}): {p['stopped']}")
    L.append("clocks at up: " + ", ".join(f"{s} {c}" for s, c in clocks.items())
             + "; a time between two computers includes their difference")
    return L


def message_verdict(pairs: list, n: int) -> tuple[int, int, int]:
    """(arrived, meant to arrive, pairs that went wrong) over the pairs meant
    to arrive, n messages each; an island that got through counts as wrong."""
    meant = [p for p in pairs if p["expect"] != "not"]
    wrong = sum(1 for p in meant if p["stopped"]) + sum(
        1 for p in pairs if p["expect"] == "not" and p["delivered"])
    return sum(p["delivered"] for p in meant), n * len(meant), wrong


# ---------------------------------------------------------------- data use


def read_bytes(path: str) -> dict:
    """name -> (epoch, source, {id: (up, down)}), from site.sh's bytes_snapshot."""
    snaps, cur = {}, None
    with open(path) as f:
        for line in f:
            w = line.split()
            if not w:
                continue
            if w[0] == "@":
                cur = {}
                snaps[w[1]] = (float(w[2]), w[3] if len(w) > 3 else "?", cur)
            elif cur is not None and len(w) == 3:
                cur[w[0]] = (int(w[1]), int(w[2]))
    return snaps


WINDOWS = (("forming", "dial", "settled"), ("settled", "settled", "messages-start"),
           ("messages", "messages-start", "messages-end"))


def internet_lines(bytes_by_site: dict) -> list:
    rows = []
    for s, snaps in bytes_by_site.items():
        if not snaps:
            continue
        src = next(iter(snaps.values()))[1]
        cells, rate = [], {}
        for name, a, b in WINDOWS:
            if a in snaps and b in snaps and snaps[b][0] > snaps[a][0]:
                ta, _, ca = snaps[a]
                tb, _, cb = snaps[b]
                tot = sum(sum(cb[i]) - sum(ca.get(i, (0, 0))) for i in cb)
                secs = tb - ta
                rate[name] = tot / secs
                cells.append(f"{tot / 1e6:>7.2f} MB {tot / secs / 1e3:>6.1f} KB/s")
            else:
                cells.append(f"{'-':>20}")
        extra = ""
        if "messages" in rate and "settled" in rate:
            ta, tb = snaps["messages-start"][0], snaps["messages-end"][0]
            extra = f"{(rate['messages'] - rate['settled']) * (tb - ta) / 1e3:>9.0f} KB"
        n = len(next(iter(snaps.values()))[2])
        rows.append(f"{s:<9} {n:>3} {'links' if src == 'hostlink' else 'ways out'}  "
                    + "  ".join(cells) + f"  {extra}")
    if not rows:
        return []
    return ["\nover the real Internet, each computer's own counters (everything qaul sent, "
            "chat included), up + down:",
            f"{'computer':<9} {'through':<12}  {'forming':>20}  {'settled':>20}  {'messages':>20}  "
            f"{'messages, extra':>15}"] + rows


ROLE_LINKS = (("member", "lan", "member, radio"), ("gateway", "lan", "gateway, radio"),
              ("gateway", "internet", "gateway, Internet"),
              ("remote", "internet", "person abroad, Internet"),
              ("server", "internet", "server, Internet"))


def per_device_lines(archive: str, windows: list) -> list:
    """windows: [(name, start, end)]: median B/s per device, in + out, by role
    and link, from qaul's own routing and management counters."""
    _, nodes = overhead.load_archive(archive)
    if not nodes:
        return ["\n(no device logged TRAFFIC lines: no per-device data use)"]
    rates = {}   # (window, role, link) -> [B/s per node]
    out_bytes = {}  # window -> {nid: bytes sent}
    secs_of = {}
    for name, a, b in windows:
        out_bytes[name] = {}
        for nid, node in nodes.items():
            w = overhead.window(node, a, b)
            if not w or w[0] < 1:
                continue
            secs, delta = w
            secs_of[(name, nid)] = secs
            per_link = {}
            sent = 0
            for label, v in delta.items():
                p = overhead.parse_label(label)
                if not p:
                    continue
                per_link[p[1]] = per_link.get(p[1], 0) + v[1]
                if p[0] == "out":
                    sent += v[1]
            out_bytes[name][nid] = sent
            for link, b_ in per_link.items():
                rates.setdefault((name, node["role"], link), []).append(b_ / secs)
            for link in ("lan", "internet"):
                if link not in per_link and link in overhead.links_of(node):
                    rates.setdefault((name, node["role"], link), []).append(0.0)
    names = [w[0] for w in windows]
    L = ["\nqaul's routing and management data per device (its own counters; chat not "
         "included), median B/s, in + out:",
         f"{'':<24}" + "".join(f"{n:>11}" for n in names)]
    for role, link, label in ROLE_LINKS:
        cells = [rates.get((n, role, link)) for n in names]
        if any(cells):
            L.append(f"{label:<24}" + "".join(f"{(med(c) or 0):>11.0f}" if c else f"{'-':>11}"
                                              for c in cells))
    if "messages" in names and "settled" in names:
        extra = []
        for nid, sent in out_bytes["messages"].items():
            base = out_bytes["settled"].get(nid)
            if base is None:
                continue
            extra.append(sent - base / secs_of[("settled", nid)] * secs_of[("messages", nid)])
        if extra:
            L.append(f"during the messages, routing and management sent {sum(extra) / 1e3:,.0f} KB "
                     f"more than at the settled rate, across {len(extra)} devices")
    return L


def windows_of(checks: list, info: dict) -> list:
    """[(name, start, end)] for the per-device table."""
    if not checks:
        return []
    t0 = min(c["t0"] for c in checks)
    verdict = max(c["t0"] + c.get("judged_at_s", 0) for c in checks)
    out = [("forming", t0, verdict)]
    if info:
        out += [("settled", verdict, info["start"]), ("messages", info["start"], info["end"])]
    return [w for w in out if w[2] > w[1]]


def load_site_files(results_dir: str, tag_prefix: str = "") -> tuple[dict | None, dict]:
    """A site archive's results -> (its site-messages document, its bytes snapshots)."""
    msgs, snaps = None, {}
    for f in sorted(os.listdir(results_dir)) if os.path.isdir(results_dir) else []:
        p = os.path.join(results_dir, f)
        if f.startswith("site-messages-") and f.endswith(".json"):
            with open(p) as fh:
                msgs = json.load(fh)
        elif f.startswith("site-bytes-") and f.endswith(".txt"):
            snaps = read_bytes(p)
    return msgs, snaps
