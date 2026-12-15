-- Mates find each other: everyone running the add-on tells the others what they can craft and
-- which version they have. Only recipes and version, never stock or gold.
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
	for id in pairs(ns.Char().recipes) do ids[#ids + 1] = id end
	table.sort(ids)
	for i, id in ipairs(ids) do ids[i] = ns.Base36(id) end
	return ("%s:%s:%s:%s"):format(kind, version(), ns.Me(), table.concat(ids, ","))
end

function ns.ShareRecipes(kind)
	lastSent = GetTime()
	send(ns.KnownMessage(kind or "K"))
end

-- O:id:state: how far a mate's order is
function ns.ShareOrder(id, state) send(("O:%s:%s"):format(id, state)) end

local ORDER_STATES = { got = true, made = true, done = true }

function ns.OnMessage(prefix, text, _, sender)
	if ns.Secret(prefix) or prefix ~= PREFIX or ns.Secret(text) or ns.Secret(sender) then return end
	local from = ns.Plain(sender)
	if from:find(ns.Plain(ns.Me()), 1, true) == 1 then return end
	local db = ns.DB()
	local kind, theirs, name, list = text:match("^([KQ]):([%d%.]+):([^:|]+):([%w,]*)$")
	if kind then
		-- the name in the message must be the sender's own
		if #name > 60 or from:find(ns.Plain(name), 1, true) ~= 1 then return end
		local items = {}
		for part in list:gmatch("[^,]+") do
			local id = tonumber(part, 36)
			if id and ns.Recipes[id] then items[id] = true end
		end
		db.mates[name] = { items = items, seen = time(), version = theirs }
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
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	C_Timer.After(JOIN_DELAY, function()
		joinChannel()
		C_Timer.After(5, function() ns.ShareRecipes("Q") end)
	end)
end
ns.On("CHAT_MSG_ADDON", ns.OnMessage)
ns.On("GROUP_ROSTER_UPDATE", function() if GetTime() - lastSent > RESEND then ns.ShareRecipes("Q") end end)
