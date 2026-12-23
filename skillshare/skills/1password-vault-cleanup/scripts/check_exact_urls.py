#!/usr/bin/env python3
"""
Exact saved-URL probe for stripped 1Password Login JSON exports.

Tests the exact saved URL (not just the root domain) for every Login item to catch:
  1. Broken hosts & URLs (NXDOMAIN, unreachable)
  2. Broken saved paths where the root site is alive (404/500/400/503)
  3. Stale one-time / OAuth / signup / logout / reset / checkout URLs
  4. Missing URLs (no_url)
  5. Cross-domain redirects (so autofill root domains are never broken accidentally)

Usage:
  python3 check_exact_urls.py ~/op-metadata.json [--exclude-ids archived.txt] [--out exact_urls.json]
"""
import argparse
import concurrent.futures
import json
import re
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

HEADERS = {
    "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.9",
}

STALE_URL_RE = re.compile(
    r"(oauth|callback|sso-callback|state=|code_challenge|identityTransaction|activation\?|token=|forgot|reset|signup|sign-up|sign_up|register|create_account|checkout|order_confirm|confirmation|logout|jsessionid|bad_credentials|error=)",
    re.I,
)

MULTI_TLDS = {"co.uk", "org.uk", "com.au", "co.jp", "co.in", "qc.ca", "gc.ca", "com.br", "com.sg"}


def root_domain(host: str) -> str:
    if not host:
        return ""
    parts = host.lower().strip(".").split(".")
    if len(parts) >= 3 and ".".join(parts[-2:]) in MULTI_TLDS:
        return ".".join(parts[-3:])
    return ".".join(parts[-2:])


def probe_url(url: str):
    if not url:
        return {"status": "no_url"}
    if url.startswith(("android://", "ios://", "app://", "chrome-extension://", "moz-extension://")):
        return {"status": "app_scheme"}
    u = url if "://" in url else "https://" + url
    p = urllib.parse.urlparse(u)
    host = (p.hostname or "").lower()
    if host in ("localhost", "local") or host.startswith(("192.168.", "10.", "127.")) or host.endswith((".local", ".lan", ".home")):
        return {"status": "local"}
    req = urllib.request.Request(u, headers=HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=8) as r:
            fu = r.geturl()
            fh = (urllib.parse.urlparse(fu).hostname or "").lower()
            return {
                "status": "ok",
                "code": r.getcode(),
                "final": fu,
                "cross_domain": root_domain(host) != root_domain(fh) if fh else False,
            }
    except urllib.error.HTTPError as e:
        fu = e.geturl()
        fh = (urllib.parse.urlparse(fu).hostname or "").lower()
        base = {
            "code": e.code,
            "final": fu,
            "cross_domain": root_domain(host) != root_domain(fh) if fh else False,
        }
        if e.code in (401, 403, 405, 429):
            base["status"] = "waf_or_auth"
        else:
            base["status"] = f"http_{e.code}"
        return base
    except Exception as e:
        return {"status": "error", "err": str(e)[:100]}


def check_item(it):
    urls = it.get("urls") or []
    if not urls:
        return (it, None, {"status": "no_url"}, None, False)
    primary = urls[0]
    res = probe_url(primary)
    stale_match = bool(STALE_URL_RE.search(primary)) if primary.startswith(("http://", "https://")) else False
    root_res = None
    if res["status"].startswith("http_") or res["status"] == "error":
        u = primary if "://" in primary else "https://" + primary
        p = urllib.parse.urlparse(u)
        if p.hostname:
            root_res = probe_url(f"https://{p.hostname}/")
    return (it, primary, res, root_res, stale_match)


def main():
    ap = argparse.ArgumentParser(description="Check exact saved URLs in stripped 1Password metadata.")
    ap.add_argument("input", type=Path, help="Path to stripped op-metadata.json")
    ap.add_argument("--exclude-ids", type=Path, default=None, help="Optional newline-separated item IDs to skip")
    ap.add_argument("--out", type=Path, default=None, help="Optional JSON output path")
    ap.add_argument("--workers", type=int, default=35, help="Concurrent HTTP workers")
    args = ap.parse_args()

    exclude = set()
    if args.exclude_ids and args.exclude_ids.exists():
        exclude = {line.strip() for line in args.exclude_ids.read_text().splitlines() if line.strip()}

    items = [it for it in json.loads(args.input.read_text()) if it["id"] not in exclude]
    print(f"Checking exact saved URLs for {len(items)} items...")

    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        for row in ex.map(check_item, items):
            results.append(row)

    broken_both, broken_path_root_ok, stale_urls, cross_domain, no_url = [], [], [], [], []
    for it, url, res, root_res, stale in sorted(results, key=lambda r: (r[0].get("title") or "").lower()):
        st = res["status"]
        if st == "no_url":
            no_url.append(it)
        elif st in ("app_scheme", "local"):
            continue
        elif st.startswith("http_") or st == "error":
            if root_res and root_res["status"] in ("ok", "waf_or_auth"):
                broken_path_root_ok.append((it, url, res, root_res))
            else:
                broken_both.append((it, url, res, root_res))
        else:
            if res.get("cross_domain"):
                cross_domain.append((it, url, res))
            if stale:
                stale_urls.append((it, url, res))

    print(f"\n1. BROKEN URL & HOST ({len(broken_both)}):")
    for it, u, r, _ in broken_both:
        print(f"   {it['id']} | {it['title']} ({it['updated_at'][:10]}) | {u[:65]} | {r.get('status')} {r.get('err','')[:45]}")

    print(f"\n2. BROKEN SAVED PATH, ROOT ALIVE ({len(broken_path_root_ok)}):")
    for it, u, r, rr in broken_path_root_ok:
        print(f"   {it['id']} | {it['title']} ({it['updated_at'][:10]}) | {u[:60]} | {r.get('status')} -> {rr.get('final')}")

    print(f"\n3. STALE ONE-TIME/OAUTH/SIGNUP/LOGOUT URL ({len(stale_urls)}):")
    for it, u, _ in stale_urls:
        print(f"   {it['id']} | {it['title']} ({it['updated_at'][:10]}) | {u[:75]}")

    print(f"\n4. CROSS-DOMAIN REDIRECTS ({len(cross_domain)}):")
    for it, u, r in cross_domain:
        print(f"   {it['id']} | {it['title']} | {u[:50]} -> {r.get('final')}")

    print(f"\n5. MISSING URL ({len(no_url)}):")
    for it in no_url:
        print(f"   {it['id']} | {it['title']} ({it['updated_at'][:10]})")

    if args.out:
        out = {
            "total_checked": len(items),
            "broken_both": [(it["id"], it["title"], it["updated_at"][:10], u, r, rr) for it, u, r, rr in broken_both],
            "broken_path_root_ok": [(it["id"], it["title"], it["updated_at"][:10], u, r, rr) for it, u, r, rr in broken_path_root_ok],
            "stale_urls": [(it["id"], it["title"], it["updated_at"][:10], u, r) for it, u, r in stale_urls],
            "cross_domain": [(it["id"], it["title"], it["updated_at"][:10], u, r) for it, u, r in cross_domain],
            "no_url": [(it["id"], it["title"], it["updated_at"][:10]) for it in no_url],
        }
        args.out.write_text(json.dumps(out, indent=2))
        print(f"\nWrote {args.out}")


if __name__ == "__main__":
    main()
