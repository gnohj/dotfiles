#!/usr/bin/env python3
"""Intent: dev-box's restricted to-desktop key reads a Mac's active wallpaper, its wallpapers repo's newest commit time and the active theme's name, for the Theme side panel."""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "dot_local/bin/executable_to-desktop"
STILL = "Pictures/wallpapers/Swordsman vs Stone Golems 5K.jpeg"
NEWEST = "1797650965"
THEME = "swordsman-vs-stone-golems-5k"


class ToDesktopWallpaperTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="to-desktop-wallpaper-test-")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / ".local/bin"
        self.bin.mkdir(parents=True)
        self.env = {"HOME": str(self.home), "PATH": "/usr/bin:/bin"}
        self.stub("uname", "echo Darwin")

    def stub(self, name, body):
        path = self.bin / name
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(0o755)

    def run_script(self, *args, **env):
        return subprocess.run(["bash", SCRIPT, *args], env={**self.env, **env}, capture_output=True, text=True)

    def test_forced_key_reads_the_active_wallpaper_newest_commit_and_theme(self):
        schemes = self.home / ".config/colorscheme"
        (schemes / "list").mkdir(parents=True)
        (schemes / "active").mkdir()
        (schemes / f"list/{THEME}-colors.sh").write_text(f'#!/usr/bin/env bash\nwallpaper="$HOME/{STILL}"\n')
        (schemes / "active/active-colorscheme.sh").symlink_to(f"../list/{THEME}-colors.sh")
        repo = self.home / "Developer/wallpapers"
        who = {"GIT_AUTHOR_NAME": "test", "GIT_AUTHOR_EMAIL": "test@example.com", "GIT_COMMITTER_NAME": "test", "GIT_COMMITTER_EMAIL": "test@example.com"}
        git = {**self.env, **who, "GIT_COMMITTER_DATE": f"@{NEWEST} -0600"}
        subprocess.run(["git", "init", "-q", repo], env=git, check=True)
        subprocess.run(["git", "-C", repo, "commit", "-q", "--allow-empty", "-m", "macbook-261218-212925"], env=git, check=True)

        done = self.run_script("--forced", SSH_ORIGINAL_COMMAND="wallpaper")
        self.assertEqual((done.returncode, done.stdout), (0, f"{self.home}/{STILL}\n{NEWEST}\n{THEME}\n"))

    def test_a_mac_without_a_scheme_or_repo_answers_three_empty_lines(self):
        done = self.run_script("--forced", SSH_ORIGINAL_COMMAND="wallpaper")
        self.assertEqual((done.returncode, done.stdout), (0, "\n\n\n"))

    def test_dev_box_asks_the_mac(self):
        self.stub("machine-identity", 'case "$1" in role) echo devbox ;; mac-host) echo macbook ;; esac')
        self.stub("ssh", 'echo "$@"')
        done = self.run_script("wallpaper")
        self.assertEqual(done.stdout, "-o BatchMode=yes -o ConnectTimeout=5 macbook wallpaper\n")


if __name__ == "__main__":
    unittest.main()
