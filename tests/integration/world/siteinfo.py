#!/usr/bin/env python3
"""What site.sh needs to know about one computer of a world with sites.

  siteinfo.py env ROLES SITE
      KEY=value lines: PUBLIC (1 or 0), ADDRESS (the public computer's name
      or address), NODES, WORLD_NODES (the whole world), EGRESS (this
      computer's ends of links to the public one, space-separated ids),
      FORWARDED (this computer's nodes that the others dial). site.sh reads
      them with sed; nothing is sourced.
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
  siteinfo.py load FILE [SINCE]
      One line on the load site.sh recorded in FILE (results/site-load-*.txt),
      from the epoch SINCE on if given: peak load against the cores, the
      least memory left, the most qaul used.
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
    print(f"WORLD_NODES={len(roles['nodes'])}")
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


LOAD_COLUMNS = ("utc", "load1", "mem_avail_mb", "mem_total_mb", "qauld", "qauld_rss_mb",
                "tmp_free_mb", "disk_free_mb")


def load_summary(path: str, since: float | None = None) -> dict | None:
    """Peaks of a site.sh load file: '# cores N', then one sample a line."""
    cores, rows = None, []
    with open(path) as f:
        for line in f:
            if line.startswith("# cores "):
                cores = int(line.split()[2])
            elif line.strip() and not line.startswith("#"):
                v = line.split()
                if len(v) == len(LOAD_COLUMNS):
                    rows.append(dict(zip(LOAD_COLUMNS, map(float, v))))
    rows = [r for r in rows if since is None or r["utc"] >= since]
    if not rows:
        return None
    peak = max(rows, key=lambda r: r["qauld_rss_mb"])
    return {
        "samples": len(rows), "minutes": round((rows[-1]["utc"] - rows[0]["utc"]) / 60, 1),
        "cores": cores, "load_max": max(r["load1"] for r in rows),
        "mem_total_gb": round(rows[0]["mem_total_mb"] / 1024, 1),
        "mem_avail_min_gb": round(min(r["mem_avail_mb"] for r in rows) / 1024, 1),
        "qaul_max_gb": round(peak["qauld_rss_mb"] / 1024, 1),
        "qaul_per_device_mb": round(peak["qauld_rss_mb"] / peak["qauld"]) if peak["qauld"] else None,
        "tmp_free_min_gb": round(min(r["tmp_free_mb"] for r in rows) / 1024, 1),
        "disk_free_min_gb": round(min(r["disk_free_mb"] for r in rows) / 1024, 1),
    }


def cmd_load(path: str, since: float | None) -> None:
    x = load_summary(path, since)
    if x is None:
        print("no load samples yet")
        return
    print(f"load at most {x['load_max']:.1f} on {x['cores'] or '?'} cores; "
          f"memory free at least {x['mem_avail_min_gb']} of {x['mem_total_gb']} GB; "
          f"qaul used at most {x['qaul_max_gb']} GB "
          f"({x['qaul_per_device_mb'] or '?'} MB a device); "
          f"/tmp free at least {x['tmp_free_min_gb']} GB "
          f"({x['samples']} samples over {x['minutes']} min)")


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
    elif a[:1] == ["load"] and len(a) in (2, 3):
        cmd_load(a[1], float(a[2]) if len(a) == 3 else None)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
