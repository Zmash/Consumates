// What changed, newest first, shown on the Changelog page. Add an entry with every release (tests/test_companion.py wants it).
// Key: a setting that switches the new thing (Engine.Setting), so it gets its tick right in the list. Every new setting needs one.
class Change {
    public readonly string Version, Title, Text, Key;
    public Change(string version, string title, string text, string key = null) { Version = version; Title = title; Text = text; Key = key; }

    public static readonly Change[] Log = {
        new Change("0.4.14", "One food reminder, not two", "Food is left to EllesmereUI's own Well Fed reminder. Ours stayed up after eating. Tick Well Fed there if you have it off."),
        new Change("0.4.13", "City reminder in Unlock Mode", "EllesmereUI's Unlock Mode now moves the city reminder like its own bars."),
        new Change("0.4.12", "Shows the way to the vendors", "Ankhs, vials and the like: the list says who sells them, a click sets the map pin on the nearest one. Vendor route takes you to all of them, from one to the next as you buy. In the capital cities; PathLab draws the way."),
        new Change("0.4.11", "Never without Ankhs", "Shamans get 5 Ankhs on their list, whatever raid and budget. In the city the reminder names them first."),
        new Change("0.4.10", "The list follows the sim", "Weapon oils and stones are compared with your gear and prices, the best value is listed. What brings next to nothing for its gold is off, a click brings it back."),
        new Change("0.4.9", "HerbRun shows your bank", "Tells HerbRun how many herbs lie in your bank, so its sell list can say so."),
        new Change("0.4.8", "Mails from the reagent bag", "Materials in your reagent bag now go into the mail to your mates too. Before, they were overlooked."),
        new Change("0.4.7", "One window at the auction house", "The list stays beside the auction house and moves with it. With HerbRun or StormScore they share the place, a tab each."),
        new Change("0.4.6", "Tells HerbRun what to keep", "HerbRun sells the herbs you farmed at the auction house and holds back what your next raids need."),
        new Change("0.4.5", "Windows no longer mix", "The window you open or click comes to the front. Overlapping windows no longer show through each other."),
        new Change("0.4.4", "Takes from the bank", "Open your bank and what your list needs moves to your bags. Can be switched off in the add-on's settings."),
        new Change("0.4.4", "Raid Consumables in your bags", "With Baganator, what you use in raids gets a group of its own next to your equipment sets."),
        new Change("0.4.4", "Opens the recipe", "With your profession window open, a click on something to craft shows its recipe there, ready for Create All."),
        new Change("0.4.4", "Opens where you need it", "An icon on the auction house and on the Alchemy and Cooking window opens your list, or let it open by itself in the add-on's settings. It keeps a place of its own at each."),
        new Change("0.4.4", "Ready for the campfire", "What you can make yourself to put beside a campfire, like a Fish Bowl, has its own row under your list. Click what you want to bring. Only things with a raid buff."),
        new Change("0.4.3", "Missing recipes at the vendor", "Open a vendor who sells a recipe you lack and a small bar shows who it is for, what it brings and what crafting saves. One button each, nothing is bought by itself."),
        new Change("0.4.3", "What it brings your mates", "Your sim values go to your mates and theirs to you, so recipes show the DPS for them too. Both need 0.4.3."),
        new Change("0.4.3", "The amount comes along", "A search from the list hands Auctionator the amount you need, so buying starts with 6 instead of 1."),
        new Change("0.4.3", "Demonic Runes count", "A Demonic Rune does the same as a Dark Rune, so you only buy what is missing after both."),
        new Change("0.4.3", "Major Frenzy Potion for rogues", "About 10 DPS more in the sim. It is on the rogue list and in the recipes now."),
        new Change("0.4.2", "Click to search", "At the auction house a click on any item in the list, under Recipes or Sim searches it. Some clicks did nothing before."),
        new Change("0.4.2", "Honest recipe prices", "Recipes says Vendor, Trainer or AH and shows the cheapest. Flask recipes no longer claim to cost 4 gold. The tooltip names the seller."),
        new Change("0.4.1", "Always the newest WoWSims", "The sim updates itself like the add-ons and your values are measured again. If a new one does not work, the old one stays."),
        new Change("0.4.1", "Enhancement saves its mana", "Magma Totem and Fire Nova only while the mana lasts, else Searing Totem. More DPS, and Intellect and Mp5 are no longer overrated."),
        new Change("0.4.0", "Also for Mac", "The companion runs on macOS too, with its icon in the menu bar."),
        new Change("0.4.0", "Shop for a mate", "Pick your mate under Shopping for and buy, craft and mail what is missing there. Both need this version. The add-on's settings switch off what others see of your list."),
        new Change("0.4.0", "Clearer window", "Labelled dropdowns, square icons, EllesmereUI's switches in the settings. The top edge stays put when you change tabs, long lists scroll."),
        new Change("0.4.0", "Rogue stones fit the weapons", "Sharpening stones for blades, weightstones for maces and fist weapons, enough for both hands. The list holds for all three talent trees."),
        new Change("0.3.3", "Starts again after an update", "It no longer stumbles over its own helper, and it tells you if something goes wrong."),
        new Change("0.3.2", "Your gear reaches the sim", "The add-on now recognises your spec by your talent points. Before, no gear was saved on Forever."),
        new Change("0.3.2", "Check now answers", "The button shows that it is checking, and next to it stands when it last did."),
        new Change("0.3.1", "Darker look", "The near black of EllesmereUI instead of brown."),
        new Change("0.3.1", "Clearer setup", "The first start says what Install does. Start and close take two short lines."),
        new Change("0.3.0", "Start with WoW", "Opens in the tray when WoW Forever starts. Until then only a tiny helper waits, without an icon.", "startWow"),
        new Change("0.3.0", "Start with Windows", "Or it is there as soon as you log in to Windows. Ticking one unticks the other.", "startWindows"),
        new Change("0.3.0", "Close with WoW", "When WoW closes, it sims your last gear and then quits. Opened by hand, it stays open.", "close"),
        new Change("0.3.0", "Changelog", "This page: what is new, with ticks for new settings."),
        new Change("0.2.1", "Stat weights for StormScore", "Measures what each stat is worth for your Enhancement shaman, if StormScore is installed."),
        new Change("0.2.0", "Companion as a program", "Installs your add-ons, keeps them up to date and tells you when something they need is missing."),
        new Change("0.2.0", "Sim for your real gear", "Shows in game how much DPS each consumable gives you. WoWSims Forever, a 10 MB download.", "sim"),
    };
}
