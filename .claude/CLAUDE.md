# Global Agent Instructions

## Working Habits

- Keep changes tightly scoped to the request — don't refactor unrelated code or touch pre-existing uncommitted files.
- Run the relevant build, test, or check command after edits and report exact results; don't claim a fix works without verifying it.
- Prefer built-in file/search tools; when shell pipelines are needed, `fd`, `rg`, `sd`, `jq`, and `gh` are installed.

## Research & Docs

- **Library/framework API docs:** prefer `context7` MCP over guessing or generic search.
- **Public GitHub repo internals/architecture:** prefer `deepwiki` MCP — call `read_wiki_structure` first (~0.5s), then `ask_wiki_question` for deeper cross-file questions instead of cloning locally.
- **Open-web research, reviews, comparisons, and page fetches:** prefer `parallel:web_search` and `parallel:web_fetch` over built-in web tools.
