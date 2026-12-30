#!/usr/bin/env python3
"""Messages across a scale world (SCALE.md), each computer doing its half.

Every computer works out the same list of pairs from the roles file and a
seed, so nothing is exchanged before the run. At one agreed moment, each
computer runs its half of every pair it holds an end of:

  sending half    look the recipient up, create a group named after the
                  pair, invite the recipient, wait until they joined, send
                  the messages, then wait for them to be confirmed
  receiving half  wait for an invitation to the pair's group, accept it,
                  then wait for the messages

Each computer writes its halves to one JSON file; merge_runs.py joins the
two halves of every pair after the run.

Kinds of pair:
  inside      two members of one radio network, as far apart as it allows
  same        members of two radio networks on one computer (from a home
              computer the path still goes out to the servers and back)
  across      members on two computers: every direction between them
  abroad      a member to a person abroad, and a person abroad to a member
  no-gateway  from the member of a community with no gateway of its own
              that is furthest from the gateway its radio bridges reach
              (the hamlet, the far end of the coastal chain)
  island      from a member of a radio network with no gateway at all:
              expected NOT to arrive

Looking a recipient up. A member never learns another community's users
(spec section 2.3), and the recipient may run on another computer. Every
device's account is named test-<lab id> (meshnet-lab's qaul_start.sh), and a
device in the gateway role holds the whole directory, with the names from
the profiles it fetched. So a sender's computer finds a far recipient's id
by name on one of its own gateway-role devices, and a near one's on the
recipient itself. People would swap ids by QR code; this is the test's
shortcut, and a name not found in time is reported as such, not as a lost
message.

Times come from qaul itself: the recipient stores each message's sent_at
(the sender's clock) and received_at (its own). Across computers that
includes the difference between the two clocks, which merge_runs.py reports
from each computer's NTP reading.

Usage:
    ./scale_traffic.py plan --roles topologies/scale-full.roles.json [--seed 1]
    ./scale_traffic.py run --roles R --site SITE --start EPOCH --tag TAG
                           [--messages 5] [--interval 2] [--seed 1] --json OUT
"""

import argparse
import json
import os
import random
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

from worldlib import Node, load_roles

POLL = 2.0
LOOKUP_S = 180      # a far name in a local gateway's directory
JOIN_S = 360        # the sender's wait for the recipient to join: invite + accept
INVITE_S = 420      # the recipient's wait for the invitation: lookup + invite
DELIVER_S = 240     # after the last message is sent
EXPECT_FAIL_S = 120  # how long a pair that should fail is given


def wait_for(predicate, timeout: float, poll: float = POLL):
    """predicate()'s first truthy value, or None at timeout. An error counts
    as not yet: a device busy for a moment must not end the pair."""
    end = time.time() + timeout
    while True:
        try:
            value = predicate()
        except Exception:
            value = None
        if value:
            return value
        if time.time() >= end:
            return None
        time.sleep(poll)


# ---------------------------------------------------------------- the plan


def topology_of(roles_path: str) -> dict:
    path = roles_path.replace(".roles.json", ".json")
    with open(path) as f:
        return json.load(f)


def radio(topo: dict, inside: set) -> dict:
    """The radio links among `inside` only (an Internet link never joins two
    devices of one radio network)."""
    g = {n: set() for n in inside}
    for link in topo["links"]:
        a, b = link["source"], link["target"]
        if a in inside and b in inside and not link.get("internet_only"):
            g[a].add(b)
            g[b].add(a)
    return g


def hops(g: dict, src: str) -> dict:
    seen, todo = {src: 0}, [src]
    while todo:
        nxt = []
        for cur in todo:
            for n in sorted(g[cur]):
                if n not in seen:
                    seen[n] = seen[cur] + 1
                    nxt.append(n)
        todo = nxt
    return seen


def plan(roles: dict, topo: dict, seed: int) -> list:
    """The pairs, the same on every computer for one roles file and seed."""
    rng = random.Random(seed)
    nodes = roles["nodes"]
    sites = list(roles["sites"])
    members = lambda ids: sorted(n for n in ids if nodes[n]["role"] == "member")
    spheres = []
    for s in roles["spheres"]:
        m = members(s["members"])
        if len(m) >= 2:
            spheres.append({"name": s["name"], "site": nodes[m[0]]["site"], "members": m,
                            "gateways": s["gateways"], "communities": s["communities"],
                            "all": set(s["members"])})
    connected = [s for s in spheres if s["gateways"]]
    by_site = {site: [s for s in connected if s["site"] == site] for site in sites}
    pairs = []
    used = set()

    def fresh(draw):
        """draw() -> (sender, recipient): a new pair, if 20 tries find one."""
        for _ in range(20):
            s, r = draw()
            if s != r and (s, r) not in used:
                return s, r
        return s, r

    def add(kind, sender, recipient, expect="arrive", note=""):
        used.add((sender, recipient))
        pairs.append({"id": f"p{len(pairs) + 1:02d}", "kind": kind,
                      "sender": sender, "recipient": recipient,
                      "sender_name": nodes[sender]["name"], "recipient_name": nodes[recipient]["name"],
                      "sender_site": nodes[sender]["site"], "recipient_site": nodes[recipient]["site"],
                      "expect": expect, "note": note})

    def anyone(site=None, not_site=None):
        pool = [s for s in connected if (site is None or s["site"] == site)
                and (not_site is None or s["site"] != not_site)] or connected
        return rng.choice(rng.choice(pool)["members"])

    # inside: the two biggest radio networks on each computer, ends far apart
    for site in sites:
        for s in sorted([x for x in spheres if x["site"] == site],
                        key=lambda x: (-len(x["members"]), x["name"]))[:2]:
            g = radio(topo, s["all"])
            start = rng.choice(s["members"])
            d = hops(g, start)
            a = max(s["members"], key=lambda n: (d.get(n, -1), n))
            d = hops(g, a)
            b = max(s["members"], key=lambda n: (d.get(n, -1), n))
            if a != b:
                add("inside", a, b, note=f"{s['name']}, {d.get(b, '?')} radio hops")

    # same: two radio networks with gateways on one computer
    for site in sites:
        if len(by_site[site]) >= 2:
            x, y = rng.sample(by_site[site], 2)
            add("same", *fresh(lambda: (rng.choice(x["members"]), rng.choice(y["members"]))),
                note=f"{x['name']} -> {y['name']}")

    # across: every direction between two computers, twice
    for a in sites:
        for b in sites:
            if a != b and by_site[a] and by_site[b]:
                for _ in range(2):
                    add("across", *fresh(lambda: (anyone(site=a), anyone(site=b))),
                        note=f"{a} -> {b}")

    # abroad: to and from people abroad
    remote = sorted(n for n, v in nodes.items() if v["role"] == "remote")
    if remote and connected:
        def to_abroad():
            r = rng.choice(remote)
            return anyone(not_site=nodes[r]["site"]), r

        def from_abroad():
            r = rng.choice(remote)
            return r, anyone(not_site=nodes[r]["site"])
        for _ in range(2):
            add("abroad", *fresh(to_abroad), note="member -> person abroad")
        for _ in range(2):
            add("abroad", *fresh(from_abroad), note="person abroad -> member")

    # no-gateway: per bridged radio network, from its member furthest from a gateway
    for s in connected:
        own_gw = {c for c in s["communities"]
                  if any(nodes[g].get("community") == c for g in s["gateways"])}
        if len(s["communities"]) < 2:
            continue
        g = radio(topo, s["all"])
        dist = {}
        for gw in s["gateways"]:
            for n, h in hops(g, gw).items():
                dist[n] = min(h, dist.get(n, h))
        far = [n for n in s["members"] if nodes[n].get("community") not in own_gw]
        if far:
            m = max(far, key=lambda n: (dist.get(n, -1), n))
            add("no-gateway", m, anyone(not_site=s["site"]) if len(sites) > 1 else anyone(),
                note=f"{nodes[m]['community']}, {dist.get(m, '?')} radio hops from a gateway")

    # island: a radio network with no gateway at all
    for s in spheres:
        if not s["gateways"]:
            add("island", rng.choice(s["members"]),
                anyone(not_site=s["site"]) if len(sites) > 1 else anyone(),
                expect="not", note=f"{s['name']} has no gateway")
    return pairs


# ---------------------------------------------------------------- lookup


class Directory:
    """Names to user ids, from this computer's gateway-role devices."""

    def __init__(self, devices: list):
        self.devices = devices
        self.ids: dict = {}
        self.via: dict = {}
        self.lock = threading.Lock()
        self.read_at = 0.0

    def find(self, name: str):
        with self.lock:
            if name not in self.ids and time.time() - self.read_at >= 5:
                for d in self.devices:
                    try:
                        users = Node(d).known_users()
                    except Exception:
                        continue
                    for u in users:
                        if u.get("name") and len(u.get("id", "")) >= 40 and u["name"] not in self.ids:
                            self.ids[u["name"]] = u["id"]
                            self.via[u["name"]] = d
                    if name in self.ids:
                        break
                self.read_at = time.time()
            return self.ids.get(name), self.via.get(name)


def own_user(node: Node):
    """A device's own account id, from its user list (measure.py's way)."""
    for u in node.known_users():
        if any(c.get("module") == "LOCAL" for c in u.get("connections", [])):
            return u["id"] if len(u["id"]) >= 40 else None
    return None


# ---------------------------------------------------------------- the halves


def now_ms() -> int:
    return int(time.time() * 1000)


def send_half(p: dict, args, site: str, directory: Directory, names: dict) -> dict:
    out = {"started_ms": now_ms()}
    s = Node(p["sender"])
    give_up = EXPECT_FAIL_S if p["expect"] == "not" else None

    # 1. the recipient's id
    t = time.time()
    rname = f"test-{p['recipient']}"
    if p["recipient_site"] == site:
        rid = wait_for(lambda: own_user(Node(p["recipient"])), LOOKUP_S)
        via = p["recipient"]
    else:
        found = wait_for(lambda: (lambda x: x if x[0] else None)(directory.find(rname)), LOOKUP_S)
        rid, via = found if found else (None, None)
    out["lookup_s"] = round(time.time() - t, 1)
    if not rid:
        return {**out, "failed_at": "lookup", "error": f"{rname} in no gateway's directory here"}
    out["recipient_user"], out["lookup_via"] = rid, names.get(via, via)

    # 2. the group and the invitation
    gname = f"{args.tag}-{p['id']}"
    try:
        gid = s.create_group(gname)
        out["group_id"] = gid
        out["invited_ms"] = now_ms()
        s.invite_to_group(gid, rid)
    except Exception as e:
        return {**out, "failed_at": "invite", "error": str(e)[:200]}

    # 3. the recipient joins
    t = time.time()
    joined = wait_for(lambda: any(m.get("user_id") == rid and m.get("state") == "Activated"
                                  for m in s.group_info(gid).get("members", [])),
                      give_up or JOIN_S)
    if not joined:
        return {**out, "failed_at": "join"}
    out["joined_s"] = round(time.time() - t, 1)

    # 4. the messages
    contents = []
    for j in range(args.messages):
        c = f"{gname}-m{j}"
        try:
            s.send_chat_message(gid, c)
        except Exception as e:
            out["error"] = str(e)[:200]
            break
        contents.append(c)
        if j + 1 < args.messages:
            time.sleep(args.interval)
    out["sent"] = contents

    # 5. confirmations, as the sender sees them
    def mine():
        got = {}
        for m in s.conversation(gid).get("messages", []):
            for c in m.get("content") or []:
                if c in contents:
                    got[c] = {"sent_at": m.get("sent_at"), "status": m.get("status")}
        return got
    confirmed = wait_for(lambda: (lambda g: g if len(g) == len(contents) and all(
        v["status"] == "Confirmed" for v in g.values()) else None)(mine()), DELIVER_S)
    try:
        out["own"] = confirmed or mine()
    except Exception:
        out["own"] = {}
    out["ended_ms"] = now_ms()
    return out


def receive_half(p: dict, args) -> dict:
    out = {"started_ms": now_ms()}
    r = Node(p["recipient"])
    gname = f"{args.tag}-{p['id']}"
    wait_invite = EXPECT_FAIL_S + LOOKUP_S if p["expect"] == "not" else INVITE_S

    inv = wait_for(lambda: next((x for x in r.invitations() if x.get("name") == gname), None),
                   wait_invite)
    if not inv:
        return {**out, "failed_at": "invite"}
    out["invite_received_at"] = inv.get("received_at")
    out["group_id"] = inv.get("group_id")
    try:
        r.accept_invitation(inv["group_id"])
    except Exception as e:
        return {**out, "failed_at": "accept", "error": str(e)[:200]}
    out["accepted_ms"] = now_ms()

    want = {f"{gname}-m{j}" for j in range(args.messages)}

    def arrived():
        got = {}
        for m in r.conversation(inv["group_id"]).get("messages", []):
            for c in m.get("content") or []:
                if c in want:
                    got[c] = {"sent_at": m.get("sent_at"), "received_at": m.get("received_at")}
        return got
    got = wait_for(lambda: (lambda g: g if len(g) == len(want) else None)(arrived()),
                   JOIN_S + args.messages * args.interval + DELIVER_S)
    if not got:
        try:
            got = arrived()
        except Exception:
            got = {}
    out["received"] = got
    out["ended_ms"] = now_ms()
    return out


# ---------------------------------------------------------------- main


def cmd_plan(args) -> None:
    roles = load_roles(args.roles)
    for p in plan(roles, topology_of(args.roles), args.seed):
        print(f"{p['id']}  {p['kind']:<10} {p['sender_name']:>6} ({p['sender_site']}) -> "
              f"{p['recipient_name']:<6} ({p['recipient_site']})  {p['note']}"
              + ("  [expected not to arrive]" if p["expect"] == "not" else ""))


def cmd_run(args) -> int:
    roles = load_roles(args.roles)
    nodes = roles["nodes"]
    if args.site not in roles["sites"]:
        raise SystemExit(f"{args.site} is not a site of {roles['name']}")
    pairs = plan(roles, topology_of(args.roles), args.seed)
    sends = [p for p in pairs if p["sender_site"] == args.site]
    recvs = [p for p in pairs if p["recipient_site"] == args.site]
    order = {"gateway": 0, "remote": 1, "server": 2}
    lookups = sorted((n for n in roles["expected"]["gateway_role"] if nodes[n]["site"] == args.site),
                     key=lambda n: (order.get(nodes[n]["role"], 3), n))
    names = {n: v["name"] for n, v in nodes.items()}
    directory = Directory(lookups)

    left = args.start - time.time()
    print(f"{len(pairs)} pairs in {roles['name']}; this computer sends {len(sends)} and "
          f"receives {len(recvs)}, {args.messages} messages each, {args.interval:g} s apart")
    if left > 0:
        print(f"  starting in {left:.0f} s", flush=True)
        time.sleep(left)
    started = time.time()

    results = {"send": {}, "recv": {}}
    with ThreadPoolExecutor(max_workers=max(1, len(sends) + len(recvs))) as pool:
        futs = {pool.submit(send_half, p, args, args.site, directory, names): ("send", p["id"])
                for p in sends}
        futs.update({pool.submit(receive_half, p, args): ("recv", p["id"]) for p in recvs})
        for f, (half, pid) in futs.items():
            try:
                results[half][pid] = f.result()
            except Exception as e:
                results[half][pid] = {"failed_at": "error", "error": f"{type(e).__name__}: {e}"[:200]}
    ended = time.time()

    doc = {"world": roles["name"], "site": args.site, "tag": args.tag, "seed": args.seed,
           "messages": args.messages, "interval": args.interval,
           "start": started, "end": ended, "pairs": pairs, **results}
    if args.json:
        with open(args.json, "w") as f:
            json.dump(doc, f, indent=1)

    # this computer's half, in short
    print(f"\nmessages, this computer's half ({ended - started:.0f} s):")
    for p in sends:
        x = results["send"][p["id"]]
        sent = len(x.get("sent") or [])
        conf = sum(1 for v in (x.get("own") or {}).values() if v.get("status") == "Confirmed")
        state = (f"FAILED at {x['failed_at']}" if x.get("failed_at") else
                 f"sent {sent}, confirmed {conf}")
        print(f"  {p['id']} {p['kind']:<10} {p['sender_name']:>6} -> {p['recipient_name']:<6} "
              f"({p['recipient_site']})  {state}"
              + ("  (expected)" if p["expect"] == "not" and x.get("failed_at") else ""))
    for p in recvs:
        x = results["recv"][p["id"]]
        state = (f"FAILED at {x['failed_at']}" if x.get("failed_at") else
                 f"received {len(x.get('received') or {})} of {args.messages}")
        print(f"  {p['id']} {p['kind']:<10} {p['recipient_name']:>6} <- {p['sender_name']:<6} "
              f"({p['sender_site']})  {state}"
              + ("  (expected)" if p["expect"] == "not" and x.get("failed_at") else ""))
    print("the whole picture, both ends of every pair, comes from merge_runs.py after finish")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("plan", help="print the pairs")
    a.add_argument("--roles", required=True)
    a.add_argument("--seed", type=int, default=1)
    b = sub.add_parser("run", help="this computer's half of every pair")
    b.add_argument("--roles", required=True)
    b.add_argument("--site", required=True)
    b.add_argument("--start", type=float, required=True, help="epoch seconds, the same everywhere")
    b.add_argument("--tag", required=True, help="names the groups; the same everywhere")
    b.add_argument("--messages", type=int, default=5)
    b.add_argument("--interval", type=float, default=2.0)
    b.add_argument("--seed", type=int, default=1)
    b.add_argument("--json")
    args = ap.parse_args()
    if args.cmd == "plan":
        cmd_plan(args)
        return 0
    return cmd_run(args)


if __name__ == "__main__":
    sys.exit(main())
