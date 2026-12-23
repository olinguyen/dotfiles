---
name: 1password-vault-cleanup
description: >-
  Guides a safe, zero-secret-exposure cleanup of any 1Password vault using
  metadata-only `op` CLI exports, DNS/HTTP liveness and exact-URL probes,
  optional Gmail dormancy checks, and local HIBP k-anonymity scans. Use when
  the user wants to clean up a 1Password vault, improve their Watchtower score,
  triage reused/weak passwords, or audit a personal, family, or parents vault.
---

# 1Password Vault Cleanup

## Core Rules

1. **Isolate credentials:** Keep `op` signed in **only in the user's terminal**. Never read plaintext passwords, TOTP seeds, recovery codes, Secret Keys, or raw CSV/1PUX exports into agent context.
2. **Use metadata only:** Run agent analysis strictly on a stripped JSON export containing `{id, title, vault, tags, created_at, updated_at, urls}` (omit `additional_information`/usernames and all secrets).
3. **Archive, never delete:** Generate `op item delete "<id>" --archive` exclusively so every change is reversible via 1Password's Archive.
4. **Keep auth human-driven:** Never use browser/computer-use automation to sign in, rotate passwords, or enroll passkeys/2FA. Guide the user directly in their own browser with the 1Password extension.
5. **Coordinate on shared/parents vaults:** Archiving dead domains/duplicates and repairing broken URLs is safe, but **do not** rotate passwords or add 2FA/passkeys on a family/parents vault without coordinating with the owners so their other devices aren't locked out.

---

## Phase 0 — Scope & Baseline

1. **Separate mixed vaults:** If the vault mixes personal and family/parents items, have the user move the other group into its own vault first.
2. **Scope Watchtower with a Collection:** In 1Password 8, Watchtower scans the active Collection. Instruct the user to click the top-left switcher → **Manage Collections** → create a collection with only the target vault(s) → switch to it.
3. **Clear 5-minute native wins:** Set up the 1Password **Recovery Code / Emergency Kit**, turn **ON** *Settings → Watchtower → Check for vulnerable passwords*, and resolve any **Unsecured websites (`http://`)** card.
4. **Verify:** Record the scoped Watchtower score and counts (Compromised, Reused, Weak, Passkeys available, 2FA available) as the benchmark.

## Phase 1 — Export Metadata (User's Terminal)

Have the user authenticate `op` in their own terminal and export stripped metadata for the target vault:

```bash
op account add   # first time only (skip if desktop app integration is enabled)
eval $(op signin)
op vault list    # confirm exact vault name

VAULT="Private"  # replace with target vault
op item list --vault "$VAULT" --categories Login --format=json \
  | jq '[.[] | {id, title, vault: .vault.name, tags: (.tags // []), created_at, updated_at, urls: [(.urls // [])[].href]}]' \
  > ~/op-metadata.json
```

**Verify:** Inspect `head -n 25 ~/op-metadata.json` and confirm only `{created_at, id, tags, title, updated_at, urls, vault}` keys are present and only the target vault is included.

## Phase 2 — Metadata Audit & Bulk-Archive Waves

Run [audit_metadata.py](./scripts/audit_metadata.py) against `~/op-metadata.json`:

```bash
python3 ./scripts/audit_metadata.py ~/op-metadata.json --out /tmp/audit_results.json
```

Build reviewable, safety-tiered bash scripts using exact 26-char IDs verified against `~/op-metadata.json`:
- **Wave 1 (Zero-risk junk):** Identical no-URL duplicate stubs; legacy `android://` / extension stubs matching an existing web login or discontinued app; retired school/hackathon subdomain clusters; confirmed `nxdomain` or expired reset/checkout URLs.
- **Wave 2 (Superseded duplicates):** Older bulk-import copies where a newer login exists for the same root domain; redundant `/signup`, `/create_account`, `api.`, `http://`, or `m-`/`www-ssl.` entries; old job-application portals.
- **Guidance:**
  - Treat HTTP `401/403/429` and WAF timeouts (airlines, banks, large retailers) as **live**, never dead.
  - Append `|| echo "Skipped (likely SSO): <title>"` to every `op item delete/edit` line. When `op` skips an `ssoLogin` item, **keep the SSO entry** and tell the user to archive any non-SSO password duplicate in the 1Password UI.

**Verify:** Have the user refresh `~/op-metadata.json` after major waves, diff item counts to confirm zero stragglers, and check the updated Watchtower score.

## Phase 3 — Exact Saved-URL Audit & Autofill-Safe Repair

Root-domain checks miss dead deep paths (`404`/`500`), `/logout`, `/signup`, and expired OAuth tokens. Run [check_exact_urls.py](./scripts/check_exact_urls.py):

```bash
python3 ./scripts/check_exact_urls.py ~/op-metadata.json --out /tmp/exact_url_audit.json
```

Generate a reviewable `~/op-fix-broken-urls.sh` script to archive newly confirmed `nxdomain`/dead-duplicate items and repair broken/stale/missing URLs via `op item edit "<id>" --url "<clean-url>"`.

- **Guidance:**
  - **Preserve autofill root domains:** 1Password matches autofill by root domain. Never replace an item's domain with a marketing domain if Sign-In redirects to a different root domain (e.g., `trello.com` → `id.atlassian.com`, banks using a separate `secure.*` domain, or `.ca` vs `.com` portals). Probe the sign-in redirect first; when two domains are needed, add the second URL instead of overwriting (see [troubleshooting.md](./references/troubleshooting.md) for the passkey-safe `add_url` helper).
  - **Protect passkeys:** Never pipe JSON into `op item edit` on any item that may contain a passkey — JSON templates silently overwrite passkeys. Edit passkey items in the 1Password UI.

**Verify:** Re-probe every replacement URL in the generated script to confirm it resolves cleanly on the intended root domain before giving it to the user.

## Phase 4 — Optional Gmail Dormancy Check

Only if the vault belongs to the user, they consent, and Google Workspace Gmail search is available:
1. Exclude Crown Jewels (email, identity, finance, tax, insurance, health, utilities, active infra) — never archive those from email silence.
2. Search remaining untouched bulk-import domains in batches of 8–12 with `after:<YYYY-3>/01/01 -category:promotions (from:a.com OR from:b.com ...)`. If a noisy sender hits the page cap, exclude it and re-query the remaining domains in that batch.
3. Put 3+ year silent, low-stakes sites into a **commented line-per-site** script (`~/op-archive-dormant.sh`) so the user can `#` comment out anything to keep before running.
4. Surface any security alerts or unexpected password-reset emails found during the scan.

## Phase 5 — Optional Local HIBP Breach & Cluster Scan

To verify breached passwords directly (or group reused clusters without exposing any password), have the user run [check_hibp.py](./scripts/check_hibp.py) in **their own terminal**:

```bash
python3 ./scripts/check_hibp.py --vault "$VAULT"
```

It keeps passwords strictly in RAM, queries `api.pwnedpasswords.com` with padded 5-char SHA-1 prefixes, and prints **only** item titles and breach/cluster counts. For checking a single password interactively, use the `check_pw` function in [troubleshooting.md](./references/troubleshooting.md).

## Phase 6 — Low-Disruption Rotation, Tagging & Passkeys

1. **Tag clickable Sprint queues** in 1Password (`op item edit "$id" --tags "cleanup/s1-identity"` and `"cleanup/s2-finance"`).
2. **Prioritize to minimize disruption and burnout:**
   - **First:** Breached clusters (if any) and small/risky/IoT/saved-card reused accounts (zero cross-device sign-out pain).
   - **Second:** Fast **Passkey** upgrades on major active sites (keeps password as fallback, zero sign-out pain, large Watchtower boost). Always verify direct security deep-links with `curl` before sharing a tab-launcher command, or have the user click **Open & Fill** inside 1Password.
   - **Third:** Flagged accounts inside `cleanup/s2-finance` (active banks, brokerages, crypto, tax).
   - **Last:** Disruptive root accounts (Google, Apple) — add Passkey/2FA anytime, and wait for a quiet window with devices handy to rotate passwords if flagged.
   - **Long tail (Just-in-Time):** Do not proactively rotate 100 minor old sites — rotate or archive them the next time they're visited.
3. **Verify:** Confirm passkey enrollment via Watchtower's *Passkeys available* count or the 1Password UI — **never** rely on `op item get --format=json`, which intentionally strips passkey fields. Consult [troubleshooting.md](./references/troubleshooting.md) if Chrome steals passkey popups or a site blocks passkey creation on Linux.

## Phase 7 — Teardown

Once cleanup is complete, have the user remove temporary `cleanup/*` tags in 1Password, delete local temp files, and sign out of `op`:

```bash
rm -f ~/op-metadata.json ~/op-*.sh
op signout --all
# Optional on secondary machines: op account forget
```
