#!/usr/bin/env python3
"""Run dream unattended in Claude Code, for a scheduler. Prints a short message to send to the user.

    dream_job.py          review the time since the last run, save the report, record the run
    dream_job.py check    only prove that Claude Code can sign in, run the scripts and save files (a few seconds)

The agent can run dream's own scripts and read files. It can write only to the report and trial folders,
so it cannot apply its own proposals.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from dream_trial import sign_in_settings  # noqa: E402

SKILL = Path(__file__).resolve().parent.parent
STATE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "agent-dream"
TMP = "/tmp"  # not TMPDIR: a scheduler may put that under the home folder, where trials could load the live CLAUDE.md
READ_ONLY = ("ls", "cat", "rg", "wc", "head", "tail", "sed -n", "jq", "mkdir", "cp")


def prompt(report: Path, work: Path) -> str:
    py = f"python3 -B {SKILL}/scripts"
    return f"""Run the dream skill at {SKILL}/SKILL.md (its folder is <skill_dir>) as a scheduled run.
Do every step up to and including Record. Never apply a change.
Run the scripts exactly as `{py}/dream_harvest.py ...` and `{py}/dream_trial.py ...`, in the foreground. One plain command at a time;
only these others will run: {', '.join(READ_ONLY)}. Put trial folders under {work}, not in mktemp.
Write the full report to {report}. Do this before Record. If a write is refused, stop there: do not
run `record run`, because this period would then be skipped next time.
Your last message goes to the user's phone, so keep it under 100 words, with no private details: one line on what cost them
the most time, then each proposal as a number, a title and its trial counts, then any earlier fix that came back. If there
is nothing to propose, say so in one line."""


def claude(text: str, work: Path, writable: list[Path], timeout: int) -> str:
    settings = work / "settings.json"
    settings.touch(0o600)
    settings.write_text(json.dumps(sign_in_settings()))
    allow = [f"Bash(python3 -B {SKILL}/scripts/{name} *)" for name in ("dream_harvest.py", "dream_trial.py")]
    allow += [f"Bash({name} *)" for name in READ_ONLY] + ["Read"]
    allow += [f"{tool}(/{folder}/**)" for folder in writable for tool in ("Write", "Edit")]
    cli = shutil.which("claude") or str(Path.home() / ".toolbox/bin/claude")
    env = {**os.environ, "PATH": f"{Path(cli).parent}{os.pathsep}{os.environ.get('PATH', '/usr/bin:/bin')}",
           "TMPDIR": TMP, "BASH_DEFAULT_TIMEOUT_MS": "900000", "BASH_MAX_TIMEOUT_MS": "1200000"}
    done = subprocess.run(
        [cli, "-p", text, "--setting-sources", "project", "--settings", str(settings), "--strict-mcp-config",
         "--no-session-persistence", "--tools", "Bash,Read,Write,Edit", "--allowedTools", *allow,
         "--disallowedTools", "Read(~/.aws/**)", "Read(~/.ssh/**)", "Read(~/.midway/**)", "--output-format", "json"],
        cwd=work, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout)
    try:
        result = json.loads(done.stdout)
    except json.JSONDecodeError:
        raise RuntimeError((done.stderr or done.stdout or "no output").strip()[-300:]) from None
    if result.get("is_error"):
        raise RuntimeError(str(result.get("result"))[:300])
    return str(result.get("result") or "").strip()


def main(mode: str = "") -> str:
    """The message to send. Says so plainly if the run failed."""
    os.umask(0o077)
    # Claude Code matches write rules against the real path, so a symlinked home folder must be resolved.
    reports = (STATE / "reports").resolve()
    reports.mkdir(parents=True, exist_ok=True)
    report = reports / f"{datetime.now():%Y-%m-%d}.md"
    work = Path(tempfile.mkdtemp(prefix="dream-job-", dir=TMP)).resolve()
    try:
        if mode == "check":
            harvest = f"python3 -B {SKILL}/scripts/dream_harvest.py"
            probes = [folder / "write-check.txt" for folder in (reports, work)]
            try:
                reply = claude(f"Use the Write tool to write `ok` to {probes[0]} and to {probes[1]}. Then run `{harvest} fixes` "
                               "and reply with only the number of fixes it lists.", work, [reports, work], 300)
                refused = [str(p.parent) for p in probes if not p.exists()]
            finally:
                probes[0].unlink(missing_ok=True)
            if refused:
                return f"**Dream check failed.** Claude Code could not write to {' or '.join(refused)}"
            return f"dream check: Claude Code signed in and ran the script. Fixes on record: {reply[:40]}"
        report.unlink(missing_ok=True)
        message = claude(prompt(report, work), work, [reports, work], 3400)
        if not report.exists():
            return f"**Dream ran, but saved no report.**\n\n{message}"
        return f"**Dream report, {datetime.now():%b %-d}**\n\n{message}\n\nFull report: {report}\nTo apply one, tell Claude in T3: \"apply 1 from {report}\"."
    except (RuntimeError, OSError, subprocess.TimeoutExpired) as exc:
        return f"**Dream did not finish.** {str(exc)[:300]}"
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    print(main(*sys.argv[1:2]))
