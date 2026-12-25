# Skillshare & T3 Code MCP Setup

Cross-provider AI coding agent skills and agents managed by [skillshare](https://github.com/runkids/skillshare) (`mode: merge`, `target_naming: standard`, preserving system/distro skills like Omarchy).

## Who Publishes What

Each skill has exactly one owner, so nothing is installed twice.

| Kind | Lives in | Published by | Machines |
| :--- | :--- | :--- | :--- |
| Team / Amazon agents and skills | AIM packages | `aim` only; skillshare never touches them | Work |
| Personal skills, public | `skills/personal/`, `skills/vendor/` | skillshare | All |
| Personal skills, work-only | `dotfiles-work/skills/` (private repo), linked in as `skills/_work` | skillshare | Work (absent elsewhere) |
| Skills owned by a work repo | a repo's `.claude/skills`, linked in as `skills/_<repo>` | skillshare | Work |
| Plugins with hooks, MCP or subagents | Native Claude plugin, declared under `plugins:` | `skillshare sync --plugins` | All |

Skill-only plugins go through `skillshare install`, not the Claude marketplace, so they reach every agent. If a skill exists in both skillshare and AIM, exclude it from the target AIM already serves (see the `kiro` target).

## Layout

- `global-config.yaml` → symlinked to `~/.config/skillshare/config.yaml` (keep `~/` paths portable across macOS and Linux)
- `skills/` → symlinked to `~/.config/skillshare/skills`
  - Personal skills live under `skills/personal/` (e.g., `personal/obsidian/ingest-paper/`, `personal/pr-description/`, `personal/1password-vault-cleanup/`)
  - Upstream bundles & third-party skills live under `skills/vendor/` (tracked via `bundles:` in `global-config.yaml` and `skills/.metadata.json`, no nested `.git` repos)
- `agents/` → symlinked to `~/.config/skillshare/agents` (shared subagents synced to targets that support them, e.g., `~/.claude/agents`)
- `update.sh` → check or update all upstream skills/bundles and re-sync targets

> **Naming convention (`target_naming: standard`):** Every skill's leaf folder name must match the `name:` field in its `SKILL.md` frontmatter (e.g., `skills/personal/obsidian/ingest-paper/SKILL.md` has `name: ingest-paper`). That lets nested folders like `vendor/obsidian/defuddle` link cleanly as `~/.claude/skills/defuddle`.

## Targets

- `universal` (`~/.agents/skills`) — Codex, OpenCode, Pi, Gemini, Cursor
- `claude` (`~/.claude/skills`, `~/.claude/agents`) — Claude Code
- `antigravity` (`~/.gemini/config/skills`) — Antigravity in T3 Code
- `kiro` (`~/.kiro/skills`, copy mode) — kiro-cli and KiroCrew

Target `include`/`exclude` patterns match the flat name (source path joined with `__`, e.g. `vendor__impeccable`), so use globs like `'*impeccable'`.

## Setup on a New Machine

1. Install Skillshare:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/runkids/skillshare/main/install.sh | sh
   # or on macOS / Homebrew:
   # brew install runkids/tap/skillshare
   ```
2. Link dotfiles (links `~/.config/skillshare/{config.yaml,skills,agents}`, global agent instructions `.claude/CLAUDE.md` to `~/.agents/AGENTS.md`, `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/config/GEMINI.md`, runs `skillshare sync --all -g`, and links `GEMINI.md` + `skills` into any initialized T3 Code Antigravity profiles under `~/.t3/userdata/providers/antigravity/*/config/`):
   ```bash
   ./symlink-dotfiles.sh
   # or on a headless/minimal machine without shell/editor configs:
   ./symlink-dotfiles.sh --agents-only
   ```
   *(If you sign into Antigravity in T3 Code after running this, re-run `./symlink-dotfiles.sh --agents-only` once so the new T3 profile gets the `GEMINI.md` and `skills` symlinks.)*
3. On a work machine, link the private skill folders (the `skills/_*` links are gitignored):
   ```bash
   skillshare link ~/workspace/personal/dotfiles-work/skills --name _work --enable -g
   skillshare link <work-repo>/.claude/skills --name _<repo> -g   # repo-owned skills, if any
   skillshare sync --all -g
   ```
4. Verify:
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

MCP servers are intentionally managed in **T3 Code's MCP Gateway** rather than Skillshare MCP: the gateway provides lazy on-demand stdio startup (so `google-workspace` only spawns on first call), centralized OAuth/secret storage across all providers, per-project/thread toggles, and avoids writing `~/.gemini/config/mcp_config.json` (which adds up to a 10s Antigravity boot wait and disables Antigravity title/commit generation). Avoid registering the same server in both T3 Code and native agent configs.

Enable **Settings → Labs → MCP gateway**, then add these in **Settings → Tools**:

| Server | Type | Config |
| :--- | :--- | :--- |
| `context7` | HTTP | `https://mcp.context7.com/mcp` |
| `deepwiki` | HTTP | `https://mcp.deepwiki.com/mcp` |
| `parallel` | HTTP | `https://mcp.parallel.ai/mcp` |
| `google-workspace` | stdio | Command: `uvx`, Args: `workspace-mcp --tool-tier core`, Env: `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET`, `OAUTHLIB_INSECURE_TRANSPORT=1` |

*(Reuse the same Google Cloud Desktop OAuth Client ID/Secret from your password manager across machines; complete the browser sign-in once on first use. Global agent rules — including `## Research & Docs` — are linked automatically from `.claude/CLAUDE.md` by `./symlink-dotfiles.sh`.)*

## Obsidian Headless Sync (Linux Servers)

On headless Linux servers (without the Obsidian desktop app), sync your vault with [Obsidian Headless](https://help.obsidian.md/headless) (`ob`, requires Node.js 22+):

```bash
npm install -g obsidian-headless --allow-scripts=better-sqlite3
# If global npm bin isn't on PATH, symlink `ob` into ~/.local/bin/ob
ob login
mkdir -p ~/Documents/Obsidian-Vault/Main
ob sync-setup --vault Main --path ~/Documents/Obsidian-Vault/Main --device-name "$(hostname -s)"
ob sync --path ~/Documents/Obsidian-Vault/Main
```

Run `ob sync --path ~/Documents/Obsidian-Vault/Main --continuous` as a `systemd --user` service (with `loginctl enable-linger "$USER"`) and export `OBSIDIAN_VAULT=~/Documents/Obsidian-Vault/Main` in `~/.config/environment.d/20-obsidian.conf` so synced Obsidian skills find the vault automatically.
