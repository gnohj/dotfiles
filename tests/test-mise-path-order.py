#!/usr/bin/env python3
"""Intent: a Mac's zsh runs a repo's mise-pinned node, not Homebrew's, and ~/.local/bin wrappers still win."""
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.path.exists("/opt/homebrew/bin/node"), "needs a Mac with Homebrew's node")
class MisePathOrderTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="mise-path-test-")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        zdotdir = self.home / ".config/zshrc"
        zdotdir.mkdir(parents=True)
        for name in (".zshenv", ".zprofile"):
            shutil.copy(REPO / "dot_config/zshrc" / ("dot_" + name[1:]), zdotdir / name)
        entry = subprocess.run(
            ["chezmoi", "execute-template"], input=(REPO / "dot_zshenv.tmpl").read_text(),
            capture_output=True, text=True, check=True,
        ).stdout
        (self.home / ".zshenv").write_text(entry)
        for command in (".local/share/mise/shims/node", ".local/share/mise/shims/claude", ".local/bin/claude"):
            path = self.home / command
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("#!/bin/sh\n")
            path.chmod(0o755)

    def check(self, flags):
        # A parent that already ran Homebrew's shellenv; the nix flag keeps /etc/zshenv from replacing PATH.
        env = {"HOME": str(self.home), "PATH": "/opt/homebrew/bin:/usr/bin:/bin", "__NIX_DARWIN_SET_ENVIRONMENT_DONE": "1"}
        out = subprocess.run(
            ["/bin/zsh", flags, "command -v node claude"], env=env, capture_output=True, text=True, check=True,
        ).stdout.split()
        self.assertEqual(out, [str(self.home / ".local/share/mise/shims/node"), str(self.home / ".local/bin/claude")])

    def test_login_shell(self):
        self.check("-lc")

    def test_shell_with_inherited_path(self):
        self.check("-c")


if __name__ == "__main__":
    unittest.main()
