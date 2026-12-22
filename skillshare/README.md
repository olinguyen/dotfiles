# Skillshare & T3 Code MCP Setup

Cross-provider AI coding agent skills managed by [skillshare](https://github.com/runkids/skillshare) (`mode: merge`, preserving system/distro skills like Omarchy).

## Targets

- `universal` (`~/.agents/skills`) — Codex, OpenCode, Pi, Gemini, Cursor
- `claude` (`~/.claude/skills`) — Claude Code
- `antigravity` (`~/.gemini/config/skills`) — Antigravity in T3 Code

## Setup on a New Machine

1. Install Skillshare:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/runkids/skillshare/main/install.sh | sh
   # or on macOS / Homebrew:
   # brew install runkids/tap/skillshare
   ```
2. Link dotfiles (links `~/.config/skillshare/{config.yaml,skills}` and runs `skillshare sync -g`):
   ```bash
   ./symlink-dotfiles.sh
   ```
3. Verify:
   ```bash
   skillshare status
   skillshare doctor
   ```

## T3 Code MCP Servers (Per Machine)

T3 Code stores MCP servers per machine/environment rather than syncing them globally. Enable **Settings → Labs → MCP gateway**, then add these in **Settings → Tools**:

| Server | Type | Config |
| :--- | :--- | :--- |
| `context7` | HTTP | `https://mcp.context7.com/mcp` |
| `parallel` | HTTP | `https://mcp.parallel.ai/mcp` |
| `google-workspace` | stdio | Command: `uvx`, Args: `workspace-mcp --tool-tier core`, Env: `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET`, `OAUTHLIB_INSECURE_TRANSPORT=1` |

*(Reuse the same Google Cloud Desktop OAuth Client ID/Secret from your password manager across machines; complete the browser sign-in once on first use.)*
