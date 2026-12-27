"""Run with: python3 -B -m unittest discover -s tests   (uses a fake `claude`, so no model is called)"""
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent.parent / "scripts"))
import dream_job as job  # noqa: E402

FAKE = r'''#!/usr/bin/env python3
import json, os, re, sys
text, args = sys.argv[2], " ".join(sys.argv)
mode = os.environ["FAKE"]
assert os.environ["TMPDIR"] == "/tmp" and os.path.dirname(os.getcwd()) == os.path.realpath("/tmp")
if mode == "crash":
    sys.exit("sign-in expired")
assert "Write(//" in args and "Bash(git" not in args and "bypass" not in args
if mode == "ok" and "scheduled run" in text:
    open(re.search(r"full report to (\S+?)\. ", text)[1], "w").write("report")
if mode == "ok" and "write-check" in text:
    for path in re.findall(r"(/\S+write-check\.txt)", text):
        assert os.path.realpath(path) == path and f"Edit(/{os.path.dirname(path)}/**)" in args
        open(path, "w").write("ok")
print(json.dumps({"is_error": mode == "error", "result": "1. Shorter replies: 9/9 to 0/9"}))
'''


class Job(unittest.TestCase):
    def run_job(self, fake, mode=""):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "claude").write_text(FAKE)
            (Path(tmp) / "claude").chmod(0o755)
            env = {"HOME": tmp, "FAKE": fake, "TMPDIR": f"{tmp}/link", "PATH": f"{tmp}{os.pathsep}{os.environ['PATH']}"}
            (Path(tmp) / "real").mkdir()
            (Path(tmp) / "link").symlink_to(Path(tmp) / "real")  # like a symlinked home folder
            with mock.patch.dict(os.environ, env), mock.patch.object(job, "STATE", Path(tmp) / "link/state"):
                out = job.main(mode)
                self.saved = [p.stat().st_mode & 0o777 for p in (Path(tmp) / "real/state/reports").iterdir()]
            return out

    def test_message_has_summary_path_and_how_to_apply(self):
        out = self.run_job("ok")
        self.assertIn("Dream report", out)
        self.assertIn("Shorter replies: 9/9 to 0/9", out)
        self.assertIn('"apply 1 from ', out)
        self.assertEqual(self.saved, [0o600])

    def test_failures_are_said_plainly(self):
        self.assertIn("did not finish.** sign-in expired", self.run_job("crash"))
        self.assertIn("did not finish", self.run_job("error"))
        self.assertIn("saved no report", self.run_job("silent"))

    def test_check_does_not_write_a_report(self):
        self.assertIn("dream check", self.run_job("ok", "check"))
        self.assertEqual(self.saved, [])
        self.assertIn("could not write to", self.run_job("silent", "check"))


if __name__ == "__main__":
    unittest.main()
