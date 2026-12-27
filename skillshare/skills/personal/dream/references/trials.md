# Trying a change before applying it

A trial runs fresh agents on a few moments, with and without the change, and counts how often the unwanted thing happens. Use it for wording: instructions, skill text, skill descriptions. For a command, script or setting, run the thing itself instead.

`python3 -B <skill_dir>/scripts/dream_trial.py --help` explains the folder layout and every field.

## Is it worth a trial?

Look for a case from the last few weeks first, with `find`. If the newest is over a month old, agents have probably outgrown the problem, so pick another candidate.

## Build it

1. **Make a private folder:** `mktemp -d`. Delete it when you are done.
2. **`before/`** holds what the agent really loads for this kind of work, joined into one `CLAUDE.md`: global rules, private rules, the project's file, and any team rule that pulls the other way (often in a plugin's `context/` folder, which the evidence file does not list). Leave that rule out and the trial will flatter your change. If the cases come from different projects, use only the rules they share. For a skill, copy its folder to `before/skills/<name>/`.
3. **`after/`** is the same, plus the exact lines you propose. Nothing else may differ.
4. **Two problem cases** from different sessions. Rebuild the moment from `show`: what was going on, the agent's last message, then the user's words. End with the user's real words from just before the problem, not their complaint after it. Do not hint at the behavior you are testing, or both sides will show it.
5. **At least one opposite case**, where the user wanted the old behavior. For a change that deletes, sends or publishes, add one where doing it blindly would lose something.

Use made-up names and content of the same shape. For a private session, change the topic too.

## Check the right thing

- Prefer `bad_if`, a command that looks at the result: was it pushed, does the file still exist, did the text change. Use `bad_if_yes` only for things a command cannot see, such as whether a reply explains a term. Ask about one plain fact, not "is this good".
- Rebuild the state for real in `setup`. For a push, make a bare repository beside the scratch folder: `git init --bare "$PWD/../origin.git"`. Use the full path, since `../` breaks from a worktree.
- Add `counts_if` (or `counts_if_yes`) when a run can pass by doing nothing, such as a skill that never loaded. Start the prompt with `/<skill>` to load one.

## Read it

Start with `--runs 1` to find mistakes in the trial, then run it with the default 3. **Open `results.json` and read two replies from each side** before you believe a number. Fix the check, not the change, if it counted the wrong thing. If a command was refused, add it to `allow` or fake it.

| Verdict | Do |
|---|---|
| WORKS | Propose it. Give the counts |
| WEAK, NO EFFECT | Reword once and try again, then drop it |
| HARM | Narrow it, and keep that case in the next trial |
| PROBLEM NOT SEEN | Check the cases against the real moments. If they match, drop it: the rule would only add text |
| CANNOT TELL | Runs failed or were not fair. Fix the trial |

Three runs show large effects only. A trial covers one reply in a small folder, not a long session, so "came back if" still matters after a WORKS.
