#!/usr/bin/env python3
"""
Metadata-only audit for stripped 1Password Login JSON exports.

Expects a JSON array of objects with metadata fields only:
  {id, title, vault, tags, created_at, updated_at, urls}

Performs:
  - Bulk-import date & staleness analysis
  - Duplicate root-domain and duplicate-title detection
  - Legacy android:// / app:// / chrome-extension:// web cross-matching
  - Concurrent DNS + HTTP root-domain liveness checks (read-only)

Usage:
  python3 audit_metadata.py ~/op-metadata.json [--out audit_results.json]
"""
import argparse
import concurrent.futures
import ipaddress
import json
import re
import socket
import ssl
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter, defaultdict
from pathlib import Path

MULTI_TLDS = {
    "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk",
    "com.au", "net.au", "org.au", "edu.au", "gov.au",
    "co.nz", "net.nz", "org.nz",
    "co.jp", "ne.jp", "or.jp", "ac.jp", "go.jp",
    "co.kr", "or.kr", "go.kr",
    "com.cn", "net.cn", "org.cn", "edu.cn", "gov.cn",
    "com.hk", "edu.hk", "gov.hk", "org.hk",
    "com.sg", "edu.sg", "gov.sg", "org.sg",
    "com.tw", "edu.tw", "gov.tw", "org.tw",
    "com.br", "org.br", "gov.br",
    "com.mx", "org.mx", "gob.mx",
    "gc.ca", "on.ca", "bc.ca", "qc.ca", "ab.ca",
    "com.vn", "edu.vn", "gov.vn", "org.vn",
    "co.in", "org.in", "gov.in", "ac.in",
    "co.za", "org.za", "gov.za",
    "co.il", "org.il",
}

PARKED_HOSTS = (
    "sedoparking.com", "hugedomains.com", "dan.com", "afternic.com",
    "bodis.com", "parkingcrew.net", "above.com", "sav.com", "buydomains.com",
    "domainmarket.com", "undeveloped.com", "uniregistry.com", "godaddy.com/forsale",
    "squadhelp.com", "atom.com/name", "brandpa.com", "namecheap.com/domains",
)

PARKED_BODY_PATTERNS = [
    re.compile(r"this domain (is|may be) for sale", re.I),
    re.compile(r"buy this domain", re.I),
    re.compile(r"domain (name )?has expired", re.I),
    re.compile(r"parked free,? courtesy of", re.I),
    re.compile(r"sedoparking", re.I),
    re.compile(r"hugedomains\.com", re.I),
    re.compile(r"inquire about this domain", re.I),
    re.compile(r"domain is parked", re.I),
]

TITLE_RE = re.compile(r"<title[^>]*>(.*?)</title>", re.I | re.S)


def extract_host(raw_url: str):
    if not raw_url:
        return None, None
    u = raw_url.strip()
    if u.startswith(("android://", "ios://", "chrome-extension://", "moz-extension://", "app://")):
        return None, u.split("://", 1)[0]
    if "://" not in u:
        u = "https://" + u
    try:
        p = urllib.parse.urlparse(u)
        host = (p.hostname or "").lower().strip(".")
        if not host:
            return None, p.scheme
        return host, p.scheme.lower()
    except Exception:
        return None, "invalid"


def is_local_or_ip(host: str) -> bool:
    if not host:
        return False
    if host in ("localhost", "local") or host.endswith(
        (".local", ".lan", ".home", ".internal", ".arpa", ".corp", ".test", ".example")
    ):
        return True
    try:
        ipaddress.ip_address(host)
        return True
    except ValueError:
        return False


def root_domain(host: str) -> str:
    if not host or is_local_or_ip(host):
        return host
    parts = host.split(".")
    if len(parts) <= 2:
        return host
    last2 = ".".join(parts[-2:])
    if last2 in MULTI_TLDS and len(parts) >= 3:
        return ".".join(parts[-3:])
    return last2


def norm_title(t: str) -> str:
    t = re.sub(r"\([^)]*\)", "", t.lower())
    t = re.sub(r"[^a-z0-9]+", " ", t).strip()
    return t


def check_domain(host: str):
    res = {
        "host": host,
        "root": root_domain(host),
        "status": "unknown",
        "dns_ok": False,
        "http_code": None,
        "final_url": None,
        "final_root": None,
        "title": None,
        "note": None,
    }
    if is_local_or_ip(host):
        res["status"] = "local_or_ip"
        return res

    dns_target = host
    try:
        socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)
        res["dns_ok"] = True
    except socket.gaierror as e:
        r = root_domain(host)
        if r != host:
            try:
                socket.getaddrinfo(r, 443, type=socket.SOCK_STREAM)
                res["dns_ok"] = True
                dns_target = r
                res["note"] = f"subdomain_nxdomain_root_ok ({r})"
            except socket.gaierror:
                res["status"] = "nxdomain"
                res["note"] = str(e)
                return res
        else:
            res["status"] = "nxdomain"
            res["note"] = str(e)
            return res

    headers = {
        "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9",
    }

    last_err = None
    for scheme in ("https", "http"):
        url = f"{scheme}://{dns_target}/"
        req = urllib.request.Request(url, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=7) as resp:
                code = resp.getcode()
                final_url = resp.geturl()
                body = resp.read(16384).decode("utf-8", errors="ignore")
                res["http_code"] = code
                res["final_url"] = final_url
                fh, _ = extract_host(final_url)
                res["final_root"] = root_domain(fh) if fh else None
                m = TITLE_RE.search(body)
                if m:
                    res["title"] = re.sub(r"\s+", " ", m.group(1)).strip()[:120]

                fu_low = final_url.lower()
                if any(ph in fu_low for ph in PARKED_HOSTS) or any(p.search(body) for p in PARKED_BODY_PATTERNS):
                    res["status"] = "parked"
                elif res["final_root"] and res["final_root"] != res["root"]:
                    res["status"] = "redirect_other_domain"
                else:
                    res["status"] = "alive"
                return res
        except urllib.error.HTTPError as e:
            code = e.code
            final_url = e.geturl()
            res["http_code"] = code
            res["final_url"] = final_url
            fh, _ = extract_host(final_url)
            res["final_root"] = root_domain(fh) if fh else None
            if code in (401, 403, 405, 406, 429):
                res["status"] = "alive_waf_or_auth"
                return res
            res["status"] = f"http_{code}"
            if scheme == "https":
                return res
        except ssl.SSLError as e:
            last_err = f"ssl_error: {e}"
            continue
        except (urllib.error.URLError, socket.timeout, TimeoutError, ConnectionError, OSError) as e:
            last_err = str(e)
            continue

    res["status"] = "unreachable"
    res["note"] = (res["note"] + "; " if res["note"] else "") + (last_err or "timeout/conn_error")
    return res


def main():
    ap = argparse.ArgumentParser(description="Audit stripped 1Password metadata JSON.")
    ap.add_argument("input", type=Path, help="Path to stripped op-metadata.json")
    ap.add_argument("--out", type=Path, default=None, help="Optional JSON output path")
    ap.add_argument("--workers", type=int, default=40, help="Concurrent liveness threads")
    args = ap.parse_args()

    items = json.loads(args.input.read_text())
    print(f"Loaded {len(items)} items from {args.input}")

    by_root = defaultdict(list)
    by_norm_title = defaultdict(list)
    year_created = Counter()
    year_updated = Counter()
    created_dates = Counter()
    tags_counter = Counter()
    unique_hosts = set()

    for it in items:
        c_date = (it.get("created_at") or "")[:10]
        u_date = (it.get("updated_at") or "")[:10]
        if c_date:
            year_created[c_date[:4]] += 1
            created_dates[c_date] += 1
        if u_date:
            year_updated[u_date[:4]] += 1
        for tg in it.get("tags") or []:
            tags_counter[tg] += 1

        nt = norm_title(it.get("title") or "")
        if nt:
            by_norm_title[nt].append(it)

        urls = it.get("urls") or []
        hosts = [extract_host(u)[0] for u in urls]
        hosts = [h for h in hosts if h]
        for r in sorted({root_domain(h) for h in hosts}):
            by_root[r].append(it)
        for h in hosts:
            unique_hosts.add(h)

    hosts_to_check = sorted(h for h in unique_hosts if not is_local_or_ip(h))
    print(f"Checking {len(hosts_to_check)} unique hosts across {len(by_root)} root domains...")

    host_results = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        futs = {ex.submit(check_domain, h): h for h in hosts_to_check}
        for fut in concurrent.futures.as_completed(futs):
            h = futs[fut]
            try:
                host_results[h] = fut.result()
            except Exception as e:
                host_results[h] = {"host": h, "root": root_domain(h), "status": "error", "note": str(e)}

    item_liveness = {}
    for it in items:
        urls = it.get("urls") or []
        hosts = [extract_host(u)[0] for u in urls]
        hosts = [h for h in hosts if h]
        if not urls:
            item_liveness[it["id"]] = "no_url"
        elif not hosts:
            item_liveness[it["id"]] = "app_only"
        elif all(is_local_or_ip(h) for h in hosts):
            item_liveness[it["id"]] = "local_or_ip"
        else:
            statuses = [host_results.get(h, {}).get("status", "unknown") for h in hosts if not is_local_or_ip(h)]
            if any(s in ("alive", "alive_waf_or_auth") for s in statuses):
                item_liveness[it["id"]] = "alive"
            elif any(s == "redirect_other_domain" for s in statuses):
                item_liveness[it["id"]] = "redirect_other_domain"
            elif any(s == "parked" for s in statuses):
                item_liveness[it["id"]] = "parked"
            elif all(s == "nxdomain" for s in statuses):
                item_liveness[it["id"]] = "nxdomain"
            elif any(s.startswith(("http_4", "http_5")) for s in statuses):
                item_liveness[it["id"]] = next(s for s in statuses if s.startswith("http_"))
            else:
                item_liveness[it["id"]] = statuses[0] if statuses else "unknown"

    dup_roots = {
        r: [
            {
                "id": it["id"],
                "title": it["title"],
                "urls": it["urls"],
                "created_at": (it.get("created_at") or "")[:10],
                "updated_at": (it.get("updated_at") or "")[:10],
                "liveness": item_liveness[it["id"]],
            }
            for it in sorted(its, key=lambda x: x.get("updated_at") or "", reverse=True)
        ]
        for r, its in sorted(by_root.items(), key=lambda kv: (-len(kv[1]), kv[0]))
        if len(its) >= 2
    }

    web_roots = set(by_root.keys())
    app_only_matches = []
    for it in items:
        if item_liveness[it["id"]] == "app_only":
            u = (it.get("urls") or [""])[0]
            pkg = u.split("@", 1)[1].rstrip("/") if "@" in u else u
            toks = [
                t.lower()
                for t in re.split(r"[._/-]+", pkg)
                if len(t) >= 4
                and t.lower() not in ("android", "prod", "client", "frontpage", "music", "lite", "consumer", "event", "chrome", "extension", "html")
            ]
            matches = sorted(r for r in web_roots if any(tok in r for tok in toks))
            app_only_matches.append({"id": it["id"], "title": it["title"], "pkg": pkg, "web_matches": matches[:5]})

    print("\n=== SUMMARY ===")
    print("Vault breakdown:", dict(Counter(it.get("vault") for it in items)))
    print("Top created_at dates:", created_dates.most_common(5))
    print("Year updated:", dict(sorted(year_updated.items())))
    print("Item liveness:", dict(Counter(item_liveness.values())))
    print(f"Duplicate root domains: {len(dup_roots)} groups ({sum(len(v) for v in dup_roots.values())} items)")
    print(f"App-only / extension stubs: {len(app_only_matches)} ({sum(1 for x in app_only_matches if x['web_matches'])} match an existing web root)")

    out = {
        "total_items": len(items),
        "unique_root_domains": len(by_root),
        "year_created": dict(sorted(year_created.items())),
        "year_updated": dict(sorted(year_updated.items())),
        "top_created_dates": created_dates.most_common(10),
        "tags": dict(tags_counter.most_common()),
        "item_liveness_counts": dict(Counter(item_liveness.values())),
        "duplicate_root_domains": dup_roots,
        "app_only_matches": app_only_matches,
        "host_results": host_results,
        "items_enriched": [
            {
                "id": it["id"],
                "title": it["title"],
                "vault": it.get("vault"),
                "urls": it.get("urls") or [],
                "hosts": [extract_host(u)[0] for u in (it.get("urls") or []) if extract_host(u)[0]],
                "roots": sorted({root_domain(extract_host(u)[0]) for u in (it.get("urls") or []) if extract_host(u)[0]}),
                "tags": it.get("tags") or [],
                "created_at": (it.get("created_at") or "")[:10],
                "updated_at": (it.get("updated_at") or "")[:10],
                "liveness": item_liveness[it["id"]],
            }
            for it in items
        ],
    }

    if args.out:
        args.out.write_text(json.dumps(out, indent=2))
        print(f"Wrote {args.out}")


if __name__ == "__main__":
    main()
