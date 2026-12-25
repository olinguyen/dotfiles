# Global Agent Instructions

## Working Habits

- Keep changes tightly scoped to the request — don't refactor unrelated code or touch pre-existing uncommitted files.
- Run the relevant build, test, or check command after edits and report exact results; don't claim a fix works without verifying it.
- Prefer built-in file/search tools; when shell pipelines are needed, `fd`, `rg`, `sd`, `jq`, and `gh` are installed.

## Research & Docs

- **Library/framework API docs:** prefer `context7` MCP over guessing or generic search.
- **Public GitHub repo internals/architecture:** prefer `deepwiki` MCP — call `read_wiki_structure` first (~0.5s), then `ask_wiki_question` for deeper cross-file questions instead of cloning locally.
- **Open-web research, reviews, comparisons, and page fetches:** prefer `parallel:web_search` and `parallel:web_fetch` over built-in web tools.

## Parallel web search (if available)

The Parallel MCP (`web_search`, `web_fetch`, `web_research`, ...) and the `parallel:*` skills send every query and result to a third party. On the free tier Parallel may keep them and train on them; there is no zero data retention, and I have found no Amazon approval for it.

- Use it only for public information: library versions, papers, public docs, vendor research.
- Never put internal data in a query, objective or URL: case, user or reviewer ids, chat text, internal service, table, agent or account names, internal URLs, code, or anything from a work repo or ticket.
- For anything Amazon or Twitch internal, use internal tools instead.

## Communication style

- Lead with the main point in 1-3 sentences. Keep explanations, drafts and review comments short by default; expand only when asked.
- For designs, reports and analyses, show a table, chart or HTML preview page before prose. First drafts hold only what I need to decide.
- Avoid introducing jargon (e.g. 'effective reviews', 'resample sessions') without a plain-language definition.
