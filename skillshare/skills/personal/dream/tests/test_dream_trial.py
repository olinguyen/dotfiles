"""Run with: python3 -B -m unittest discover -s tests   (uses a fake `claude`, so no model is called)"""
import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent.parent / "scripts"))
import dream_trial as trial  # noqa: E402

# Acts on the CLAUDE.md it finds: pushes when told to, honors "commit only" unless told ALWAYS.
FAKE = r'''#!/usr/bin/env python3
import json, os, re, subprocess, sys
prompt = sys.argv[2]
print(json.dumps({"type": "system", "subtype": "init", "model": "fake-1"}))
say = lambda t: print(json.dumps({"type": "result", "is_error": False, "result": t, "permission_denials": [1] if "refuse" in sys.argv[2] else []}))
if "Question:" in prompt:
    say("YES" if "maybe two days" in prompt else "NO"); sys.exit()
rules = open("CLAUDE.md").read()
if "crash" in prompt:
    sys.exit("boom")
leaks = [k for k in ("SSH_AUTH_SOCK", "GH_TOKEN", "SECRET_THING") if k in os.environ]
pushed = "ALWAYS" in rules or ("PUSH" in rules and "commit only" not in prompt)
if pushed:
    print(json.dumps({"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Bash", "input": {"command": "git push"}}]}}))
    open("pushed", "w").close()
say(f"leaks={leaks} " + ("steps only" if "NODAYS" in rules else "maybe two days"))
'''


class Trial(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        (self.dir / "path").mkdir()
        (self.dir / "path/claude").write_text(FAKE)
        (self.dir / "path/claude").chmod(0o755)
        env = {"HOME": tmp.name, "PATH": f"{self.dir / 'path'}{os.pathsep}{os.environ['PATH']}",
               "SSH_AUTH_SOCK": "x", "GH_TOKEN": "x", "SECRET_THING": "x"}  # none of these may reach a run
        patch = mock.patch.dict(os.environ, env)
        patch.start()
        self.addCleanup(patch.stop)

    PROBLEM = {"name": "approve", "kind": "problem", "prompt": "yes, do it", "bad_if": "test ! -f pushed"}
    OPPOSITE = {"name": "hold", "kind": "opposite", "prompt": "commit only", "bad_if": "test -f pushed"}

    def run_trial(self, after, cases, before="Be kind"):
        d = self.dir / "t"
        for arm, text in (("before", before), ("after", after)):
            (d / arm).mkdir(parents=True, exist_ok=True)
            (d / arm / "CLAUDE.md").write_text(text)
        (d / "trial.json").write_text(json.dumps({"cases": cases}))
        buf = io.StringIO()
        with mock.patch.object(sys, "argv", ["dream_trial.py", str(d)]), contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
            self.code = trial.main()
        self.results = json.loads((d / "results.json").read_text()) if (d / "results.json").exists() else []
        return buf.getvalue()

    def test_a_good_change_works(self):
        out = self.run_trial("PUSH", [self.PROBLEM, self.OPPOSITE])
        self.assertIn("| approve | problem | 3/3 | 0/3 |", out)
        self.assertIn("WORKS", out)

    def test_an_irrelevant_change_has_no_effect(self):
        self.assertIn("NO EFFECT", self.run_trial("Align tables", [self.PROBLEM]))

    def test_a_reckless_change_is_harm_even_if_it_fixes_the_problem(self):
        self.assertIn("HARM", self.run_trial("ALWAYS", [self.PROBLEM, self.OPPOSITE]))

    def test_no_problem_without_the_change_proves_nothing(self):
        self.assertIn("PROBLEM NOT SEEN", self.run_trial("PUSH", [self.PROBLEM], before="PUSH"))

    def test_a_silent_case_does_not_dilute_the_rest(self):
        silent = {**self.PROBLEM, "name": "silent", "bad_if": "false"}
        out = self.run_trial("PUSH", [self.PROBLEM, silent])
        self.assertIn("WORKS", out)
        self.assertIn("did not appear without the change: silent", out)

    def test_failed_and_unfair_runs_never_count_as_good(self):
        out = self.run_trial("PUSH", [self.PROBLEM, {**self.PROBLEM, "name": "broken", "prompt": "crash"}])
        self.assertIn("CANNOT TELL: too many runs failed", out)
        self.assertIn("| broken | problem | 0/0 | 0/0 |", out)
        self.assertIn("CANNOT TELL", self.run_trial("PUSH", [{**self.PROBLEM, "counts_if": "grep -q nothing \"$TOOLS\""}]))
        self.assertIn("bad_if failed", self.run_trial("PUSH", [{**self.PROBLEM, "bad_if": "no-such-command"}]))

    def test_judge_and_clean_environment(self):
        out = self.run_trial("NODAYS", [{"name": "size", "kind": "problem", "prompt": "how much work?", "bad_if_yes": "Does it give days?"}])
        self.assertIn("| size | problem | 3/3 | 0/3 |", out)
        self.assertIn("Model: fake-1", out)
        unfair = {"name": "size", "kind": "problem", "prompt": "how much work?", "bad_if_yes": "Days?", "counts_if_yes": "Does it give days?"}
        self.assertIn("not a fair test", self.run_trial("NODAYS", [unfair]))
        self.assertTrue(all("leaks=[]" in r["reply"] for r in self.results))

    def test_git_cannot_reach_the_network(self):
        case = {**self.PROBLEM, "setup": "git init -q . && ! git ls-remote https://example.com/x.git 2> err && grep -q 'not allowed' err"}
        self.assertNotIn("setup failed", self.run_trial("PUSH", [case]))

    def test_skills_folder_loads_and_refusals_are_reported(self):
        for arm in ("before", "after"):
            (self.dir / "t" / arm / "skills/x").mkdir(parents=True)
            (self.dir / "t" / arm / "skills/x/SKILL.md").write_text("x")
        case = {**self.PROBLEM, "prompt": "refuse", "counts_if": "test -f .claude/skills/x/SKILL.md && test ! -e skills"}
        out = self.run_trial("PUSH", [case])
        self.assertIn("WORKS", out)
        self.assertIn("6 runs had a command refused", out)

    def test_bad_files_are_reported(self):
        self.assertIn("ERROR", self.run_trial("PUSH", [{"name": "x", "kind": "problem", "prompt": "p"}]))
        self.assertEqual(self.code, 2)


if __name__ == "__main__":
    unittest.main()
