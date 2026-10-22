#!/usr/bin/env python3
"""tools/export.sh `build_info` step tests (US-027). Standard library + bash (Git Bash on Windows); no Godot needed.

Run: python tools/test_build_info.py   (on Windows `python` or `py -3`, from Git Bash so `bash` is Git's)
Coverage: the build identity JSON written before every export (fields, version from project.godot, protocol from
autoload/game.gd, CI hash/tag from GITHUB_SHA/GITHUB_REF_NAME, local git hash) and that res://build_info.json does not stay in
the project root (the editor must show "+dev").
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIELDS = {"version", "git", "tag", "date", "protocol", "debug"}


def project_version() -> str:
    with open(os.path.join(ROOT, "project.godot"), encoding="utf-8") as f:
        return re.search(r'^config/version="([^"]*)"', f.read(), re.M).group(1)


def protocol_version() -> int:
    with open(os.path.join(ROOT, "autoload", "game.gd"), encoding="utf-8") as f:
        return int(re.search(r"^const PROTOCOL_VERSION := (\d+)$", f.read(), re.M).group(1))


class BuildInfoStep(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.mkdtemp(prefix="us027_")
        self.out = os.path.join(self.tmp, "info.json")

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_step(self, extra_env: dict[str, str] | None = None, debug: bool = False) -> dict:
        env = dict(os.environ)
        for key in ("GITHUB_SHA", "GITHUB_REF_NAME", "EXPORT_DEBUG"):
            env.pop(key, None)
        env["BUILD_INFO_OUT"] = self.out.replace("\\", "/")
        env.update(extra_env or {})
        # shutil.which follows PATH (Git Bash); a bare "bash" on Windows would start System32's WSL bash first.
        bash = shutil.which("bash")
        if bash is None:
            self.skipTest("bash yok")
        args = [bash, "tools/export.sh"] + (["--debug"] if debug else []) + ["build_info"]
        proc = subprocess.run(args, cwd=ROOT, env=env, capture_output=True, text=True, encoding="utf-8",
                              errors="replace", timeout=60)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertFalse(os.path.exists(os.path.join(ROOT, "build_info.json")), "kökte build_info.json kalmamalı")
        with open(self.out, encoding="utf-8") as f:
            return json.load(f)

    def test_fields_and_sources(self) -> None:
        info = self.run_step()
        self.assertEqual(set(info), FIELDS)
        self.assertEqual(info["version"], project_version())
        self.assertEqual(info["protocol"], protocol_version())
        self.assertIs(info["debug"], False)
        self.assertRegex(info["date"], r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$")
        # Local: short hash (+ "-dirty" with uncommitted changes) or "nogit" outside a git checkout.
        self.assertRegex(info["git"], r"^([0-9a-f]{7,40}(-dirty)?|nogit)$")
        self.assertRegex(info["tag"], r"^[0-9A-Za-z._+-]*$")

    def test_ci_hash_and_tag(self) -> None:
        info = self.run_step({"GITHUB_SHA": "0123456789abcdef0123456789abcdef01234567", "GITHUB_REF_NAME": "test-3"}, debug=True)
        self.assertEqual(info["git"], "0123456")
        self.assertEqual(info["tag"], "test-3")
        self.assertIs(info["debug"], True)

    def test_bad_ci_values_are_neutralised(self) -> None:
        info = self.run_step({"GITHUB_SHA": "not-a-hash;rm", "GITHUB_REF_NAME": "main"})
        self.assertEqual(info["git"], "nogit")
        self.assertNotEqual(info["tag"], "main", "test-* olmayan ref etiket sayılmaz")


if __name__ == "__main__":
    unittest.main()
