#!/usr/bin/env python3
"""Test-3 package files (IS-115): tools/oyna.bat and tools/paket/{OKU-BENI,READ-ME}.txt. Standard library only; no Godot needed.

Run: python3 tools/test_paket.py   (on Windows `python`; tools/ci_local.sh `tools` step)
     python3 tools/test_paket.py --yaz   regenerates the two guide files from docs/tasarim/danisma/test-3-protokol.md §A / §B
- OKU-BENI.txt (TR) / READ-ME.txt (EN) = a title line + the protocol section as plain text (Markdown ** and ` removed), UTF-8 with
  BOM so Windows Notepad shows the Turkish letters; the test fails when the protocol text and the files drift apart.
- oyna.bat: ASCII, no goto; on Windows it is run against a fake exe (INSIDERS_EXE = a .cmd that records its argument line) to check
  the command line `-- --log-on-exit=kayit-<safe name>.json [--low-gfx]`, the name cleaning, the old-log keep and the exit code.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROTOCOL = os.path.join(ROOT, "docs", "tasarim", "danisma", "test-3-protokol.md")
BAT = os.path.join(ROOT, "tools", "oyna.bat")
GUIDES = {
    # file -> (protocol section letter, title line)
    os.path.join(ROOT, "tools", "paket", "OKU-BENI.txt"): ("A", "INSIDERS - Test-3 oyuncu yönergesi (OKU-BENI)"),
    os.path.join(ROOT, "tools", "paket", "READ-ME.txt"): ("B", "INSIDERS - Test-3 player guide (READ-ME)"),
}
BOM = b"\xef\xbb\xbf"


def section(md: str, letter: str) -> str:
    """Body of the protocol's `## <letter>. ...` section (up to the next `## ` heading or `---` rule), trimmed."""
    m = re.search(rf"^## {letter}\. .*?$\n(.*?)(?=^## |^---\s*$)", md, re.M | re.S)
    if not m:
        raise ValueError(f"§{letter} bulunamadı")
    return m.group(1).strip()


def plain(text: str) -> str:
    """Markdown emphasis and code marks removed (Notepad shows them literally)."""
    return text.replace("**", "").replace("`", "")


def expected(path: str) -> str:
    letter, title = GUIDES[path]
    with open(PROTOCOL, encoding="utf-8") as f:
        md = f.read()
    return f"{title}\n\n{plain(section(md, letter))}\n"


def write_guides() -> None:
    for path in GUIDES:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(BOM + expected(path).encode("utf-8"))
        print(f"yazıldı: {os.path.relpath(path, ROOT)}")


class GuideTest(unittest.TestCase):
    def test_guides_match_protocol_with_bom(self) -> None:
        for path in GUIDES:
            with self.subTest(os.path.basename(path)):
                with open(path, "rb") as f:
                    raw = f.read()
                self.assertTrue(raw.startswith(BOM), "UTF-8 BOM yok (Not Defteri Türkçe harfleri bozar)")
                text = raw[len(BOM):].decode("utf-8").replace("\r\n", "\n")
                self.assertEqual(text, expected(path), "protokol §A/§B ile aynı değil: python tools/test_paket.py --yaz")

    def test_guides_name_package_files(self) -> None:
        # The guide tells players to double-click these; they must exist in the package sources.
        for path in GUIDES:
            with open(path, encoding="utf-8-sig") as f:
                text = f.read()
            for name in ("oyna.bat", "perf_dump.bat", "kayit-", "F8"):
                self.assertIn(name, text)
        self.assertTrue(os.path.exists(os.path.join(ROOT, "tools", "perf_dump.bat")))
        self.assertTrue(os.path.exists(BAT))

    def test_section_parser(self) -> None:
        md = "x\n## A. Bir\n\n**k** `c`\n\n## B. İki\nb\n---\n## C. Üç\n"
        self.assertEqual(plain(section(md, "A")), "k c")
        self.assertEqual(section(md, "B"), "b")
        with self.assertRaises(ValueError):
            section(md, "D")


class OynaBatStaticTest(unittest.TestCase):
    def test_ascii_no_goto_and_args(self) -> None:
        with open(BAT, "rb") as f:
            raw = f.read()
        raw.decode("ascii")  # cmd reads the file in the OEM code page: ASCII only
        text = raw.decode("ascii")
        code = "\n".join(ln for ln in text.splitlines() if not ln.lower().startswith("rem "))
        self.assertNotRegex(code.lower(), r"\bgoto\b")
        self.assertEqual(text.count("set /p"), 1, "yalnız ad sorulur (grafik sorusu yok; --low-gfx yalnız argümanla)")
        self.assertIn('"%EXE%" -- --log-on-exit=%LOG%', text)
        self.assertIn('set "LOG=kayit-%SAFE%.json"', text)
        self.assertIn("--low-gfx", text)


def crlf_copy(src: str, dst: str) -> None:
    """Copy with CRLF line ends, as tools/export.sh does for the .bat files (`sed 's/\\r*$/\\r/'`)."""
    with open(src, "rb") as f:
        data = f.read().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    with open(dst, "wb") as f:
        f.write(data)


FAKE_EXE = (
    '@>"%~dp0args.txt" echo %*\r\n'
    '@if defined FAKE_LOG >"%~dp0%FAKE_LOG%" echo {}\r\n'
    "@exit\r\n"
)


@unittest.skipUnless(os.name == "nt" and shutil.which("powershell"), "oyna.bat yalnız Windows'ta (cmd + powershell) koşar")
class OynaBatRunTest(unittest.TestCase):
    def run_bat(self, tmp: str, args: list[str], stdin: str = "", fake_log: str = "") -> tuple[int, str, str]:
        crlf_copy(BAT, os.path.join(tmp, "oyna.bat"))
        fake = os.path.join(tmp, "fake.cmd")
        with open(fake, "w", encoding="ascii", newline="") as f:
            f.write(FAKE_EXE)
        env = dict(os.environ, INSIDERS_EXE=fake)
        env.pop("FAKE_LOG", None)
        if fake_log:
            env["FAKE_LOG"] = fake_log
        stdin_path = os.path.join(tmp, "stdin.txt")
        with open(stdin_path, "w", encoding="ascii", newline="") as f:
            f.write(stdin)
        with open(stdin_path, "rb") as fin:
            proc = subprocess.run(["cmd", "/d", "/c", os.path.join(tmp, "oyna.bat"), *args], cwd=tmp, env=env, stdin=fin,
                                  capture_output=True, timeout=120)
        args_path = os.path.join(tmp, "args.txt")
        line = ""
        if os.path.exists(args_path):
            with open(args_path, encoding="ascii", errors="replace") as f:
                line = f.read().strip()
            os.remove(args_path)
        return proc.returncode, line, proc.stdout.decode("ascii", errors="replace")

    def test_name_arg_and_lite(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            rc, line, out = self.run_bat(tmp, ["anna"], fake_log="kayit-anna.json")
            self.assertEqual(rc, 0, out)
            self.assertEqual(line, "-- --log-on-exit=kayit-anna.json")
            self.assertIn("Kayit yazildi: kayit-anna.json", out)
            # Same name again: the old log is kept as .onceki, the new run writes a fresh one.
            rc, line, out = self.run_bat(tmp, ["anna", "lite"], fake_log="kayit-anna.json")
            self.assertEqual(rc, 0, out)
            self.assertEqual(line, "-- --log-on-exit=kayit-anna.json --low-gfx")
            self.assertTrue(os.path.exists(os.path.join(tmp, "kayit-anna.onceki.json")))

    def test_name_cleaning(self) -> None:
        cases = {
            "Ayşe Nur!": "aysenur",
            "IŞIK_ğüç-2": "isik_guc-2",
            "../..\\x:y*?": "xy",
            "ÇokUzunBirOyuncuAdıBuradaBitmiyor": "cokuzunbiroyuncuadiburad",
            "###": "oyuncu",
        }
        with tempfile.TemporaryDirectory() as tmp:
            for raw, safe in cases.items():
                with self.subTest(raw):
                    rc, line, out = self.run_bat(tmp, [raw], fake_log=f"kayit-{safe}.json")
                    self.assertEqual(line, f"-- --log-on-exit=kayit-{safe}.json", out)
                    self.assertEqual(rc, 0, out)

    def test_prompts_and_missing_log(self) -> None:
        # No arguments: only the name is asked (stdin); no graphics question, so a stray "e" line changes nothing (--low-gfx is
        # argument-only). The fake writes no log -> message + exit code 1.
        with tempfile.TemporaryDirectory() as tmp:
            rc, line, out = self.run_bat(tmp, [], stdin="Can\r\ne\r\n\r\n")
            self.assertEqual(line, "-- --log-on-exit=kayit-can.json")
            self.assertEqual(rc, 1)
            self.assertIn("Kayit yazilamadi", out)
            rc, line, out = self.run_bat(tmp, [], stdin="Can\r\n", fake_log="kayit-can.json")
            self.assertEqual((rc, line), (0, "-- --log-on-exit=kayit-can.json"), out)

    def test_success_line_matches_guides(self) -> None:
        # The guides (§A/§B step 3) quote the black window's line verbatim.
        with tempfile.TemporaryDirectory() as tmp:
            rc, _, out = self.run_bat(tmp, ["anna"], fake_log="kayit-anna.json")
        self.assertEqual(rc, 0, out)
        self.assertIn("Kayit yazildi: kayit-anna.json", out.splitlines())
        for path in GUIDES:
            with open(path, encoding="utf-8-sig") as f:
                self.assertIn("Kayit yazildi: kayit-anna.json", f.read())

    def test_missing_exe(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            crlf_copy(BAT, os.path.join(tmp, "oyna.bat"))
            env = dict(os.environ, INSIDERS_EXE=os.path.join(tmp, "yok.exe"))
            proc = subprocess.run(["cmd", "/d", "/c", os.path.join(tmp, "oyna.bat"), "anna"], cwd=tmp, env=env, stdin=subprocess.DEVNULL,
                                  capture_output=True, timeout=60)
            self.assertEqual(proc.returncode, 1)
            self.assertIn(b"Insiders.exe bulunamadi", proc.stdout)


if __name__ == "__main__":
    if "--yaz" in sys.argv:
        write_guides()
        sys.exit(0)
    unittest.main()
