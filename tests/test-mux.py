#!/usr/bin/env python3
import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class MuxTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="mux-test-")
        self.addCleanup(self.tmp.cleanup)
        self.home = Path(self.tmp.name)
        self.bin = self.home / ".local/bin"
        self.bin.mkdir(parents=True)
        shutil.copytree(ROOT / "dot_local/bin/mux/shared", self.bin / "mux/shared")
        self.mux = ROOT / "dot_local/bin/mux/executable_mux"
        self.env = {
            "HOME": str(self.home),
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "SHELL": "/bin/bash",
            "LC_ALL": "C.UTF-8",
        }
        self.stub(
            "rex",
            """
assert args.pop(0) == "--autostart=false", args
if args == ["server", "status"]:
    sys.exit(0 if os.getenv("TEST_REX") else 4)
elif args[:2] == ["window", "new"]:
    if os.getenv("TEST_NEW_FAIL"):
        sys.exit(1)
    print(json.dumps({} if os.getenv("TEST_NO_BLOCK") else {"session_id": "session:origin", "window_id": "window:new", "block_ids": ["block:new"]}))
elif args[:2] == ["session", "inspect"]:
    print(json.dumps({"label": "review"}))
elif args == ["client", "ls", "--json"]:
    print(json.dumps({"clients": [] if os.getenv("TEST_NO_CLIENT") else [
        {"client_id": "client:old", "info": {"kind": "app"}, "connection_state": "connected", "connected_at": 1},
        {"client_id": "client:new", "info": {"kind": "app"}, "connection_state": "connected", "connected_at": 2},
        {"client_id": "client:gone", "info": {"kind": "app"}, "connection_state": "disconnected", "connected_at": 3}]}))
elif args[:2] == ["block", "call"] or args[:1] == ["-C"]:
    pass
else:
    sys.exit("unexpected Rex argv: " + repr(args))
""",
        )
        for name in ["jq", "lua"]:
            real = shutil.which(name)
            if real:
                (self.bin / name).symlink_to(real)

    def stub(self, name, body):
        path = self.bin / name
        path.write_text(
            f"#!{shutil.which('python3')}\nimport json, os, sys\nargs = sys.argv[1:]\nwith open(os.path.join(os.environ['HOME'], 'argv.jsonl'), 'a') as log:\n    log.write(json.dumps([os.path.basename(sys.argv[0]), args]) + '\\n')\n"
            + body
        )
        path.chmod(0o755)
        return path

    def run_mux(self, *args, **env):
        return subprocess.run(
            ["/bin/bash", str(self.mux), *args],
            env=self.env | env,
            text=True,
            capture_output=True,
            check=False,
        )

    def test_detection_matrix(self):
        cases = [
            ({"TERM_PROGRAM": "rex", "REX_BLOCK": "b"}, "rex"),
            ({"REX_BLOCK": "b"}, "none"),
            ({"TERM_PROGRAM": "rex"}, "none"),
            ({"MUX_FORCE_KIND": "rex"}, "rex"),
            ({"TEST_REX": "1"}, "rex"),
            ({}, "none"),
        ]
        for env, expected in cases:
            with self.subTest(env=env):
                result = self.run_mux("kind", **env)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.strip(), expected)

    def test_rex_bin_dir_without_path_binary(self):
        rex_dir = self.home / "rex-bundle"
        rex_dir.mkdir()
        (self.bin / "rex").rename(rex_dir / "rex")
        result = self.run_mux("kind", REX_BIN_DIR=str(rex_dir), TEST_REX="1")
        self.assertEqual(result.stdout.strip(), "rex")

    def recorded(self, name="rex"):
        return [
            args
            for tool, args in map(
                json.loads, (self.home / "argv.jsonl").read_text().splitlines()
            )
            if tool == name
        ]

    def test_rex_window_options(self):
        cases = [
            ([], []),
            (["--keep-open"], ["--keep-open"]),
            (["--no-focus"], ["--focus=false"]),
            (["--focus", "--no-focus"], ["--focus=false"]),
        ]
        for options, expected in cases:
            with self.subTest(options=options):
                (self.home / "argv.jsonl").write_text("")
                result = self.run_mux(
                    "window",
                    *options,
                    "--print-pane",
                    "Review",
                    "/a path",
                    "echo 'ok'",
                    MUX_FORCE_KIND="rex",
                    REX_SESSION="session:origin",
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout, "block:new\n")
                calls = self.recorded()
                self.assertEqual(
                    calls[0],
                    [
                        "--autostart=false",
                        "window",
                        "new",
                        "-s",
                        "session:origin",
                        "Review",
                        "-c",
                        "/a path",
                        *expected,
                        "--shell=none",
                        "--json",
                        "--",
                        "env",
                        "SKIP_FETCH=1",
                        "/bin/bash",
                        "-lic",
                        "echo 'ok'",
                    ],
                )
                self.assertEqual(
                    calls[1],
                    [
                        "--autostart=false",
                        "block",
                        "call",
                        "-s",
                        "session:origin",
                        "-b",
                        "block:new",
                        "resize",
                        '{"columns":200,"rows":50}',
                    ],
                )
                if "--no-focus" in options:
                    self.assertEqual(len(calls), 2)
                    continue
                self.assertEqual(len(calls), 4)
                self.assertEqual(
                    calls[-1],
                    [
                        "--autostart=false",
                        "-C",
                        "client:new",
                        "do",
                        "session.select",
                        "session_id=session:origin",
                        "window_id=window:new",
                    ],
                )

    def test_rex_window_env_and_workspace_and_focus(self):
        result = self.run_mux(
            "window",
            "--workspace",
            "session:target",
            "--env",
            "A=b c",
            "--env",
            "B=it's $literal;*",
            "--focus",
            "Review",
            "~/a path",
            "echo ok",
            MUX_FORCE_KIND="rex",
            REX_SESSION="session:origin",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.recorded()
        self.assertEqual(
            calls[0],
            [
                "--autostart=false",
                "window",
                "new",
                "-s",
                "session:target",
                "Review",
                "-c",
                str(self.home / "a path"),
                "--shell=none",
                "--json",
                "--",
                "env",
                "SKIP_FETCH=1",
                "A=b c",
                "B=it's $literal;*",
                "/bin/bash",
                "-lic",
                "echo ok",
            ],
        )
        self.assertEqual(
            calls[-1],
            [
                "--autostart=false",
                "-C",
                "client:new",
                "do",
                "session.select",
                "session_id=session:target",
                "window_id=window:new",
            ],
        )

    def test_rex_session_label(self):
        result = self.run_mux(
            "session-label", MUX_FORCE_KIND="rex", REX_SESSION="session:origin"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "review\n")
        self.assertEqual(
            self.recorded(),
            [["--autostart=false", "session", "inspect", "session:origin", "--json"]],
        )

    def test_rex_window_failures(self):
        for env in [
            {"TEST_NEW_FAIL": "1"},
            {"TEST_NO_BLOCK": "1"},
            {"TEST_NO_CLIENT": "1"},
        ]:
            with self.subTest(env=env):
                result = self.run_mux(
                    "window",
                    "--focus",
                    "Review",
                    "/tmp",
                    "true",
                    MUX_FORCE_KIND="rex",
                    REX_SESSION="session:origin",
                    **env,
                )
                self.assertNotEqual(result.returncode, 0)

    def test_nvim_detection_mirror(self):
        lua = shutil.which("lua")
        if not lua:
            self.skipTest("lua unavailable")
        script = """
local path = arg[1]
local cases = {
  {{TERM_PROGRAM="rex", REX_BLOCK="b"}, "rex"},
  {{REX_BLOCK="b"}, nil},
  {{MUX_FORCE_KIND="rex"}, "rex"},
}
for _, case in ipairs(cases) do
  vim = {env=case[1], fn={system=function() return "none" end, expand=function(s) return s end}, v={shell_error=0}, trim=function(s) return s end}
  local mux = dofile(path)
  assert(mux.kind() == case[2], "unexpected kind: " .. tostring(mux.kind()))
end
"""
        result = subprocess.run(
            [lua, "-", str(ROOT / "dot_config/nvim/lua/config/mux.lua")],
            input=script,
            text=True,
            capture_output=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
