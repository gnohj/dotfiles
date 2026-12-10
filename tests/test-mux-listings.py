#!/usr/bin/env python3
# Multiplexer listing guards that wtrm and treehouse-orphans rely on: a lease with a pane or a failed probe is kept, and a stopped multiplexer contributes nothing.
import importlib.util
import json
import shutil
import subprocess
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "mux_tests", Path(__file__).with_name("test-mux.py")
)
mux_tests = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mux_tests)
ROOT = mux_tests.ROOT


class MuxListingTests(unittest.TestCase):
    stub = mux_tests.MuxTests.stub
    run_mux = mux_tests.MuxTests.run_mux

    def setUp(self):
        mux_tests.MuxTests.setUp(self)
        self.stub(
            "rex",
            """
assert args.pop(0) == "--autostart=false", args
if args == ["server", "status"]:
    sys.exit(4 if os.getenv("TEST_ALL_DOWN") else 0)
elif args == ["ls", "--json"]:
    print(json.dumps({"sessions": [{"session_id": "session:one"}]}))
elif args[:2] == ["window", "ls"]:
    print(json.dumps({"windows": []}))
elif args[:2] == ["block", "ls"]:
    print(json.dumps({"blocks": [{"block_id": "block:one"}]}))
elif args[:2] == ["block", "call"]:
    if os.getenv("TEST_FAIL") == "process": sys.exit(1)
    print(json.dumps({"foreground": {"cwd": os.getenv("TEST_CWD")}} if os.getenv("TEST_PANE") == "rex" else {}))
else:
    sys.exit("unexpected Rex argv: " + repr(args))
""",
        )
        self.stub(
            "treehouse",
            """
assert args[0] == "return", args
with open(os.path.join(os.environ["HOME"], "returns"), "a") as log:
    log.write(json.dumps(args) + "\\n")
""",
        )
        self.wt = self.home / "pool/123"
        self.wt.mkdir(parents=True)
        self.env |= {
            "MUX": str(
                self.stub(
                    "mux-command",
                    f'os.execv("/bin/bash", ["bash", {str(self.mux)!r}, *args])\n',
                )
            ),
            "TEST_CWD": str(self.wt / "nested"),
        }
        pool = self.home / ".treehouse/pool/treehouse-state.json"
        pool.parent.mkdir(parents=True, exist_ok=True)
        pool.write_text(
            json.dumps(
                {
                    "worktrees": [
                        {
                            "leased": True,
                            "lease_holder": "fm-open-web-123-head",
                            "path": str(self.wt),
                        }
                    ]
                }
            )
        )

    def run_function(self, relative, function, end, invocation, **env):
        source = (ROOT / relative).read_text()
        script = source[source.index(function + "() {") : source.index(end)]
        return subprocess.run(
            [
                shutil.which("zsh") if function == "treehouse-orphans" else "/bin/bash",
                "-f" if function == "treehouse-orphans" else "-s",
            ],
            input=script + "\n" + invocation,
            env=self.env | env,
            capture_output=True,
            text=True,
            check=False,
        )

    def test_treehouse_orphans_keeps_leases_with_a_pane_or_a_failed_probe(self):
        for state, code in [({"TEST_PANE": "rex"}, 0), ({"TEST_FAIL": "process"}, 1)]:
            with self.subTest(state=state):
                result = self.run_function(
                    "dot_config/zshrc/dot_zshrc",
                    "treehouse-orphans",
                    "# Housekeeping companion to treehouse-orphans",
                    "treehouse-orphans -r",
                    **state,
                )
                self.assertEqual(result.returncode, code, result.stderr)
                self.assertFalse((self.home / "returns").exists())

    def test_treehouse_orphans_returns_a_lease_with_no_pane(self):
        result = self.run_function(
            "dot_config/zshrc/dot_zshrc",
            "treehouse-orphans",
            "# Housekeeping companion to treehouse-orphans",
            "treehouse-orphans -r",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            [json.loads(line) for line in (self.home / "returns").read_text().splitlines()],
            [["return", str(self.wt), "--force"]],
        )

    def test_wtrm_refuses_a_worktree_with_an_open_pane_or_a_failed_probe(self):
        for state, code in [({"TEST_PANE": "rex"}, 1), ({}, 0), ({"TEST_FAIL": "process"}, 1)]:
            with self.subTest(state=state):
                result = self.run_function(
                    "dot_local/bin/worktree/executable_wtrm",
                    "worktree_available",
                    "delete_one() {",
                    'worktree_available "$HOME/pool/123"',
                    **state,
                )
                self.assertEqual(result.returncode, code, result.stderr)
                self.assertFalse((self.home / "returns").exists())

    def test_stopped_multiplexers_contribute_nothing(self):
        for query in ["tabs", "pane-cwds"]:
            result = self.run_mux(query, "--all-muxes", TEST_ALL_DOWN="1")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "")

    def test_successful_empty_listings_are_not_errors(self):
        for query in ["tabs", "pane-cwds"]:
            result = self.run_mux(query, "--all-muxes")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "")


if __name__ == "__main__":
    unittest.main()
