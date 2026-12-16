#!/usr/bin/env python3
"""Intent: `up` fills turbo's sign-in file from TURBO_TOKEN so crew shells use web's shared cache, without printing it."""
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "dot_local/bin/executable_turbo-sign-in"
FOLDER = "Library/Application Support/turborepo" if sys.platform == "darwin" else ".config/turborepo"


class TurboSignInTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="turbo-sign-in-test-")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.file = self.home / FOLDER / "config.json"

    def run_script(self):
        # An up terminal still exports the token it started with.
        env = {"HOME": str(self.home), "PATH": os.environ["PATH"], "TURBO_TOKEN": "made-up-stale"}
        done = subprocess.run([SCRIPT], env=env, capture_output=True, text=True, check=True)
        self.assertEqual(done.stdout + done.stderr, "")

    def token(self):
        return json.loads(self.file.read_text())["token"]

    def test_local_wins_over_secrets_in_a_private_file(self):
        # The shape the Bitwarden script writes (printf %q), then a hand-written override.
        (self.home / ".zsh_gnohj_env.secrets").write_text("export TURBO_TOKEN=made-up\\$secret\n")
        self.run_script()
        self.assertEqual(self.token(), "made-up$secret")

        self.file.chmod(0o644)
        (self.home / ".zsh_gnohj_env.local").write_text('export TURBO_TOKEN="made-up-local"\n')
        self.run_script()
        self.assertEqual(self.token(), "made-up-local")
        self.assertEqual(stat.S_IMODE(self.file.stat().st_mode), 0o600)
        self.assertEqual(os.listdir(self.file.parent), ["config.json"])

    def test_no_token_writes_nothing(self):
        (self.home / ".zsh_gnohj_env.secrets").write_text("export OTHER=made-up\n")
        self.run_script()
        self.assertFalse(self.file.exists())


if __name__ == "__main__":
    unittest.main()
