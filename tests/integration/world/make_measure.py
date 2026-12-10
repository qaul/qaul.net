#!/usr/bin/env python3
"""Write a measuring region: villages with no Internet, to find how many
devices one computer can carry.

Every village is its own radio network of --village people (default 50, the
size of a town). No gateways, no servers, no Internet: the network the
computer simulates, and nothing that depends on another computer. Bigger
single networks are a separate test.

Usage:
    ./make_measure.py --devices 200 > worlds/measure-200.json
    ./gen_world.py worlds/measure-200.json
"""

import argparse
import json
import string


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--devices", type=int, required=True)
    ap.add_argument("--village", type=int, default=50, help="people per village")
    ap.add_argument("--name", help="world name (default measure-DEVICES)")
    args = ap.parse_args()
    if args.devices < 1 or args.village < 1:
        raise SystemExit("--devices and --village must be at least 1")

    full, rest = divmod(args.devices, args.village)
    sizes = [args.village] * full + ([rest] if rest else [])
    if len(sizes) > len(string.ascii_uppercase):
        raise SystemExit(f"{len(sizes)} villages; at most 26 (raise --village)")

    desc = {
        "name": args.name or f"measure-{args.devices}",
        "seed": 3,
        "description": (f"Measuring region: {args.devices} devices in {len(sizes)} "
                        f"village(s) of up to {args.village}, no Internet. "
                        "Written by make_measure.py; see SCALE.md."),
        "servers": [],
        "server_links": [],
        "communities": [
            {"name": letter, "members": size, "situation": "a village with no Internet",
             "gateways": []}
            for letter, size in zip(string.ascii_uppercase, sizes)
        ],
        "radio_bridges": [],
        "remote_users": [],
    }
    print(json.dumps(desc, indent=1))


if __name__ == "__main__":
    main()
