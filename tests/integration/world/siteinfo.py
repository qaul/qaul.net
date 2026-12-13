#!/usr/bin/env python3
"""What site.sh needs to know about one computer of a world with sites.

  siteinfo.py env ROLES SITE
      KEY=value lines: PUBLIC (1 or 0), ADDRESS (the public computer's name
      or address), NODES, EGRESS (this computer's ends of links to the public
      one, space-separated ids), FORWARDED (this computer's nodes that the
      others dial). site.sh reads them with sed; nothing is sourced.
  siteinfo.py far ROLES SITE PUBLIC_IP
      --far NAME=MULTIADDR for every node this computer dials on the public
      one, one word per line, for wire.py and check.py.
  siteinfo.py forwards ROLES SITE
      PUB:ID:PORT for every forwarded node, for hostlink.sh forward. PORT is
      the QUIC port the running node listens on, which is random, so this
      asks the node.
  siteinfo.py homes
      The home computers' addresses in SCALE.md's firewall set
      (inet qaul_scale homes), split by commas. Run as root.
"""

import ipaddress
import json
import subprocess
import sys

from worldlib import Node, far_specs, load_roles, pick_lab_address, site_far


def site_of(roles: dict, site: str) -> dict:
    sites = roles.get("sites") or {}
    if not sites:
        raise SystemExit(f"{roles['name']} has no sites: run it with run.sh, not site.sh")
    if site not in sites:
        raise SystemExit(f"{site!r} is not a site of {roles['name']}; its sites are "
                         f"{', '.join(sites)}")
    return sites[site]


def cmd_env(roles: dict, site: str) -> None:
    s = site_of(roles, site)
    public = next((n for n, x in roles["sites"].items() if x["public"]), None)
    print(f"PUBLIC={1 if s['public'] else 0}")
    print(f"PUBLIC_SITE={public or ''}")
    print(f"ADDRESS={roles['sites'][public]['address'] if public else ''}")
    print(f"NODES={s['nodes']}")
    print(f"EGRESS={' '.join(s['egress'])}")
    print(f"FORWARDED={' '.join(sorted(s['forwarded']))}")


def cmd_far(roles: dict, site: str, public_ip: str) -> None:
    site_of(roles, site)
    ipaddress.IPv4Address(public_ip)
    for spec in far_specs(roles, site_far(roles, site, public_ip)):
        print("--far")
        print(spec)


def cmd_forwards(roles: dict, site: str) -> None:
    s = site_of(roles, site)
    for nid, pub in sorted(s["forwarded"].items(), key=lambda x: x[1]):
        addr = pick_lab_address(Node(nid).addresses())
        if not addr or "/udp/" not in addr:
            raise SystemExit(f"{roles['nodes'][nid]['name']} has no QUIC address to "
                             f"forward to: {addr}")
        print(f"{pub}:{nid}:{addr.split('/udp/')[1].split('/')[0]}")


def cmd_homes() -> None:
    res = subprocess.run(["nft", "-j", "list", "set", "inet", "qaul_scale", "homes"],
                         capture_output=True, text=True)
    if res.returncode != 0:
        raise SystemExit("no firewall set inet qaul_scale homes on this computer "
                         f"(SCALE.md, step 5): {res.stderr.strip()}")
    out = []
    for item in json.loads(res.stdout).get("nftables", []):
        for elem in (item.get("set") or {}).get("elem", []):
            if isinstance(elem, str):
                out.append(str(ipaddress.IPv4Address(elem)))
            else:
                raise SystemExit(f"the homes set holds something other than addresses: {elem}")
    print(",".join(out))


def main() -> None:
    a = sys.argv[1:]
    if a[:1] == ["env"] and len(a) == 3:
        cmd_env(load_roles(a[1]), a[2])
    elif a[:1] == ["far"] and len(a) == 4:
        cmd_far(load_roles(a[1]), a[2], a[3])
    elif a[:1] == ["forwards"] and len(a) == 3:
        cmd_forwards(load_roles(a[1]), a[2])
    elif a == ["homes"]:
        cmd_homes()
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
