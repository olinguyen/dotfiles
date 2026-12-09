# --- Terminal fallback --------------------------------------------------------
# Fallback to xterm-256color if the current TERM isn't in terminfo (needed on Linux)
if not infocmp $TERM &>/dev/null
    set -gx TERM xterm-256color
end

# --- Disable vendor auto-activation (we use shims instead) --------------------
set -gx MISE_FISH_AUTO_ACTIVATE 0

# --- Env & session basics -----------------------------------------------------
# Use exported globals (-gx) so they apply to this session without permanently
# writing fish "universal" variables (which can be hard to undo).
# set -gx COLORTERM truecolor # 24-bit color for apps that honor it
set -gx EDITOR nvim # or vim, nano, code -w, etc.
set -gx VISUAL $EDITOR

# --- Greeting & misc ----------------------------------------------------------
set -g fish_greeting

# --- PATH additions -----------------------------------------------------------
fish_add_path -gP $HOME/.atuin/bin
fish_add_path -gP $HOME/.fzf/bin
fish_add_path -gaP ~/.toolbox/bin ~/bin ~/.local/bin ~/.claude/local ~/.krew/bin

# Linuxbrew (Linux only)
if test -d /home/linuxbrew/.linuxbrew/bin
    fish_add_path -gP /home/linuxbrew/.linuxbrew/bin
end

# pnpm / bun (macOS paths)
if test -d ~/Library
    set -gx PNPM_HOME $HOME/Library/pnpm
    fish_add_path -gaP $PNPM_HOME
    set -gx BUN_INSTALL "$HOME/Library/Application Support/reflex/bun"
    fish_add_path -gaP "$BUN_INSTALL/bin"
end

if status is-interactive
    # Alt+Left/Right/Backspace: stop at path separators (/ . etc)
    bind \e\[1\;3D backward-token
    bind \e\[1\;3C forward-token
    bind alt-backspace backward-kill-path-component

    test -f ~/.bash_aliases && source ~/.bash_aliases

    # Directory jumping
    command -q zoxide && zoxide init fish | source

    # AWS config
    set -gx AWS_SDK_LOAD_CONFIG 1
    set -gx AWS_REGION us-west-2
    set -gx AWS_DEFAULT_REGION us-west-2
    set -gx ZED_AWS_REGION us-west-2

    # set -gx BAT_THEME Nord

    # Claude Code
    set -gx DISABLE_TELEMETRY 1
    set -gx DISABLE_ERROR_REPORTING 1
    set -gx DISABLE_BUG_COMMAND 1
    set -gx DISABLE_FEEDBACK_COMMAND 1
    set -gx CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC 1
    set -gx CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY 1
    set -gx CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR 1

    # Init starship
    command -q starship && starship init fish | source

    # Tokyo Night (Ghostty tuned)
    set -gx FZF_DEFAULT_OPTS '
      --color=fg:#c0caf5,bg:#1a1b26,hl:#7aa2f7
      --color=fg+:#c0caf5,bg+:#24283b,hl+:#7dcfff
      --color=info:#7aa2f7,prompt:#7dcfff,pointer:#ff9e64,marker:#9ece6a,spinner:#bb9af7
      --border=rounded
      --layout=reverse
      --height=80%
    '
    set -gx FZF_DEFAULT_COMMAND 'fd --type f --hidden'
    set -gx FZF_CTRL_T_COMMAND 'fd --type f --hidden'
    set -gx FZF_ALT_C_COMMAND 'fd --type d --hidden'

    # Shell history with atuin
    command -q atuin && atuin init fish --disable-up-arrow --disable-ctrl-r | source

    # Runtime management
    command -q mise && fish_add_path -gP ~/.local/share/mise/shims

    # Source private/work config if present
    for f in ~/.config/fish.private/conf.d/*.fish
        source $f
    end

    # Add private functions to function path
    if test -d ~/.config/fish.private/functions
        set -p fish_function_path ~/.config/fish.private/functions
    end
end

# Suppress Electron helper app warnings from Obsidian CLI
function obsidian
    command obsidian $argv 2>/dev/null
end

# opencode
fish_add_path -gP $HOME/.opencode/bin
