# Consumates

Raid consumables for WoW Forever: what you need, what you have, the cheapest way to the rest, and crafting for your mates.

Needs EllesmereUI. Prices and auction house search need Auctionator (Midas also works for prices).

## Companion (once per PC)

Download `ConsumatesCompanion.exe` from the [latest release](https://github.com/Zmash/Consumates/releases/latest) and start it. It finds the game and asks once what to install. From then on it opens in the tray when WoW Forever starts and quits after WoW closes (both can be changed in its settings):

- installs Consumates (and Oathbreaker, if your GitHub account has access) and keeps them up to date
- tells you when an add-on they need is missing
- sims your raiders with the gear they wear (WoWSims Forever, counts everyone as level 60)
- if StormScore is installed, also measures what each stat is worth for an Enhancement shaman

It is not signed, so Windows may warn about an unknown publisher. Log, settings and backups: `<_forever_>\ConsumatesCompanion`. To remove it: untick "Start with WoW" and "Start with Windows" in its settings, quit it, wait a few seconds, delete that folder.

## Development

    python tests/test_plan.py; python tests/test_client.py; python tests/test_companion.py

The companion is C# for the .NET Framework that comes with Windows 10 and 11: `powershell -ExecutionPolicy Bypass -File companion\build.ps1`.

After a game patch: `python tools/patchcheck.py <old sim version> <new sim version>`.
Release: raise the TOC version, add an entry to `companion/Changelog.cs` (a new setting gets its key there, so it can be switched right in the changelog), run `..\deploy.ps1 Consumates`, build the companion, attach the ZIP and `ConsumatesCompanion.exe` to a GitHub release named `v<version>`.

Sim rotations and buff data: [WoWSims Forever](https://github.com/wowsims/forever) (MIT).
