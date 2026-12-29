-- Characters, stock, prices, places, sim data: everything the list needs from the game.
local ADDON, ns = ...
local db, me

local RAIDER_LEVEL = 50 -- below this a character is a bank character, not a raider
local CITIES = { 1637, 1638, 1497, 1519, 1537, 1657 } -- area ids: Orgrimmar, Thunder Bluff, Undercity, Stormwind, Ironforge, Darnassus
local EARLY_DEATH_PULLS, EARLY_DEATH_SHARE = 5, 0.5

ns.ADDON = ADDON
ns.DEFAULTS = { city = true, learn = false, order = true, share = true, minSaving = 5000, reminder = false, house = false, craft = false, bank = true }

function ns.Print(text) print("|cfff0a984" .. ADDON .. "|r " .. text) end
function ns.Secret(v) return issecretvalue and issecretvalue(v) or false end
function ns.Plain(name) return (tostring(name):gsub("[%s%-]", "")) end

-- Forever names have two parts; mail and whispers need both
function ns.FullName()
	local name, surname = UnitName("player")
	if not name or ns.Secret(name) then return nil end
	if not surname or ns.Secret(surname) or surname == "" then return name end
	return name .. " " .. surname
end

function ns.Me() return me end
function ns.DB() return db end
function ns.Char(name) return db.chars[name or me] end

local requested = {} -- once per item: the answer triggers a redraw, which would ask again
function ns.Name(id)
	local name = C_Item.GetItemInfo(id)
	if not name and not requested[id] then
		requested[id] = true
		C_Item.RequestLoadItemDataByID(id)
	end
	return name or ("item " .. id)
end

-------------------------------------------------------------------------------
-- Prices: Midas' newest, else Auctionator
-------------------------------------------------------------------------------
function ns.Price(id)
	if ns.VENDOR[id] then return ns.VENDOR[id] end
	if MidasAPI and MidasAPI.GetCurrentPrice then
		local ok, p = pcall(MidasAPI.GetCurrentPrice, id)
		if ok and type(p) == "number" and p > 0 then return p end
	end
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if api and api.GetAuctionPriceByItemID then
		local ok, p = pcall(api.GetAuctionPriceByItemID, ADDON, id)
		if ok and type(p) == "number" and p > 0 then return p end
	end
end

-------------------------------------------------------------------------------
-- Stock of this character. Other characters of the account keep their last one.
-------------------------------------------------------------------------------
local tracked
function ns.TrackedItems()
	if tracked then return tracked end
	tracked = {}
	local function add(list) for _, e in ipairs(list) do tracked[e[1]] = true end end
	for _, list in pairs(ns.Lists) do add(list) end
	for _, list in pairs(ns.ByRaid) do add(list) end
	add(ns.Safe)
	add(ns.Flasks)
	for _, list in pairs(ns.Reagents) do for id in pairs(list) do tracked[id] = true end end
	for _, twin in pairs(ns.Twins) do tracked[twin] = true end
	for id, recipe in pairs(ns.Recipes) do
		tracked[id] = true
		add(recipe.mats)
	end
	return tracked
end

local bankOpen = false
function ns.ReadStock()
	local c = db.chars[me]
	for id in pairs(ns.TrackedItems()) do
		local bags = C_Item.GetItemCount(id)
		local all = C_Item.GetItemCount(id, true)
		if not ns.Secret(bags) and not ns.Secret(all) then
			c.bags[id] = bags > 0 and bags or nil
			local bank = all - bags
			-- away from the bank a zero can also mean "not loaded", the bank cannot have changed then
			if bankOpen or bank > 0 then c.bank[id] = bank > 0 and bank or nil end
		end
	end
	if bankOpen then c.bankSeen = time() end
end

function ns.ReadRecipes()
	local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
	local c, changed = db.chars[me], false
	for id, recipe in pairs(ns.Recipes) do
		local info = C_TradeSkillUI.GetRecipeInfo(recipe.spell)
		local has = known(recipe.spell) or (info and info.learned)
		if has and not c.recipes[id] then c.recipes[id], changed = true, true end
	end
	return changed
end

function ns.ReadSkills()
	local c = db.chars[me]
	c.skills = {}
	for _, index in pairs({ GetProfessions() }) do -- pairs: a missing profession leaves a hole
		local _, _, rank, _, _, _, line = GetProfessionInfo(index)
		if line == 171 then c.skills.Alchemy = rank elseif line == 185 then c.skills.Cooking = rank end
	end
end

-------------------------------------------------------------------------------
-- Gear and talents for the companion, which sims this character
-------------------------------------------------------------------------------
local SLOTS = { head = 1, neck = 2, shoulder = 3, back = 15, chest = 5, wrist = 9, hands = 10, waist = 6, legs = 7, feet = 8,
	finger1 = 11, finger2 = 12, trinket1 = 13, trinket2 = 14, main_hand = 16, off_hand = 17, ranged = 18 }

local SUFFIXES = { 12718, 13784 } -- lowest and highest random suffix id in WoWSims 1.0.63

-- WoWSims' talent string: three trees, each talent's rank row by row, trailing zeros cut
function ns.TalentString()
	local configID, _, trees = EllesmereUI.ForeverTalentTrees()
	if not trees then return "" end
	local parts = {}
	for i, tree in ipairs(trees) do
		local cells, list = EllesmereUI.TalentTreeGrid(configID, tree.nodes), {}
		for _, cell in pairs(cells) do list[#list + 1] = cell end
		table.sort(list, function(a, b) if a.row ~= b.row then return a.row < b.row end return a.col < b.col end)
		local s = ""
		for _, cell in ipairs(list) do s = s .. (cell.info.activeRank or cell.info.ranksPurchased or 0) end
		parts[i] = s:gsub("0+$", "")
	end
	return table.concat(parts, "-")
end

function ns.SimExport(spec)
	local _, race = UnitRace("player")
	local ok, talents = pcall(ns.TalentString)
	local gear = {}
	for slot, index in pairs(SLOTS) do
		local link = GetInventoryItemLink("player", index)
		local parts = {}
		for part in ((link or ""):match("item:([%-%d:]+)") or ""):gmatch("([^:]*):?") do parts[#parts + 1] = tonumber(part) or 0 end
		if (parts[1] or 0) > 0 then
			local suffix = 0
			for i = 14, 13 + (parts[13] or 0) do -- Forever keeps "of the Gorilla" among the bonus ids
				if SUFFIXES[1] <= (parts[i] or 0) and (parts[i] or 0) <= SUFFIXES[2] then suffix = parts[i] end
			end
			gear[#gear + 1] = ("%s=%d:%d:%d"):format(slot, parts[1], parts[2] or 0, suffix)
		end
	end
	if #gear == 0 then return nil end
	table.sort(gear)
	local list, worn = {}, {}
	for _, e in ipairs(ns.Lists[spec]) do
		local normal, cheap = ns.Amount(e[1], e[2], db.chars[me].stones), ns.Amount(e[1], e[3], db.chars[me].stones)
		if normal + cheap > 0 then
			if e.swap and worn[e.swap] then normal, cheap = 0, 0 end -- simmed in the place of the first one
			worn[e.swap or 0] = true
			list[#list + 1] = e[1] .. ":" .. normal .. ":" .. cheap
		end
	end
	return table.concat({ "SIM1", me, spec, race, UnitLevel("player"), ok and talents or "",
		table.concat(gear, ","), table.concat(list, ",") }, ";")
end

-- What the companion worked out for a character, or nil
function ns.SimFor(name)
	local c = db.chars[name]
	local sim = ConsumatesSim and c and c.spec and ConsumatesSim[name .. "|" .. c.spec]
	if sim then sim.stale = c.sim ~= nil and sim.export ~= c.sim end
	return sim
end

-- The game has just written this character's gear to disk, so the companion sims it now. Its values need a while; then
-- take them in without a /reload if the game reads the file afresh, else offer the /reload. Once per change of gear.
local SIM_SECONDS = 90
StaticPopupDialogs.CONSUMATES_RELOAD = { text = "Consumates\n\nThe sim values for your new gear should be ready.", button1 = "Reload", button2 = "Later",
	OnAccept = function() ReloadUI() end, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3 }

local function outOfCombat(fn)
	if not InCombatLockdown() then return fn() end
	local done = false
	ns.On("PLAYER_REGEN_ENABLED", function() if not done then done = true fn() end end)
end

-- written: the export in the saved variables this session started with
function ns.AwaitSim(written)
	local c = db.chars[me]
	local key = c.spec and me .. "|" .. c.spec
	local function ready() return ConsumatesSim[key] ~= nil and ConsumatesSim[key].export == written end
	-- no Consumates_Sim: no companion on this PC. Healers are not simmed.
	if not written or not ConsumatesSim or not ns.IsRaider(c) or c.spec == "RESTORATION" or ready() or c.simAsked == written then return end
	C_Timer.After(SIM_SECONDS, function()
		outOfCombat(function()
			c.simAsked = written
			local old = ConsumatesSim
			pcall(C_AddOns.LoadAddOn, "Consumates_SimLive")
			if type(ConsumatesSim) ~= "table" then ConsumatesSim = old end
			if ready() then
				ns.Print("Sim values for your new gear are in.")
				return ns.Changed()
			end
			StaticPopup_Show("CONSUMATES_RELOAD")
		end)
	end)
end

-------------------------------------------------------------------------------
-- The plan for the current choices
-------------------------------------------------------------------------------
-- Forever has no specializations (GetSpecialization answers nil): the talent tree with the most points counts.
-- known: what it was last time, kept while the talents cannot be read yet, as at login.
local function currentSpec(known)
	local _, class = UnitClass("player")
	local specs = ns.SPECS[class]
	if not specs then return nil end
	local build = EllesmereUI.ForeverSpecGroupTalents(C_SpecializationInfo.GetActiveSpecGroup() or 1)
	if not build or not build.lead then return known end
	return specs[build.lead], ns.TREES[class][build.lead]
end

local BLUNT = { [4] = true, [5] = true, [10] = true, [13] = true } -- weapon subclasses: maces, staves, fist weapons
local function stones(known)
	local n
	for _, slot in ipairs({ 16, 17 }) do
		local link = GetInventoryItemLink("player", slot)
		local class, subclass = select(6, C_Item.GetItemInfoInstant(link or 0))
		if class == 2 then
			n = n or { [12404] = 0, [12643] = 0 }
			local id = BLUNT[subclass] and 12643 or 12404
			n[id] = n[id] + 1
		end
	end
	return n or known
end

function ns.IsRaider(c) return c ~= nil and c.spec ~= nil and c.level >= RAIDER_LEVEL end

function ns.Raiders()
	local list = {}
	for name, c in pairs(db.chars) do if ns.IsRaider(c) then list[#list + 1] = name end end
	table.sort(list)
	return list
end

-- Whom this character shops for: the one chosen this session, else itself when it raids, else the last chosen or first raider
local chosen
function ns.ChooseTarget(name)
	chosen, db.target = name, name
	ns.Changed()
end
function ns.Target()
	if ns.IsRaider(db.chars[chosen]) then return chosen end
	if ns.IsRaider(db.chars[me]) then return me end
	if ns.IsRaider(db.chars[db.target]) then return db.target end
	return ns.Raiders()[1]
end

function ns.Raid()
	for _, raid in ipairs(ns.Raids) do if raid.key == (db.raid or "barrow") then return raid end end
	return ns.Raids[1]
end

function ns.Crafters()
	local crafters = {}
	if db.set.order then
		for name, mate in pairs(db.mates) do crafters[name] = { items = mate.items } end
	end
	for name, c in pairs(db.chars) do
		local items = {}
		for id in pairs(c.recipes) do items[id] = true end
		if db.set.learn then
			for id, recipe in pairs(ns.Recipes) do
				if recipe.prof and (c.skills and c.skills[recipe.prof] or 0) >= recipe.skill then items[id] = true end
			end
		end
		crafters[name] = { own = true, items = items }
	end
	return crafters
end

function ns.Plan()
	local target = ns.Target()
	if not target then return nil end
	local c, raid, sim = db.chars[target], ns.Raid(), ns.SimFor(target)
	local focus = c.focus[raid.key] or "Damage"
	local rows = ns.BuildList({ spec = c.spec, raid = raid, profile = c.profile, focus = focus, hours = c.hours,
		off = c.off[c.profile], price = ns.Price, sim = sim and sim.dps, total = sim and sim.Normal, stones = c.stones, camp = ns.CampFor(c.recipes) })
	local groups, orders, stats = ns.MakePlan({ rows = rows, target = target, viewer = me, chars = db.chars, crafters = ns.Crafters(),
		price = ns.Price, minSaving = db.set.minSaving, reserved = ns.Reserved(), sent = ns.SentItems(target) })
	return { target = target, char = c, raid = raid, focus = focus, rows = rows, groups = groups, orders = orders, stats = stats, sim = sim }
end

-- Shopping for a mate: what their add-on said is missing, bought, crafted and mailed by this character.
-- What this character needs itself stays out of it.
local MAILED_DAYS = 3
-- Whether this character uses it in a raid, at any budget
local function inList(spec, id)
	for _, e in ipairs(ns.Lists[spec] or {}) do if e[1] == id then return true end end
	for _, f in ipairs(ns.Flasks) do if f[1] == id then return (f.dps[spec] or 0) > 0 end end
end
function ns.ForRaid(id)
	if not ns.IsRaider(db.chars[me]) then return false end
	for item, twin in pairs(ns.Twins) do if twin == id then id = item end end
	if inList(db.chars[me].spec, id) or ns.Camp[id] and db.chars[me].recipes[id] then return true end
	for _, f in ipairs(ns.Flasks) do if f[1] == id and f.health >= 1200 then return true end end
	for _, e in ipairs(ns.Safe) do if e[1] == id then return true end end
	for _, list in pairs(ns.ByRaid) do for _, e in ipairs(list) do if e[1] == id then return true end end end
	return false
end

-- Who needs what a recipe makes, most important first: this character, then the own raiders and mates, then
-- everybody else with a list, then staying alive. Budget and ticks do not matter, a recipe is for good.
-- returns { { rank, text, dps } }
function ns.RecipeUse(id)
	local uses, seen, own = {}, {}, ns.Char().spec
	local function needs(spec) return inList(spec, id) end
	local function add(rank, text, dps) uses[#uses + 1] = { rank = rank, text = text, dps = dps or 0 } end
	local function simmed(name) return (ns.SimFor(name) or {}).dps end
	local function addOne(rank, text, all)
		local dps = all and all[id]
		add(rank, text .. (dps and (", %+.1f DPS"):format(dps) or ""), dps)
	end
	if own and needs(own) then
		addOne(1, "For you", simmed(me))
		seen[own] = true
	end
	for _, people in ipairs({ db.chars, db.mates }) do
		for name, p in pairs(people) do
			if name ~= me and p.spec and needs(p.spec) then
				addOne(2, "For " .. name, people == db.mates and p.dps or simmed(name))
				seen[p.spec] = true
			end
		end
	end
	for spec, label in pairs(ns.SPEC_NAMES) do if not seen[spec] and needs(spec) then add(3, "For " .. label) end end
	for _, f in ipairs(ns.Flasks) do if f[1] == id and f.health >= 1200 then add(4, "For tanks") end end
	for _, e in ipairs(ns.Safe) do if e[1] == id then add(4, "For staying alive, any class") end end
	for _, raid in ipairs(ns.Raids) do
		for _, e in ipairs(ns.ByRaid[raid.key] or {}) do if e[1] == id then add(4, "For " .. raid.name .. ", any class") end end
	end
	table.sort(uses, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end if a.dps ~= b.dps then return a.dps > b.dps end return a.text < b.text end)
	if #uses == 0 then add(5, "For nobody on these lists") end
	return uses
end

function ns.MatePlan(name)
	local mate, own = db.mates[name], ns.Plan()
	if not (mate and mate.need) then return nil end
	local rows, mine, free = {}, db.chars[me], { bags = {}, bank = {}, mail = {} }
	mate.off = mate.off or {}
	for _, it in ipairs(mate.need) do rows[#rows + 1] = { id = it.id, need = it.n, key = it.id, on = not mate.off[it.id] } end
	for _, where in ipairs({ "bags", "mail" }) do for id, n in pairs(mine[where]) do free[where][id] = n end end
	for _, row in ipairs(own and own.rows or {}) do
		if row.on then
			local keep = row.need - (mine.bank[row.id] or 0)
			for _, where in ipairs({ "bags", "mail" }) do
				local n = math.max(0, math.min(keep, free[where][row.id] or 0))
				if n > 0 then free[where][row.id], keep = free[where][row.id] - n, keep - n end
			end
		end
	end
	local coming = time() - (mate.mailed or 0) < MAILED_DAYS * 86400 and mate.mail or {}
	local c = { bags = {}, bank = {}, mail = coming, pulls = {}, focus = {}, off = { Normal = mate.off }, profile = "Normal", hours = 4, level = 60 }
	local groups, orders, stats = ns.MakePlan({ rows = rows, target = name, viewer = me, chars = { [me] = free, [name] = c },
		crafters = { [me] = ns.Crafters()[me], [name] = { own = true, items = mate.items } },
		price = ns.Price, reserved = ns.Reserved() })
	return { target = name, mate = mate, char = c, raid = ns.Raid(), focus = "Damage", rows = rows, groups = groups, orders = orders, stats = stats }
end

-- What to hold back of the materials in this character's bags so that the raider can do that many raids, as { [id] = n }, and
-- what for: { [id] = { { id, n, mats } } }. Only what this account or a mate can make, but always the flask: anybody will brew
-- it from your herbs. Not when the finished item costs less than its materials bring, after the auction house's 5 %.
-- Nil without a raider. HerbRun sells the rest. Third: what bank, mail and other characters hold of it, already taken off.
function ns.Keep(nights)
	local plan = me and ns.Plan()
	if not plan then return nil end
	local crafters, sent, keep, uses = ns.Crafters(), ns.SentItems(plan.target), {}, {}
	local stored = {}
	local function makes(id) for _, c in pairs(crafters) do if c.items[id] then return true end end end
	for _, row in ipairs(plan.rows) do
		local recipe = ns.Recipes[row.id]
		if row.on and recipe and (row.key == "flask" or makes(row.id)) then
			local miss = row.need * nights - (sent[row.id] or 0)
			for _, c in pairs(db.chars) do miss = miss - ns.Have(c, row.id) end
			local ah, craft = ns.Price(row.id), ns.CraftCost(row.id, ns.Price)
			if miss > 0 and not (ah and craft and ah < craft * 0.95) then
				for _, m in ipairs(recipe.mats) do
					local n = m[2] * math.ceil(miss / recipe.makes)
					keep[m[1]] = (keep[m[1]] or 0) + n
					uses[m[1]] = uses[m[1]] or {}
					table.insert(uses[m[1]], { id = row.id, n = miss, mats = n })
				end
			end
		end
	end
	for id, n in pairs(keep) do
		stored[id] = 0
		for name, c in pairs(db.chars) do
			stored[id] = stored[id] + (c.bank[id] or 0) + (c.mail[id] or 0) + (name ~= me and c.bags[id] or 0)
		end
		keep[id] = math.max(0, n - stored[id])
	end
	for id, n in pairs(ns.Reserved()) do keep[id] = (keep[id] or 0) + n end -- a mate's, in my bags
	return keep, uses, stored
end
ConsumatesAPI = { Keep = ns.Keep }

-- One rebuild for a burst of events
local queued, listeners = false, {}
function ns.OnChange(fn) listeners[#listeners + 1] = fn end
function ns.Changed()
	if queued then return end
	queued = true
	C_Timer.After(0.2, function()
		queued = false
		for _, fn in ipairs(listeners) do fn() end
	end)
end

-------------------------------------------------------------------------------
-- Where the player stands
-------------------------------------------------------------------------------
local places = {}
function ns.Place()
	-- what is on the screen beats the events: a close that never came would hide the next place
	for _, p in ipairs({ { "AuctionHouseFrame", "Auction House" }, { "MailFrame", "Mailbox" }, { "MerchantFrame", "Vendor" }, { "ProfessionsFrame", "Craft" } }) do
		local f = _G[p[1]]
		if f and f:IsShown() then return p[2] end
	end
	for _, p in ipairs({ "Mailbox", "Bank", "Auction House", "Vendor", "Craft" }) do if places[p] then return p end end
end

function ns.AtBank() return places.Bank or false end

function ns.InCity()
	local zone = GetRealZoneText()
	for _, area in ipairs(CITIES) do if C_Map.GetAreaInfo(area) == zone then return true end end
	return false
end

-------------------------------------------------------------------------------
-- Early deaths: dying while most of the raid still stands. Often? Then Safe is worth a thought.
-------------------------------------------------------------------------------
local pull
local function raidHere()
	local name, kind = GetInstanceInfo()
	if kind ~= "raid" then return nil end
	for _, raid in ipairs(ns.Raids) do if raid.name == name then return raid end end
end

local function mostAlive()
	local alive, all = 0, GetNumGroupMembers()
	for i = 1, all do if not UnitIsDeadOrGhost("raid" .. i) then alive = alive + 1 end end
	return all > 0 and alive / all >= 0.5
end

function ns.SuggestSafe(char, raidKey)
	local log, deaths = char.pulls[raidKey] or {}, 0
	for _, died in ipairs(log) do if died then deaths = deaths + 1 end end
	return #log >= EARLY_DEATH_PULLS and deaths / #log >= EARLY_DEATH_SHARE and char.focus[raidKey] ~= "Safe", deaths, #log
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local function updateChar()
	local c = db.chars[me]
	local _, class = UnitClass("player")
	local spec, tree = currentSpec(c.spec)
	c.class, c.level, c.spec, c.tree, c.stones = class, UnitLevel("player"), spec, tree or spec and c.tree, stones(c.stones)
	if ns.IsRaider(c) then c.sim = ns.SimExport(c.spec) or c.sim end
end

local function login()
	ConsumatesDB = ConsumatesDB or {}
	db = ConsumatesDB
	for _, key in ipairs({ "chars", "mates", "orders", "sent", "set", "minimap" }) do db[key] = db[key] or {} end
	for key, value in pairs(ns.DEFAULTS) do if db.set[key] == nil then db.set[key] = value end end
	if not db.worth then -- until 0.4.9 a click off and on again left a false behind, now that means: keep it although it is not worth it
		for _, c in pairs(db.chars) do
			for _, off in pairs(c.off or {}) do
				for key, value in pairs(off) do if value == false and type(key) == "number" and not ns.Camp[key] then off[key] = nil end end
			end
		end
		db.worth = true
	end
	me = ns.FullName()
	if not me then return false end
	db.chars[me] = db.chars[me] or { bags = {}, bank = {}, mail = {}, recipes = {}, pulls = {}, focus = {},
		off = { Normal = {}, Cheap = {} }, profile = "Normal", hours = 4 }
	local written = db.chars[me].sim
	updateChar()
	ns.AwaitSim(written)
	ns.ReadStock()
	ns.ReadSkills()
	ns.ReadRecipes()
	return true
end

local frame = CreateFrame("Frame")
local handlers = {}
function ns.On(event, fn)
	handlers[event] = handlers[event] or {}
	table.insert(handlers[event], fn)
	pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, ...)
	if not me and event ~= "PLAYER_LOGIN" then return end
	for _, fn in ipairs(handlers[event]) do fn(...) end
end)

ns.On("PLAYER_LOGIN", function() if login() then ns.Start() end end)

for event, p in pairs({
	MAIL_SHOW = { "Mailbox", true }, MAIL_CLOSED = { "Mailbox" }, BANKFRAME_OPENED = { "Bank", true }, BANKFRAME_CLOSED = { "Bank" },
	AUCTION_HOUSE_SHOW = { "Auction House", true }, AUCTION_HOUSE_CLOSED = { "Auction House" },
	MERCHANT_SHOW = { "Vendor", true }, MERCHANT_CLOSED = { "Vendor" }, TRADE_SKILL_SHOW = { "Craft", true }, TRADE_SKILL_CLOSE = { "Craft" },
}) do
	ns.On(event, function()
		if p[2] and p[1] ~= "Craft" then -- one NPC at a time: a close that never came must not hide the new place
			for other in pairs(places) do if other ~= "Craft" then places[other] = nil end end
		end
		places[p[1]] = p[2]
		if p[1] == "Bank" then
			bankOpen = p[2] or false
			if bankOpen then ns.ReadStock() end
		end
		ns.Changed()
	end)
end
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED" }) do
	ns.On(event, function()
		ns.ReadStock()
		ns.Changed()
	end)
end
for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do
	ns.On(event, function()
		updateChar()
		ns.Changed()
	end)
end
for _, event in ipairs({ "NEW_RECIPE_LEARNED", "TRADE_SKILL_LIST_UPDATE", "SKILL_LINES_CHANGED" }) do
	ns.On(event, function()
		ns.ReadSkills()
		if ns.ReadRecipes() then ns.ShareRecipes() end
		ns.Changed()
	end)
end
for _, event in ipairs({ "GET_ITEM_INFO_RECEIVED", "ZONE_CHANGED_NEW_AREA", "MERCHANT_UPDATE", "CURRENCY_DISPLAY_UPDATE", "PLAYER_MONEY" }) do ns.On(event, ns.Changed) end
ns.On("PLAYER_ENTERING_WORLD", function()
	local raid = raidHere()
	if raid then db.raid = raid.key end
	updateChar() -- talents are not readable at login yet
	ns.Changed()
end)
ns.On("ENCOUNTER_START", function()
	local raid = raidHere()
	pull = raid and { key = raid.key, died = false }
end)
ns.On("PLAYER_DEAD", function() if pull and mostAlive() then pull.died = true end end)
ns.On("ENCOUNTER_END", function()
	if not pull then return end
	local pulls = db.chars[me].pulls
	pulls[pull.key] = pulls[pull.key] or {}
	table.insert(pulls[pull.key], pull.died)
	if #pulls[pull.key] > 20 then table.remove(pulls[pull.key], 1) end
	pull = nil
end)
