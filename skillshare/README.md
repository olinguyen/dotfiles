# Skillshare & T3 Code MCP Setup

Cross-provider AI coding agent skills and agents managed by [skillshare](https://github.com/runkids/skillshare) (`mode: merge`, `target_naming: standard`, preserving system/distro skills like Omarchy).

## Layout

- `global-config.yaml` → symlinked to `~/.config/skillshare/config.yaml` (keep `~/` paths portable across macOS and Linux)
- `skills/` → symlinked to `~/.config/skillshare/skills`
  - Personal skills live at top level or topic folders (e.g., `obsidian/ingest-paper/`, `pr-description/`, `1password-vault-cleanup/`)
  - Upstream bundles & third-party skills live under `skills/vendor/` (tracked via `bundles:` in `global-config.yaml` and `skills/.metadata.json`, no nested `.git` repos)
- `agents/` → symlinked to `~/.config/skillshare/agents` (shared subagents synced to targets that support them, e.g., `~/.claude/agents`)
- `update.sh` → check or update all upstream skills/bundles and re-sync targets

> **Naming convention (`target_naming: standard`):** Every skill's leaf folder name must match the `name:` field in its `SKILL.md` frontmatter (e.g., `skills/obsidian/ingest-paper/SKILL.md` has `name: ingest-paper`). That lets nested folders like `vendor/obsidian/defuddle` link cleanly as `~/.claude/skills/defuddle`.

## Targets

- `universal` (`~/.agents/skills`) — Codex, OpenCode, Pi, Gemini, Cursor
- `claude` (`~/.claude/skills`, `~/.claude/agents`) — Claude Code
- `antigravity` (`~/.gemini/config/skills`) — Antigravity in T3 Code

## Setup on a New Machine

1. Install Skillshare:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/runkids/skillshare/main/install.sh | sh
   # or on macOS / Homebrew:
   # brew install runkids/tap/skillshare
   ```
2. Link dotfiles (links `~/.config/skillshare/{config.yaml,skills,agents}` and runs `skillshare sync --all -g`):
   ```bash
   ./symlink-dotfiles.sh
   ```
3. Verify:
   ```bash
   skillshare status --no-tui
   skillshare doctor
   ```

## Managing Upstream Skills & Plugins

### Unpack a skill bundle / Agent Plugin (e.g., `obsidianmd/obsidian-skills`)
Unpacks the plugin's skills into `skills/vendor/<name>/`, records the bundle in `global-config.yaml` + `skills/.metadata.json`, and syncs to all 3 targets:
```bash
skillshare plugin unpack obsidianmd/obsidian-skills --all-skills --into vendor/obsidian -g
skillshare sync --all -g
```

### Install standalone skills from a plain GitHub repo
```bash
skillshare install owner/repo -s skill-a,skill-b --into vendor -g
skillshare sync --all -g
```
*(Avoid `--track` inside this dotfiles repo — `--track` creates a nested `.git` checkout under `skills/`.)*

### Native Claude plugins (with hooks, MCP, or custom commands)
For plugins that rely on Claude Code's native runtime rather than portable `SKILL.md` files:
```bash
skillshare plugin add owner/repo --plugin <name> --target claude -g
# or adopt an existing native Claude install:
skillshare plugin import --from claude --share -g
# reconcile on a new machine:
skillshare sync --all --plugins -g
```

### Checking & Updating Upstream Skills
```bash
./skillshare/update.sh --check    # read-only check for upstream changes
./skillshare/update.sh --dry-run  # preview updates + sync
./skillshare/update.sh            # update upstream skills & bundles (audited), then sync
```
After updating, review changes with `git diff skillshare/` before committing.

*(Note: CLI commands that modify `global-config.yaml` such as `skillshare target` may expand `~/` to `/home/<user>` or `/Users/<user>` — restore `~/` before committing so the config stays portable.)*

## T3 Code MCP Servers (Per Machine)

T3 Code stores MCP servers per machine/environment rather than syncing them globally. Enable **Settings → Labs → MCP gateway**, then add these in **Settings → Tools**:

| Server | Type | Config |
| :--- | :--- | :--- |
| `context7` | HTTP | `https://mcp.context7.com/mcp` |
| `parallel` | HTTP | `https://mcp.parallel.ai/mcp` |
| `google-workspace` | stdio | Command: `uvx`, Args: `workspace-mcp --tool-tier core`, Env: `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET`, `OAUTHLIB_INSECURE_TRANSPORT=1` |

*(Reuse the same Google Cloud Desktop OAuth Client ID/Secret from your password manager across machines; complete the browser sign-in once on first use.)*
