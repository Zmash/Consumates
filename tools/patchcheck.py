"""After a game patch: what changed in WoWSims Forever's data for our lists? Compares two of its versions.
Usage: python tools/patchcheck.py 1.0.63 1.0.64      (needs gh, logged in)
Then: adjust Lists.lua, run gen_data.py, and raise $SimVersion and $SimHash in Companion.ps1 (printed at the end)."""
import json, pathlib, re, subprocess, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
DB = "assets/database/db.json"
KINDS = {1: "potion", 2: "flask", 3: "food", 6: "weapon stone or oil", 11: "elixir", 12: "conjured", 13: "poison"}

def gh(*args): return subprocess.run(["gh", *args], capture_output=True, check=True).stdout.decode("utf-8")

def load(version):
    raw = gh("api", "-H", "Accept: application/vnd.github.raw+json", f"repos/wowsims/forever/contents/{DB}?ref=v{version}")
    return {c["id"]: c for c in json.loads(raw)["consumables"]}

old, new = sys.argv[1], sys.argv[2]
a, b = load(old), load(new)
ours = {int(x) for x in re.findall(r"\{ *(\d{4,6}),", (ROOT / "Consumates/Lists.lua").read_text(encoding="utf-8"))}
label = lambda c: f"{c['id']} {c['name']} ({KINDS.get(c['type'], c['type'])})"
print(f"WoWSims {old} -> {new}: {len(a)} -> {len(b)} consumables")
for i in sorted(b.keys() - a.keys()): print("  new     ", label(b[i]))
for i in sorted(a.keys() - b.keys()): print("  removed ", label(a[i]), "<- ON OUR LISTS" if i in ours else "")
for i in sorted(a.keys() & b.keys()):
    if a[i] != b[i]:
        print("  changed ", label(b[i]), "<- ON OUR LISTS" if i in ours else "", [k for k in b[i] if a[i].get(k) != b[i][k]])
lost = ours - b.keys()
print("On our lists but unknown to the sim:", sorted(lost) or "none")
sums = gh("release", "download", f"v{new}", "-R", "wowsims/forever", "-p", "checksums.txt", "-O", "-")
print("SimHash:", next((l.split()[0] for l in sums.splitlines() if "wowsimcli_windows_amd64.zip" in l), "not found"))
