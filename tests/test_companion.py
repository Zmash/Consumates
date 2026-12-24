"""Builds the companion and lets it update from a fake GitHub, on Windows or on a Mac. Run: python tests/test_companion.py"""
import hashlib, http.server, io, json, os, pathlib, platform, re, shutil, subprocess, sys, tempfile, threading, zipfile
HERE = pathlib.Path(__file__).resolve().parent.parent
MAC, ARM = sys.platform == "darwin", platform.machine() == "arm64"
root = pathlib.Path(tempfile.mkdtemp()).resolve()
game, bin_ = root / "game", root / "bin"
addons, data = game / "Interface/AddOns", game / "ConsumatesCompanion"
for d in (addons, data, bin_): d.mkdir(parents=True)
EXE, APP = ("", ".app") if MAC else (".exe", ".exe")
OWN = "Consumates Companion.app" if MAC else "ConsumatesCompanion.exe"  # its name once installed
ASSET = f"ConsumatesCompanion-mac-{'apple-silicon' if ARM else 'intel'}.zip" if MAC else OWN

def build(version, out, extra=None, main=None):
    if MAC: cmd = ["bash", HERE / "companion/mac/build.sh", version, out, "arm64" if ARM else "x64"] + ([f"-p:Extra={extra}", f"-p:MainClass={main}"] if extra else [])
    else: cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", HERE / "companion/build.ps1", "-Version", version, "-Out", out] + (["-Extra", extra, "-Main", main] if extra else [])
    r = subprocess.run(list(map(str, cmd)), capture_output=True, text=True, errors="replace")
    assert r.returncode == 0, r.stdout + r.stderr

def program(app): return app / "Contents/MacOS/ConsumatesCompanion" if MAC else app
def packed(app):  # as it is attached to a release
    if not MAC: return app.read_bytes()
    subprocess.run(["ditto", "-c", "-k", "--keepParent", app, root / "app.zip"], check=True)
    return (root / "app.zip").read_bytes()

def fake(path, mac, windows):  # a stand-in for a tool
    if MAC:
        path.write_text("#!/bin/sh\n" + mac + "\n"); path.chmod(0o755)
        return
    (root / "fake.cs").write_text(windows)
    csc = pathlib.Path(os.environ["WINDIR"]) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
    subprocess.run([str(csc), "/nologo", f"/out:{path}", str(root / "fake.cs")], check=True, capture_output=True)

releases, seen, files = {}, [], {}  # repo -> release; (host, path, token); name -> bytes
class GitHub(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        token = self.headers.get("Authorization")
        host = self.headers["Host"].split(":")[0]
        seen.append((host, self.path, token))
        def send(code, body=b"", **h):
            self.send_response(code)
            for k, v in h.items(): self.send_header(k, v)
            self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
        if self.path.startswith("/store/"): return send(200, files[self.path[7:]])
        repo = "/".join(self.path.split("/")[2:4])
        if repo not in releases or (repo.endswith("Oathbreaker") and token != "Bearer secret"): return send(404)
        if "/asset/" in self.path: return send(302, Location=f"http://localhost:{port}/store/{self.path.split('/')[-1]}")  # another host, like the real one
        send(200, json.dumps(releases[repo]).encode())
server = http.server.ThreadingHTTPServer(("", 0), GitHub)
port = server.server_address[1]
threading.Thread(target=server.serve_forever, daemon=True).start()
API = f"http://127.0.0.1:{port}"

def release(addon, version, entries, digest=None, extra=None):
    z = io.BytesIO()
    with zipfile.ZipFile(z, "w") as f:
        for name, text in entries.items(): f.writestr(name, text)
    assets = {f"{addon}-{version}.zip": z.getvalue(), **(extra or {})}
    files.update(assets)
    releases[f"Zmash/{addon}"] = {"tag_name": "v" + version, "assets": [
        {"name": n, "url": f"{API}/repos/Zmash/{addon}/asset/{n}", "digest": "sha256:" + (digest or hashlib.sha256(b).hexdigest())} for n, b in assets.items()]}

def install(addon, toc, names=()):
    d = addons / addon; shutil.rmtree(d, ignore_errors=True); d.mkdir()
    (d / f"{addon}.toc").write_text(toc)
    for n in names: (d / n).write_text("old")
    return d

def settings(names, sim=0): (data / "settings.txt").write_text(f"addons={names}\nsim={sim}\n")

def run(exe=None):
    log = data / "log.txt"; log.unlink(missing_ok=True); seen.clear()
    env = dict(os.environ, PATH=f"{bin_}:/usr/bin:/bin" if MAC else f"{bin_};{os.environ['WINDIR']}\\System32")
    r = subprocess.run([str(program(exe or first)), "--once", "--root", str(game), "--api", API], env=env, timeout=120)
    assert r.returncode == 0, r.returncode
    return log.read_text(encoding="utf-8") if log.exists() else ""

toc = lambda v, deps="": f"## Version: {v}\n## Dependencies: {deps}\n"
try:
    first = root / "first" / OWN
    build("1.0.0", first)
    r = subprocess.run([str(program(first)), "--once", "--root", str(game), "--api", API], timeout=60)
    assert r.returncode == 1 and not seen and not list(addons.iterdir()), "nothing happens before the setup"

    # update, backup, leftovers, sub add-ons
    settings("Consumates")
    d = install("Consumates", toc("1.9.0"), ["gone.lua", "kept.lua"])
    release("Consumates", "1.10.0", {"Consumates/Consumates.toc": toc("1.10.0", "EllesmereUI"), "Consumates/kept.lua": "new", "Consumates/sub/a.lua": "a", "Consumates_Extra/Consumates_Extra.toc": "x"})
    out = run()
    assert "Consumates updated to 1.10.0" in out, out
    assert (d / "kept.lua").read_text() == "new" and (d / "sub/a.lua").exists() and not (d / "gone.lua").exists()
    assert (addons / "Consumates_Extra/Consumates_Extra.toc").exists()
    assert (data / "backup/Consumates/gone.lua").read_text() == "old", "the old version is kept"
    assert "Missing: EllesmereUI, Auctionator" in out, out
    for name in ("EllesmereUI", "Auctionator"): install(name, "x")
    out = run()
    assert "updated" not in out and "Missing" not in out, out
    assert not list(data.glob("*.tmp")) and not (data / "new").exists()

    # never back, nothing strange
    install("Consumates", toc("2.0.0"), ["mine.lua"])
    assert "updated" not in run() and (d / "mine.lua").exists(), "a newer local version stays"
    for bad in ({"Consumates/Consumates.toc": toc("3.0.0"), "../evil.lua": "x"}, {"Consumates/Consumates.toc": toc("3.0.0"), "Other/a.lua": "x"},
                {"Consumates/Consumates.toc": toc("3.0.0"), "Consumates/../../evil.lua": "x"}, {"readme.txt": "x"}):
        release("Consumates", "3.0.0", bad)
        assert "skipped" in run() and (d / "mine.lua").exists(), bad
    good = {"Consumates/Consumates.toc": toc("3.0.0")}
    release("Consumates", "3.0.0", good, digest="0" * 64)
    assert "does not match its checksum" in run() and (d / "mine.lua").exists()
    assert not list(data.glob("*.tmp"))
    del releases["Zmash/Consumates"]
    assert "No release on GitHub yet" in run()

    # the private one: only with a sign-in, and the token stays with GitHub's API
    settings("Consumates,Oathbreaker")
    release("Consumates", "3.0.0", good)
    release("Oathbreaker", "1.0.0", {"Oathbreaker/Oathbreaker.toc": toc("1.0.0")})
    run()
    assert not (addons / "Oathbreaker").exists() and not any("Oathbreaker" in p for _, p, _ in seen)
    fake(bin_ / f"gh{EXE}", '[ "$1 $2" = "auth token" ] && echo secret',
         'class P { static int Main(string[] a) { if (a[0] != "auth" || a[1] != "token") return 1; System.Console.WriteLine("secret"); return 0; } }')
    assert "Oathbreaker updated to 1.0.0" in run()
    assert (addons / "Oathbreaker/Oathbreaker.toc").exists()
    for host, path, token in seen:
        assert (token == "Bearer secret") == (host == "127.0.0.1" and "/Oathbreaker/" in path), (host, path, token)

    # itself: only from its own place, only the version the release says
    settings("Consumates")
    own, after = data / OWN, root / "next" / OWN
    (shutil.copytree if MAC else shutil.copy)(first, own)
    same = lambda a, b: program(a).read_bytes() == program(b).read_bytes()
    release("Consumates", "4.0.0", {"Consumates/Consumates.toc": toc("4.0.0")}, extra={ASSET: packed(own)})
    assert "another version, skipped" in run(own) and same(own, first)
    build("4.0.0", after)
    release("Consumates", "4.0.0", {"Consumates/Consumates.toc": toc("4.0.0")}, extra={ASSET: packed(after)})
    assert "Companion updated" not in run() and "Companion updated to 4.0.0" in run(own)
    assert same(own, after)
    assert "Companion updated" not in run(own), "and then it is done"

    # stat weights: only with StormScore, once per gear
    fake(data / f"wowsimcli-1.0.63{EXE}", """grep -q '(strength=40)' "$3" && d=120 || d=100; grep -q elemental_sharpening_stone "$3" && { grep -q dense_ "$3" && d=0 || d=111; }; printf '{"raidMetrics":{"dps":{"avg":%s' $d""",
         'class P { static void Main(string[] a) { var t = System.IO.File.ReadAllText(a[2]); System.Console.Write("{\\"raidMetrics\\":{\\"dps\\":{\\"avg\\":" + (t.Contains("(strength=40)") ? 120 : t.Contains("elemental_sharpening_stone") ? t.Contains("dense_") ? 0 : 111 : 100)); } }')
    saved = game / "WTF/Account/X/SavedVariables"; saved.mkdir(parents=True)
    (saved / "Consumates.lua").write_text('["sim"] = "SIM1;A B;ENHANCEMENT;Orc;60;1-2-3;head=1:0:0;13452:6:4,12404:8:8,18262:0:0",\n["sim"] = "SIM1;C D;ROGUE;Orc;60;1-2-3;head=1:0:0;13452:6:4",')
    settings("", 1)
    values = lambda: (addons / "Consumates_Sim/Data.lua").read_text(encoding="utf-8")
    run(); assert values().count("export") == 2 and "weights" not in values()
    assert "[18262] = 11.0" in values() and "[12404] = 0.0" in values(), "simmed in the place of the stone: " + values()
    install("StormScore", "x")
    out = run(); assert out.count("Stat weights") == 1 and "Simming" not in out, out
    assert values().count("weights = { dps = 100.0, Strength = 0.5000, Agility = 0.0000") == 1 and values().count("export") == 2, values()
    assert "Stat weights" not in run(), "nothing changed, nothing simmed"

    data_lua = addons / "Consumates_Sim/Data.lua"; data_lua.write_text(re.sub(r", \[18262\] = [\d.]+", "", values()), encoding="utf-8")
    out = run(); assert out.count("Simming") == 1 and "[18262] = 11.0" in values(), "an older companion's values lack the oils"
    # a newer sim: only one that can read our rotations, then everything is simmed again
    SIM = ("wowsimcli_darwin_arm64.zip" if ARM else "wowsimcli_darwin_amd64.zip") if MAC else "wowsimcli_windows_amd64.zip"
    def simrelease(version, works):
        fake(root / f"sim{EXE}", """printf '{"raidMetrics":{"dps":{"avg":200'""" if works else "echo unknown field",
             'class P { static void Main() { System.Console.Write(' + ('"{\\"raidMetrics\\":{\\"dps\\":{\\"avg\\":200"' if works else '"unknown field"') + '); } }')
        z = io.BytesIO()
        with zipfile.ZipFile(z, "w") as f: f.write(root / f"sim{EXE}", f"wowsimcli{EXE}")
        files[SIM] = z.getvalue()
        releases["wowsims/forever"] = {"tag_name": "v" + version, "assets": [{"name": SIM, "url": f"{API}/repos/wowsims/forever/asset/{SIM}", "digest": "sha256:" + hashlib.sha256(files[SIM]).hexdigest()}]}
    sims = lambda: [f.name for f in data.glob("wowsimcli-*")]
    simrelease("1.0.100", False)
    out = run(); assert "does not work with this companion, keeping 1.0.63" in out and sims() == [f"wowsimcli-1.0.63{EXE}"] and "Simming" not in out, out
    simrelease("1.0.101", True)
    out = run(); assert "WoWSims 1.0.101 installed" in out and sims() == [f"wowsimcli-1.0.101{EXE}"] and out.count("Simming") == 2, out
    assert values().count('version = "1.0.101"') == 2 and "dps = 200.0" in values(), values()
    out = run(); assert "installed" not in out and "Simming" not in out, out
    # the changelog: an entry for this version, a tick for every setting
    log = (HERE / "companion/Changelog.cs").read_text(encoding="utf-8")
    version = re.search(r"## Version: (\S+)", (HERE / "Consumates/Consumates.toc").read_text(encoding="utf-8"))[1]
    assert re.search(r'new Change\("([^"]+)"', log)[1] == version, "Changelog.cs has no entry for " + version
    keys = set(re.findall(r'case "(\w+)": return', (HERE / "companion/Engine.cs").read_text(encoding="utf-8")))
    assert keys and keys == set(re.findall(r'", "(\w+)"\),', log)), keys

    # closing with the game, and only with Forever's
    (root / "check.cs").write_text("""using System; using System.Diagnostics; using System.Threading;
static class Check {
    static void Is(bool ok, string what) { if (!ok) { Console.Error.WriteLine(what); Environment.Exit(1); } }
    static int Main(string[] a) {
        if (a.Length == 0) { Thread.Sleep(60000); return 0; } // plays the game
        var e = new Engine { Root = a[0] };
        e.Load();
        Is(e.CloseWithWow && e.MayClose && !e.UseSim, "settings from before 0.3.0 close with WoW");
        e.Switch("close", false); Is(!e.MayClose, "switched off");
        var again = new Engine { Root = a[0] }; again.Load(); Is(!again.Setting("close") && !again.UseSim && again.Chosen.Contains("Consumates"), "kept");
        e.Switch("close", true); e.Manual = true; Is(!e.MayClose, "opened by hand it stays");
        foreach (var c in Change.Log) if (c.Key != null) e.Setting(c.Key);
        var wow = a[2];
        foreach (var dir in new[] { a[1], a[0] }) {
            Is(!e.GameRunning(), "no game yet");
            using (var p = Process.Start(new ProcessStartInfo(dir + wow) { UseShellExecute = false })) {
                Thread.Sleep(500); var found = e.GameRunning(); p.Kill(); p.WaitForExit();
                Is(found == (dir == a[0]), dir);
            }
        }
        // updating while the watcher still runs from the file before
        var exe = a[0] + "/ConsumatesCompanion/x.exe";
        System.IO.File.Copy(a[0] + wow, exe + ".old"); System.IO.File.Copy(a[0] + wow, exe);
        using (var p = Process.Start(new ProcessStartInfo(exe + ".old") { UseShellExecute = false })) {
            Thread.Sleep(300);
            try { for (var i = 0; i < 2; i++) Engine.Replace(exe, to => System.IO.File.WriteAllText(to, "new")); } finally { p.Kill(); p.WaitForExit(); }
        }
        Is(System.IO.File.ReadAllText(exe) == "new", "replaced");
        Engine.Replace(exe, to => System.IO.File.WriteAllText(to, "newer"));
        Is(System.IO.Directory.GetFiles(a[0] + "/ConsumatesCompanion", "x.exe*.old").Length == 1, "old ones are gone");
        return 0;
    }
}""")
    check = root / f"check{APP}"
    build("1.0.0", check, root / "check.cs", "Check")
    wow = "/World of Warcraft.app/Contents/MacOS/World of Warcraft" if MAC else "/Wow.exe"
    for d in (game, root / "retail"):
        to = pathlib.Path(str(d) + wow)
        to.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(program(check), to)
    settings("Consumates")
    r = subprocess.run([str(program(check)), str(game), str(root / "retail"), wow], capture_output=True, text=True, timeout=60)
    assert r.returncode == 0, r.stderr
    print("companion ok")
finally:
    server.shutdown()
    shutil.rmtree(root, ignore_errors=True)
