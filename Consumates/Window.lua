-- Window, city strip, minimap icon and data bar entry, in EllesmereUI's look.
local ADDON, ns = ...
local EUI = EllesmereUI

local W, ROW, ICON = 316, 21, "Interface\\Icons\\INV_Potion_41"
local CLOSE = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-close.png"
local ARROW = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-down3.png"
local CIRCLE = "Interface\\AddOns\\EllesmereUI\\media\\rounded\\circle-32.tga"
local ACCENT, DIM, GREEN, AMBER = { 0.94, 0.66, 0.52 }, { 1, 1, 1, 0.53 }, { 0.37, 0.83, 0.54 }, { 1, 0.77, 0.42 }
local TABS = { "Shopping", "Orders", "Recipes", "Sim" }
local SETTINGS = {
	{ "city", "City reminder", "Once per visit, only if something is missing" },
	{ "order", "Orders to mates", "Compare prices with what mates can craft" },
	{ "share", "Mates can shop for you", "Others see what you are missing" },
	{ "learn", "Plan with recipes I could learn", "Otherwise only recipes you know" },
	{ "reminder", "EllesmereUI reminders", "This list's buffs, in raids only" },
	{ "bank", "Take from the bank", "What your list needs, as soon as you open it" },
	{ "house", "Open with the auction house", "And close with it" },
	{ "craft", "Open with Alchemy and Cooking", "And close with the profession window" },
	{ "minimap", "Minimap icon", "Click: list, right-click: settings" },
}

-- The list's choices: stored value, name on screen, what it means
local RAIDS, HOURS = {}, {}
for i, raid in ipairs(ns.Raids) do RAIDS[i] = { raid.key, raid.name } end
for i = 2, 5 do HOURS[i - 1] = { i, i .. " hours" } end
local BUDGET = { { "Normal", "Everything", "All that is worth its price, flask included" }, { "Cheap", "Save gold", "No flask, cheaper and fewer elixirs" } }
local GOAL = { { "Damage", "Most damage", "The flask with the most DPS" }, { "Safe", "Survive", "Health flask, Fortitude and healing potions" } }
local GOAL_HEALER = { { "Damage", "Most healing", "The flask for healing" }, GOAL[2] }
local GRID, SLOT = 8, 38 -- icons per row, width of one with its gap
local FOOT, LEAST = 38, 160 -- height of the footer, and of the scrolled part at least

local win, strip, copy, launcher
local mate -- the mate this window shops for, or nil
local placing = false -- the city strip is shown to be moved
local unlocking = false -- the same for Unlock Mode
local tab, dismissed = "Shopping", false
local refresh

local function accent()
	if EUI.GetAccentColor then return EUI.GetAccentColor() end
	return unpack(ACCENT)
end

local function text(parent, size, color, justify)
	local f = EUI.MakeFont(parent, size or 12, nil, unpack(color or { 1, 1, 1 }))
	f:SetJustifyH(justify or "LEFT")
	f:SetWordWrap(false)
	f:SetShadowOffset(1, -1)
	return f
end

local function tooltip(owner, title, body)
	GameTooltip:SetOwner(owner, "ANCHOR_TOP")
	GameTooltip:SetText(title, 1, 1, 1)
	if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
	GameTooltip:Show()
end

local function fillBg(frame, r, g, b, a)
	local t = frame:CreateTexture(nil, "BACKGROUND")
	t:SetAllPoints()
	t:SetColorTexture(r, g, b, a)
	return t
end

-- EllesmereUI's own window colours
local function panel(frame)
	fillBg(frame, 0.069, 0.058, 0.047, 0.97)
	EUI.MakeBorder(frame, 1, 1, 1, 0.15)
end

-- In front when opened or clicked; without it the contents of overlapping windows mix
local function toFront(frame)
	frame:SetToplevel(true)
	frame:Raise()
	frame:HookScript("OnShow", frame.Raise)
end

function ns.Money(copper)
	copper = math.floor(copper + 0.5)
	local g, s = math.floor(copper / 10000), math.floor(copper % 10000 / 100)
	if g == 0 and s == 0 then return copper .. "|cffb87333c|r" end
	if s == 0 then return g .. "|cffffd100g|r" end
	return (g > 0 and g .. "|cffffd100g|r " or "") .. s .. "|cffa8a8a8s|r"
end

-------------------------------------------------------------------------------
-- A pool of lines, rebuilt from top to bottom on every refresh
-------------------------------------------------------------------------------
local COLUMN = 80 -- right edge of the middle column, so numbers stand below each other
local lines, used, y = {}, 0, 0

local function line(height)
	used = used + 1
	local b = lines[used]
	if not b then
		b = CreateFrame("Button", nil, win.body)
		b.bg = fillBg(b, 1, 1, 1, 0.06)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(17, 17)
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.left, b.mid, b.right = text(b), text(b, 12, DIM, "RIGHT"), text(b, 12, nil, "RIGHT")
		b:SetScript("OnEnter", function(self)
			if self.hover then self.bg:Show() end
			if self.item then
				GameTooltip:SetOwner(self, "ANCHOR_LEFT")
				GameTooltip:SetItemByID(self.item)
				if self.tip then GameTooltip:AddLine(self.tip, accent()) end
				GameTooltip:Show()
			end
		end)
		b:SetScript("OnLeave", function(self)
			self.bg:SetShown(self.keepBg)
			GameTooltip:Hide()
		end)
		b:SetScript("OnClick", function(self) if self.run then self.run() end end)
		lines[used] = b
	end
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", 0, -y)
	b:SetSize(W, height or ROW)
	y = y + (height or ROW)
	b.item, b.tip, b.run, b.hover, b.keepBg = nil, nil, nil, false, false
	b.bg:Hide()
	b.icon:Hide()
	if b.track then
		for _, t in ipairs(b.track) do t:Hide() end
		b.knob:Hide()
		b.knob:ClearAllPoints()
	end
	for _, f in ipairs({ b.left, b.mid, b.right }) do f:SetText(""); f:ClearAllPoints() end
	b.right:SetPoint("RIGHT", -8, 0)
	b.mid:SetPoint("RIGHT", -COLUMN, 0)
	b.left:SetPoint("LEFT", 8, 0)
	b.left:SetPoint("RIGHT", b.mid, "LEFT", -4, 0)
	b.left:SetWordWrap(false)
	b.left:SetTextColor(1, 1, 1)
	b.mid:SetTextColor(unpack(DIM))
	b.right:SetTextColor(1, 1, 1)
	b:Show()
	return b
end

local function heading(label, here, unit)
	local b = line(24)
	b.left:SetPoint("RIGHT", -8, 0)
	b.right:SetText(unit or "")
	b.right:SetTextColor(unpack(DIM))
	b.left:SetText(label)
	if here then b.left:SetTextColor(accent()) else b.left:SetTextColor(unpack(DIM)) end
end

-- How many of an item the list still wants from the auction house
local function toBuy(id)
	local plan, n = ns.Plan(), 0
	for _, g in ipairs(plan and plan.groups or {}) do
		for _, r in ipairs(g.kind == "Auction House" and g.rows or {}) do if r.id == id then n = n + r.n end end
	end
	return n > 0 and n or nil
end

-- Auctionator fills in the amount when one of the results is opened
local function searchAll(rows)
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if not api then return ns.Print("Searching needs Auctionator.") end
	local terms = {}
	for _, r in ipairs(rows) do terms[#terms + 1] = { searchString = ns.Name(r.id), isExact = true, quantity = r.n } end
	local ok, err = pcall(api.MultiSearchAdvanced, ADDON, terms)
	if not ok then ns.Print("Auctionator: " .. tostring(err)) end
end

-- At the auction house every item can be searched with a click, unless the click does something else
local function itemLine(id, label, mid, right, run, tip, n)
	local b = line()
	b.icon:SetTexture(C_Item.GetItemIconByID(id))
	b.icon:SetPoint("LEFT", 8, 0)
	b.icon:Show()
	b.left:SetPoint("LEFT", 32, 0)
	b.left:SetText(label)
	b.mid:SetText(mid or "")
	b.right:SetText(right or "")
	if not run and ns.Place() == "Auction House" then
		run = function() searchAll({ { id = id, n = n or toBuy(id) } }) end
		tip = (tip and tip .. "\n" or "") .. "Click to search"
	end
	b.item, b.tip, b.run, b.hover = id, tip, run, true
	return b
end

-- EllesmereUI's switch: a pill in the accent colour with a white knob. Its own one sits in the options, which load later.
local function switch(b)
	if not b.track then
		b.track = {}
		for i, part in ipairs({ { 8, 0, 0.5 }, { 16 }, { 8, 0.5, 1 } }) do
			local t = b:CreateTexture(nil, "ARTWORK")
			t:SetSize(part[1], 16)
			if part[2] then
				t:SetTexture(CIRCLE)
				t:SetTexCoord(part[2], part[3], 0, 1)
			else t:SetColorTexture(1, 1, 1, 1) end
			t:SetPoint("LEFT", b, "RIGHT", ({ -44, -36, -20 })[i], 0)
			b.track[i] = t
		end
		b.knob = b:CreateTexture(nil, "OVERLAY")
		b.knob:SetSize(12, 12)
		b.knob:SetTexture(CIRCLE)
	end
	return function(on)
		local red, green, blue = accent()
		for _, t in ipairs(b.track) do
			if on then t:SetVertexColor(red, green, blue, 0.75) else t:SetVertexColor(0.267, 0.267, 0.267, 0.65) end
			t:Show()
		end
		b.knob:SetVertexColor(1, 1, 1, on and 1 or 0.5)
		b.knob:SetPoint("LEFT", b, "RIGHT", on and -26 or -42, 0)
		b.knob:Show()
	end
end

local function note(label)
	local b = line(34)
	b.left:SetPoint("RIGHT", -8, 0)
	b.left:SetWordWrap(true)
	b.left:SetTextColor(unpack(DIM))
	b.left:SetText(label)
end

-- Footer: a text on the left, up to two buttons on the right
local function footer(label, main, run, second, runSecond)
	win.foot:SetShown(main ~= nil or (label or "") ~= "")
	win.foot.label:SetText(label or "")
	win.foot.main:SetShown(main ~= nil)
	win.foot.second:SetShown(second ~= nil)
	if main then
		win.foot.main.label:SetText(main)
		win.foot.main:SetWidth(win.foot.main.label:GetStringWidth() + 20)
		win.foot.main.run = run
	end
	if second then
		win.foot.second.label:SetText(second)
		win.foot.second:SetWidth(win.foot.second.label:GetStringWidth() + 20)
		win.foot.second.run = runSecond
	end
end

-------------------------------------------------------------------------------
-- What the one button does at each place
-------------------------------------------------------------------------------
local function bankBags()
	local bags = {}
	for key, id in pairs(Enum.BagIndex) do
		if key:find("^CharacterBankTab") or key == "Bank" or key:find("^BankBag") then bags[#bags + 1] = id end
	end
	return bags
end

local function takeFromBank(rows)
	if InCombatLockdown() then return ns.Print("Not in combat.") end
	local want = {}
	for _, r in ipairs(rows) do want[r.id] = (want[r.id] or 0) + r.n end
	local free = {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local _, family = C_Container.GetContainerNumFreeSlots(bag)
		for slot = 1, (family or 0) == 0 and C_Container.GetContainerNumSlots(bag) or 0 do
			if not C_Container.GetContainerItemInfo(bag, slot) then free[#free + 1] = { bag, slot } end
		end
	end
	local took, used, full = {}, 0, false
	ClearCursor()
	for _, bag in ipairs(bankBags()) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and not info.isLocked and (want[info.itemID] or 0) > 0 then
				local to = free[used + 1]
				if not to then full = true break end
				used = used + 1
				want[info.itemID] = want[info.itemID] - info.stackCount -- whole stacks, the rest simply comes along
				C_Container.PickupContainerItem(bag, slot)
				C_Container.PickupContainerItem(to[1], to[2])
				ClearCursor()
				took[#took + 1] = info.stackCount .. " " .. ns.Name(info.itemID)
			end
		end
	end
	if #took > 0 then ns.Print("Out of the bank: " .. table.concat(took, ", ")) end
	if full then ns.Print("Your bags are full, some of it is still in the bank.") end
end

ns.On("BANKFRAME_OPENED", function()
	C_Timer.After(0.5, function() -- the stock of the bank is read first
		if not ns.DB().set.bank or not ns.AtBank() or InCombatLockdown() then return end
		local plan = ns.Plan()
		for _, g in ipairs(plan and plan.groups or {}) do if g.kind == "Bank" then takeFromBank(g.rows) end end
	end)
end)

-- A call without an amount buys one lot, whatever the lot size is
local function buyFromVendor(rows)
	local want = {}
	for _, r in ipairs(rows) do want[r.id] = (want[r.id] or 0) + r.n end
	local found = false
	for i = 1, GetMerchantNumItems() do
		local id = GetMerchantItemID(i)
		if id and want[id] then
			found = true
			local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
			local lot = info and info.stackCount or select(4, GetMerchantItemInfo(i)) or 1
			for _ = 1, math.ceil(want[id] / math.max(1, lot)) do BuyMerchantItem(i) end
			want[id] = nil
		end
	end
	if not found then ns.Print("This vendor does not sell any of it.") end
end

-- how many of an item the bags hold materials for
local function craftable(id, n)
	local bags = {}
	for _, m in ipairs(ns.Recipes[id].mats) do bags[m[1]] = C_Item.GetItemCount(m[1]) end
	local fit = ns.FitOrder({ { id = id, n = n } }, bags)
	return fit[1] and fit[1].n
end

-- Shows the recipe in the profession window. Forever holds the request back while no skill line is chosen, so that first.
local function openRecipe(id)
	if InCombatLockdown() then return ns.Print("Not in combat.") end
	local api, spell = C_TradeSkillUI, ns.Recipes[id].spell
	if api.GetProfessionChildSkillLineID and api.SetProfessionChildSkillLineID and api.GetProfessionInfoByRecipeID
		and api.GetProfessionChildSkillLineID() == 0 then
		local own = api.GetProfessionInfoByRecipeID(spell)
		local line = own and own.parentProfessionID and own.professionID
		if line and line ~= 0 then api.SetProfessionChildSkillLineID(line) end
	end
	api.OpenRecipe(spell)
end

local function craft(id, n)
	local recipe = ns.Recipes[id]
	if not ns.Char().recipes[id] then return ns.Print("You do not know that recipe yet. See Recipes.") end
	if InCombatLockdown() then return ns.Print("Not in combat.") end
	local fit = craftable(id, n)
	if not fit then return ns.Print("Materials for " .. ns.Name(id) .. " are missing.") end
	C_TradeSkillUI.CraftRecipe(recipe.spell, math.ceil(fit / recipe.makes))
end

local GROUP_PLACE = { Mailbox = "Mailbox", Mail = "Mailbox", Order = "Mailbox", Bank = "Bank", ["Auction House"] = "Auction House", Vendor = "Vendor", Craft = "Craft", Campfire = "Craft" }
local GROUP_ORDER = { "Mailbox", "Bank", "Char", "Mail", "Order", "Auction House", "Vendor", "Craft", "Campfire" }

local function groupTitle(g)
	if g.kind == "Char" then return "On " .. g.name end
	if g.kind == "Mail" then return "Send to " .. g.name end
	if g.kind == "Order" then return "Order from " .. g.name end
	if g.kind == "Craft" then return g.name and "Craft on " .. g.name or "Craft" end
	if g.kind == "Campfire" then return "Craft for the campfire" .. (g.name and " on " .. g.name or "") end
	if g.kind == "Mailbox" then return "In your mailbox" end
	return g.kind
end

local function mainAction(g, plan)
	if g.kind == "Bank" then return "Take all", function() takeFromBank(g.rows) end end
	if g.kind == "Auction House" then return "Search all", function() searchAll(g.rows) end end
	if g.kind == "Vendor" then return "Buy all", function() buyFromVendor(g.rows) end end
	if g.kind == "Mail" then return "Fill mail", function() ns.FillOwn(g.name, g.rows) end end
	if g.kind == "Order" then return "Fill mail", function() ns.FillOrder(plan.orders[g.name], plan.target) end end
	if g.kind == "Craft" and not g.name then 
		return "Craft next", function()
			for _, r in ipairs(g.rows) do if craftable(r.id, r.n) then return craft(r.id, r.n) end end
			ns.Print("No item has all its materials in your bags yet.")
		end
	end
end

-------------------------------------------------------------------------------
-- Tabs
-------------------------------------------------------------------------------
local pages = {}

function pages.Shopping(plan)
	local c, n = plan.char, 0
	win.shown = plan
	local top, at, camp = y + 6, 0, false
	for i, row in ipairs(plan.rows) do
		local b = win.slots[i]
		if not b then break end
		if ns.Camp[row.id] and not camp then -- apart from the list: a choice, off until ticked
			camp = true
			if i > 1 then y = top + math.ceil(at / GRID) * SLOT + 2 end
			heading("For the campfire, click what you want to bring")
			top, at = y + 2, 0
		end
		b:SetPoint("TOPLEFT", 8 + at % GRID * SLOT, -top - math.floor(at / GRID) * SLOT)
		n, at = i, at + 1
		local have = ns.Have(c, row.id)
		b.row, b.item = row, row.id
		b.icon:SetTexture(C_Item.GetItemIconByID(row.id))
		b.icon:SetDesaturated(not row.on)
		b.icon:SetAlpha(not row.on and 0.35 or have >= row.need and 0.5 or 1)
		b.count:SetText(math.min(have, row.need) .. "/" .. row.need)
		b.bar:SetShown(row.on)
		b.fill:SetShown(row.on and have > 0)
		b.fill:SetWidth(math.max(1, (b:GetWidth()) * math.min(1, have / row.need)))
		b.dps = plan.sim and plan.sim.dps and plan.sim.dps[row.id]
		b:Show()
	end
	if n > 0 then y = top + math.ceil(at / GRID) * SLOT + 2 end

	local suggest, deaths, pulls = ns.SuggestSafe(c, plan.raid.key)
	if suggest then
		local b = line()
		b.left:SetPoint("RIGHT", -8, 0)
		b.left:SetText(("Early deaths: %d of %d pulls. Try Survive?"):format(deaths, pulls))
		b.left:SetTextColor(unpack(AMBER))
		b.hover = true
		b.run = function() c.focus[plan.raid.key] = "Safe"; refresh() end
	end

	local place, action, run = ns.Place(), nil, nil
	local wanted, getPlan = {}, plan.mate and function() return ns.MatePlan(plan.target) end or ns.Plan -- from vendors
	local function show(g)
		local here = GROUP_PLACE[g.kind] == place and place ~= nil and not (GROUP_PLACE[g.kind] == "Craft" and g.name)
		local to = g.kind == "Vendor" and ns.NextVendor()
		heading(groupTitle(g) .. (here and ", you are here" or to and ", next " .. to[3] or ""), here or to)
		if here and not action then action, run = mainAction(g, plan) end
		for _, r in ipairs(g.rows) do
			local right = r.unknown and "no price" or r.cost and r.cost > 0 and ns.Money(r.cost) or ""
			if r.saves then right = "|cff5fd48asaves " .. ns.Money(r.saves) .. "|r" end
			local click
			if place ~= "Auction House" and GROUP_PLACE[g.kind] == "Craft" and not g.name then click = function() openRecipe(r.id) end end
			local tip = click and "Click to open the recipe" or nil
			if g.kind == "Vendor" then
				wanted[#wanted + 1] = r.id
				local seller, city = ns.Seller(r.id)
				if seller then tip = ("Sold by %s, %s%s"):format(seller[3], seller[4], city and " in " .. city or "") end
				if ns.VendorCity() then
					click = function() ns.StartRoute({ r.id }, getPlan) end
					tip = (tip and tip .. "\n" or "") .. "Click for the way"
				end
			end
			local makes = GROUP_PLACE[g.kind] == "Craft" and ns.Recipes[r.id].makes or 1 -- 8 oils are 4 crafts
			itemLine(r.id, r.n .. " " .. ns.Name(r.id), r.mat and "mats" or makes > 1 and "craft " .. math.ceil(r.n / makes) .. "x" or "", right, click, tip)
		end
	end
	for pass = 1, 2 do
		for _, kind in ipairs(GROUP_ORDER) do
			for _, g in ipairs(plan.groups) do
				if g.kind == kind and (GROUP_PLACE[kind] == place and place ~= nil) == (pass == 1) then show(g) end
			end
		end
	end
	if #plan.groups == 0 then heading(plan.mate and "Nothing left to do for " .. plan.target .. "." or "Nothing missing. Have a good raid!") end
	local second, runSecond
	if ns.NextVendor() then second, runSecond = "Stop route", ns.StopRoute
	elseif #wanted > 0 and place ~= "Vendor" and ns.VendorCity() then
		second, runSecond = "Vendor route", function() ns.StartRoute(wanted, getPlan) end
	end
	if not action then action, run, second = second, runSecond, nil end
	footer(plan.stats.cost > 0 and ns.Money(plan.stats.cost) .. " to go" or "", action, run, second, runSecond)
end

function pages.Orders(plan)
	local db, any = ns.DB(), false
	local action, run, second, runSecond
	for id, o in pairs(db.orders) do
		if o.state ~= "done" then
			any = true
			heading("For " .. o.who .. ({ mail = ", mats are in the mail", got = ", ready to craft", made = ", finished" })[o.state], true)
			for _, it in ipairs(o.items) do
				itemLine(it.id, it.n .. " " .. ns.Name(it.id), "", o.state == "made" and "|cff5fd48acrafted|r" or "",
					o.state == "got" and function() craft(it.id, it.n) end or nil, o.state == "got" and "Click to craft (Alchemy window open)" or nil)
			end
			if not action then
				if o.state == "mail" then action, run = "Take mats", function() ns.TakeMats(id) end
				elseif o.state == "got" then action, run = "All crafted", function() ns.SetOrderState(id, "made") end
				else
					action, run = "Fill mail", function() ns.FillDelivery(id) end
					second, runSecond = "I bring it", function() ns.SetOrderState(id, "done") end
				end
			end
		end
	end
	for _, o in pairs(db.sent) do
		any = true
		heading("At " .. o.to .. ({ sent = ", in the mail", got = ", being crafted", made = ", finished", done = ", on its way back" })[o.state])
		for _, it in ipairs(o.items) do itemLine(it.id, it.n .. " " .. ns.Name(it.id), nil, nil, nil, nil, it.n) end
	end
	for name, o in pairs(plan and plan.orders or {}) do
		any = true
		local b = line()
		b.left:SetText(name)
		b.left:SetTextColor(accent())
		b.mid:SetText("Buy")
		b.right:SetText("Order")
		for _, it in ipairs(o.items) do
			local cost = ns.CraftCost(it.id, ns.Price) * it.n
			itemLine(it.id, it.n .. " " .. ns.Name(it.id), ns.Money(cost + it.saves), ns.Money(cost), nil, nil, it.n)
		end
		local s = line()
		s.left:SetText("|cff5fd48asaves " .. ns.Money(o.saves) .. "|r")
		s.mid:SetText(ns.Money(o.buy))
		s.right:SetText(ns.Money(o.mats))
		if not action then
			action, run = "Fill mail", function() ns.FillOrder(o, plan.target) end
			second, runSecond = "Copy text", function() ns.ShowCopy(ns.OrderText(o, plan.target)) end
		end
	end
	for name, m in pairs(db.mates) do
		local n = 0
		for _ in pairs(m.items) do n = n + 1 end
		local b = line()
		b.left:SetText(name)
		b.left:SetTextColor(unpack(DIM))
		b.right:SetText(("%d recipes, seen %s"):format(n, date("%d.%m.", m.seen)))
		b.right:SetTextColor(unpack(DIM))
		any = true
	end
	if not any then note("No mates seen yet. They show up here by themselves once you are both online with " .. ADDON .. ".") end
	footer("", action, run, second, runSecond)
end

-- Making it against buying it
local function craftOrBuy(id)
	local cost, ah = ns.CraftCost(id, ns.Price), ns.Price(id)
	local parts = {}
	if cost then parts[1] = "Craft " .. ns.Money(cost) end
	if ah then parts[#parts + 1] = "AH " .. ns.Money(ah) end
	return table.concat(parts, ", "), cost and ah and cost < ah
end

local function worth(id, uses)
	local all = {}
	for _, u in ipairs(uses) do all[#all + 1] = u.text end
	local prices = craftOrBuy(id)
	if prices ~= "" then all[#all + 1] = prices .. " each" end
	return table.concat(all, "\n")
end

function pages.Recipes(plan)
	local skills, c = ns.Char().skills or {}, ns.Char()
	if not (skills.Alchemy or skills.Cooking) then note("No Alchemy or Cooking on this character."); return footer("") end
	local known = {}
	for _, prof in ipairs({ "Alchemy", "Cooking" }) do if skills[prof] then known[#known + 1] = prof .. " " .. skills[prof] end end
	heading(table.concat(known, ", "))
	local missing = {}
	for id, recipe in pairs(ns.Recipes) do
		if not c.recipes[id] and skills[recipe.prof] then
			local need = 0
			for _, r in ipairs(plan and plan.rows or {}) do if r.id == id and r.on then need = r.need end end
			local ah, cost = ns.Price(id), ns.CraftCost(id, ns.Price)
			local saves = ah and cost and (ah - cost) * need or 0
			missing[#missing + 1] = { id = id, recipe = recipe, need = need, saves = saves, uses = ns.RecipeUse(id) }
		end
	end
	table.sort(missing, function(a, b)
		local x, z = a.uses[1], b.uses[1]
		if x.rank ~= z.rank then return x.rank < z.rank end
		if x.dps ~= z.dps then return x.dps > z.dps end
		if a.saves ~= b.saves then return a.saves > b.saves end
		return a.id < b.id
	end)
	local scrolls = {}
	for _, m in ipairs(missing) do
		local r = m.recipe
		local scroll = r.scroll and ns.Price(r.scroll)
		local atAH = scroll and not r.favor and not (r.price and r.price <= scroll) -- cheapest first
		local source = r.favor and r.favor .. " Favor" or atAH and "AH " .. ns.Money(scroll) or r.price and (r.scroll and "Vendor " or "Trainer ") .. ns.Money(r.price)
			or r.reals and "Reals" or "not on AH"
		if atAH then scrolls[#scrolls + 1] = { id = r.scroll } end
		local find = r.scroll and not r.favor and ns.Place() == "Auction House" and function() searchAll({ { id = r.scroll } }) end or nil
		if find then ns.Name(r.scroll) end -- loads the name, the search goes by it
		local skillShort = (skills[r.prof] or 0) < r.skill
		itemLine(m.id, ns.Name(m.id), skillShort and "|cffffc46b" .. r.prof .. " " .. r.skill .. "|r" or m.uses[1].dps > 0 and ("%+.1f DPS"):format(m.uses[1].dps) or "", source, find,
			worth(m.id, m.uses) .. (m.saves > 0 and "\nSaves " .. ns.Money(m.saves) .. " per raid on the current list" or "")
			.. (r.vendor and "\nSold by " .. r.vendor .. (r.reals and " for Tarnished Undermine Reals" or r.favor and "" or " for " .. ns.Money(r.price)) or "")
			.. (find and "\nClick to search the recipe" or ""))
	end
	if #missing == 0 then heading("You know every recipe on the list.") end
	footer("", ns.Place() == "Auction House" and #scrolls > 0 and "Search recipes" or nil, function() searchAll(scrolls) end)
end

function pages.Sim(plan)
	local sim = plan and plan.sim
	if plan and plan.char.spec == "RESTORATION" then
		note("No sim for healing: WoWSims Forever does not score it. The list follows guides instead.")
		return footer("")
	end
	if not sim then
		note("No values for " .. (plan and plan.target or "this character") .. " yet. With the Consumates Companion running on your PC, /reload once. The values follow about a minute later.")
		note("Until then flasks are picked with WoWSims values for preset gear.")
		return footer("WoWSims Forever, wowsims.com")
	end
	local b = line()
	b.left:SetPoint("RIGHT", -8, 0)
	b.left:SetText(("Nothing %d, %s %d, %s %d DPS"):format(sim.base, BUDGET[1][2]:lower(), sim.Normal, BUDGET[2][2]:lower(), sim.Cheap))
	if plan.char.level < 60 then
		local s = line()
		s.left:SetPoint("RIGHT", -8, 0)
		s.left:SetText("You are level " .. plan.char.level .. ". WoWSims counts everyone as 60.")
	end
	if sim.stale then
		local s = line()
		s.left:SetPoint("RIGHT", -8, 0)
		s.left:SetText("Gear or talents changed since. /reload updates this.")
		s.left:SetTextColor(unpack(AMBER))
	end
	heading("Best value first", nil, "DPS")
	local rows = {}
	for _, r in ipairs(plan.rows) do
		local dps, p = sim.dps[r.id], ns.Price(r.id)
		if dps and dps > 0.5 then rows[#rows + 1] = { id = r.id, dps = dps, value = p and dps / (p * r.need / 10000) } end
	end
	table.sort(rows, function(a, c) return (a.value or 0) > (c.value or 0) end)
	for _, r in ipairs(rows) do itemLine(r.id, ns.Name(r.id), r.value and ("%.1f per gold"):format(r.value) or "no price", ("+%.1f"):format(r.dps)) end
	heading("Flasks in " .. plan.raid.name, nil, "DPS")
	for _, flask in ipairs(ns.Flasks) do
		local dps = sim.dps[flask[1]]
		if dps then
			if flask.natural and not plan.raid.natural then dps = 0 end
			itemLine(flask[1], ns.Name(flask[1]), ns.Price(flask[1]) and ns.Money(ns.Price(flask[1])) or "no price", ("+%.1f"):format(dps))
		end
	end
	footer("WoWSims Forever " .. sim.version .. ", wowsims.com")
end

function pages.Options()
	local db = ns.DB()
	heading("Settings")
	for i, s in ipairs(SETTINGS) do
		local key, b = s[1], line(40)
		b.left:SetPoint("RIGHT", -56, 0)
		b.left:SetWordWrap(true)
		b.left:SetText(s[2] .. "\n|cff8f8d8a" .. s[3] .. "|r")
		local on
		if key == "minimap" then on = not db.minimap.hide else on = db.set[key] end
		switch(b)(on)
		b.hover = true
		b.run = function()
			if key == "minimap" then
				db.minimap.hide = on or nil
				LibStub("LibDBIcon-1.0")[on and "Hide" or "Show"](LibStub("LibDBIcon-1.0"), ADDON)
			elseif key == "reminder" then ns.ApplyReminder(not on)
			else db.set[key] = not on end
			ns.Changed()
			refresh()
		end
	end
	local b = line(40)
	b.left:SetPoint("RIGHT", -56, 0)
	b.left:SetWordWrap(true)
	b.left:SetText("Move the city reminder\n|cff8f8d8aShows it now, so you can drag it|r")
	b.right:SetText(placing and "Done" or "Show")
	b.right:SetTextColor(accent())
	b.hover = true
	b.run = function()
		placing = not placing
		ns.Changed()
	end
	footer("Version " .. (C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?"))
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------
local function button(parent, run)
	local b = CreateFrame("Button", nil, parent)
	b.label = text(b)
	b.label:SetPoint("CENTER")
	b:SetScript("OnClick", function(self) (self.run or run)() end)
	return b
end

local function nameOf(list, value)
	for _, o in ipairs(list) do if o[1] == value then return o[2] end end
	return value
end

-- A labelled field that opens EllesmereUI's menu. items() gives the menu's entries.
local function dropdown(label, x, row, width, items)
	local b = CreateFrame("Button", nil, win.bar)
	b:SetSize(width, 22)
	b:SetPoint("TOPLEFT", x, -4 - row * 25)
	fillBg(b, 0.103, 0.095, 0.088, 0.9)
	EUI.MakeBorder(b, 1, 1, 1, 0.2)
	b.wash = fillBg(b, 1, 1, 1, 0.06)
	b.wash:SetDrawLayer("BACKGROUND", 1)
	b.wash:Hide()
	b.name = text(b, 11, DIM)
	b.name:SetPoint("LEFT", 7, 0)
	b.name:SetText(label)
	b.arrow = b:CreateTexture(nil, "ARTWORK")
	b.arrow:SetSize(10, 10)
	b.arrow:SetPoint("RIGHT", -6, 0)
	b.arrow:SetTexture(ARROW)
	b.label = text(b, 12, nil, "RIGHT")
	b.label:SetPoint("RIGHT", b.arrow, "LEFT", -5, 0)
	b.label:SetPoint("LEFT", b.name, "RIGHT", 6, 0)
	b:SetScript("OnEnter", function() b.wash:Show() end)
	b:SetScript("OnLeave", function() b.wash:Hide() end)
	b:SetScript("OnClick", function() EUI.ShowContextMenu(b, items(), { below = true, minWidth = width }) end)
	return b
end

-- entries for a list of choices; current() and pick(value)
local function choices(list, current, pick)
	return function()
		local items = {}
		for i, o in ipairs(type(list) == "function" and list() or list) do
			items[i] = { text = o[2], desc = o[3], noLoc = true, isActive = o[1] == current(), onClick = function()
				pick(o[1])
				ns.Changed()
				refresh()
			end }
		end
		return items
	end
end

local function who(name)
	local c = ns.DB().chars[name]
	return c and c.tree and name .. ", " .. c.tree or name
end

local function never() return true end
local function buyers()
	local items = {}
	for _, name in ipairs(ns.Raiders()) do
		items[#items + 1] = { text = who(name), noLoc = true, isActive = not mate and name == ns.Target(), onClick = function()
			mate = nil
			ns.ChooseTarget(name)
			refresh()
		end }
	end
	local names = {}
	for name in pairs(ns.DB().mates) do names[#names + 1] = name end
	table.sort(names)
	if #items > 0 then items[1 + #items] = "---" end
	for _, name in ipairs(names) do
		local m = ns.DB().mates[name]
		items[#items + 1] = { text = name, noLoc = true, isActive = name == mate, isDisabled = not m.need and never or nil,
			desc = not m.need and "Needs a newer " .. ADDON or #m.need == 0 and "Nothing missing" or ("Missing %d items, as of %s"):format(#m.need, date("%d.%m. %H:%M", m.seen)),
			onClick = function()
				mate, tab = name, "Shopping"
				refresh()
			end }
	end
	if #names == 0 then
		items[#items + 1] = { text = "No mates yet", desc = "They show up once you were both online with " .. ADDON, noLoc = true, isDisabled = never }
	end
	return items
end

-- Beside the profession window the list has a place of its own; at the auction house AuctionDock.lua holds it
local SPOTS = { craft = "craftPoint" }
local spot, opener -- where the list is now, and which of the two opened it
local function moveToSpot()
	local db = ns.DB()
	local p = spot and db[SPOTS[spot]] or db.point
	win:ClearAllPoints()
	if p then win:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else win:SetPoint("RIGHT", -60, 60) end
end

local function createWindow()
	win = CreateFrame("Frame", "ConsumatesWindow", UIParent)
	win:SetSize(W, 200)
	moveToSpot()
	win:SetFrameStrata("HIGH")
	toFront(win)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", function(self) if not ZmashAuctionDock:Drag(self) then self:StartMoving() end end)
	-- Held at its top left corner: however long a page is, title and tabs stay under the mouse
	function win:Pin()
		local left, top = self:GetLeft(), self:GetTop()
		if not left then return end
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		ns.DB()[spot and SPOTS[spot] or "point"] = { "TOPLEFT", "BOTTOMLEFT", left, top }
	end
	win:SetScript("OnDragStop", function(self)
		if not ZmashAuctionDock:Drop(self) then
			self:StopMovingOrSizing()
			self:Pin()
		end
		refresh()
	end)
	panel(win)
	tinsert(UISpecialFrames, "ConsumatesWindow") -- Escape closes it

	win.title = text(win, 14)
	win.title:SetPoint("TOP", 0, -8)
	win.title:SetText(ADDON)
	local close = CreateFrame("Button", nil, win)
	close:SetSize(14, 14)
	close:SetPoint("TOPRIGHT", -9, -8)
	close:SetNormalTexture(CLOSE)
	close:SetScript("OnClick", function() win:Hide() end)
	local gear = CreateFrame("Button", nil, win)
	gear:SetSize(15, 15)
	gear:SetPoint("TOPLEFT", 9, -8)
	gear:SetNormalTexture(EUI.COGS_ICON)
	local before
	gear:SetScript("OnClick", function()
		if tab == "Options" then tab = before or "Shopping" else before, tab = tab, "Options" end
		refresh()
	end)
	gear:SetScript("OnEnter", function(self) self:SetAlpha(1); tooltip(self, tab == "Options" and "Back to the list" or "Settings") end)
	gear:SetScript("OnLeave", function(self) self:SetAlpha(tab == "Options" and 1 or 0.7); GameTooltip:Hide() end)
	gear:SetHitRectInsets(-8, -8, -8, -8)
	win.gear = gear
	close:SetAlpha(0.7)
	close:SetHitRectInsets(-8, -8, -8, -8)
	close:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
	close:SetScript("OnLeave", function(self) self:SetAlpha(0.7) end)

	win.tabs = {}
	for i, name in ipairs(TABS) do
		local b = button(win, function()
			tab = name
			refresh()
			if placing then ns.Changed() end
		end)
		b:SetSize((W - 8) / #TABS, 22)
		b:SetPoint("TOPLEFT", 4 + (i - 1) * (W - 8) / #TABS, -30)
		b.bg = fillBg(b, 1, 1, 1, 0.05)
		b.under = b:CreateTexture(nil, "ARTWORK")
		b.under:SetPoint("BOTTOMLEFT")
		b.under:SetPoint("BOTTOMRIGHT")
		b.under:SetHeight(2)
		b.label:SetText(name)
		b:SetScript("OnEnter", function() b.label:SetTextColor(1, 1, 1) end)
		b:SetScript("OnLeave", function() if tab ~= name then b.label:SetTextColor(unpack(DIM)) end end)
		win.tabs[name] = b
	end

	win.bar = CreateFrame("Frame", nil, win)
	win.bar:SetSize(W, 80)
	win.bar:SetPoint("TOPLEFT", 0, -52)
	local function target() return ns.Char(ns.Target()) end
	local half, right = (W - 20) / 2, (W - 20) / 2 + 12
	win.buyer = dropdown("Shopping for", 8, 0, W - 16, buyers)
	win.raid = dropdown("Raid", 8, 1, half, choices(RAIDS, function() return ns.Raid().key end, function(v) ns.DB().raid = v end))
	win.hours = dropdown("Raid time", right, 1, half, choices(HOURS, function() return target().hours end, function(v) target().hours = v end))
	win.profile = dropdown("Budget", 8, 2, half, choices(BUDGET, function() return target().profile end, function(v) target().profile = v end))
	win.focus = dropdown("Goal", right, 2, half, choices(function() return target().spec == "RESTORATION" and GOAL_HEALER or GOAL end,
		function() return target().focus[ns.Raid().key] or "Damage" end, function(v) target().focus[ns.Raid().key] = v end))

	win.scroll = CreateFrame("ScrollFrame", nil, win)
	win.body = CreateFrame("Frame", nil, win.scroll)
	win.body:SetSize(W, 1)
	win.scroll:SetScrollChild(win.body)
	win.thumb, win.scrollTo = EUI.AttachSmoothScrollbar(win.scroll, { child = win.body, width = 3 })
	win.slots = {}
	for i = 1, 24 do
		local b = CreateFrame("Button", nil, win.body)
		b:SetSize(SLOT - 4, SLOT - 4)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.bar = b:CreateTexture(nil, "OVERLAY")
		b.bar:SetPoint("BOTTOMLEFT")
		b.bar:SetPoint("BOTTOMRIGHT")
		b.bar:SetHeight(3)
		b.bar:SetColorTexture(0.64, 0.09, 0.11)
		b.fill = b:CreateTexture(nil, "OVERLAY", nil, 1)
		b.fill:SetPoint("BOTTOMLEFT")
		b.fill:SetHeight(3)
		b.fill:SetColorTexture(0.18, 0.68, 0.36)
		b.count = EUI.MakeFont(b, 11, "OUTLINE", 1, 1, 1)
		b.count:SetPoint("BOTTOMRIGHT", -2, 4)
		b:SetScript("OnClick", function(self)
			local c, off = win.shown.char, nil
			if self.row.on ~= self.row.off then off = self.row.on end -- back to what the add-on would do: nothing to remember
			c.off[c.profile][self.row.key] = off
			if ns.Camp[self.row.id] then for _, off in pairs(c.off) do off[self.row.key] = self.row.on end end -- whatever the budget
			ns.Changed()
			refresh()
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetItemByID(self.item)
			if self.dps then GameTooltip:AddLine(("+%.1f DPS with your gear"):format(self.dps), 0.37, 0.83, 0.54) end
			if self.row.weak then GameTooltip:AddLine(("Not worth %.1f gold a raid"):format(self.row.weak), 1, 0.77, 0.42) end
			GameTooltip:AddLine(self.row.on and "Click to leave it out" or "Click to add it", accent())
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		win.slots[i] = b
	end

	win.foot = CreateFrame("Frame", nil, win)
	win.foot:SetSize(W, FOOT)
	win.foot:SetPoint("BOTTOM")
	win.foot.label = text(win.foot)
	win.foot.label:SetPoint("LEFT", 8, 0)
	win.foot.main = button(win.foot)
	win.foot.main:SetHeight(22)
	win.foot.main:SetPoint("RIGHT", -8, 0)
	win.foot.main.bg = fillBg(win.foot.main, accent())
	win.foot.main.label:SetTextColor(0.09, 0.06, 0.04)
	win.foot.main.label:SetShadowOffset(0, 0)
	win.foot.main:SetScript("OnEnter", function(self) self.bg:SetAlpha(0.85) end)
	win.foot.main:SetScript("OnLeave", function(self) self.bg:SetAlpha(1) end)
	win.foot.second = button(win.foot)
	win.foot.second:SetHeight(22)
	win.foot.second:SetPoint("RIGHT", win.foot.main, "LEFT", -8, 0)
	fillBg(win.foot.second, 0.089, 0.080, 0.072, 0.6)
	EUI.MakeBorder(win.foot.second, 1, 1, 1, 0.3)
	win:Pin()
	win:Hide()
	win:SetScript("OnHide", ns.Changed)
end

local drawn -- the page shown last
function refresh()
	if not win or not win:IsShown() then return end
	local plan = tab == "Shopping" and mate and ns.MatePlan(mate) or ns.Plan()
	local forMate = plan and plan.mate
	used, y = 0, 0
	for _, b in ipairs(win.slots) do b:Hide() end
	for name, b in pairs(win.tabs) do
		local on = name == tab
		b.bg:SetShown(on)
		b.under:SetShown(on)
		b.under:SetColorTexture(accent())
		b.label:SetTextColor(unpack(on and { 1, 1, 1 } or DIM))
	end
	local withBar = tab ~= "Options" and (plan ~= nil or next(ns.DB().mates) ~= nil)
	local top = not withBar and 56 or (forMate or not plan) and 84 or 134
	win.bar:SetShown(withBar)
	win.bar:SetHeight(top - 54)
	for _, b in ipairs({ win.raid, win.hours, win.profile, win.focus }) do b:SetShown(plan ~= nil and not forMate) end
	win.gear:SetAlpha(tab == "Options" and 1 or 0.7)
	if plan then
		win.buyer.label:SetText(who(plan.target))
		win.raid.label:SetText(plan.raid.name)
		win.profile.label:SetText(nameOf(BUDGET, plan.char.profile))
		win.focus.label:SetText(nameOf(plan.char.spec == "RESTORATION" and GOAL_HEALER or GOAL, plan.focus))
		win.focus.label:SetTextColor(unpack(plan.focus == "Safe" and GREEN or { 1, 1, 1 }))
		win.hours.label:SetText(nameOf(HOURS, plan.char.hours))
	else
		win.buyer.label:SetText("Choose")
	end
	if plan or tab == "Options" or tab == "Orders" then
		pages[tab](plan)
	else
		note("Log in once with the character that raids (Enhancement, Restoration or Rogue, level 50+). After that its list shows up here.")
		footer("")
	end
	for i = used + 1, #lines do lines[i]:Hide() end
	win.body:SetHeight(math.max(1, y))
	-- no longer than the screen has room below the top edge, the rest scrolls
	local foot = win.foot:IsShown() and FOOT or 8
	local room = math.max(LEAST, (win:GetTop() or 9999) - top - foot - 8)
	local shown = math.min(y, room)
	win.scroll:ClearAllPoints()
	win.scroll:SetPoint("TOPLEFT", 0, -top)
	win.scroll:SetSize(W, math.max(1, shown))
	win:SetHeight(top + shown + foot)
	local page = tab .. (forMate and mate or "")
	win.scrollTo(page == drawn and win.scroll:GetVerticalScroll() or 0)
	drawn = page
end

function ns.Toggle(page)
	if not win then createWindow() end
	if win:IsShown() and not page then return win:Hide() end
	tab = page or "Shopping"
	win:Show()
	win:Raise() -- already open, but maybe behind another window
	if not ZmashAuctionDock:Take("buy") then moveToSpot() end
	refresh()
end

-- An icon on the auction house and on the profession window opens the list, or the list opens by itself
local beside, isOpen = {}, {}
local function leave(kind)
	if not isOpen[kind] then return end
	isOpen[kind] = nil
	if spot == kind then spot = nil end
	if win and win:IsShown() then
		if opener == kind then win:Hide() else moveToSpot() end
	end
	if opener == kind then opener = nil end
end

local function enter(kind, frame)
	local b = beside[kind]
	if not b then
		b = CreateFrame("Button", "ConsumatesButton_" .. kind, frame)
		b:SetSize(28, 28)
		b:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 4)
		b:SetNormalTexture(ICON)
		EUI.MakeBorder(b, 1, 1, 1, 0.3)
		b:SetScript("OnClick", function()
			ns.Toggle()
			opener = win:IsShown() and kind or nil
		end)
		b:SetScript("OnEnter", function(self) tooltip(self, ADDON .. ": shopping list") end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		beside[kind] = b
		frame:HookScript("OnHide", function() leave(kind) end)
	end
	b:Show()
	if isOpen[kind] then return end -- closed by hand it stays closed
	isOpen[kind], spot = true, kind
	if win and not (win:IsShown() and ZmashAuctionDock:Take("buy")) then moveToSpot() end
	if ns.DB().set[kind] and not (win and win:IsShown()) then
		if kind == "house" then return ZmashAuctionDock:Offer("buy") end
		ns.Toggle()
		opener = kind
	end
end
ZmashAuctionDock:Add({ key = "buy", order = 2, label = "Buy", frame = function() return win end, db = ns.DB, open = function()
	ns.Toggle("Shopping")
	opener = "house"
end })

ns.On("AUCTION_HOUSE_SHOW", function()
	C_Timer.After(0, function() -- the game may load its window after this event
		if AuctionHouseFrame and AuctionHouseFrame:IsShown() then enter("house", AuctionHouseFrame) end
	end)
end)

-- Only professions the add-on has recipes for. One window shows them all, so it can change while it is open.
local OUR_SKILLS = { [171] = true, [185] = true } -- Alchemy, Cooking
local function checkCraft()
	C_Timer.After(0, function()
		local frame = ProfessionsFrame
		if not frame or not frame:IsShown() then return end
		local info = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
		local line = info and info.professionID or 0
		if line == 0 then return end -- not loaded yet, another event follows
		if OUR_SKILLS[line] then return enter("craft", frame) end
		if beside.craft then beside.craft:Hide() end
		leave("craft")
	end)
end
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_LIST_UPDATE" }) do ns.On(event, checkCraft) end

-- Text to copy by hand
function ns.ShowCopy(content)
	if not copy then
		copy = CreateFrame("Frame", "ConsumatesCopy", UIParent)
		copy:SetSize(340, 220)
		copy:SetPoint("CENTER")
		copy:SetFrameStrata("DIALOG")
		panel(copy)
		local title = text(copy, 13)
		title:SetPoint("TOP", 0, -8)
		title:SetText("Ctrl+C to copy, Escape to close")
		copy.box = CreateFrame("EditBox", nil, copy)
		copy.box:SetMultiLine(true)
		copy.box:SetAutoFocus(true)
		copy.box:SetFontObject(ChatFontNormal)
		copy.box:SetPoint("TOPLEFT", 12, -34)
		copy.box:SetWidth(316)
		copy.box:SetScript("OnEscapePressed", function() copy:Hide() end)
	end
	copy.box:SetText(content)
	copy:Show()
	copy.box:SetFocus()
	copy.box:HighlightText()
end

-------------------------------------------------------------------------------
-- City strip: what is missing, once per visit
-------------------------------------------------------------------------------
local STRIP_ICONS = 14
local inCity = false
local function placeStrip()
	local at = ns.DB().stripPoint
	strip:ClearAllPoints()
	if at then strip:SetPoint("TOP", UIParent, "BOTTOMLEFT", at[1], at[2]) else strip:SetPoint("TOP", 0, -140) end
end
-- held at the middle of its top edge: its width changes with the list
local function keepStrip()
	local x, top = strip:GetCenter(), strip:GetTop()
	ns.DB().stripPoint = { x, top }
	placeStrip()
end
local function buildStrip()
	if strip then return strip end
	strip = CreateFrame("Button", "ConsumatesStrip", UIParent)
	strip:SetHeight(38)
	placeStrip()
	strip:SetFrameStrata("HIGH")
	strip:SetMovable(true)
	strip:SetClampedToScreen(true)
	strip:RegisterForDrag("LeftButton")
	strip:SetScript("OnDragStart", strip.StartMoving)
	strip:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		keepStrip()
	end)
	panel(strip)
	strip.icons = {}
	for i = 1, STRIP_ICONS do
		local b = CreateFrame("Button", nil, strip) -- takes the mouse for its tooltip, clicks and drags are the strip's
		b:SetSize(34, 34)
		b:SetPoint("LEFT", 2 + (i - 1) * 36, 0)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.count = EUI.MakeFont(b, 11, "OUTLINE", 1, 1, 1)
		b.count:SetPoint("BOTTOMRIGHT", -1, 2)
		b:RegisterForDrag("LeftButton")
		for _, script in ipairs({ "OnClick", "OnDragStart", "OnDragStop" }) do
			b:SetScript(script, function() strip:GetScript(script)(strip) end)
		end
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetItemByID(self.row.id)
			GameTooltip:AddLine(("%d missing"):format(self.row.n), accent())
			for _, from in ipairs(self.row.from) do GameTooltip:AddLine(from, 1, 1, 1) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		strip.icons[i] = b
	end
	strip.label = text(strip, 12)
	local function placed()
		if not placing then return false end
		placing = false
		ns.Changed()
		return true
	end
	strip:SetScript("OnClick", function()
		if placed() then return end
		dismissed = true
		strip:Hide()
		mate = nil -- the strip shows the own list
		if not (win and win:IsShown()) then ns.Toggle() end
	end)
	local x = CreateFrame("Button", nil, strip)
	x:SetSize(12, 12)
	x:SetPoint("RIGHT", -8, 0)
	x:SetNormalTexture(CLOSE)
	x:SetScript("OnClick", function()
		if placed() then return end
		dismissed = true
		strip:Hide()
	end)
	return strip
end
-- EllesmereUI's Unlock Mode moves it like its own bars
local function addMover()
	if not (EUI.RegisterUnlockElements and EUI.MakeUnlockElement) then return end
	EUI:RegisterUnlockElements({ EUI.MakeUnlockElement({
		key = "Consumates_Strip", label = "City Reminder", group = ADDON, order = 920, noResize = true, noSpecLayout = true, noInitHook = true,
		isHidden = function() return not ns.DB().set.city end,
		getFrame = buildStrip,
		getSize = function() return buildStrip():GetSize() end,
		savePos = function(_, point, relPoint, x, y)
			if not point then return end
			buildStrip():ClearAllPoints()
			strip:SetPoint(point, UIParent, relPoint, x, y)
			keepStrip()
		end,
		loadPos = function()
			local at = ns.DB().stripPoint
			return at and { point = "TOP", relPoint = "BOTTOMLEFT", x = at[1], y = at[2] }
		end,
		clearPos = function()
			ns.DB().stripPoint = nil
			if strip then placeStrip() end
		end,
		applyPos = function() buildStrip() placeStrip() end,
	}) }, ADDON)
	local function sample(show)
		unlocking = show
		ns.Changed()
	end
	if EUI.RegisterUnlockModeListener then EUI:RegisterUnlockModeListener(ADDON, sample, sample) end
end
local function updateStrip(plan)
	local city = ns.InCity()
	if not city then dismissed = false end
	inCity = city
	local rows, known = {}, {} -- one entry per item, even if part of it is in the bank and the rest has to be bought
	for _, g in ipairs(plan and plan.groups or {}) do
		for _, r in ipairs(g.rows) do
			if not r.mat then
				local row = known[r.id]
				if not row then
					row = { id = r.id, n = 0, from = {} }
					known[r.id], rows[#rows + 1] = row, row
				end
				row.n = row.n + r.n
				row.from[#row.from + 1] = r.n .. " " .. groupTitle(g)
			end
		end
	end
	-- what every raid needs comes first, by name: among a dozen potions it would be overlooked
	local reagents, urgent = plan and ns.Reagents[plan.char.spec] or {}, ""
	for i = 1, #rows do
		if reagents[rows[i].id] then
			table.insert(rows, 1, table.remove(rows, i))
			urgent = urgent .. ("|cffffc46b%d %s missing|r, "):format(rows[1].n, ns.Name(rows[1].id))
		end
	end
	placing = placing and win:IsShown() and tab == "Options"
	-- at the auction house the list has its tab: the strip would only say the same again
	local docked = isOpen.house and (ns.DB().set.house or ZmashAuctionDock.current)
	local show = placing or unlocking and ns.DB().set.city or not docked and inCity and ns.DB().set.city and not dismissed and #rows > 0 and not (win and win:IsShown()) and not InCombatLockdown()
	if not show then
		if strip then strip:Hide() end
		return
	end
	buildStrip()
	local n = math.min(#rows, STRIP_ICONS)
	for i, b in ipairs(strip.icons) do
		b:SetShown(i <= n)
		if i <= n then
			b.row = rows[i]
			b.icon:SetTexture(C_Item.GetItemIconByID(rows[i].id))
			b.count:SetText(rows[i].n)
		end
	end
	strip.label:ClearAllPoints()
	strip.label:SetPoint("LEFT", 2 + n * 36 + 8, 0)
	strip.label:SetText((placing or unlocking) and (placing and "Drag me, then click" or "City reminder")
		or urgent .. (#rows > n and "+" .. #rows - n .. " more, " or "") .. (plan.stats.cost > 0 and ns.Money(plan.stats.cost) .. " to go" or "ready to collect"))
	strip:SetWidth(n * 36 + strip.label:GetStringWidth() + 46)
	strip:Show()
end

-------------------------------------------------------------------------------
-- Recipe bar: at a vendor, the recipes this character still misses. Each has its own button, nothing is bought by itself.
-------------------------------------------------------------------------------
local VROW = 52
local ASKED = 3 -- seconds a pressed button rests, so a double click does not buy twice
local bar, closed, asked = nil, false, {}

local function findAtVendor(scroll)
	for i = 1, GetMerchantNumItems() do if GetMerchantItemID(i) == scroll then return i end end
end

-- The vendor's own price: gold and up to three currencies or items, each with what this character has of it (nil: unknown)
local function vendorCosts(index, info)
	local costs = {}
	if (info.price or 0) > 0 then costs[1] = { key = "gold", n = info.price, have = GetMoney(), show = ns.Money } end
	for i = 1, GetMerchantItemCostInfo(index) or 0 do
		local texture, value, link, currency = GetMerchantItemCostItem(index, i)
		if value and value > 0 then
			local have
			if currency then
				local c = link and C_CurrencyInfo.GetCurrencyInfoFromLink(link)
				have = c and c.quantity
			elseif link then have = C_Item.GetItemCount(link) end
			costs[#costs + 1] = { key = currency or link or i, n = value, have = have,
				show = function(n) return n .. (texture and " |T" .. texture .. ":14|t" or "") end }
		end
	end
	return costs
end

local function shortOf(costs)
	for _, c in ipairs(costs) do if c.have and c.have < c.n then return c.show(c.n - c.have) .. " short" end end
end

-- One line per currency: what is there, and how far it gets down the list
local function budget(rows)
	local purses, order = {}, {}
	for _, row in ipairs(rows) do
		for _, c in ipairs(not row.blocked and row.costs or {}) do
			local p = purses[c.key]
			if c.have and not p then
				p = { have = c.have, show = c.show, sum = 0, fits = 0, left = c.have, n = 0 }
				purses[c.key], order[#order + 1] = p, p
			end
			if p then
				p.n, p.sum = p.n + 1, p.sum + c.n
				if c.n <= p.left then p.fits, p.left = p.fits + 1, p.left - c.n end
			end
		end
	end
	local out = {}
	for _, p in ipairs(order) do
		out[#out + 1] = "You have " .. p.show(p.have) .. ", " .. (p.sum <= p.have and (p.n > 1 and "enough for all " .. p.n or "enough")
			or (p.n > 1 and "enough for " .. p.fits .. " of " .. p.n .. ", " or "") .. p.show(p.sum - p.have) .. " short")
	end
	return out
end

local function vendorRecipes()
	local c, rows = ns.Char(), {}
	for i = 1, GetMerchantNumItems() do
		local item = GetMerchantItemID(i)
		for id, r in pairs(ns.Recipes) do
			local rank = item and r.scroll == item and not c.recipes[id] and C_Item.GetItemCount(item, true) == 0 and c.skills and c.skills[r.prof]
			local info = rank and C_MerchantFrame.GetItemInfo(i)
			if info then
				local costs, price = vendorCosts(i, info), {}
				for _, c in ipairs(costs) do price[#price + 1] = c.show(c.n) end
				local blocked = rank < r.skill and r.prof .. " " .. r.skill or info.numAvailable == 0 and "Sold out"
					or info.isPurchasable == false and "Locked" or nil
				rows[#rows + 1] = { id = id, scroll = item, price = table.concat(price, " "), costs = costs, uses = ns.RecipeUse(id),
					blocked = blocked, why = blocked or shortOf(costs) }
			end
		end
	end
	table.sort(rows, function(a, b)
		local x, z = a.uses[1], b.uses[1]
		if x.rank ~= z.rank then return x.rank < z.rank end
		if (a.why == nil) ~= (b.why == nil) then return a.why == nil end
		if x.dps ~= z.dps then return x.dps > z.dps end
		return a.id < b.id
	end)
	return rows
end

local function buyRecipe(row)
	local index = findAtVendor(row.scroll) -- looked up again: the vendor's filter may have moved it
	if not index or asked[row.scroll] then return end
	asked[row.scroll] = true
	C_Timer.After(ASKED, function()
		asked[row.scroll] = nil
		ns.Changed()
	end)
	BuyMerchantItem(index)
	ns.Changed()
end

local function updateVendor()
	local open = ns.Place() == "Vendor"
	if not open then closed = false end
	local rows = open and not closed and vendorRecipes() or {}
	if #rows == 0 then
		if bar then bar:Hide() end
		return
	end
	if not bar then
		bar = CreateFrame("Frame", "ConsumatesVendor", UIParent)
		bar:SetWidth(W)
		local at = ns.DB().vendorPoint
		if at then bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1], at[2]) else bar:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 8, 0) end
		bar:SetFrameStrata("HIGH")
		toFront(bar)
		bar:SetClampedToScreen(true)
		bar:EnableMouse(true)
		bar:SetMovable(true)
		bar:RegisterForDrag("LeftButton")
		bar:SetScript("OnDragStart", bar.StartMoving)
		bar:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			local left, top = self:GetLeft(), self:GetTop()
			self:ClearAllPoints()
			self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
			ns.DB().vendorPoint = { left, top }
		end)
		panel(bar)
		local title = text(bar, 13)
		title:SetPoint("TOPLEFT", 8, -8)
		title:SetText("Recipes you are missing")
		local x = CreateFrame("Button", nil, bar)
		x:SetSize(12, 12)
		x:SetPoint("TOPRIGHT", -8, -9)
		x:SetHitRectInsets(-8, -8, -8, -8)
		x:SetNormalTexture(CLOSE)
		x:SetScript("OnClick", function() closed = true; bar:Hide() end)
		bar.rows, bar.budget = {}, text(bar, 11)
		bar.budget:SetPoint("BOTTOMLEFT", 8, 8)
	end
	for i, row in ipairs(rows) do
		local b = bar.rows[i]
		if not b then
			b = CreateFrame("Frame", nil, bar)
			b:SetSize(W, VROW)
			b:SetPoint("TOPLEFT", 0, -30 - (i - 1) * VROW)
			b:EnableMouse(true)
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetSize(26, 26)
			b.icon:SetPoint("LEFT", 8, 0)
			b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.name, b.use, b.note = text(b), text(b, 11), text(b, 11, DIM)
			b.name:SetPoint("TOPLEFT", 42, -4)
			b.use:SetPoint("TOPLEFT", 42, -19)
			b.note:SetPoint("TOPLEFT", 42, -33)
			b.price = text(b, 12, nil, "RIGHT")
			b.price:SetPoint("RIGHT", -70, 0)
			b.buy = button(b)
			b.buy:SetSize(54, 22)
			b.buy:SetPoint("RIGHT", -8, 0)
			b.buy.bg = fillBg(b.buy, accent())
			b.buy.label:SetText("Buy")
			b.buy.label:SetTextColor(0.09, 0.06, 0.04)
			b.buy.label:SetShadowOffset(0, 0)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_LEFT")
				GameTooltip:SetItemByID(self.row.scroll)
				GameTooltip:AddLine(worth(self.row.id, self.row.uses), accent())
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			bar.rows[i] = b
		end
		b.row = row
		b.icon:SetTexture(C_Item.GetItemIconByID(row.id))
		b.name:SetText(ns.Name(row.id))
		b.use:SetText(row.uses[1].text)
		b.use:SetTextColor(unpack(row.uses[1].rank <= 2 and GREEN or DIM))
		local prices, cheaper = craftOrBuy(row.id)
		b.note:SetText(row.why or prices)
		b.note:SetTextColor(unpack(row.why and AMBER or cheaper and GREEN or DIM))
		b.price:SetText(row.price)
		local can = not row.why and not asked[row.scroll]
		b.buy:SetEnabled(can)
		b.buy:SetAlpha(can and 1 or 0.35)
		b.buy.run = function() buyRecipe(row) end
		b:Show()
	end
	for i = #rows + 1, #bar.rows do bar.rows[i]:Hide() end
	local purse = budget(rows)
	bar.budget:SetText(table.concat(purse, "\n"))
	bar:SetHeight(34 + #rows * VROW + (#purse > 0 and 10 + #purse * 14 or 0))
	bar:Show()
end

-------------------------------------------------------------------------------
-- Start
-------------------------------------------------------------------------------
function ns.Start()
	ns.CleanOrders()
	-- Baganator gives each item set a group of its own in the bags
	if Baganator and Baganator.API and Baganator.API.RegisterItemSetSource then
		local name = "Raid Consumables"
		pcall(Baganator.API.RegisterItemSetSource, ADDON, "consumates", function(_, _, link)
			local id = link and C_Item.GetItemInfoInstant(link)
			return id and ns.ForRaid(id) and { { name = name, iconTexture = ICON } } or nil
		end, function() return ns.IsRaider(ns.Char()) and { name } or {} end)
	end
	launcher = LibStub("LibDataBroker-1.1"):NewDataObject(ADDON, { type = "data source", text = ADDON, icon = ICON,
		OnClick = function(_, mouse) if mouse == "RightButton" then ns.Toggle("Options") else ns.Toggle() end end,
		OnTooltipShow = function(tip)
			local plan = ns.Plan()
			tip:AddLine(ADDON)
			if plan then
				tip:AddLine(("%s, %s: %d/%d stocked"):format(plan.target, plan.raid.name, plan.stats.stocked, plan.stats.total), 1, 1, 1)
				if plan.stats.cost > 0 then tip:AddLine(ns.Money(plan.stats.cost) .. " to go", 1, 1, 1) end
			end
			tip:AddLine("Click: list, right-click: settings", 0.62, 0.6, 0.57)
		end })
	LibStub("LibDBIcon-1.0"):Register(ADDON, launcher, ns.DB().minimap)
	ns.OnChange(function()
		local plan = ns.Plan()
		launcher.text = plan and ("%d/%d stocked"):format(plan.stats.stocked, plan.stats.total) or ADDON
		updateStrip(plan)
		updateVendor()
		refresh()
	end)
	addMover()
	ns.StartSync()
	ns.Changed()
end

SLASH_CONSUMATES1 = "/consumates"
SlashCmdList.CONSUMATES = function() ns.Toggle() end
