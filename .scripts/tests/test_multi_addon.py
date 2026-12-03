# /// script
# requires-python = ">=3.12"
# ///
"""Run the repo's Makefile, .busted and .luacov against a temporary two-addon repo.

The real repo ships one addon folder, so it cannot show that the tooling handles
several. Each test builds a throwaway core addon plus one module, then checks that
a target covers both and that a defect in the module alone fails it by name.

Usage:
  make test_tooling

Needs busted, wow-build-tools, lua, uv and the wow-build-tools i18n scripts
(WBT_DIR). toc_check and toc_update reach the network.

Module folders will be named with a separator (RPGLootFeed_Currency). The fixture
module is not yet, because wow-build-tools reads "_" and "-" as a flavor suffix,
finds no addon name for any other suffix, and rejects the folder
(internal/toc/general.go, DetermineProjectName). UnderscoreFolderName covers the
targets that do not go through wow-build-tools' name detection. Once the fix
ships, give MODULE the separator and drop the extra class:
https://github.com/McTalian-WoW-Addons/wow-build-tools/issues/322
"""

import os
import re
import shutil
import subprocess  # nosec B404
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CORE = "RPGLootFeed"
MODULE = "RPGLootFeedFixture"
WBT_DIR = Path(os.environ.get("WBT_DIR") or REPO.parent / "wow-build-tools").resolve()


def interface_line() -> str:
    """The real toc's interface list, so the fixture is as current as the repo."""
    toc = (REPO / CORE / f"{CORE}.toc").read_text(encoding="utf-8")
    match = re.search(r"^## Interface:.*$", toc, re.M)
    if not match:
        raise ValueError("no ## Interface line in the core toc")
    return match.group(0)


def write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def write_addon(root: Path, name: str, dependency: str = "") -> None:
    deps = f"## Dependencies: {dependency}\n" if dependency else ""
    write(
        root,
        f"{name}/{name}.toc",
        f"{interface_line()}\n## Title: {name}\n## Version: @project-version@\n"
        f"{deps}\nlocale/index.xml\nMain.lua\n",
    )
    write(root, f"{name}/.pkgmeta", f"package-as: {name}\n")
    write(
        root,
        f"{name}/Main.lua",
        "local _, ns = ...\n" 'ns.greeting = ns.L and ns.L["Hello"]\n' "return ns\n",
    )
    write(
        root,
        f"{name}/locale/index.xml",
        '<Ui xmlns="http://www.blizzard.com/wow/ui/">\n'
        '    <Script file="enUS.lua"/>\n'
        '    <Script file="deDE.lua"/>\n'
        "</Ui>\n",
    )
    header = "if not LibStub then\n\treturn\nend\n"
    new_locale = f'local L = LibStub("AceLocale-3.0"):NewLocale("{name}", '
    write(
        root,
        f"{name}/locale/enUS.lua",
        f'{header}{new_locale}"enUS", true)\n\n'
        '--#region 1.0.0\nL["Hello"] = "Hello"\n--#endregion\n',
    )
    write(
        root,
        f"{name}/locale/deDE.lua",
        f'{header}{new_locale}"deDE")\n\n'
        '--#region 1.0.0\n-- L["Hello"] = "Hello"\n--#endregion\n',
    )
    write(
        root,
        f"{name}_spec/Main_spec.lua",
        f'describe("{name}", function()\n'
        '\tit("loads its main file", function()\n'
        '\t\tlocal ns = { L = { Hello = "Hello" } }\n'
        f'\t\tassert(loadfile("{name}/Main.lua"))("TestAddon", ns)\n'
        '\t\tassert.are.equal("Hello", ns.greeting)\n'
        "\tend)\n"
        "end)\n",
    )


class MultiAddonTest(unittest.TestCase):
    module = MODULE

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "repo"
        self.root.mkdir()
        for name in ("Makefile", ".busted", ".luacov"):
            shutil.copy(REPO / name, self.root / name)
        # The HTML coverage reporter .luacov names is the repo's own.
        shutil.copytree(REPO / "luacov", self.root / "luacov")
        write(
            self.root,
            ".gitignore",
            ".release\n.i18n-output\n/luacov-html\n/luacov.*out\n",
        )
        write_addon(self.root, CORE)
        write_addon(self.root, self.module, dependency=CORE)
        write(self.root, f"{CORE}_spec/_mocks/helper.lua", "")
        self.git("init", "-q", "-b", "main")
        # The packager refuses a repository without an origin remote.
        self.git("remote", "add", "origin", "https://example.invalid/fixture.git")
        self.commit("fixture")

    def git(self, *args: str) -> None:
        identity = [
            "-c",
            "user.name=fixture",
            "-c",
            "user.email=fixture@example.invalid",
        ]
        command = ["git", *identity, *args]
        subprocess.run(command, cwd=self.root, check=True)  # nosec B603 B607

    def commit(self, message: str) -> None:
        self.git("add", "-A")
        self.git("commit", "-q", "--no-gpg-sign", "-m", message)

    def make(self, *args: str, env: dict[str, str] | None = None) -> tuple[int, str]:
        # A parent make (make test_tooling) must not leak its flags into this one.
        base = {
            k: v for k, v in os.environ.items() if not k.startswith(("MAKE", "MFLAGS"))
        }
        base.pop("WBT_DIR", None)
        proc = subprocess.run(  # nosec B603 B607
            ["make", "--no-print-directory", *args, f"WBT_DIR={WBT_DIR}"],
            cwd=self.root,
            env={**base, **(env or {})},
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            errors="replace",
            timeout=600,
        )
        return proc.returncode, proc.stdout

    def passes(self, *args: str, env: dict[str, str] | None = None) -> str:
        code, out = self.make(*args, env=env)
        self.assertEqual(code, 0, out)
        return out

    def fails_in_module(self, target: str) -> str:
        code, out = self.make(target)
        self.assertNotEqual(code, 0, out)
        self.assertIn(f"{target} failed in addon folder {self.module}/", out)
        return out


def coverage_report(root: Path) -> tuple[str, dict[str, str]]:
    """The HTML coverage index, and the page of each folder it links."""
    html = root / "luacov-html"
    index = (html / "index.html").read_text(encoding="utf-8")
    folders = re.findall(r'href="([^"./][^"]*)/index\.html"', index)
    return index, {
        f: (html / f / "index.html").read_text(encoding="utf-8") for f in folders
    }


class TestsAndCoverage(MultiAddonTest):
    def test_every_spec_dir_runs(self) -> None:
        for target in ("test", "test-ci"):
            with self.subTest(target):
                out = self.passes(target)
                if target == "test":
                    self.assertIn("2 successes", out)
                else:
                    self.assertIn("ok 2", out)

    def test_pattern_and_file(self) -> None:
        self.assertIn(
            "1 success", self.passes("test-pattern", f"PATTERN={self.module} loads")
        )
        self.assertIn(
            "1 success",
            self.passes("test-file", f"FILE={self.module}_spec/Main_spec.lua"),
        )

    def test_module_spec_failure_fails_the_run(self) -> None:
        write(
            self.root,
            f"{self.module}_spec/Broken_spec.lua",
            'it("breaks", function() error("x") end)\n',
        )
        code, out = self.make("test")
        self.assertNotEqual(code, 0, out)
        self.assertIn(f"{self.module}_spec/Broken_spec.lua", out)

    def test_coverage_includes_every_addon(self) -> None:
        self.passes("test-cov")
        _, pages = coverage_report(self.root)
        # Only addon folders are measured: no spec folder, no locale subfolder.
        self.assertEqual(set(pages), {CORE, self.module})
        for addon, page in pages.items():
            self.assertIn("Main.lua", page, addon)
            self.assertNotIn("locale", page, addon)


class Checks(MultiAddonTest):
    def test_all_checks_covers_every_locale_table(self) -> None:
        out = self.passes("all_checks")
        for addon in (CORE, self.module):
            self.assertIn(f"/repo/{addon}/locale", out)
            # One report dir per addon, or the second run would erase the first.
            reports = self.root / ".i18n-output" / addon
            self.assertTrue(list(reports.glob("deDE*")), f"no report in {reports}")

    def test_missing_locale_key_in_module(self) -> None:
        write(
            self.root,
            f"{self.module}/Main.lua",
            'local _, ns = ...\nns.x = ns.L["Absent"]\n',
        )
        self.fails_in_module("i18n_check")
        self.fails_in_module("missing_locale_key_check")

    def test_a_key_defined_only_in_core_does_not_satisfy_a_module(self) -> None:
        enus = self.root / CORE / "locale" / "enUS.lua"
        enus.write_text(enus.read_text() + 'L["CoreOnly"] = "Core only"\n')
        write(
            self.root,
            f"{self.module}/Main.lua",
            'local _, ns = ...\nns.x = ns.L["CoreOnly"]\n',
        )
        self.fails_in_module("i18n_check")

    def test_extra_translation_in_module(self) -> None:
        dede = self.root / self.module / "locale" / "deDE.lua"
        dede.write_text(dede.read_text() + 'L["Stray"] = "Streuner"\n')
        self.fails_in_module("missing_translation_check")

    def test_hardcoded_string_in_module(self) -> None:
        write(
            self.root,
            f"{self.module}/Main.lua",
            'local _, ns = ...\nns:Print("raw text")\n',
        )
        self.fails_in_module("hardcode_string_check")

    def test_i18n_fmt_organizes_every_locale_table(self) -> None:
        for addon in (CORE, self.module):
            enus = self.root / addon / "locale" / "enUS.lua"
            enus.write_text(
                enus.read_text().replace('L["Hello"]', 'L["Zed"] = "Zed"\nL["Hello"]')
            )
        self.passes("i18n_fmt")
        for addon in (CORE, self.module):
            text = (self.root / addon / "locale" / "enUS.lua").read_text()
            self.assertLess(text.index('L["Hello"]'), text.index('L["Zed"]'), addon)

    def test_untracked_file_in_module(self) -> None:
        out = self.passes("check_untracked_files")
        self.assertLess(out.index(f"in {CORE}/."), out.index(f"in {self.module}/."))
        write(self.root, f"{self.module}/Stray.lua", "return\n")
        code, out = self.make("check_untracked_files")
        self.assertNotEqual(code, 0, out)
        self.assertIn(f"untracked files in {self.module}/:", out)
        self.assertIn(f"{self.module}/Stray.lua", out)

    def test_untracked_files_are_reported_for_every_folder(self) -> None:
        for addon in (CORE, self.module):
            write(self.root, f"{addon}/Stray.lua", "return\n")
        code, out = self.make("check_untracked_files")
        self.assertNotEqual(code, 0, out)
        for addon in (CORE, self.module):
            self.assertIn(f"untracked files in {addon}/:", out)
        self.assertEqual(out.count("Please stage or remove them."), 1, out)

    def test_toc_check_and_update(self) -> None:
        self.passes("toc_check")
        self.passes("toc_update")
        toc = self.root / self.module / f"{self.module}.toc"
        toc.write_text(toc.read_text() + "Absent.lua\n")
        self.fails_in_module("toc_check")

    def test_addons_override(self) -> None:
        out = self.passes("check_untracked_files", f"ADDONS={CORE}")
        self.assertNotIn(self.module, out)

    def test_shell_environment_does_not_narrow_the_addons(self) -> None:
        env = {"ADDONS": CORE, "ADDON": self.module}
        self.assertIn(self.module, self.passes("check_untracked_files", env=env))
        self.assertIn("2 successes", self.passes("test", env=env))
        # watch never returns, so read the command it would run.
        self.assertIn(f"build watch -t {CORE} ", self.passes("-n", "watch", env=env))
        out = self.passes("-n", "watch", f"ADDON={self.module}")
        self.assertIn(f"build watch -t {self.module} ", out)


class Builds(MultiAddonTest):
    def test_dev_and_build_package_every_addon(self) -> None:
        for target in ("dev", "build"):
            with self.subTest(target):
                shutil.rmtree(self.root / ".release", ignore_errors=True)
                self.passes(target)
                for addon in (CORE, self.module):
                    self.assertTrue(
                        (self.root / ".release" / addon / f"{addon}.toc").is_file(),
                        addon,
                    )

    def test_module_without_pkgmeta_fails_the_build(self) -> None:
        (self.root / self.module / ".pkgmeta").unlink()
        self.commit("drop pkgmeta")
        self.fails_in_module("dev")

    def test_boot_sim_runs_core_and_names_skipped_modules(self) -> None:
        out = self.passes("boot_sim")
        self.assertIn(f"boot_sim skipped {self.module}/", out)

    def test_deck_targets_cover_every_addon(self) -> None:
        # A stand-in rsync records its arguments instead of reaching a device.
        log = self.root.parent / "rsync.log"
        stub = self.root.parent / "bin" / "rsync"
        write(stub.parent, "rsync", f'#!/bin/sh\necho "$*" >>"{log}"\n')
        stub.chmod(0o755)
        env = {"PATH": f"{stub.parent}{os.pathsep}{os.environ['PATH']}"}
        self.passes("deploy-deck", "DECK_HOST=fixture.invalid", env=env)
        synced = log.read_text()
        for addon in (CORE, self.module):
            self.assertIn(f"./.release/{addon}/ ", synced)
            self.assertIn(f"Interface/AddOns/{addon}/", synced)
        log.unlink()
        self.passes("deck-logs", "DECK_HOST=fixture.invalid", env=env)
        pulled = log.read_text()
        for addon in (CORE, self.module):
            self.assertIn(f"--include={addon}.lua*", pulled)


class UnderscoreFolderName(MultiAddonTest):
    """Discovery does not depend on the naming scheme, apart from the packager."""

    module = f"{CORE}_Fixture"

    def test_make_and_luacov_discover_it(self) -> None:
        self.assertIn("2 successes", self.passes("test"))
        self.passes("i18n_check")
        self.assertIn(f"in {self.module}/.", self.passes("check_untracked_files"))
        self.passes("test-cov")
        _, pages = coverage_report(self.root)
        self.assertEqual(set(pages), {CORE, self.module})
        self.assertIn("Main.lua", pages[self.module])


if __name__ == "__main__":
    unittest.main(verbosity=2)
