---
name: 1password-vault-cleanup
description: Safely audit, deduplicate, repair broken URLs, and prioritize password/passkey cleanup for a 1Password vault using metadata-only `op` CLI exports, DNS/HTTP probes, optional Gmail dormancy checks, and local HIBP k-anonymity checks without exposing secrets. Use when cleaning up a 1Password vault, improving Watchtower score, triaging reused/weak passwords, or auditing a personal, family, or parents vault.
---

# 1Password Vault Cleanup

End-to-end, zero-secret-exposure playbook for shrinking a cluttered 1Password vault, fixing broken autofill URLs, and prioritizing password rotation and passkey upgrades.

## Hard Security Invariants

1. **Zero-secret isolation:** Never ask for or inspect plaintext passwords, Master Password, Secret Key, TOTP seeds, recovery codes, or raw CSV/1PUX exports. Keep `op` authenticated **only in the user's own terminal** (never share `OP_SESSION_*` with the agent shell).
2. **Metadata-only input:** All agent analysis runs strictly on a stripped JSON export containing only `{id, title, vault, tags, created_at, updated_at, urls}` (explicitly omitting `additional_information`/usernames and all secret fields).
3. **Reversible archival only:** Always generate `op item delete "<id>" --archive` — **never** permanent delete. Archived items disappear from Watchtower and autofill immediately while staying recoverable in 1Password's Archive.
4. **No browser automation on authenticated security pages:** Do not use browser/computer-use automation to log into accounts, rotate passwords, or enroll passkeys/2FA (DOM snapshots/screenshots risk leaking credentials/recovery codes, and WebAuthn/MFA/CAPTCHAs block automation). The user handles rotations and passkeys directly in their own browser with the 1Password extension.
5. **Shared / family / parents vault guardrail:** Before changing *any* password, enabling 2FA, or adding passkeys in a vault belonging to family members or parents, **coordinate with the account owners first** so they are not locked out on devices that don't sync with this 1Password account. Archiving obvious dead domains/duplicates is safe; rotating active logins must be done together.

---

## Workflow

### Phase 0 — Scope & Safety Net (In 1Password App)
1. **Isolate vaults:** If the vault mixes personal and family/parents logins, move the other group into a dedicated vault first.
2. **Scope Watchtower with a Collection:** In 1Password 8, Watchtower scans the active Collection. Click the top-left account/collection switcher → **Manage Collections** → create a collection containing **only** the target vault(s), switch to it, and record the baseline **Watchtower score** and counts (**Compromised, Reused, Weak, Unsecured HTTP, Passkeys available, 2FA available**).
3. **Quick wins before CLI:**
   - Ensure the **1Password Recovery Code / Emergency Kit** is set up and stored offline.
   - Verify **Settings → Security / Watchtower → Check for vulnerable passwords** is **ON**.
   - Clear any **Unsecured websites (`http://`)** card directly (upgrade to `https://` or archive dead ones).

### Phase 1 — Metadata-Only Export (User Runs in Their Terminal)
Have the user sign in to `op` in their own terminal (or enable desktop-app integration if 1Password desktop is installed) and export stripped metadata for the target vault:

```bash
# If standalone CLI (no desktop app integration):
op account add   # first time only
eval $(op signin)

# Verify exact vault name:
op vault list

# Export metadata ONLY (zero passwords, zero usernames):
VAULT="Private"   # replace with target vault name
op item list --vault "$VAULT" --categories Login --format=json \
  | jq '[.[] | {id, title, vault: .vault.name, tags: (.tags // []), created_at, updated_at, urls: [(.urls // [])[].href]}]' \
  > ~/op-metadata.json

# Sanity-check before letting the agent read it:
head -n 25 ~/op-metadata.json
```

### Phase 2 — Automated Metadata Audit & Bulk-Archive Waves
Run the bundled metadata audit script on `~/op-metadata.json`:

```bash
python3 scripts/audit_metadata.py ~/op-metadata.json --out /tmp/audit_results.json
```

Use the output to build **reviewable, safety-tiered `--archive` scripts** (always verified against exact 26-char IDs from `~/op-metadata.json`):
- **Wave 1 (Highest confidence, zero website visits):**
  - Exact duplicate stubs (e.g., identical items created on the same date with no URL).
  - Legacy bulk-import `android://` / `chrome-extension://` stubs (often titled `"Login"`) that already have a matching web login or belong to discontinued apps.
  - Retired school/university/hackathon subdomain clusters (keep the newest active login if still needed).
  - Confirmed `nxdomain`, retired/acquired, or expired password-reset/checkout URLs.
- **Wave 2 (Superseded duplicates):**
  - Older bulk-import copies where a newer entry for the same domain already exists.
  - Redundant `/signup`, `/create_account`, `/resetpassword`, `api.`, `http://`, or mobile `m-` / `www-ssl.` copies when a canonical login entry exists.
  - Old one-off job/application portals (`myworkdayjobs`, `avature`, `bamboohr`, etc.).
- **Note:** Never classify Akamai/WAF timeouts or HTTP `401/403/429` as dead sites (airlines, banks, and large retailers routinely block automated HTTP probes).

Have the user refresh `~/op-metadata.json` after major waves and check their Watchtower score jump.

### Phase 3 — Exact Saved URL Audit & Autofill-Safe Repair
Root-domain checks miss broken deep links (`/login.aspx` 404s, expired OAuth `?state=...`, `/logout`, `/signup`). Run:

```bash
python3 scripts/check_exact_urls.py ~/op-metadata.json --out /tmp/exact_url_audit.json
```

Generate a reviewable `op-fix-broken-urls.sh` script to:
1. Archive any newly discovered `nxdomain` hosts or dead duplicate OpenID/auth URLs.
2. Repair broken paths, stale `/signup` / `/logout` / OAuth URLs, and missing URLs (`no_url`) to clean canonical `https://` homepages using `op item edit "<id>" --url "<url>"`.

> **CRITICAL — Cross-Domain Autofill Rule:**
> 1Password matches autofill by **root domain**. **Never** replace an item's root domain with a marketing homepage if the actual Sign-In button redirects to a *different* root domain (e.g., `trello.com` → `id.atlassian.com`, banks with separate `secure.*` auth domains, or `.ca` vs `.com` portals).
> Verify where Sign-In actually lands, and when two domains are needed, add the second URL rather than overwriting the first (always guarding against items that contain a passkey — see Gotchas below):
> ```bash
> add_url() {
>   local id="$1" extra="$2"
>   op item get "$id" --format=json \
>     | jq --arg u "$extra" '
>         if any(.fields[]?; .type == "PASSKEY") then error("Passkey present; edit in UI")
>         else .urls = ((.urls // []) + [{"label": "website", "href": $u}] | unique_by(.href))
>         end' \
>     | op item edit "$id" >/dev/null && echo "Updated $id (+$extra)"
> }
> ```

### Phase 4 — Optional Gmail Dormancy Scan
If the vault still has a large tail of untouched bulk-import logins and the user grants permission + provides the Gmail address to check (and Google Workspace MCP is available):
1. Exclude Crown Jewels (identity, finance, tax, insurance, healthcare, utilities, active dev/infra) — **never** bulk-archive those based on email silence.
2. Query the remaining low-priority domains in batches of 8–12 using:
   ```
   after:<YYYY-3>/01/01 -category:promotions (from:domain1.com OR from:domain2.com OR ...)
   ```
3. If any noisy sender hits the page limit, exclude it and re-query the rest of that batch so there are zero blind spots.
4. Put all 3+ year silent, low-stakes accounts into a **commented, line-per-site** reviewable script (`~/op-archive-dormant.sh`) so the user can `#` comment out any site they still want to keep before running.
5. Flag any security alerts or unexpected password-reset emails discovered during the scan.

### Phase 5 — Optional Local HIBP k-Anonymity Scan
If the user wants to verify breached passwords directly (or group reused clusters without exposing any password), have them run the bundled script in **their own terminal**:

```bash
python3 scripts/check_hibp.py --vault "$VAULT"
```

It keeps passwords strictly in RAM, sends only padded 5-char SHA-1 prefixes (`Add-Padding: true`) to `api.pwnedpasswords.com`, and prints **only** item titles and breach/cluster counts.

### Phase 6 — Low-Disruption Prioritization, Tagging & Passkeys
1. **Tag Sprint queues inside 1Password** (`op item edit "$id" --tags "cleanup/s1-identity"` / `"cleanup/s2-finance"`) so the user has clickable checklists in the 1Password sidebar.
2. **Low-disruption rotation order** (avoid burnout and cross-device sign-outs):
   - **Small / risky / breach-prone / IoT / saved-card accounts first** (zero device disruption; eliminates weakest links in reused clusters).
   - **Fast Passkey upgrades** on major modern sites (GitHub, Amazon, LinkedIn, Dropbox, Uber, etc. — keeps password as fallback, zero sign-out pain, huge Watchtower boost; always **verify** direct security deep links with `curl` before sharing).
   - **Active financial / tax / brokerage accounts** (`cleanup/s2-finance`) — only those actually flagged in Watchtower Reused/Weak or missing 2FA.
   - **Disruptive root accounts last** (Google, Apple — wait for a quiet window with devices handy; adding a Passkey/2FA first is zero-disruption even before rotating the password).
   - **Just-in-Time (JIT) for the long tail:** Don't proactively rotate 100 minor old accounts — rotate or archive them the next time they're actually visited.

### Phase 7 — Clean Teardown
Once finished, have the user remove temporary local files, remove temporary `cleanup/*` tags in 1Password, and sign out of `op`:

```bash
rm -f ~/op-metadata.json ~/op-*.sh
op signout --all
# Optional on a secondary/infrequently used machine:
# op account forget
```

---

## Known `op` CLI & 1Password Gotchas

| Gotcha | Impact & Workaround |
| :--- | :--- |
| **`ssoLogin` validation error** | `op item delete --archive` and `op item edit` fail with `unsupported field type: ssoLogin` on "Sign in with Google/Apple" items. Skip safely (`\|\| echo "Skipped (likely SSO)"`), **keep the SSO entry**, and archive any non-SSO password duplicate instead (in the UI if needed). |
| **Passkeys hidden in `op` JSON** | `op item get --format=json` intentionally strips passkey fields per FIDO rules. Do **not** assume `passkey=false` from CLI JSON means passkey creation failed — verify via Watchtower's *Passkeys available* count or item view in the 1Password app. |
| **JSON template overwrites passkeys** | Piping JSON into `op item edit` silently destroys passkeys on that item. Never use JSON-template edits on items that may have a passkey — edit those in the 1Password UI instead. |
| **PayPal passkeys on Linux** | PayPal blocks passkey *creation* on Linux browsers. Use TOTP 2FA on Linux, or create the passkey on macOS/iOS/Android and save it to 1Password (it syncs back to Linux). |
| **Chrome stealing passkey popups** | Turn off *"Offer to save passwords and passkeys"* in `chrome://password-manager/settings` and ensure the 1Password browser extension is unlocked so passkeys save into 1Password (cross-device synced) instead of local OS/Chrome. |
| **Multi-line `read` paste bug** | If giving the user an interactive bash snippet using `read -rs`, wrap it in a shell function so pasting multiple lines doesn't feed line 2 into `read`. |
