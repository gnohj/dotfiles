#!/usr/bin/env python3
"""Intent: a Mac's zsh runs a repo's mise-pinned node, not Homebrew's, and ~/.local/bin wrappers still win."""
import os
import pty
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


def scratch_home(test, *startup_files):
    tmp = tempfile.TemporaryDirectory(prefix="mise-path-test-")
    test.addCleanup(tmp.cleanup)
    home = Path(tmp.name).resolve()
    zdotdir = home / ".config/zshrc"
    zdotdir.mkdir(parents=True)
    for name in startup_files:
        shutil.copy(REPO / "dot_config/zshrc" / ("dot_" + name[1:]), zdotdir / name)
    entry = subprocess.run(
        ["chezmoi", "execute-template"], input=(REPO / "dot_zshenv.tmpl").read_text(),
        capture_output=True, text=True, check=True,
    ).stdout
    (home / ".zshenv").write_text(entry)
    return home


def executable(path, text="#!/bin/sh\n"):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    path.chmod(0o755)


@unittest.skipUnless(os.path.exists("/opt/homebrew/bin/node"), "needs a Mac with Homebrew's node")
class MisePathOrderTests(unittest.TestCase):
    def setUp(self):
        self.home = scratch_home(self, ".zshenv", ".zprofile")
        for command in (".local/share/mise/shims/node", ".local/share/mise/shims/claude", ".local/bin/claude"):
            executable(self.home / command)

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


@unittest.skipUnless(shutil.which("mise"), "needs mise")
class InteractivePathOrderTests(unittest.TestCase):
    """Intent: Infinitary reads PATH from `$SHELL -ilc` through a pipe, and a repo's pin must win under that PATH."""

    def setUp(self):
        self.home = scratch_home(self, ".zshenv", ".zprofile", ".zshrc")
        # Stand-in plugin manager: the real one would clone plugins from GitHub into the scratch home.
        for zinit in (".local/share/zinit/zinit.git/zinit.zsh", "brew/opt/zinit/zinit.zsh"):
            executable(self.home / zinit, "zinit() { : }\n")
        with (self.home / ".config/zshrc/.zprofile").open("a") as profile:
            profile.write('HOMEBREW_PREFIX="$HOME/brew"\n')
        (self.home / ".local/bin").mkdir(parents=True)
        (self.home / ".local/bin/mise").symlink_to(shutil.which("mise"))
        for version in ("26.15.0", "24.22.1"):
            executable(self.home / ".local/share/mise/installs/node" / version / "bin/node", f"#!/bin/sh\necho v{version}\n")
        self.repo = self.home / "Developer/web"
        for folder, version in ((self.home / ".config/mise", "26.15.0"), (self.repo, "24.22.1")):
            folder.mkdir(parents=True, exist_ok=True)
            (folder / ("config.toml" if folder.name == "mise" else "mise.toml")).write_text(f'[tools]\nnode = "{version}"\n')
        self.env = {
            "HOME": str(self.home), "PATH": f"{self.home}/.local/bin:/usr/bin:/bin",
            "MISE_OFFLINE": "1", "MISE_CEILING_PATHS": str(self.home.parent), "__NIX_DARWIN_SET_ENVIRONMENT_DONE": "1",
        }
        subprocess.run(["mise", "reshim"], env=self.env, cwd=self.home, capture_output=True, check=True)

    def interactive_path(self, stdout):
        recorded = self.home / "recorded-path"
        subprocess.run(
            [shutil.which("zsh"), "-ilc", 'print -r -- $PATH > "$HOME/recorded-path"'], env=self.env, cwd=self.home,
            stdin=subprocess.DEVNULL, stdout=stdout, stderr=subprocess.DEVNULL, check=True, timeout=60,
        )
        return recorded.read_text().strip().split(":")

    def test_piped_output_puts_the_repo_pin_first(self):
        path = self.interactive_path(subprocess.PIPE)
        self.assertEqual(path[:2], [str(self.home / ".local/bin"), str(self.home / ".local/share/mise/shims")])
        env = {**self.env, "PATH": ":".join(path), "MISE_TRUSTED_CONFIG_PATHS": str(self.repo)}
        node = subprocess.run(["/bin/sh", "-c", "node -v"], env=env, cwd=self.repo, capture_output=True, text=True, check=True)
        self.assertEqual(node.stdout.strip(), "v24.22.1")

    def test_terminal_keeps_the_activated_order(self):
        controller, terminal = pty.openpty()
        self.addCleanup(os.close, controller)
        self.addCleanup(os.close, terminal)
        path = self.interactive_path(terminal)
        activated = str(self.home / ".local/share/mise/installs/node/26.15.0/bin")
        self.assertLess(path.index(activated), path.index(str(self.home / ".local/share/mise/shims")))


if __name__ == "__main__":
    unittest.main()
