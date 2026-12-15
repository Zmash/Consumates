# Consumates

Raid consumables for WoW Forever: what you need, what you have, the cheapest way to the rest, and crafting for your mates.

Needs EllesmereUI. Prices and auction house search need Auctionator (Midas also works for prices).

## Companion (once per PC)

Sims with your real gear and keeps the add-on up to date. Updates need GitHub's `gh` (`winget install GitHub.cli`, then `gh auth login`).

    powershell -ExecutionPolicy Bypass -File "<_forever_>\Interface\AddOns\Consumates\Companion\Companion.ps1" -Install

`-Uninstall` removes it from startup. Log and backups: `<_forever_>\ConsumatesCompanion`.

## Development

    python tests/test_plan.py; python tests/test_client.py; python tests/test_companion.py

After a game patch: `python tools/patchcheck.py <old sim version> <new sim version>`.
Release: raise the TOC version, run `..\deploy.ps1 Consumates`, attach the ZIP to a GitHub release named `v<version>`.

Sim rotations and buff data: [WoWSims Forever](https://github.com/wowsims/forever) (MIT).
