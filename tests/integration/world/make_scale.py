#!/usr/bin/env python3
"""Write a scale world's description: one region per computer (SCALE.md).

Four computers, each running one region of the world in its own lab:

  server   test.qaul.net, the only public one: the servers S1-S4 and a
           district of a city, one big radio mesh
  home     a laptop at home: countryside villages, a coastal chain whose
           gateway is at one end, an island with no gateway
  chaika   a laptop abroad: towns
  argon    a desktop abroad: a camp, one big radio mesh

Every gateway and every remote user dials one server, taking the servers in
turn, so each server gets dialers from every computer. The servers dial each
other. Remote users (people abroad, alone on mobile data) run on the home
computers, so their link to a server crosses the real Internet; in the full
world only on chaika and argon, which keeps the home laptop to 140 devices.
Internet links inside one lab (city gateways to the servers, server to
server) get 15 ms each way.

The sizes:
  pair       the server and the home laptop only, 20 devices each: a first
             rehearsal of the connections between computers
  plumb      20 devices per computer: proves the connections between computers
  half       about 500
  full       about 1,000
  full-pair  the full world's server and home parts only (364 devices): the
             city's one 220-person mesh, tried before all four computers

No radio mesh has more than 250 people: a ROUTING_UPDATE counts its index
mappings in one byte (router_v2/codec/messages.rs, spec-review finding 3).
The full world's city (220) and camp (230) are each one mesh. One 250-person
mesh did not form on the server in Test 1 (2026-12-13, CPU 95 %); full-pair
tries the city first, and if it fails they are split into districts.

Usage:
    ./make_scale.py --size plumb > worlds/scale-plumb.json
    ./gen_world.py worlds/scale-plumb.json
"""

import argparse
import json

# Each computer's ceiling, measured with villages of 50 (SCALE.md, "Measure
# each computer"); gen_world.py refuses a world that puts more on one. The
# home laptop has not been measured yet.
SITES = [
    {"name": "server", "public": True, "address": "test.qaul.net", "devices": 300},
    {"name": "home", "devices": 200},
    {"name": "chaika", "devices": 400},
    {"name": "argon", "devices": 300},
]

# Per size: the computers taking part (all of them unless "sites" names some),
# servers, remote users per home computer, and each computer's
# communities as (name, people, gateways, situation). A community with no
# gateways reaches the Internet only through a radio bridge, or not at all.
SIZES = {
    "pair": {
        "sites": ["server", "home"],
        "servers": 2,
        "remote": {"home": 2},
        "communities": {
            "server": [("C", 18, 2, "a city district")],
            "home": [("V", 12, 1, "a village"),
                     ("W", 6, 0, "a hamlet in radio range of V, with no Internet of its own")],
        },
        "bridges": [("V", "W")],
    },
    "plumb": {
        "servers": 2,
        "remote": {"home": 2, "chaika": 2, "argon": 2},
        "communities": {
            "server": [("C", 18, 2, "a city district")],
            "home": [("V", 12, 1, "a village"),
                     ("W", 6, 0, "a hamlet in radio range of V, with no Internet of its own")],
            "chaika": [("T", 18, 2, "a town")],
            "argon": [("A", 18, 2, "a camp")],
        },
        "bridges": [("V", "W")],
    },
    "half": {
        "servers": 4,
        "remote": {"home": 10, "chaika": 20, "argon": 20},
        "communities": {
            "server": [("C", 110, 4, "a city district during a blackout")],
            "home": [("V", 30, 2, "a farming village"),
                     ("W", 20, 0, "a village in radio range of V, with no Internet of its own"),
                     ("X", 15, 1, "a farming village"),
                     ("I", 5, 0, "an island with no Internet and no radio link out")],
            "chaika": [("T", 75, 3, "a town"), ("U", 75, 3, "a town")],
            "argon": [("A", 115, 3, "a camp")],
        },
        "bridges": [("V", "W")],
    },
    "full": {
        "servers": 4,
        "remote": {"chaika": 60, "argon": 40},
        "communities": {
            "server": [("C", 220, 8, "a city district during a blackout")],
            "home": [("V", 30, 2, "a farming village"),
                     ("W", 20, 0, "a village in radio range of V, with no Internet of its own"),
                     ("X", 25, 2, "a farming village"),
                     ("Y", 20, 1, "a farming village"),
                     ("K", 10, 1, "the coastal village at the end of the chain, with the Internet"),
                     ("L", 10, 0, "a coastal village, second in the chain"),
                     ("M", 10, 0, "a coastal village, third in the chain"),
                     ("N", 10, 0, "a coastal village, last in the chain"),
                     ("I", 5, 0, "an island with no Internet and no radio link out")],
            "chaika": [("T", 75, 3, "a town"), ("U", 75, 3, "a town"),
                       ("P", 75, 3, "a town"), ("Q", 75, 3, "a town")],
            "argon": [("A", 230, 4, "a camp")],
        },
        "bridges": [("V", "W"), ("K", "L"), ("L", "M"), ("M", "N")],
    },
}

SIZES["full-pair"] = {**SIZES["full"], "sites": ["server", "home"]}

SEED = 11
DELAY_MS = 15
MAX_MESH = 250


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--size", choices=sorted(SIZES), required=True)
    args = ap.parse_args()
    spec = SIZES[args.size]
    taking_part = spec.get("sites", [x["name"] for x in SITES])
    sites = [x for x in SITES if x["name"] in taking_part]

    servers = [f"S{i + 1}" for i in range(spec["servers"])]
    turn = 0

    def next_server() -> str:
        nonlocal turn
        s = servers[turn % len(servers)]
        turn += 1
        return s

    communities = []
    for site in (x["name"] for x in sites):
        for name, people, gateways, situation in spec["communities"].get(site, []):
            if people > MAX_MESH:
                raise SystemExit(f"{name}: {people} people in one mesh, over {MAX_MESH}")
            communities.append({
                "name": name, "site": site, "members": people, "situation": situation,
                "gateways": [{"name": f"{name}{g + 1}", "place": "edge",
                              "peers": [next_server()]} for g in range(gateways)],
            })

    remote_users = []
    for site in (x["name"] for x in sites):
        for _ in range(spec["remote"].get(site, 0)):
            remote_users.append({
                "name": f"r{len(remote_users) + 1}", "site": site,
                "situation": "a person abroad, alone on mobile data",
                "peers": [next_server()],
            })

    desc = {
        "name": f"scale-{args.size}",
        "seed": SEED,
        "description": (
            f"Scale world ({args.size}): one region per computer, joined over the real "
            "Internet through the servers on test.qaul.net. Written by make_scale.py; "
            "see SCALE.md."),
        "sites": sites,
        "internet_delay_ms": DELAY_MS,
        "servers": [{"name": s, "site": "server",
                     "stands_in_for": "a community server in a data centre"} for s in servers],
        "server_links": [{"dialer": a, "target": b}
                         for i, a in enumerate(servers) for b in servers[i + 1:]],
        "communities": communities,
        "radio_bridges": [{"between": list(b)} for b in spec["bridges"]],
        "remote_users": remote_users,
    }
    print(json.dumps(desc, indent=1))


if __name__ == "__main__":
    main()
