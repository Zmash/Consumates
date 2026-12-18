-- Mates find each other: everyone running the add-on tells the others what they can craft, what they
-- play, what their sim says and which version they have. On top, unless switched off, what is missing from their own list, so a mate
-- can shop for them. Never gold or other items.
-- Whispers do not always arrive in Forever, so guild, group and a hidden channel carry it;
-- the last answer is kept, so a mate's recipes also count while they are offline.
local ADDON, ns = ...

local PREFIX, CHANNEL = ADDON, ADDON .. "Net"
local JOIN_DELAY, RESEND, ANSWER_JITTER = 10, 60, 6
local lastSent, told, answering = 0, nil, false

local function version() return C_AddOns.GetAddOnMetadata(ADDON, "Version") or "0" end

function ns.IsNewer(a, b)
	local x, y = {}, {}
	for n in tostring(a):gmatch("%d+") do x[#x + 1] = tonumber(n) end
	for n in tostring(b):gmatch("%d+") do y[#y + 1] = tonumber(n) end
	for i = 1, 3 do
		if (x[i] or 0) ~= (y[i] or 0) then return (x[i] or 0) > (y[i] or 0) end
	end
	return false
end

local function send(text)
	if #text > 250 then return end
	local function to(channel, target) pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, channel, target) end
	if IsInGuild() then to("GUILD") end
	if IsInGroup() then to(IsInRaid() and "RAID" or "PARTY") end
	local id = GetChannelName(CHANNEL)
	if id and id > 0 then to("CHANNEL", id) end
end

-- Base 36 keeps all recipes inside one message
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function ns.Base36(n)
	local s = ""
	repeat
		local d = n % 36
		s, n = DIGITS:sub(d + 1, d + 1) .. s, (n - d) / 36
	until n == 0
	return s
end

-- K:version:name:recipes tells, Q: the same and asks the others to tell too
function ns.KnownMessage(kind)
	local ids = {}
	for id in pairs(ns.Char().recipes) do if ns.Recipes[id] and not ns.Camp[id] then ids[#ids + 1] = id end end
	table.sort(ids)
	for i, id in ipairs(ids) do ids[i] = ns.Base36(id) end
	return ("%s:%s:%s:%s"):format(kind, version(), ns.Me(), table.concat(ids, ","))
end

-- N:name:item x amount,...: what this raider is still missing; nothing while shopping for somebody else
function ns.NeedMessage()
	local plan, list = ns.Plan(), {}
	if not plan or plan.target ~= ns.Me() then return nil end
	for _, it in ipairs(ns.DB().set.share and plan.stats.missing or {}) do list[#list + 1] = ns.Base36(it.id) .. "x" .. it.n end
	return ("N:%s:%s"):format(ns.Me(), table.concat(list, ","))
end

-- S:name:spec:item x tenths of DPS,...: what this raider plays and what their own sim says each item brings, best first
function ns.PlayMessage()
	local me = ns.Me()
	local spec, sim = ns.Char().spec, ns.SimFor(me)
	if not spec then return nil end
	local ids, dps = {}, sim and sim.dps or {}
	for id, n in pairs(dps) do if n >= 0.1 then ids[#ids + 1] = id end end
	table.sort(ids, function(a, b) if dps[a] ~= dps[b] then return dps[a] > dps[b] end return a < b end)
	local text = ("S:%s:%s:"):format(me, spec)
	for i, id in ipairs(ids) do
		local more = (i > 1 and "," or "") .. ns.Base36(id) .. "x" .. math.floor(dps[id] * 10 + 0.5)
		if #text + #more > 250 then break end
		text = text .. more
	end
	return text
end

local NEED_DELAY = 20 -- buying twenty things in a row is one message
local needSent, playSent, needWaits
local function shareNeed()
	local text = ns.NeedMessage()
	if text then
		needSent = text
		send(text)
	end
end

local function sharePlay()
	local text = ns.PlayMessage()
	if text then
		playSent = text
		send(text)
	end
end

function ns.ShareRecipes(kind)
	lastSent = GetTime()
	send(ns.KnownMessage(kind or "K"))
	sharePlay()
	shareNeed()
end

-- What arrived there is no longer on its way
local function arrived(mate, need)
	local now = {}
	for _, it in ipairs(need) do now[it.id] = it.n end
	for _, it in ipairs(mate.need or {}) do
		local got = it.n - (now[it.id] or 0)
		if got > 0 and mate.mail then
			local off = ns.Recipes[it.id] and ns.MatsFor({ { id = it.id, n = got } }) or {}
			off[it.id] = got
			for id, n in pairs(off) do
				local left = (mate.mail[id] or 0) - n
				mate.mail[id] = left > 0 and left or nil
			end
		end
	end
	mate.need = need
end

-- O:id:state: how far a mate's order is
function ns.ShareOrder(id, state) send(("O:%s:%s"):format(id, state)) end

local ORDER_STATES = { got = true, made = true, done = true }

function ns.OnMessage(prefix, text, _, sender)
	if ns.Secret(prefix) or prefix ~= PREFIX or ns.Secret(text) or ns.Secret(sender) then return end
	local from = ns.Plain(sender)
	if from:find(ns.Plain(ns.Me()), 1, true) == 1 then return end
	local db = ns.DB()
	local needy, wants = text:match("^N:([^:|]+):([%w,]*)$")
	if needy then
		if #needy > 60 or from:find(ns.Plain(needy), 1, true) ~= 1 then return end
		local need = {}
		for part in wants:gmatch("[^,]+") do
			local id, n = part:match("^(%w+)x(%d+)$")
			id, n = id and tonumber(id, 36), tonumber(n)
			if id and ns.TrackedItems()[id] and n > 0 and n <= 100 and #need < 20 then need[#need + 1] = { id = id, n = n } end
		end
		local mate = db.mates[needy] or { items = {} }
		db.mates[needy], mate.seen = mate, time()
		arrived(mate, need)
		return ns.Changed()
	end
	local who, spec, worth = text:match("^S:([^:|]+):(%u+):([%w,]*)$")
	if who then
		if #who > 60 or from:find(ns.Plain(who), 1, true) ~= 1 or not ns.Lists[spec] then return end
		local mate = db.mates[who] or { items = {} }
		db.mates[who], mate.seen, mate.spec, mate.dps = mate, time(), spec, {}
		for part in worth:gmatch("[^,]+") do
			local id, n = part:match("^(%w+)x(%d+)$")
			id, n = id and tonumber(id, 36), tonumber(n)
			if id and ns.TrackedItems()[id] and n < 10000 then mate.dps[id] = n / 10 end
		end
		return ns.Changed()
	end
	local kind, theirs, name, list = text:match("^([KQ]):([%d%.]+):([^:|]+):([%w,]*)$")
	if kind then
		-- the name in the message must be the sender's own
		if #name > 60 or from:find(ns.Plain(name), 1, true) ~= 1 then return end
		local items = {}
		for part in list:gmatch("[^,]+") do
			local id = tonumber(part, 36)
			if id and ns.Recipes[id] then items[id] = true end
		end
		local mate = db.mates[name] or {}
		db.mates[name], mate.items, mate.seen, mate.version = mate, items, time(), theirs
		if kind == "Q" and not answering then -- several questions at once get one answer
			answering = true
			C_Timer.After(math.random() * ANSWER_JITTER, function()
				answering = false
				ns.ShareRecipes()
			end)
		end
		if ns.IsNewer(theirs, version()) and told ~= theirs then
			told = theirs
			ns.Print(("Version %s is out, you have %s. With the companion running, /reload is enough."):format(theirs, version()))
		end
		return ns.Changed()
	end
	local id, state = text:match("^O:(%w+):(%a+)$")
	local order = id and db.sent[id]
	if order and ORDER_STATES[state] and from:find(ns.Plain(order.to), 1, true) == 1 then
		order.state = state
		ns.Changed()
	end
end

local function joinChannel()
	if not JoinTemporaryChannel then return end
	pcall(JoinTemporaryChannel, CHANNEL)
	for i = 1, NUM_CHAT_WINDOWS or 10 do
		local f = _G["ChatFrame" .. i]
		if f and f.RemoveChannel then pcall(f.RemoveChannel, f, CHANNEL)
		elseif f and ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, f, CHANNEL) end
	end
end

function ns.StartSync()
	ns.OnChange(function()
		if needWaits or ns.NeedMessage() == needSent and ns.PlayMessage() == playSent then return end
		needWaits = true
		C_Timer.After(NEED_DELAY, function()
			needWaits = false
			if ns.NeedMessage() ~= needSent then shareNeed() end
			if ns.PlayMessage() ~= playSent then sharePlay() end
		end)
	end)
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	C_Timer.After(JOIN_DELAY, function()
		joinChannel()
		C_Timer.After(5, function() ns.ShareRecipes("Q") end)
	end)
end
ns.On("CHAT_MSG_ADDON", ns.OnMessage)
ns.On("GROUP_ROSTER_UPDATE", function() if GetTime() - lastSent > RESEND then ns.ShareRecipes("Q") end end)
