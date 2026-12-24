-- Mail: fills the Send Mail form (the player always clicks Send) and reads orders from the inbox.
local ADDON, ns = ...

local MAX = ATTACHMENTS_MAX_SEND or 12
local STEP, TIMEOUT = 0.15, 4
local KEEP_DAYS = 14
local pending -- what the filled mail holds, until it is sent
local busy = false

-------------------------------------------------------------------------------
-- Stock tied up in orders
-------------------------------------------------------------------------------
-- Mats and finished items in my bags that belong to a mate
function ns.Reserved()
	local reserved = {}
	for _, o in pairs(ns.DB().orders) do
		if o.by == ns.Me() and o.state == "got" then
			for id, n in pairs(ns.MatsFor(o.items)) do reserved[id] = (reserved[id] or 0) + n end
		elseif o.by == ns.Me() and o.state == "made" then
			for _, it in ipairs(o.items) do reserved[it.id] = (reserved[it.id] or 0) + it.n end
		end
	end
	return reserved
end

-- Items a mate is crafting for this raider
function ns.SentItems(target)
	local items = {}
	for _, o in pairs(ns.DB().sent) do
		if o.who == target then
			for _, it in ipairs(o.items) do items[it.id] = (items[it.id] or 0) + it.n end
		end
	end
	return items
end

-------------------------------------------------------------------------------
-- Filling the form
-------------------------------------------------------------------------------
local function bagStacks(wanted)
	local stacks, places = {}, { Enum.BagIndex.ReagentBag } -- NUM_BAG_SLOTS leaves the reagent bag out
	for bag = 0, NUM_BAG_SLOTS or 4 do places[#places + 1] = bag end
	for _, bag in ipairs(places) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and wanted[info.itemID] and not info.isLocked and not info.isBound then
				stacks[#stacks + 1] = { bag = bag, slot = slot, id = info.itemID, n = info.stackCount }
			end
		end
	end
	return stacks
end

local function freeSlot()
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local _, family = C_Container.GetContainerNumFreeSlots(bag)
		if (family or 0) == 0 then
			for slot = 1, C_Container.GetContainerNumSlots(bag) do
				if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
			end
		end
	end
end

local function formOpen() return SendMailFrame and SendMailFrame:IsVisible() end

local function waitFor(check, done, failed)
	local waited = 0
	local function poll()
		if check() then return done() end
		waited = waited + STEP
		if waited > TIMEOUT or not formOpen() then return failed() end
		C_Timer.After(STEP, poll)
	end
	poll()
end

local function attachments()
	local n = 0
	for i = 1, MAX do if GetSendMailItem(i) then n = n + 1 end end
	return n
end

local function attach(steps, i, finish)
	local s = steps[i]
	if not s then return finish(true) end
	local function put(bag, slot)
		local before = attachments()
		C_Container.UseContainerItem(bag, slot) -- with the form open this attaches
		waitFor(function() return attachments() > before end, function() attach(steps, i + 1, finish) end,
			function() finish(false, "Could not attach " .. ns.Name(s.id)) end)
	end
	if not s.split then return put(s.bag, s.slot) end
	local bag, slot = freeSlot()
	if not bag then return finish(false, "Splitting a stack needs a free bag slot") end
	C_Container.SplitContainerItem(s.bag, s.slot, s.n)
	C_Container.PickupContainerItem(bag, slot)
	waitFor(function()
		local info = C_Container.GetContainerItemInfo(bag, slot)
		return info and info.itemID == s.id and info.stackCount == s.n and not info.isLocked
	end, function() put(bag, slot) end, function()
		ClearCursor()
		finish(false, "Could not split " .. ns.Name(s.id))
	end)
end

local function bodyBox()
	for _, name in ipairs({ "MailEditBox", "SendMailBodyEditBox" }) do
		local box = _G[name]
		if box and box.SetText then return box end
	end
end

-- mail: { to, text, need = { [id] = n }, sent = function }
local function fill(mail)
	if busy then return end
	if InCombatLockdown() then return ns.Print("Not in combat.") end
	if not formOpen() then return ns.Print("Open the Send Mail tab of a mailbox first, then click again.") end
	if attachments() > 0 then return ns.Print("The mail already holds something. Send or clear it first.") end
	if GetCursorInfo() then return ns.Print("Put down what is on your cursor first.") end
	local steps, why, id = ns.AttachSteps(mail.need, bagStacks(mail.need), MAX)
	if not steps then
		if why == "missing" then return ns.Print("Not enough " .. ns.Name(id) .. " in your bags.") end
		return ns.Print("That needs more than " .. MAX .. " attachments. Stack your bags first.")
	end
	SendMailNameEditBox:SetText(mail.to)
	SendMailSubjectEditBox:SetText(ADDON)
	if mail.text then
		local box = bodyBox()
		if box then box:SetText(mail.text) else ns.ShowCopy(mail.text) end
	end
	busy = true
	attach(steps, 1, function(ok, problem)
		busy = false
		if ok then
			pending = mail
			ns.Print("The mail to " .. mail.to .. " is ready. Check it and click Send.")
		else
			ns.Print(problem .. ". Clear the mail and try again.")
		end
		ns.Changed()
	end)
end

local function freeBagCounts()
	local bags, reserved = {}, ns.Reserved()
	for id in pairs(ns.TrackedItems()) do
		local n = C_Item.GetItemCount(id) - (reserved[id] or 0)
		if n > 0 then bags[id] = n end
	end
	return bags
end

local function newID() return ns.Base36(time()) .. ns.Base36(math.random(36, 1295)) end

-- An order: the mats in my bags that make whole items, and the list of those items
function ns.FillOrder(order, who)
	local items, need = ns.FitOrder(order.items, freeBagCounts())
	if #items == 0 then return ns.Print("Your bags do not hold all materials for a single item yet.") end
	local id = newID()
	fill({ to = order.to, need = need, text = ns.MailText("C", who, items, id, ns.Name), sent = function()
		ns.DB().sent[id] = { to = order.to, who = who, items = items, time = time(), state = "sent" }
	end })
end

-- An order's text, for copying by hand
function ns.OrderText(order, who) return ns.MailText("C", who, order.items, newID(), ns.Name) end

function ns.FillDelivery(id)
	local o = ns.DB().orders[id]
	local need = {}
	for _, it in ipairs(o.items) do need[it.id] = (need[it.id] or 0) + it.n end
	fill({ to = o.who, need = need, text = ns.MailText("D", o.who, o.items, id, ns.Name),
		sent = function() ns.SetOrderState(id, "done") end })
end

-- What this character holds for another one of the account, or for a mate
function ns.FillOwn(to, rows)
	local need = {}
	for _, r in ipairs(rows) do need[r.id] = (need[r.id] or 0) + r.n end
	fill({ to = to, need = need, sent = function()
		local c = ns.DB().chars[to] or ns.DB().mates[to]
		c.mail, c.mailed = c.mail or {}, time()
		for id, n in pairs(need) do c.mail[id] = (c.mail[id] or 0) + n end
	end })
end

local sentTo
hooksecurefunc("SendMail", function(to) sentTo = to end)
ns.On("MAIL_SEND_SUCCESS", function()
	if pending and sentTo and ns.Plain(sentTo):lower() == ns.Plain(pending.to):lower() then pending.sent() end
	pending, sentTo = nil, nil
	ns.Changed()
end)
ns.On("MAIL_FAILED", function() sentTo = nil end)
ns.On("MAIL_CLOSED", function() pending = nil end)

-------------------------------------------------------------------------------
-- Inbox
-------------------------------------------------------------------------------
function ns.SetOrderState(id, state)
	ns.DB().orders[id].state = state
	ns.ShareOrder(id, state)
	ns.Changed()
end

-- Only this add-on's own mails are opened, so no other mail gets marked as read
local function readMail(i)
	local _, _, sender, subject, _, cod, _, held = GetInboxHeaderInfo(i)
	if ns.Secret(subject) or subject ~= ADDON or ns.Secret(sender) then return nil end
	return ns.ParseMail((GetInboxText(i))), sender, cod, held
end

local function findOrderMail(id)
	for i = 1, GetInboxNumItems() do
		local mail, _, cod, held = readMail(i)
		if mail and mail.id == id then return i, cod, held end
	end
end

function ns.ReadInbox()
	local db = ns.DB()
	local shown, all = GetInboxNumItems()
	local inMail = {}
	for i = 1, shown do
		local mail, sender, _, held = readMail(i)
		local order = mail and mail.kind == "C"
		if order and not db.orders[mail.id] then
			db.orders[mail.id] = { from = sender, who = mail.who, items = mail.items, state = "mail", by = ns.Me(), time = time() }
			ns.Print("New order for " .. mail.who .. ".")
		elseif mail and mail.kind == "D" then
			db.sent[mail.id] = nil -- arrived, from here on it counts as stock
		end
		if held and not order then -- an order's mats are the mate's
			for k = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
				local _, id, _, n = GetInboxItem(i, k)
				if id and ns.TrackedItems()[id] then inMail[id] = (inMail[id] or 0) + n end
			end
		end
	end
	if (all or shown) <= shown then ns.Char().mail = inMail end
	ns.Changed()
end
ns.On("MAIL_INBOX_UPDATE", ns.ReadInbox)

function ns.TakeMats(id)
	local index, cod, held = findOrderMail(id)
	if not index then return ns.Print("Open the mailbox the order is in.") end
	if cod and cod > 0 then return ns.Print("That mail asks for money (COD). Please check it yourself.") end
	if not held then return ns.SetOrderState(id, "got") end
	AutoLootMailItem(index)
	C_Timer.After(2, function()
		local again, _, left = findOrderMail(id)
		if again and left then return ns.Print("Not everything is in your bags yet. Make room and click again.") end
		ns.SetOrderState(id, "got")
	end)
end

function ns.CleanOrders()
	for _, t in pairs({ ns.DB().orders, ns.DB().sent }) do
		for id, o in pairs(t) do
			if time() - o.time > KEEP_DAYS * 86400 then t[id] = nil end
		end
	end
end
