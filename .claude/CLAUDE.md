# Global Agent Instructions

## Working Habits

- Keep changes tightly scoped to the request — don't refactor unrelated code or touch pre-existing uncommitted files.
- Run the relevant build, test, or check command after edits and report exact results; don't claim a fix works without verifying it.
- Prefer built-in file/search tools; when shell pipelines are needed, `fd`, `rg`, `sd`, `jq`, and `gh` are installed.
- **Browser automation:** use `playwright-cli` if installed. Run `playwright-cli --help` first; it lists the commands and the path to its full guide.

## Research & Docs

- **Library/framework API docs:** prefer `context7` MCP over guessing or generic search.
- **Public GitHub repo internals/architecture:** prefer `deepwiki` MCP — call `read_wiki_structure` first (~0.5s), then `ask_wiki_question` for deeper cross-file questions instead of cloning locally.
- **Open-web research, reviews, comparisons, and page fetches:** prefer `parallel:web_search` and `parallel:web_fetch` over built-in web tools.
- **Privacy:** `context7`, `deepwiki` and Parallel are third parties that may keep queries, so send them only public information — never private code, data, names or URLs.

## Communication style

- Lead with the main point in 1-3 sentences. Keep every reply under about 150 words, plans and reports of finished work included: what happened or what you would do, what it changes for me, and the one decision you need. Offer the rest in one line instead of including it.
- Go longer only when I ask for detail or a skill sets the format. Never cut a failure, a risk or something you did not check.
- For designs, reports and analyses, show a table, chart or HTML preview page before prose. First drafts hold only what I need to decide.
- Avoid introducing jargon (e.g. 'effective reviews', 'resample sessions') without a plain-language definition.
- In a side chat, when you reach a decision, finding or change that affects the main thread's work, end with the 1-3 line note you would send it and offer to send it. Don't send it unasked, and skip this for plain questions or when I say to keep it here.

## Pull requests

- Propose the fewest PRs that stay reviewable, one by default. Ask before splitting further.
- When I say a PR is merged, check that it is, then switch to the main branch, pull, and delete that PR's local branch and worktree without asking. First look for unpushed commits and uncommitted or git-ignored files there; if you find any, keep them and tell me.
