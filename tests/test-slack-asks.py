#!/usr/bin/env python3
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class SlackAsksTests(unittest.TestCase):
    def test_sweep_started_inside_infinitary_uses_the_work_account(self):
        """A sweep launched from inside Infinitary still uses the work account's Slack connection."""
        with tempfile.TemporaryDirectory(prefix="slack-asks-test-") as tmp:
            home = Path(tmp)
            bin = home / ".local/bin"
            bin.mkdir(parents=True)
            for name in ["slack-asks", "claude"]:
                shutil.copy(ROOT / f"dot_local/bin/executable_{name}", bin / name)
                (bin / name).chmod(0o755)

            def stub(name, body):
                (bin / name).write_text(f"#!/bin/sh\n{body}\n")
                (bin / name).chmod(0o755)

            stub("claude-account", f"""case "$1" in
resolve) echo "$CLAUDE_ACCOUNT" ;;
dir) echo "{home}/.claude-$CLAUDE_ACCOUNT" ;;
token) echo "token-$CLAUDE_ACCOUNT" ;;
esac""")
            stub("mise", f'echo "{bin}/real-claude"')
            stub("real-claude", f"""echo "$CLAUDE_CONFIG_DIR" > "{home}/used-config"
echo '{{"structured_output": {{"items": [], "resolved": [], "error": "", "connected": true}}}}'""")

            env = {
                "HOME": str(home),
                "PATH": "/usr/bin:/bin",
                "CLAUDE_CONFIG_DIR": f"{home}/.claude-infinitary-96cf175a",
                "CLAUDE_CODE_ENTRYPOINT": "infinitary",
            }
            subprocess.run([sys.executable, bin / "slack-asks", "slack"], env=env, check=True, timeout=30)

            self.assertEqual((home / "used-config").read_text().strip(), f"{home}/.claude-work")


if __name__ == "__main__":
    unittest.main()
