---
name: vault-lint
description: Run a fast health check across the Obsidian vault to catch broken wikilinks, +Inbox bloat, empty stubs, Untitled files, Base query errors, and accidental credentials. Use when the user asks to lint the vault, check vault health, find broken links, or audit vault hygiene.
---

# Vault Lint

Run a fast, read-only hygiene audit of the Obsidian vault and propose targeted fixes.

## Vault context

Locate the vault root using `$OBSIDIAN_VAULT` if set, otherwise check `~/Documents/Obsidian-Vault/Main` (or `~/Documents/Obsidian-Vault`). Read `<vault>/AGENTS.md` first for current conventions.

## Checks to run

Run one inspection pass over the active vault (excluding `.obsidian/`, `.smart-env/`, `.trash/`, and `Archive/` unless checking cross-links):

1. **Broken wikilinks:** Scan all active `.md` files (excluding `Templates/` and literal doc examples) for `[[...]]` targets that do not resolve to any note or asset in the vault.
2. **`+Inbox/` backlog & untitled files:** Count files in `+Inbox/` (flag if > 10) and list any `Untitled*` files anywhere outside `Archive/`.
3. **Empty / ghost files & empty dirs:** Flag 0-byte `.md` files, Iconize-only stubs (`sticker:` with no body), and empty folders.
4. **Credential / secret leak scan:** Check for common secret patterns (`hf_`, `ghp_`, `gho_`, `xoxb-`, `xapp-`, `AKIA`, `tvly-`, `exaApiKey=`, private key headers). **NEVER print secret values** — report only file paths and token types.
5. **Obsidian Bases validation:** Verify every `.base` file parses and returns rows via `obsidian base:query path="<relpath>"` (unset `ELECTRON_RUN_AS_NODE` if running inside an Electron host). On headless hosts without the `obsidian` CLI, validate `.base` YAML syntax directly and note that live `base:query` execution was skipped.
6. **Duplicate basenames:** Flag non-`README` duplicate filenames outside `Archive/` that make short `[[wikilinks]]` ambiguous.

## Reporting & Fixing

1. Present a concise health scorecard (pass/warn counts per check) with exact file paths.
2. Group actionable fixes by risk:
   - **Safe mechanical fixes** (broken links with clear targets, empty dirs, formatting)
   - **Needs decision** (empty placeholders, duplicate filenames, `+Inbox/` triage)
   - **Security action required** (live credentials — never auto-move; recommend removal & rotation)
3. **Never delete or move files without explicit user approval.** Use `obsidian move` / `obsidian delete` (trash, never `permanent`) when the desktop CLI is available so links stay updated and deletions stay recoverable; on headless hosts without `obsidian` CLI, move files directly and update any affected `[[wikilinks]]` in the same pass.
