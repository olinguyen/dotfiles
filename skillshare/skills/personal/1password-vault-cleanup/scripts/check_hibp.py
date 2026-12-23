#!/usr/bin/env python3
"""
Local-only HIBP k-anonymity breach & reused-cluster checker for a 1Password vault.

- Run in YOUR terminal with an active `op` session (`eval $(op signin)`).
- Never writes passwords to disk and NEVER prints passwords or hashes.
- Sends ONLY padded 5-char SHA-1 prefixes (Add-Padding: true) to api.pwnedpasswords.com.
- Outputs only item titles, breach counts, and reused-cluster counts.

Usage:
  python3 check_hibp.py [--vault Private]
"""
import argparse
import concurrent.futures
import hashlib
import json
import subprocess
import sys
import urllib.request
from collections import defaultdict


def run_op(args):
    p = subprocess.run(["op", *args], capture_output=True, text=True)
    if p.returncode != 0:
        return None, p.stderr.strip()
    return p.stdout, None


def fetch_item_pw(item):
    out, err = run_op(["item", "get", item["id"], "--format=json", "--reveal"])
    if err or not out:
        return (item["title"], None, err or "skipped")
    try:
        data = json.loads(out)
    except json.JSONDecodeError:
        return (item["title"], None, "json_error")
    pw = None
    for f in data.get("fields") or []:
        if (
            f.get("purpose") == "PASSWORD"
            or f.get("id") == "password"
            or (f.get("label") or "").lower() == "password"
        ):
            val = f.get("value")
            if val:
                pw = val
                break
    if not pw:
        return (item["title"], None, "no_password")
    h = hashlib.sha1(pw.encode("utf-8")).hexdigest().upper()
    del pw
    return (item["title"], h, None)


def query_hibp_prefix(prefix):
    req = urllib.request.Request(
        f"https://api.pwnedpasswords.com/range/{prefix}",
        headers={
            "User-Agent": "local-op-hibp-check",
            "Add-Padding": "true",
        },
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        body = resp.read().decode("utf-8", errors="ignore")
    matches = {}
    for line in body.splitlines():
        if ":" in line:
            suf, cnt = line.strip().split(":", 1)
            try:
                c = int(cnt)
                if c > 0:
                    matches[suf.upper()] = c
            except ValueError:
                pass
    return prefix, matches


def main():
    ap = argparse.ArgumentParser(description="Check a 1Password vault locally against HIBP via k-anonymity.")
    ap.add_argument("--vault", default="Private", help="1Password vault name (default: Private)")
    args = ap.parse_args()

    out, err = run_op(["item", "list", "--vault", args.vault, "--categories", "Login", "--format=json"])
    if err or not out:
        print(f"Error listing items in vault '{args.vault}': {err}", file=sys.stderr)
        print("Make sure you ran: eval $(op signin)", file=sys.stderr)
        sys.exit(1)

    items = json.loads(out)
    print(f"Scanning {len(items)} logins in '{args.vault}' locally via k-anonymity...")

    by_hash = defaultdict(list)
    skipped = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
        for title, h, _ in ex.map(fetch_item_pw, items):
            if h:
                by_hash[h].append(title)
            else:
                skipped += 1

    prefixes = sorted({h[:5] for h in by_hash})
    print(f"Checked {sum(len(v) for v in by_hash.values())} passwords ({len(by_hash)} unique, {skipped} no-password/SSO skipped).")
    print(f"Querying {len(prefixes)} 5-char SHA-1 prefixes on api.pwnedpasswords.com...")

    prefix_tables = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=12) as ex:
        for pref, tbl in ex.map(query_hibp_prefix, prefixes):
            prefix_tables[pref] = tbl

    breached = []
    for h, titles in by_hash.items():
        cnt = prefix_tables.get(h[:5], {}).get(h[5:], 0)
        if cnt > 0:
            breached.append((cnt, sorted(titles)))

    breached.sort(key=lambda x: (-len(x[1]), -x[0]))
    print("\n=== BREACHED PASSWORDS SUMMARY (ZERO PASSWORDS PRINTED) ===")
    if not breached:
        print("0 breached passwords found! Every checked password came back clean on HIBP.")
    else:
        total_items = sum(len(t) for _, t in breached)
        print(f"Found {len(breached)} unique breached password(s) affecting {total_items} login(s):\n")
        for idx, (cnt, titles) in enumerate(breached, 1):
            print(f"  Cluster #{idx} — seen {cnt:,}x in breaches ({len(titles)} login(s)):")
            for t in titles:
                print(f"    - {t}")

    reused_clean = [
        sorted(t)
        for h, t in by_hash.items()
        if len(t) >= 2 and prefix_tables.get(h[:5], {}).get(h[5:], 0) == 0
    ]
    reused_clean.sort(key=lambda t: -len(t))
    print(f"\nNon-breached reused password clusters: {len(reused_clean)} clusters ({sum(len(t) for t in reused_clean)} logins).")
    if reused_clean:
        print("Top 5 largest non-breached reused clusters (titles only):")
        for idx, titles in enumerate(reused_clean[:5], 1):
            print(f"  Reused #{idx} ({len(titles)} logins): {', '.join(titles[:10])}{' ...' if len(titles) > 10 else ''}")


if __name__ == "__main__":
    main()
