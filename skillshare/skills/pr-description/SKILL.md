---
name: pr-description
description: Generate a concise pull request description (Summary, Changes, Testing) by inspecting the current git branch commits and diff against the repository's default branch. Use when the user asks for a PR description, pull request summary, or to draft a PR body.
---

# PR Description

Generate a PR description for the current branch.

Steps:
1. Run `git branch --show-current` to get the current branch name
2. Detect the default base branch (e.g. `git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||'`, falling back to `main` or `master`)
3. Run `git log <base>..HEAD --oneline` to see commits on this branch
4. Run `git diff <base>...HEAD --stat` to see changed files
5. Run `git diff <base>...HEAD` to see actual changes

Write a PR description with this format:

```markdown
## Summary
<2-3 sentences explaining what this PR does and why>

## Changes
<bulleted list of key changes>

## Testing
<how to test these changes, or "N/A" for config/docs changes>
```

Guidelines:
- Keep it concise — reviewers skim PR descriptions
- Focus on the "what" and "why", not implementation details
- Group related changes together
- Mention any breaking changes or migration steps if applicable
