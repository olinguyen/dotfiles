# 1Password Cleanup — Reference & Troubleshooting

Load this reference when handling multi-domain autofill, `op` CLI edge cases, passkey snags, or single-password HIBP checks.

## Adding a Second Login Domain (Passkey-Safe)

When a site's homepage and sign-in portal live on different root domains (e.g., `trello.com` → `id.atlassian.com`), add the second URL rather than replacing the first. Run in the user's terminal:

```bash
add_url() {
  local id="$1" extra="$2"
  op item get "$id" --format=json \
    | jq --arg u "$extra" '
        if any(.fields[]?; .type == "PASSKEY") then error("Passkey present; edit in UI instead")
        else .urls = ((.urls // []) + [{"label": "website", "href": $u}] | unique_by(.href))
        end' \
    | op item edit "$id" >/dev/null && echo "Updated $id (+$extra)"
}

# Example:
# add_url "<item-id>" "https://id.atlassian.com/"
```

> **Note:** Because `op item get --format=json` omits passkey fields per FIDO rules, only use `add_url` on items known **not** to have a passkey. For items with passkeys, add extra websites via **Edit → Add another Website** in the 1Password UI.

## Checking a Single Password Against HIBP Locally

Wrap `read -rs` in a shell function so multi-line pasting does not feed line 2 into `read`:

```bash
check_pw() {
  local pw hash prefix suffix count
  read -rs -p "Password to check (hidden): " pw; echo
  hash=$(printf '%s' "$pw" | sha1sum | awk '{print toupper($1)}')
  unset pw
  prefix="${hash:0:5}"; suffix="${hash:5}"
  count=$(curl -s -H "Add-Padding: true" "https://api.pwnedpasswords.com/range/$prefix" \
    | tr -d '\r' | awk -F: -v s="$suffix" '$1==s {print $2}')
  echo "Seen in known breaches: ${count:-0} times"
}
```

## Restoring or Inspecting Archived Items

- **1Password UI:** Sidebar → **Archive** → search site name → view password or click **Restore**.
- **User's terminal (never paste password output into chat):**
  ```bash
  op item get "<item-id>" --include-archive --fields label=username,label=password --reveal
  ```

## Common Passkey & CLI Snags

- **`unsupported field type: ssoLogin` from `op`:** 1Password CLI cannot modify or archive "Sign in with Google/Apple" items. Keep the SSO entry (it does not hurt Watchtower's password score) and archive any non-SSO duplicate in the 1Password UI.
- **Chrome / Google Password Manager hijacking passkey popups:** Open `chrome://password-manager/settings` and disable *"Offer to save passwords and passkeys"*, then make sure the 1Password browser extension is unlocked so passkeys save into 1Password (cross-device synced) instead of local Chrome/OS.
- **Site blocks passkey creation on Linux (e.g., PayPal):** Enable TOTP 2FA on Linux right away, then enroll the passkey from macOS/iOS/Android into 1Password — once synced in 1Password, it works across devices.
- **Already have a Google Password Manager passkey on a site (e.g., Amazon):** Add a second passkey saved into 1Password first, verify it appears on the item in 1Password, then optionally delete the older browser-specific passkey from the site's security settings.
