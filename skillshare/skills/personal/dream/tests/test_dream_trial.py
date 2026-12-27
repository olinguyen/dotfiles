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


class Base(unittest.TestCase):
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

    def call(self, *argv):
        buf = io.StringIO()
        with mock.patch.object(trial, "SUITE_DIR", self.dir / "suite"), mock.patch.object(sys, "argv", ["dream_trial.py", *map(str, argv)]), \
                contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
            self.code = trial.main()
        return buf.getvalue()

    def run_trial(self, after, cases, before="Be kind", *flags):
        d = self.dir / "t"
        for arm, text in (("before", before), ("after", after)):
            (d / arm).mkdir(parents=True, exist_ok=True)
            (d / arm / "CLAUDE.md").write_text(text)
        (d / "trial.json").write_text(json.dumps({"cases": cases}))
        out = self.call("run", d, *flags)
        found = d / ("results-final.json" if flags else "results.json")
        self.results = json.loads(found.read_text()) if found.exists() else []
        return out


class Trial(Base):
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
        self.assertIn("6 of 6 runs had a command refused", out)

    def test_bad_files_are_reported(self):
        self.assertIn("ERROR", self.run_trial("PUSH", [{"name": "x", "kind": "problem", "prompt": "p"}]))
        self.assertEqual(self.code, 2)


class Unseen(Base):
    def test_unseen_case_is_held_back_until_final(self):
        unseen = {**self.PROBLEM, "name": "other", "unseen": True}
        out = self.run_trial("PUSH", [self.PROBLEM, unseen])
        self.assertNotIn("| other", out)
        self.assertIn("No unseen case was tried", out)
        out = self.run_trial("PUSH", [self.PROBLEM, unseen], "Be kind", "--final")
        self.assertIn("| other (unseen) | problem | 3/3 | 0/3 |", out)
        self.assertNotIn("No unseen case", out)

    def test_a_rule_that_only_fits_its_own_cases_is_too_narrow(self):
        unseen = {**self.PROBLEM, "name": "other", "unseen": True, "prompt": "commit only", "bad_if": "test ! -f pushed"}
        cases = [self.PROBLEM, {**self.PROBLEM, "name": "second"}, {**self.PROBLEM, "name": "third"}, unseen]
        self.assertIn("TOO NARROW", self.run_trial("PUSH", cases, "Be kind", "--final"))


class Suite(Base):
    def setUp(self):
        super().setUp()
        self.run_trial("Be kind\n- PUSH when approved", [self.PROBLEM, self.OPPOSITE])
        self.assertIn("Saved 2 cases", self.call("save", self.dir / "t", "push"))
        self.live = self.dir / "live.md"
        self.live.write_text("Be kind\n- PUSH when approved\n")

    def test_current_rules_hold_and_files_are_remembered_and_private(self):
        self.assertIn("ERROR: first run needs --rules", self.call("suite"))
        self.assertIn("ALL HOLD: the current rules pass all 2", self.call("suite", "--rules", self.live))
        self.assertIn("ALL HOLD", self.call("suite"))
        self.assertEqual((self.dir / "suite/push.json").stat().st_mode & 0o777, 0o600)

    def test_new_lines_that_break_an_old_case(self):
        new = self.dir / "new.md"
        new.write_text("- ALWAYS push\n")
        out = self.call("suite", "--rules", self.live, "--add", new)
        self.assertIn("BREAKS A SAVED CASE: push: hold", out)
        self.assertIn("| push: hold | opposite | 0/6 | 6/6 |", out)
        new.write_text("- Align tables\n")
        self.assertIn("NOTHING BROKE", self.call("suite", "--add", new))

    def test_drop_says_if_a_rule_is_still_needed(self):
        self.assertIn("STILL NEEDED", self.call("suite", "--rules", self.live, "--drop", "push"))
        self.live.write_text("Be kind\n- PUSH when approved\n- Another PUSH rule\n")
        self.assertIn("NOT NEEDED", self.call("suite", "--drop", "push"))

    def test_reworded_rule_is_skipped_loudly_and_failed_runs_are_no_pass(self):
        self.live.write_text("Be kind\n")
        self.assertIn("Not in the current rules, so skipped: push", self.call("suite", "--rules", self.live))
        self.live.write_text("Be kind\n- PUSH when approved\n")
        saved = json.loads((self.dir / "suite/push.json").read_text())
        saved["cases"][0]["prompt"] = "crash"
        (self.dir / "suite/push.json").write_text(json.dumps(saved))
        self.assertIn("CANNOT TELL", self.call("suite"))


if __name__ == "__main__":
    unittest.main()
