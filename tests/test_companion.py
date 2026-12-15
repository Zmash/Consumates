"""Updates with a fake GitHub CLI: newer is installed, older, broken and foreign ZIPs are not. Run: python tests/test_companion.py"""
import os, pathlib, shutil, subprocess, tempfile, zipfile
HERE = pathlib.Path(__file__).resolve().parent.parent
root = pathlib.Path(tempfile.mkdtemp())
addons, bin_ = root / "game/Interface/AddOns", root / "bin"
bin_.mkdir(); addons.mkdir(parents=True)
shutil.copytree(HERE / "Consumates", addons / "Consumates")
(bin_ / "gh.cmd").write_text('@echo off\r\nif "%2"=="view" (\r\nif not "%4"=="me/Tool" exit /b 1\r\ntype "%FAKE%\\tag.txt" 2>nul || exit /b 1\r\n) else (\r\nmkdir "%~9"\r\ncopy "%FAKE%\\*.zip" "%~9\\" >nul\r\n)\r\n')
fake = root / "fake"; fake.mkdir()

def addon(version, files=()):
    d = addons / "Tool"; shutil.rmtree(d, ignore_errors=True); d.mkdir()
    (d / "Tool.toc").write_text(f"## Version: {version}\n## X-Update: me/Tool\n")
    for f in files: (d / f).write_text("old")

def release(version, entries):
    for f in fake.iterdir(): f.unlink()
    (fake / "tag.txt").write_text("v" + version)
    with zipfile.ZipFile(fake / f"Tool-{version}.zip", "w") as z:
        for name, text in entries.items(): z.writestr(name, text)

def run():
    env = dict(os.environ, PATH=f"{bin_};{os.environ['PATH']}", FAKE=str(fake))
    r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(addons / "Consumates/Companion/Companion.ps1"), "-Once"],
                       env=env, capture_output=True, text=True, errors="replace")
    assert r.returncode == 0, r.stderr
    return r.stdout

toc = lambda v: f"## Version: {v}\n## X-Update: me/Tool\n"
try:
    addon("1.9.0", ["gone.lua", "kept.lua"])
    release("1.10.0", {"Tool/Tool.toc": toc("1.10.0"), "Tool/kept.lua": "new", "Tool/sub/a.lua": "a", "Tool_Extra/Tool_Extra.toc": "x"})
    out = run()
    assert "Tool updated to 1.10.0" in out, out
    d = addons / "Tool"
    assert (d / "kept.lua").read_text() == "new" and (d / "sub/a.lua").exists() and not (d / "gone.lua").exists()
    assert (addons / "Tool_Extra/Tool_Extra.toc").exists()
    assert (root / "game/ConsumatesCompanion/backup/Tool/gone.lua").read_text() == "old", "the old version is kept"
    assert "updated" not in run(), "same version: nothing to do"
    addon("2.0.0", ["mine.lua"])
    assert "updated" not in run() and (d / "mine.lua").exists(), "a newer local version stays"
    for bad in ({"Tool/Tool.toc": toc("3.0.0"), "../evil.lua": "x"}, {"Tool/Tool.toc": toc("3.0.0"), "Other/a.lua": "x"}, {"readme.txt": "x"}):
        release("3.0.0", bad)
        assert "skipped" in run() and (d / "mine.lua").exists(), bad
    (fake / "tag.txt").unlink()
    assert "no release readable" in run()
    print("companion ok")
finally:
    shutil.rmtree(root, ignore_errors=True)
