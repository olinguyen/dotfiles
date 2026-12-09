#!/bin/bash
# Wired via ~/.claude/settings.json:
#   "fileSuggestion": { "type": "command", "command": "~/.claude/file-suggestion.sh" }

query=$(cat | jq -r '.query')

fd -t f -p \
    --color=never \
    --strip-cwd-prefix=always \
    --max-results=15 \
    -C "$CLAUDE_PROJECT_DIR" \
    "$query"
