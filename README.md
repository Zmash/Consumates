# Consumates

Raid consumables for WoW Forever: what you need, what you have, the cheapest way to the rest, and crafting for your mates.

Needs EllesmereUI. Prices and auction house search need Auctionator (Midas also works for prices).

Shopping for a mate: you both need Consumates and have to be online together once. Then pick them under "Shopping for". Their add-on tells yours what they are missing (it goes to everyone with Consumates; "Mates can shop for you" in the settings switches that off). Your spec, your recipes and what your sim says each item brings always go to them, so recipes can show who they are for.

## Companion (once per PC or Mac)

Download it from the [latest release](https://github.com/Zmash/Consumates/releases/latest) and start it:

- Windows: `ConsumatesCompanion.exe`
- Mac, macOS 14 or newer: `ConsumatesCompanion-mac-apple-silicon.zip`, or `-mac-intel.zip` for a Mac with an Intel chip. The app is not notarized by Apple, so the first start is refused: open System Settings, Privacy & Security, and click "Open Anyway".

It finds the game and asks once what to install. From then on it opens in the tray (on a Mac in the menu bar) when WoW Forever starts and quits after WoW closes (both can be changed in its settings):

- installs Consumates (and Oathbreaker, if your GitHub account has access) and keeps them up to date
- tells you when an add-on they need is missing
- sims your raiders with the gear they wear (WoWSims Forever, counts everyone as level 60)
- if StormScore is installed, also measures what each stat is worth for an Enhancement shaman

It is not signed, so Windows may warn about an unknown publisher. Log, settings and backups: `<_forever_>\ConsumatesCompanion`. To remove it: untick both "Start with" boxes in its settings, quit it, wait a few seconds, delete that folder.

## Development

    python tests/test_plan.py; python tests/test_client.py; python tests/test_companion.py

The companion is C#. `companion/Engine.cs` is the same everywhere, `Windows.cs` and `App.cs` are Windows (.NET Framework 4.8, comes with Windows 10 and 11), `mac/` is macOS (.NET 10 and Avalonia).

- Windows: `powershell -ExecutionPolicy Bypass -File companion\build.ps1`
- macOS: `companion/mac/build.sh "" "Consumates Companion.app" arm64`, or take both ZIPs from the [mac workflow](.github/workflows/mac.yml), which also runs the tests and starts the real app against a stand-in for the game.

After a game patch: `python tools/patchcheck.py <old sim version> <new sim version>`. A new item in `ns.VENDOR` (Lists.lua): `python tools/gen_vendors.py <AddOns folder>`, needs QuestieDB there.
Release: raise the TOC version, add an entry to `companion/Changelog.cs` (a new setting gets its key there, so it can be switched right in the changelog), run `..\deploy.ps1 Consumates`, build the companion, attach the ZIP, `ConsumatesCompanion.exe` and the two Mac ZIPs to a GitHub release named `v<version>`.

Sim rotations and buff data: [WoWSims Forever](https://github.com/wowsims/forever) (MIT).
