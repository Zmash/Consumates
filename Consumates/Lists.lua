-- What a raid needs. Amounts are for a four hour raid, deaths included.
local _, ns = ...

ns.VENDOR = { [3371] = 4, [3372] = 40, [8925] = 500, [18256] = 6000, -- vials: copper each at the vendor
	[159] = 5, [2320] = 10, [4470] = 38, [17030] = 2000 } -- water, thread, Simple Wood, Ankh

-- natural: the Natural flasks' 2% bonus works here
ns.Raids = {
	{ key = "hyjal", name = "Hyjal Summit", natural = true },
	{ key = "barrow", name = "Barrow Deeps", natural = true },
	{ key = "onyxia", name = "Onyxia's Lair" },
}

-- { item, normal, cheap }; flasks are picked by ns.PickFlask. swap: only one of these is worn at a time, ns.PickSwap takes the
-- best value; the first the weapon can take is the one until the companion has simmed them all.
ns.Lists = {
	ENHANCEMENT = {
		{ 13452, 6, 4 }, -- Elixir of the Mongoose
		{ 9206, 6, 4 }, -- Elixir of Greater Strength
		{ 13454, 4, 0 }, -- Greater Arcane Elixir
		{ 9155, 0, 4 }, -- Arcane Elixir
		{ 250341, 4, 0 }, -- Greater Mageblood Elixir
		{ 12217, 12, 6 }, -- Dragonbreath Chili
		{ 250067, 20, 16 }, -- Bat Hachee: 20 intellect, about twice the DPS of 20 strength
		{ 12404, 8, 8, swap = "imbue" }, -- Dense Sharpening Stone, see ns.Stones
		{ 12643, 8, 8, swap = "imbue" }, -- Dense Weightstone
		{ 3824, 8, 8, swap = "imbue" }, -- Shadow Oil
		{ 20750, 8, 8, swap = "imbue" }, -- Wizard Oil
		{ 18262, 8, 8, swap = "imbue" }, -- Elemental Sharpening Stone
		{ 13444, 10, 10 }, -- Major Mana Potion
		{ 20520, 10, 10 }, -- Dark Rune
	},
	ROGUE = { -- the same for all three trees: Archon's top picks do not differ
		{ 13452, 6, 4 }, -- Elixir of the Mongoose
		{ 9206, 6, 4 }, -- Elixir of Greater Strength
		{ 12217, 12, 6 }, -- Dragonbreath Chili
		{ 13934, 20, 16 }, -- Mightfish Steak
		{ 250943, 10, 0 }, -- Major Frenzy Potion: 80 attack power, about 10 DPS
		{ 8928, 8, 8 }, -- Instant Poison VI
		{ 8985, 8, 8 }, -- Deadly Poison IV
		{ 12643, 8, 8 }, -- Dense Weightstone, see ns.Stones
		{ 12404, 8, 8 }, -- Dense Sharpening Stone, see ns.Stones
		{ 13446, 5, 5 }, -- Major Healing Potion
	},
	RESTORATION = {
		{ 250333, 4, 4 }, -- Greater Cleric's Elixir
		{ 13452, 4, 0 }, -- Elixir of the Mongoose: same 2% crit as the Owl for less; the Owl's intellect is lost under Arcane Intellect
		{ 250341, 4, 4 }, -- Greater Mageblood Elixir
		{ 249870, 20, 16 }, -- Sage's Tea
		{ 20747, 8, 8 }, -- Lesser Mana Oil
		{ 13444, 10, 10 }, -- Major Mana Potion
		{ 20520, 10, 6 }, -- Dark Rune
	},
}

-- Always carried, whatever raid, hours or budget. Not simmed and nothing for mates to shop.
ns.Reagents = { ENHANCEMENT = { [17030] = 5 }, RESTORATION = { [17030] = 5 } } -- Ankh

-- Listed per weapon: maces and fist weapons take weightstones, blades sharpening stones.
-- How many of each a rogue wears comes from the gear; until that is known, two blades.
ns.Stones = { [12404] = 2, [12643] = 0 }
function ns.Amount(id, amount, stones)
	return ns.Stones[id] and amount * ((stones or ns.Stones)[id] or 0) or amount
end

-- To put beside a campfire before the raid: what this character can make itself and what gives a raid buff.
-- No fires, no workstations. Off until ticked: each player can only place one an hour.
ns.Camp = {
	[279967] = { spell = 1229745, makes = 1, mats = { { 6291, 1 }, { 3371, 1 } } }, -- Fish Bowl: 8% stats
	[279979] = { spell = 1229517, makes = 1, mats = { { 2318, 3 }, { 4470, 2 } } }, -- Camp Chair: 2% crit
	[279960] = { spell = 1230161, makes = 1, mats = { { 2835, 1 }, { 2840, 1 } } }, -- Lodestone: attack power
	[279944] = { spell = 1230171, makes = 1, mats = { { 2835, 1 }, { 2840, 1 } } }, -- Sharpening Wheel: Strength
	[279976] = { spell = 1230643, makes = 1, mats = { { 4470, 1 }, { 10940, 1 } } }, -- Enchanted Lute: armor, stats, resistances
	[279956] = { spell = 1230564, makes = 1, mats = { { 2447, 1 }, { 3371, 1 } } }, -- Mana Well: mana regeneration
	[279962] = { spell = 1229705, makes = 1, mats = { { 2447, 1 }, { 765, 1 } } }, -- Incense Candle: Intellect
	[279968] = { spell = 1230117, makes = 1, mats = { { 1251, 3 }, { 159, 1 } } }, -- First Aid Kit: Stamina
	[279972] = { spell = 1229504, makes = 1, mats = { { 2996, 1 }, { 2320, 1 } } }, -- Faction Banner, Horde: Spirit
	[279973] = { spell = 1263425, makes = 1, mats = { { 2996, 1 }, { 2320, 1 } } }, -- Faction Banner, Alliance: Spirit
}
function ns.CampFor(known)
	local list = {}
	for id in pairs(ns.Camp) do if known[id] then list[#list + 1] = id end end
	table.sort(list)
	return list
end

-- The same effect on the same cooldown, but soulbound: what the raider has of it counts, nobody can buy or send it
ns.Twins = { [20520] = 12662 } -- Dark Rune: Demonic Rune
function ns.Have(c, id)
	local n, twin = 0, ns.Twins[id]
	for _, where in ipairs({ "bags", "bank", "mail" }) do
		n = n + (c[where] and ((c[where][id] or 0) + (twin and c[where][twin] or 0)) or 0)
	end
	return n
end

-- Added in Safe, and in Onyxia's Lair whatever the focus (her breath and Deep Breath are fire)
ns.Safe = {
	{ 250335, 4, 4 }, -- Elixir of Greater Fortitude
	{ 13446, 5, 5 }, -- Major Healing Potion
}
ns.ByRaid = { onyxia = {
	{ 13457, 4, 2 }, -- Greater Fire Protection Potion
} }

-- Flasks: health they give, and DPS from WoWSims Forever 1.0.63 with preset gear, used until
-- the companion has simmed the player's own (natural: the DPS needs a Hyjal raid)
ns.Flasks = {
	{ 13512, health = 0, dps = { ENHANCEMENT = 34.2, ROGUE = 8.8 } }, -- Supreme Power
	{ 274273, health = 300, natural = true, dps = { ENHANCEMENT = 16.6, ROGUE = 12.2 } }, -- Natural Accuracy
	{ 274274, health = 300, natural = true, dps = { ENHANCEMENT = 11.0, ROGUE = 14.5 } }, -- Natural Aggression
	{ 274275, health = 300, natural = true, dps = { ENHANCEMENT = 12.3, ROGUE = 14.7 } }, -- Natural Precision
	{ 274276, health = 300, natural = true, dps = { ENHANCEMENT = 5.3, ROGUE = 8.9 } }, -- Natural Swiftness
	{ 13510, health = 1200, dps = {} }, -- Titans
	{ 13511, health = 0, dps = { RESTORATION = 10 }, healer = true }, -- Distilled Wisdom; not simmed, the number only keeps it ahead of Titans
}

-- class file name + talent tree with the most points -> list
ns.TREES = { SHAMAN = { "Elemental", "Enhancement", "Restoration" }, ROGUE = { "Assassination", "Combat", "Subtlety" } }
ns.SPEC_NAMES = { ENHANCEMENT = "Enhancement Shamans", RESTORATION = "Restoration Shamans", ROGUE = "Rogues" }
ns.SPECS = { SHAMAN = { [2] = "ENHANCEMENT", [3] = "RESTORATION" }, ROGUE = { "ROGUE", "ROGUE", "ROGUE" } }
