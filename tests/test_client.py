"""Runs the whole add-on in a fake client: raider, bank character and a mate. Run: python tests/test_client.py"""
import pathlib, re
from lupa.lua51 import LuaRuntime
A = pathlib.Path(__file__).resolve().parent.parent / "Consumates"
FILES = [l for l in (A / "Consumates.toc").read_text(encoding="utf-8").splitlines() if l.endswith(".lua") and not l.startswith("Libs")]

FAKE = r'''
now, clock, timers, printed, sent = 1765800000, 100, {}, {}, {}
time = function() return now end
date = os.date
GetTime = function() return clock end
tinsert, unpack = table.insert, unpack
print = function(t) printed[#printed + 1] = t end
local frames = {}
-- every widget method exists and does nothing, except the ones below
local W = {}
W.__index = function(self, key)
	if W[key] then return W[key] end
	if type(key) == "string" and key:match("^%u") then return function() end end
end
function W:SetScript(n, f) self.scripts[n] = f end
function W:HookScript(n, f) local old = self.scripts[n] self.scripts[n] = old and function(...) old(...) f(...) end or f end
function W:SetToplevel(on) self.toplevel = on end
function W:Raise() self.raised = (self.raised or 0) + 1 end
function W:GetScript(n) return self.scripts[n] end
function W:Show() self.shown = true end
function W:Hide() self.shown = false end
function W:SetShown(s) self.shown = s and true or false end
function W:IsShown() return self.shown end
function W:IsVisible() return self.shown end
function W:SetText(t) self.text = t end
function W:GetText() return self.text end
function W:GetStringWidth() return #(self.text or "") * 6 end
function W:GetWidth() return 58 end
function W:SetPoint(...) self.point = { ... } end
function W:GetTop() return 700 end
function W:GetCenter() return 400, 300 end
function W:GetLeft() return 100 end
function W:GetRight() return 900 end
function W:GetHeight() return self.height or 200 end
function W:GetEffectiveScale() return 1 end
function W:GetVerticalScroll() return 30 end
function W:RegisterEvent(e) self.events[e] = true end
function W:SetWidth(w) assert(w == w and w > 0, "bad width") end
function W:SetHeight(h) assert(h == h and h > 0, "bad height") self.height = h end
function W:SetNormalTexture(t) assert(t ~= nil, "texture is nil") end
function W:SetItemByID(id) assert(id) end
local function new() return setmetatable({ scripts = {}, events = {}, shown = true }, W) end
function W:CreateTexture() return new() end
function CreateFrame(_, name) local f = new() frames[#frames + 1] = f if name then _G[name] = f end return f end
function allframes() return frames end
function Fire(event, ...) for _, f in ipairs(frames) do if f.events[event] then f.scripts.OnEvent(f, event, ...) end end end
function Run(seconds)
	local till = clock + seconds
	while true do
		local best for i, t in ipairs(timers) do if t.at <= till and (not best or t.at < timers[best].at) then best = i end end
		if not best then break end
		local t = table.remove(timers, best) clock = math.max(clock, t.at) t.fn()
	end
	clock = till
end
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end }
UIParent, GameTooltip, UISpecialFrames, SlashCmdList, ChatFontNormal = new(), new(), {}, {}, {}
COGS = "cogs"
EllesmereUI = { MakeUnlockElement = function(o) return o end, RegisterUnlockElements = function(_, l) MOVER = l[1] end, RegisterUnlockModeListener = function(_, _, f) UNLOCK = f end, COGS_ICON = COGS, AttachSmoothScrollbar = function() return function() end, function(v) scrolled = v end end, ShowContextMenu = function(_, items, opts) assert(opts.below) menu = items end, MakeFont = function() return new() end, MakeBorder = function() end, GetAccentColor = function() return 0.9, 0.6, 0.5 end,
	ForeverSpecGroupTalents = function(group) if group == 1 and ME.spec then return { lead = ME.spec } end end,
	ForeverTalentTrees = function() return 1, 2, { { nodes = 1 }, { nodes = 2 }, { nodes = 3 } } end,
	TalentTreeGrid = function(_, n) return { a = { row = 1, col = 2, info = { activeRank = n } }, b = { row = 1, col = 1, info = { activeRank = 5 } }, c = { row = 2, col = 1, info = { activeRank = 0 } } } end }
registered = {}
LibStub = function(n) return n:find("DataBroker") and { NewDataObject = function(_, name, o) broker = o return o end }
	or { Register = function(_, n, _, db) assert(db) registered[n] = true end, Show = function() iconShown = true end, Hide = function() iconShown = false end } end
hooksecurefunc = function(n, f) local old = _G[n] _G[n] = function(...) old(...) f(...) end end
InCombatLockdown = function() return COMBAT or false end
StaticPopupDialogs = {}
StaticPopup_Show = function(n) assert(StaticPopupDialogs[n]) popups = (popups or 0) + 1 end
Enum = { BagIndex = { Bank = -1, CharacterBankTab_1 = 6, BankBag_1 = 5, Backpack = 0, ReagentBag = 7 } }
NUM_BAG_SLOTS, ATTACHMENTS_MAX_SEND, ATTACHMENTS_MAX_RECEIVE = 4, 12, 16
-- items: bags[bag][slot] = { id, n }
bags, SLOTS = {}, 20
for b = -1, 7 do bags[b] = {} end
C_Container = {
	GetContainerNumSlots = function() return SLOTS end,
	GetContainerNumFreeSlots = function() return 5, 0 end,
	GetContainerItemInfo = function(b, s) local i = bags[b][s] return i and { itemID = i[1], stackCount = i[2], isLocked = i.locked } or nil end,
	SplitContainerItem = function(b, s, n) cursor = { bags[b][s][1], n } bags[b][s][2] = bags[b][s][2] - n end,
	PickupContainerItem = function(b, s) if cursor then bags[b][s], cursor = cursor, nil else cursor, bags[b][s] = bags[b][s], nil end end,
	UseContainerItem = function(b, s)
		local i = bags[b][s]
		if SendMailFrame.shown then mail[#mail + 1] = i i.locked = true
		else for t = 1, SLOTS do if not bags[0][t] then bags[0][t], bags[b][s] = i, nil return end end end
	end }
ClearCursor = function() cursor = nil end
GetCursorInfo = function() return cursor end
local function count(from, to, id) local n = 0 for b = from, to do for _, i in pairs(bags[b]) do if i[1] == id then n = n + i[2] end end end return n end
C_Item = { GetItemInfoInstant = function(link) local id = tonumber(tostring(link):match("item:(%d+)")) return id, "", "", "", 1, WEAPON and WEAPON[id] and 2 or id == 647 and 2 or 4, WEAPON and WEAPON[id] or 8 end,
	GetItemInfo = function(id) return NAMES[id] or ("Item " .. id) end, GetItemIconByID = function(id) return id end, RequestLoadItemDataByID = function() end,
	GetItemCount = function(id, bank) return count(0, 4, id) + count(7, 7, id) + (bank and count(-1, -1, id) + count(5, 6, id) or 0) end }
NAMES = { [13452] = "Elixir of the Mongoose", [274275] = "Flask of Natural Precision" }
-- mail
mail, inbox, SendMailFrame, SendMailNameEditBox, SendMailSubjectEditBox, MailEditBox = {}, {}, new(), new(), new(), new()
SendMailFrame.shown = false
GetSendMailItem = function(i) return mail[i] and NAMES[mail[i][1]] or mail[i] and "x" end
SendMail = function() end
function ClickSend() -- what the player does
	local m = { to = SendMailNameEditBox.text, subject = SendMailSubjectEditBox.text, body = MailEditBox.text, items = {} }
	for _, i in ipairs(mail) do m.items[#m.items + 1] = { i[1], i[2] } for b = 0, 7 do for s, j in pairs(bags[b]) do if j == i then bags[b][s] = nil end end end end
	SendMail(m.to, m.subject, m.body) mail, MailEditBox.text = {}, nil
	Fire("MAIL_SEND_SUCCESS") return m
end
GetInboxNumItems = function() return #inbox, #inbox end
GetInboxHeaderInfo = function(i) local m = inbox[i] return nil, nil, m.from, m.subject, 0, m.cod or 0, 30, #m.items > 0 and #m.items or nil end
GetInboxText = function(i) opened = (opened or 0) + 1 return inbox[i].body end
GetInboxItem = function(i, k) local it = inbox[i].items[k] if it then return "x", it[1], 1, it[2] end end
AutoLootMailItem = function(i) for _, it in ipairs(inbox[i].items) do for t = 1, SLOTS do if not bags[0][t] then bags[0][t] = it break end end end inbox[i].items = {} end
-- character
UnitName = function() return ME[1], ME[2] end
UnitClass = function() return ME.class, ME.class end
UnitRace = function() return "Orc", "Orc" end
UnitLevel = function() return ME.level end
C_SpecializationInfo = { GetSpecialization = function() end, GetActiveSpecGroup = function() return 1 end } -- Forever has no specializations
GetProfessions = function() return nil, ME.alchemy and 1 end
GetProfessionInfo = function() return "Alchemie", 1, ME.alchemy, 300, 0, 0, 171 end
C_SpellBook = { IsSpellKnown = function(id) return ME.spells and ME.spells[id] or false end }
C_TradeSkillUI = { GetRecipeInfo = function() end, CraftRecipe = function(id, n) crafted = { id, n } end, OpenRecipe = function(id) recipeShown = { id, skillLine } end,
	GetProfessionChildSkillLineID = function() return skillLine or 0 end, SetProfessionChildSkillLineID = function(n) skillLine = n end, GetProfessionInfoByRecipeID = function() return { parentProfessionID = 171, professionID = 2485 } end }
GetInventoryItemLink = function(_, i) if i == 16 then return "|Hitem:647:8487::::::55:1489:::3:1:12723:1:28:5251|h[x]|h" elseif i == 1 then return "|cnIQ2:|Hitem:10187::::::::55:1489:::1:12724|h" end end
C_AddOns = { GetAddOnMetadata = function() return VERSION or "0.1.0" end, LoadAddOn = function(n) assert(n == "Consumates_SimLive") loaded = (loaded or 0) + 1 if LIVE then ConsumatesSim = LIVE end end }
-- places
C_Map = { GetAreaInfo = function(id) return "Area " .. id end, GetBestMapForUnit = function() return MAP end, GetMapInfo = function(id) return { name = "Map " .. id } end,
	GetPlayerMapPosition = function(map) if map == MAP and AT then return { GetXY = function() return AT[1], AT[2] end } end end,
	SetUserWaypoint = function(p) assert(not COMBAT) pin = p end, GetUserWaypoint = function() return pin end, ClearUserWaypoint = function() pin = nil end }
UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end }
UnitFactionGroup = function() return "Horde" end
tContains = function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
GetRealZoneText = function() return ZONE or "Durotar" end
GetInstanceInfo = function() return RAID or "Kalimdor", RAID and "raid" or "none" end
GetNumGroupMembers = function() return 10 end
UnitIsDeadOrGhost = function(u) return tonumber(u:match("%d+")) <= (DEAD or 0) end
GetMerchantNumItems = function() return 1 end
GetMerchantItemID = function() return 8925 end
C_MerchantFrame = { GetItemInfo = function() return { stackCount = 5 } end }
bought = 0
BuyMerchantItem = function(_, n) assert(n == nil) bought = bought + 1 end
-- chat
NUM_CHAT_WINDOWS = 1
ChatFrame1 = new()
JoinTemporaryChannel = function(n) channel = n end
GetChannelName = function() return channel and 5 or 0 end
IsInGuild = function() return false end
IsInGroup = function() return false end
IsInRaid = function() return false end
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(p, t, c, to) assert(#t <= 255) assert(c == "CHANNEL" and to == 5) sent[#sent + 1] = t end }
PRICES = { [274275]=319492,[274274]=403375,[274273]=339990,[274276]=390000,[13512]=348915,[13452]=7988,[9206]=10899,[12217]=3458,[250072]=2230,
	[8928]=800,[8985]=480,[12643]=849,[12404]=896,[248822]=29994,[248823]=13000,[13463]=7499,[13465]=1306,[13466]=1990,[8838]=2215,[8846]=7340 }
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(c, id) assert(c) return PRICES[id] end, MultiSearchAdvanced = function(_, terms) searched, amounts = {}, {} for i, t in ipairs(terms) do assert(t.isExact) searched[i], amounts[i] = t.searchString, t.quantity end end } } }
ns = {}
'''

def client(me, db=None, **globs):
    L = LuaRuntime(unpack_returned_tuples=True)
    L.execute(FAKE)
    L.execute("ME = " + me)
    if db: L.execute("ConsumatesDB = " + db)
    for k, v in globs.items(): L.globals()[k] = v
    for f in FILES:
        L.execute("local s, n = ... ; assert(loadstring(s, n))('Consumates', ns)", (A / f).read_text(encoding="utf-8"), f)
    L.execute("Fire('PLAYER_LOGIN') Fire('PLAYER_ENTERING_WORLD') Run(1)")
    return L

def dump(L):
    L.execute('''function ser(v) if type(v) ~= "table" then return type(v) == "string" and ("%q"):format(v) or tostring(v) end
        local t = {} for k, x in pairs(v) do t[#t+1] = "[" .. ser(k) .. "]=" .. ser(x) end return "{" .. table.concat(t, ",") .. "}" end''')
    return L.eval("ser(ConsumatesDB)")

RAIDER = '{ "Rook", "Marsh", class = "ROGUE", level = 60, spec = 2 }'
BANK = '{ "Penny", "Marsh", class = "MAGE", level = 5, spec = 1 }'
SMITH = '{ "Brew", "Smith", class = "SHAMAN", level = 60, spec = 2, alchemy = 300, spells = { [17571] = true, [1293561] = true } }'
txt = lambda L: L.eval('''(function() local t = {} local function w(f) for k, v in pairs(f) do if type(v) == "table" and k ~= "scripts" and v.text then t[#t+1] = tostring(v.text) end end end
    for _, b in ipairs(ConsumatesWindow.body and {ConsumatesWindow.foot, ConsumatesWindow.buyer, ConsumatesWindow.raid, ConsumatesWindow.profile, ConsumatesWindow.focus} or {}) do w(b) end return table.concat(t, "|") end)()''')

# raider: opens, every tab draws, choices work
L = client(RAIDER)
E, X = L.eval, L.execute
assert E("ns.Me()") == "Rook Marsh" and E("ns.Target()") == "Rook Marsh"
assert E("ns.Char().sim") == "SIM1;Rook Marsh;ROGUE;Orc;60;51-52-53;head=10187:0:12724,main_hand=647:8487:12723;" + ",".join(f"{a}:{b}:{c}" for a, b, c in
    [(13452, 6, 4), (9206, 6, 4), (12217, 12, 6), (13934, 20, 16), (250943, 10, 0), (8928, 8, 8), (8985, 8, 8), (12404, 8, 8), (13446, 5, 5)]), E("ns.Char().sim")
X("SlashCmdList.CONSUMATES()")
for page in ("Shopping", "Orders", "Recipes", "Sim", "Options", "Shopping"):
    X(f"ns.Toggle('{page}')")
heights = {}  # the top edge stays put on every page
for page in ("Orders", "Recipes", "Sim", "Options", "Shopping"):
    X(f"ns.Toggle('{page}')"); heights[page] = E("ConsumatesWindow.height")
    assert [E(f"ConsumatesWindow.point[{i}]") for i in (1, 3, 4, 5)] == ["TOPLEFT", "BOTTOMLEFT", 100, 700] and heights[page] <= 700 and E("scrolled") == 0, page
assert len(set(heights.values())) > 2, heights
X("Fire('BAG_UPDATE_DELAYED') Run(1)"); assert E("scrolled") == 30, "the same page keeps its place"
assert "Most damage" in txt(L) and "Barrow Deeps" in txt(L) and "Everything" in txt(L) and "Rook Marsh, Combat" in txt(L), txt(L)
def pick(L, field, entry):  # opens the dropdown and clicks an entry
    L.execute(f"ConsumatesWindow.{field}.scripts.OnClick(ConsumatesWindow.{field}) picked = nil for _, i in ipairs(menu) do if i.text == '{entry}' then picked = i end end picked.onClick()")
assert E("ns.Plan().rows[1].id") == 274275
pick(L, "focus", "Survive"); pick(L, "raid", "Onyxia's Lair".replace("'", "\\'")); pick(L, "hours", "2 hours")
assert E("ns.Plan().rows[2].need") == 3 and "Survive" not in txt(L), "the goal is kept per raid"
pick(L, "hours", "4 hours")
assert E("ns.Char().focus.barrow") == "Safe" and E("ns.Raid().key") == "onyxia"
pick(L, "profile", "Save gold")
assert E("ns.Plan().rows[1].on") is False
X("ConsumatesWindow.slots[1].scripts.OnClick(ConsumatesWindow.slots[1])")
assert E("ns.Plan().rows[1].on") is True, "the flask can be switched on in Cheap"
X("ns.DB().raid = 'hyjal' ns.Char().profile = 'Normal' ns.Char().focus = {}")
# the strip: in the city, once per visit
X("ConsumatesWindow:Hide() ZONE = 'Area 1637' Fire('ZONE_CHANGED_NEW_AREA') Run(1)")
assert E("ConsumatesStrip.shown") is True
X("ConsumatesStrip.scripts.OnClick(ConsumatesStrip) ConsumatesWindow:Hide() Fire('ZONE_CHANGED_NEW_AREA') Run(1)")
assert E("ConsumatesStrip.shown") is False
X("ZONE = nil Fire('ZONE_CHANGED_NEW_AREA') Run(1) ZONE = 'Area 1637' Fire('ZONE_CHANGED_NEW_AREA') Run(1)")
assert E("ConsumatesStrip.shown") is True
shown = E("(function() local n = 0 for _, b in ipairs(ConsumatesStrip.icons) do if b.shown then n = n + 1 end end return n end)()")
assert shown == E("#ns.Plan().stats.missing") > 6 and "to go" in E("ConsumatesStrip.label.text"), "every missing item has its icon"
X("tips = {} GameTooltip.AddLine = function(_, t) tips[#tips + 1] = t end local b = ConsumatesStrip.icons[2] b.scripts.OnEnter(b) GameTooltip.AddLine = nil")
assert re.fullmatch(r"\d+ missing", E("tips[1]")) and "Auction House" in E("tips[2]"), E("tips[2]")
# the strip can be dragged, and shown from the settings to place it, outside of a city too
X("ConsumatesStrip.scripts.OnDragStop(ConsumatesStrip)")
assert [E(f"ConsumatesStrip.point[{i}]") for i in (1, 3, 4, 5)] == ["TOP", "BOTTOMLEFT", 400, 700] and E("ns.DB().stripPoint[1]") == 400
# EllesmereUI's Unlock Mode: shown while it is open, outside of a city too; the place is kept at the middle of the top edge
X("ZONE = nil Fire('ZONE_CHANGED_NEW_AREA') Run(1) UNLOCK(true) Run(1)")
assert E("ConsumatesStrip.shown") is True and E("ConsumatesStrip.label.text") == "City reminder"
X("ns.DB().stripPoint = nil MOVER.savePos('k', 'CENTER', 'CENTER', 1, 2) P = MOVER.loadPos()")
assert (E("P.point"), E("P.relPoint"), E("P.x"), E("P.y")) == ("TOP", "BOTTOMLEFT", 400, 700)
X("UNLOCK(false) Run(1)")
assert E("ConsumatesStrip.shown") is False
X("ns.Toggle('Options') Run(1)")
assert E("ConsumatesStrip.shown") is False
MOVE = "for _, f in ipairs(allframes()) do if f.run and f.left and (f.left.text or ''):find('^Move the city') then f.run() break end end Run(1)"
X(MOVE); assert E("ConsumatesStrip.shown") is True and "Drag me" in E("ConsumatesStrip.label.text")
X("ConsumatesStrip.scripts.OnClick(ConsumatesStrip) Run(1)"); assert E("ConsumatesStrip.shown") is False and E("ConsumatesWindow.shown") is True
X(MOVE); X("ns.Toggle('Shopping') ns.Changed() Run(1)"); assert E("ConsumatesStrip.shown") is False, "leaving the settings ends it"
X("ZONE = 'Area 1637' Fire('ZONE_CHANGED_NEW_AREA') Run(1)")
# auction house, vendor
X("ns.Toggle('Shopping') Fire('AUCTION_HOUSE_SHOW') Run(1) ConsumatesWindow.foot.main.run()")
assert E("#searched") >= 8 and E("#amounts == #searched"), "all with their amount"
# every item line searches its item, Recipes the recipe; a mailbox that never said it closed does not get in the way
CLICK = "for _, f in ipairs(allframes()) do if f.run and f.item == %d and f.shown ~= false then f.run() break end end"
X("Fire('MAIL_SHOW') Fire('AUCTION_HOUSE_SHOW') Run(1) ns.Toggle('Shopping') searched = nil for _, f in ipairs(allframes()) do if f.run and f.left and f.item and f.shown ~= false then first = f f.run() break end end")
assert E("#searched") == 1 and E("searched[1] == ns.Name(first.item)") and "Click to search" in E("first.tip")
assert E("amounts[1]") == int(E("first.left:GetText()").split()[0]), "the amount on the line"
X("ns.Char().skills = { Alchemy = 300 } keep = ns.Char().recipes ns.Char().recipes = {} ns.Toggle('Recipes') searched = nil " + CLICK % 13452)
assert E("searched[1] == ns.Name(13491)"), "the recipe, not the elixir"
SOURCE = "(function() for _, f in ipairs(allframes()) do if f.item == %d and f.right and f.shown ~= false then return f.right.text, f.tip end end end)()"
assert E(SOURCE % 13510)[0] == "Reals" and "Booty Bay" in E(SOURCE % 13510)[1], "nobody sells it for the 4g of its list price"
assert E(SOURCE % 13444)[0].startswith("Vendor 3") and "Magnus Frostwake" in E(SOURCE % 13444)[1]
X("PRICES[13519] = 1149899 PRICES[13501] = 500000 ns.Toggle('Recipes')")
assert E(SOURCE % 13510)[0].startswith("AH 114") and E(SOURCE % 13444)[0].startswith("Vendor 3"), "the cheaper of the two"
X("PRICES[13501] = 20000 ns.Toggle('Recipes')"); assert E(SOURCE % 13444)[0].startswith("AH 2")
X("PRICES[13519], PRICES[13501] = nil, nil")
X("ns.Char().recipes = keep Fire('AUCTION_HOUSE_CLOSED') Run(1) AuctionHouseFrame = { IsShown = function() return true end }")
assert E("ns.Place()") == "Auction House"
X("AuctionHouseFrame = nil"); assert E("ns.Place()") is None
# the icon on the auction house, opening with it, and a place of its own there
X("""AuctionHouseFrame = CreateFrame('Frame') function AuctionHouseFrame:HookScript(n, f) self.scripts[n] = f end
function House(open) AuctionHouseFrame.shown = open if open then Fire('AUCTION_HOUSE_SHOW') else AuctionHouseFrame.scripts.OnHide() Fire('AUCTION_HOUSE_CLOSED') end Run(1) end
keepPoint = ns.DB().point ns.DB().point = { 'TOPLEFT', 'BOTTOMLEFT', 11, 22 } ConsumatesWindow:Hide() House(true)""")
assert not E("ConsumatesWindow:IsShown()") and E("ConsumatesButton_house ~= nil"), "only an icon unless switched on"
X("ConsumatesButton_house.scripts.OnClick()"); assert E("ConsumatesWindow:IsShown() and ConsumatesWindow.point[2] == ZmashAuctionDock.bar and ZmashAuctionDock.bar.point[4] == 4"), "beside the auction house"
X("ConsumatesWindow.scripts.OnDragStart(ConsumatesWindow) ConsumatesWindow.scripts.OnDragStop(ConsumatesWindow)")
assert E("ns.DB().auctionDock.x") == -800 and E("ns.DB().point[3]") == 11 and E("ConsumatesWindow.point[2] == ZmashAuctionDock.bar"), "its own place stays"
X("House(false)"); assert not E("ConsumatesWindow:IsShown()"), "opened there, closed with it"
X("ns.Toggle('Shopping') House(true)"); assert E("ConsumatesWindow.point[2] == ZmashAuctionDock.bar and ZmashAuctionDock.bar.point[4] == -800")
X("House(false)"); assert E("ConsumatesWindow:IsShown()") and E("ConsumatesWindow.point[4]") == 11, "opened before: stays, back in its place"
X("ConsumatesWindow:Hide() ns.DB().set.house = true House(true)"); assert E("ConsumatesWindow:IsShown()")
assert E("ConsumatesStrip.shown") is not True, "the city strip would say the same again"
# another tab of the shared place: the list gives way, comes back with its tab and closes with the auction house
X("""local other = CreateFrame('Frame') other:Hide()
ZmashAuctionDock:Add({ key = 'x', order = 9, label = 'X', frame = function() return other end, db = function() return {} end, open = function() other:Show() ZmashAuctionDock:Take('x') end })
House(false) House(true) TAB = function(i) local b = ZmashAuctionDock.buttons[i] b.scripts.OnClick(b) Run(1) end TAB(2)""")
assert not E("ConsumatesWindow:IsShown()") and E("ConsumatesStrip.shown") is not True
X("TAB(1)"); assert E("ConsumatesWindow:IsShown()")
X("House(false) table.remove(ZmashAuctionDock.tabs)"); assert not E("ConsumatesWindow:IsShown()")
for other in ("HerbRun", "Consumates", "StormScore"):  # one file, three copies
    copy = A.parent.parent / other / other / "AuctionDock.lua"
    assert not copy.exists() or copy.read_bytes() == (A / "AuctionDock.lua").read_bytes(), "AuctionDock.lua differs in " + other
# the same on the profession window, for professions with recipes of ours
X("""ns.DB().set.house = false ProfessionsFrame = CreateFrame('Frame') function ProfessionsFrame:HookScript(n, f) self.scripts[n] = f end
C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = LINE } end
function Craft(line, event) LINE = line ProfessionsFrame.shown = line ~= nil if line then Fire(event or 'TRADE_SKILL_SHOW') else ProfessionsFrame.scripts.OnHide() Fire('TRADE_SKILL_CLOSE') end Run(1) end
ns.DB().set.craft = true Craft(182)""")
assert E("ConsumatesButton_craft") is None and not E("ConsumatesWindow:IsShown()"), "not for Herbalism"
X("Craft(0)"); assert not E("ConsumatesWindow:IsShown()"), "not loaded yet"
X("Craft(171, 'TRADE_SKILL_LIST_UPDATE')"); assert E("ConsumatesWindow:IsShown()") and E("ConsumatesButton_craft:IsShown()") and E("ConsumatesWindow.point[4]") == 11
X("ConsumatesWindow.scripts.OnDragStop(ConsumatesWindow)"); assert E("ns.DB().craftPoint[3]") == 100 and E("ns.DB().point[3]") == 11
X("ConsumatesWindow:Hide() Craft(171, 'TRADE_SKILL_LIST_UPDATE')"); assert not E("ConsumatesWindow:IsShown()"), "closed by hand: stays closed"
X("ConsumatesButton_craft.scripts.OnClick()"); assert E("ConsumatesWindow:IsShown()")
X("Craft(182, 'TRADE_SKILL_DATA_SOURCE_CHANGED')"); assert not E("ConsumatesWindow:IsShown()") and not E("ConsumatesButton_craft:IsShown()"), "switched to another profession"
X("Craft(185)"); assert E("ConsumatesWindow:IsShown()") and E("ConsumatesButton_craft:IsShown()")
X("Craft(nil)"); assert not E("ConsumatesWindow:IsShown()")
X("ns.DB().set.craft = false ProfessionsFrame = nil ns.DB().point = keepPoint AuctionHouseFrame = nil")
X("ns.Toggle('Shopping')")
# early deaths
X("RAID = 'Hyjal Summit' for i = 1, 5 do Fire('ENCOUNTER_START') if i > 2 then Fire('PLAYER_DEAD') end Fire('ENCOUNTER_END') end Run(1)")
assert E("ns.SuggestSafe(ns.Char(), 'hyjal')")[0] is True
X("DEAD = 8 for i = 1, 10 do Fire('ENCOUNTER_START') Fire('PLAYER_DEAD') Fire('ENCOUNTER_END') end RAID = nil")
assert E("ns.SuggestSafe(ns.Char(), 'hyjal')")[0] is False, "a wipe is not an early death"
# reminders, the player's own entry stays
X("_EABR_AceDB = { profile = { forever = { customConsumables = { { itemID = 13452 }, { itemID = 5 } } } } } ns.ApplyReminder(true) list = _EABR_AceDB.profile.forever.customConsumables")
assert E("list[1].itemID") == 13452 and E("list[1].buffSpellID") is None and E("#list") == 5, E("#list")
assert E("list[3].itemID") == 274275 and E("list[3].buffSpellID") == 1293742 and E("list[3].instance") == "raid"
X("ns.ApplyReminder(false)")
assert E("#list") == 2
# food stays with EllesmereUI's own Well Fed: its use spell is only up while eating
X("keepPlan = ns.Plan ns.Plan = function() return { target = ns.Me(), rows = { { id = 250067, on = true }, { id = 13934, on = true }, { id = 249870, on = true }, { id = 12217, on = true } } } end")
X("table.insert(list, { itemID = 250067, buffSpellID = 1248400, instance = 'raid' }) ns.ApplyReminder(true)")
assert E("#list") == 3 and E("list[3].itemID") == 12217, E("#list")
X("ns.ApplyReminder(false) ns.Plan = keepPlan")

# the bank character of the same account: sees what the raider needs and mails it over
X("bags[0][1] = { 13452, 1 } bags[-1][1] = { 9206, 2 } Fire('BANKFRAME_OPENED') Run(1) Fire('BANKFRAME_CLOSED')")
B = client(BANK, dump(L))
B.execute("bags[0][1] = { 13452, 20 } bags[6][1] = { 9206, 9 } Fire('BAG_UPDATE_DELAYED') Run(1) ns.Toggle()")
assert B.eval("ns.Target()") == "Rook Marsh" and B.eval("ConsumatesWindow.buyer.label.text") == "Rook Marsh, Combat"
kinds = lambda C: {(C.eval(f"ns.Plan().groups[{i}].kind"), C.eval(f"ns.Plan().groups[{i}].name")) for i in range(1, C.eval("#ns.Plan().groups") + 1)}
assert ("Mail", "Rook Marsh") in kinds(B) and ("Bank", None) in kinds(B), kinds(B)
B.execute("SLOTS, KEEP = 1, SLOTS for b = 1, 4 do bags[b][1] = { 99, 1 } end Fire('BANKFRAME_OPENED') Run(1)")
assert B.eval("bags[6][1][2]") == 9, "no room: it stays in the bank"
B.execute("for b = 1, 4 do bags[b] = {} end SLOTS = KEEP ns.DB().set.bank = false Fire('BANKFRAME_OPENED') Run(1)")
assert B.eval("bags[6][1][2]") == 9, "switched off"
B.execute("ConsumatesWindow.foot.main.run()")
assert B.eval("bags[6][1]") is None and B.eval("C_Item.GetItemCount(9206)") == 9, "taken out of the bank"
B.execute("Fire('BANKFRAME_CLOSED') bags[6][1] = { 9206, 9 } for b = 0, 4 do for s = 1, SLOTS do if bags[b][s] and bags[b][s][1] == 9206 then bags[b][s] = nil end end end ns.DB().set.bank = true Fire('BANKFRAME_OPENED') Run(1)")
assert B.eval("bags[6][1]") is None and B.eval("C_Item.GetItemCount(9206)") == 9, "by itself, as the bank opens"
B.execute("Fire('BANKFRAME_CLOSED') Fire('BAG_UPDATE_DELAYED') SendMailFrame.shown = true Fire('MAIL_SHOW') Run(1) ConsumatesWindow.foot.main.run() Run(5) m = ClickSend() Run(1)")
got = {B.eval(f"m.items[{i}][1]"): B.eval(f"m.items[{i}][2]") for i in range(1, B.eval("#m.items") + 1)}
assert B.eval("m.to") == "Rook Marsh" and got == {13452: 5, 9206: 4} and B.eval("m.body") is None, got
assert ("Mail", "Rook Marsh") not in kinds(B), "what is on its way is not planned again"
L2 = client(RAIDER, dump(B))
assert ("Mailbox", None) in kinds(L2), "the raider sees it waiting in the mailbox"

# a mate with Alchemy: found by itself, gets an order, crafts it and sends it back
Z = client(SMITH)
Z.execute("Run(20)")
assert Z.eval("sent[1]").startswith("Q:0.1.0:Brew Smith:"), Z.eval("sent[1]")
R = client(RAIDER)
R.execute("Run(20)")
hello = Z.eval("sent[1]")
R.globals().ns.OnMessage("Consumates", hello, "CHANNEL", "Someone Else-PvE")
assert R.eval("next(ns.DB().mates)") is None, "a stranger cannot speak for a mate"
R.globals().ns.OnMessage("Consumates", hello, "CHANNEL", "Brew Smith-PvE")
assert R.eval("ns.DB().mates['Brew Smith'].items[274275]") is True
R.execute("Run(10)")
assert R.eval("sent[#sent - 2]").startswith("K:") and R.eval("sent[#sent - 1]") .startswith("S:Rook Marsh:" + R.eval("ns.Char().spec") + ":") and R.eval("sent[#sent]").startswith("N:Rook Marsh:"), "a question is answered"
assert ("Order", "Brew Smith") in kinds(R)
R.execute("ns.Toggle('Orders') ConsumatesWindow.foot.second.run()")
assert R.eval("ConsumatesCopy.box.text").startswith("CRAFT for Rook Marsh\n1x Flask") or "Mongoose" in R.eval("ConsumatesCopy.box.text")
R.execute('''bags[0] = { {13465,20}, {13466,20}, {8925,20} } Fire('BAG_UPDATE_DELAYED') SendMailFrame.shown = true Fire('MAIL_SHOW') Run(1)
ns.Toggle('Orders') ConsumatesWindow.foot.main.run() Run(8) m = ClickSend() Run(1)''')
body = R.eval("m.body")
assert R.eval("m.to") == "Brew Smith" and R.eval("m.subject") == "Consumates"
assert re.fullmatch(r"CRAFT for Rook Marsh\n6x Elixir of the Mongoose\n\nCM1:C:\w+:Rook Marsh:13452x6", body), body
items = [(R.eval(f"m.items[{i}][1]"), R.eval(f"m.items[{i}][2]")) for i in range(1, R.eval("#m.items") + 1)]
assert sorted(items) == [(8925, 6), (13465, 12), (13466, 12)], items
assert all(not (R.eval(f"ns.Plan().stats.missing[{i}].id") == 13452) for i in range(1, R.eval("#ns.Plan().stats.missing") + 1))
Z.globals().BODY = body
Z.execute('''NAMES[1] = nil inbox = { { from = "Auction", subject = "Sold", body = "x", items = {} },
  { from = "Rook Marsh", subject = "Consumates", body = BODY, items = { {13465,12}, {13466,12}, {8925,6} } } } opened = 0
Fire('MAIL_SHOW') Fire('MAIL_INBOX_UPDATE') Run(1) ns.Toggle('Orders')''')
assert Z.eval("opened") == 1, "other mails are not opened"
assert Z.eval("ns.Char().mail[13465]") is None, "an order's mats are not stock"
oid = Z.eval("next(ns.DB().orders)")[0]
Z.execute("ConsumatesWindow.foot.main.run() Run(3) Fire('BAG_UPDATE_DELAYED') Run(1)")
assert Z.eval(f"ns.DB().orders['{oid}'].state") == "got" and Z.eval("ns.Reserved()[13465]") == 12
told = Z.eval("(function() for i = #sent, 1, -1 do if sent[i]:find('^O:') then return sent[i] end end end)()")
assert told == f"O:{oid}:got"
R.globals().ns.OnMessage("Consumates", told, "CHANNEL", "Brew Smith-PvE")
assert R.eval(f"ns.DB().sent['{oid}'].state") == "got"
Z.execute("bags[0] = { { 13452, 6 } } Fire('BAG_UPDATE_DELAYED') Run(1) ConsumatesWindow.foot.main.run() Run(1) SendMailFrame.shown = true ConsumatesWindow.foot.main.run() Run(5) m = ClickSend() Run(1)")
assert Z.eval("m.to") == "Rook Marsh" and Z.eval("m.body").startswith("DONE for Rook Marsh\n6x Elixir of the Mongoose"), Z.eval("m.body")
R.globals().BODY = Z.eval("m.body")
R.execute("inbox = { { from = 'Brew Smith', subject = 'Consumates', body = BODY, items = { {13452,6} } } } Fire('MAIL_INBOX_UPDATE') Run(1)")
assert R.eval("next(ns.DB().sent)") is None and R.eval("ns.Char().mail[13452]") == 6
# COD is refused, broken mail ignored
Z.globals().BODY = body.replace(oid, "zz9")
Z.execute("crafted = nil inbox = { { from = 'Bad', subject = 'Consumates', body = BODY, cod = 99, items = { {13465,12} } }, { from = 'Bad', subject = 'Consumates', body = 'CM1:C:x:y:1x1', items = {} } } Fire('MAIL_INBOX_UPDATE') Run(1) ns.TakeMats('zz9') Run(3)")
assert Z.eval("ns.DB().orders.zz9.state") == "mail" and Z.eval("#inbox[1].items") == 1
# crafting
Z.execute("ns.DB().orders = {} bags[0] = { {13465,5}, {13466,5}, {8925,5} } Fire('BAG_UPDATE_DELAYED') Fire('MAIL_CLOSED') Fire('TRADE_SKILL_SHOW') Run(1) ns.Toggle('Shopping') ConsumatesWindow.foot.main.run()")
assert Z.eval("crafted[1]") == 17571 and Z.eval("crafted[2]") == 2, "only as many as the bags allow"
Z.execute("Fire('TRADE_SKILL_CLOSE') Fire('MERCHANT_SHOW') Run(1) ConsumatesWindow.foot.main.run()")
assert Z.eval("bought") >= 1
# version notice, sim values
R.globals().ns.OnMessage("Consumates", "K:0.2.0:Brew Smith:", "CHANNEL", "Brew Smith")
assert "0.2.0" in R.eval("printed[#printed]")
assert E("ns.IsNewer('0.10.0', '0.9.9')") and not E("ns.IsNewer('0.1.0', '0.1.0')")
X("ConsumatesSim = { ['Rook Marsh|ROGUE'] = { export = ns.Char().sim, version = '1.0.63', base = 800, Normal = 900, Cheap = 850, dps = { [13512] = 60, [13452] = 20 } } } ns.Toggle('Sim')")
assert E("ns.Plan().rows[1].id") == 13512 and E("ns.SimFor('Rook Marsh').stale") is False
X("_G.GetInventoryItemLink = function(_, i) if i == 1 then return '|Hitem:1:|h' end end Fire('PLAYER_EQUIPMENT_CHANGED') Run(1)")
assert E("ns.SimFor('Rook Marsh').stale") is True
# after a change of gear the sim values come by themselves, or a /reload is offered, once and never in combat
saved = dump(client(RAIDER))
SIM = "ConsumatesSim = { ['Rook Marsh|ROGUE'] = { export = '%s', base = 1, Normal = 2, Cheap = 1, dps = {} } }"
def session(sim, db=saved, before="", live=False):
    L = LuaRuntime(unpack_returned_tuples=True)
    L.execute(FAKE); L.execute("ME = " + RAIDER); L.execute("ConsumatesDB = " + db)
    if sim: L.execute(SIM % sim)
    if live: L.execute("LIVE = { ['Rook Marsh|ROGUE'] = { export = ConsumatesDB.chars['Rook Marsh'].sim, base = 1, Normal = 2, Cheap = 1, dps = {} } }")
    for f in FILES: L.execute("local s, n = ... ; assert(loadstring(s, n))('Consumates', ns)", (A / f).read_text(encoding="utf-8"), f)
    L.execute("Fire('PLAYER_LOGIN') Fire('PLAYER_ENTERING_WORLD') Run(5)" + before + " Run(100)")
    return L
P = session("old")
assert P.eval("popups") == 1 and P.eval("loaded") == 1
assert session("old", dump(P)).eval("popups") is None, "asked once per change"
assert session(None).eval("popups") is None, "no companion, no question"
assert session(P.eval("ns.Char().sim")).eval("popups") is None, "values fit already"
live = session("old", live=True)
assert live.eval("popups") is None and "are in" in live.eval("printed[#printed]") and live.eval("ns.SimFor('Rook Marsh').stale") is False
fight = session("old", before=" COMBAT = true")
assert fight.eval("popups") is None
fight.execute("COMBAT = false Fire('PLAYER_REGEN_ENABLED') Fire('PLAYER_REGEN_ENABLED')")
assert fight.eval("popups") == 1
# the spec: the tree with the most points; kept while talents are not readable, gone with another tree
T = client(SMITH)
def spec(lead):
    T.execute(f"ME.spec = {lead} Fire('PLAYER_TALENT_UPDATE')")
    return T.eval("ns.Char().spec")
assert (spec(2), spec("nil"), spec(3), spec(1)) == ("ENHANCEMENT", "ENHANCEMENT", "RESTORATION", None)
# shopping for a mate: Brew says what is missing, Rook buys it, keeps what is Rook's own, and mails the rest
M, K = client(SMITH), client(RAIDER)
M.execute("Run(40)"); K.execute("Run(20)")
need = M.eval("sent[#sent]")
assert need.startswith("N:Brew Smith:") and len(need) < 250, need
said = lambda text, who="Brew Smith-PvE": K.globals().ns.OnMessage("Consumates", text, "CHANNEL", who)
said(need, "Someone Else-PvE")
assert K.eval("next(ns.DB().mates)") is None
said(M.eval("ns.KnownMessage('K')")); said(need)
assert K.eval("ns.DB().mates['Brew Smith'].items[13452]") is True, "what is missing does not wipe the recipes"
K.execute("ns.Toggle('Orders')"); pick(K, "buyer", "Brew Smith")
assert K.eval("ConsumatesWindow.buyer.label.text") == "Brew Smith" and K.eval("ConsumatesWindow.raid.shown") is False
need_of = lambda id: K.eval(f"(function() for _, r in ipairs(ns.MatePlan('Brew Smith').rows) do if r.id == {id} then return r.need end end end)()")
sent_to = lambda: K.eval("(function() for _, g in ipairs(ns.MatePlan('Brew Smith').groups) do if g.kind == 'Mail' then return g.rows[1].id, g.rows[1].n, #g.rows end end end)()")
assert need_of(9206) == 6 and sent_to() is None
K.execute("bags[0] = { { 9206, 6 } } Fire('BAG_UPDATE_DELAYED') Run(1)")
assert sent_to() is None, "my own elixirs stay mine"
K.execute("bags[0] = { { 9206, 6 } } bags[7] = { { 9206, 4 } } Fire('BAG_UPDATE_DELAYED') SendMailFrame.shown = true Fire('MAIL_SHOW') Run(1)")
assert sent_to() == (9206, 4, 1)
K.execute("ConsumatesWindow.foot.main.run() Run(5) m = ClickSend() Fire('BAG_UPDATE_DELAYED') Run(1)")
assert K.eval("m.to") == "Brew Smith" and K.eval("m.items[1][2]") == 4 and K.eval("ns.DB().mates['Brew Smith'].mail[9206]") == 4
assert sent_to() is None and K.eval("ConsumatesDB.chars['Brew Smith']") is None
said(need.replace("73qx6", "73qx2"))
assert need_of(9206) == 2 and K.eval("ns.DB().mates['Brew Smith'].mail[9206]") is None, "arrived: no longer on its way"
said("N:Brew Smith:73qx999,1x5,zzzzzzx2,x"); assert K.eval("#ns.DB().mates['Brew Smith'].need") == 0, "nonsense is ignored"
pick(K, "buyer", "Rook Marsh, Combat")
assert K.eval("ConsumatesWindow.raid.shown") is True
K.execute("ns.DB().set.share = false"); assert K.eval("ns.NeedMessage()") == "N:Rook Marsh:"
# stones follow the weapons
def weapons(main, off):
    K.execute(f"WEAPON = {{ [1] = {main}, [2] = {off} }} GetInventoryItemLink = function(_, i) return i == 16 and '|Hitem:1:|h' or i == 17 and '|Hitem:2:|h' or nil end Fire('PLAYER_EQUIPMENT_CHANGED') Run(1)")
    return K.eval("(function() local n = {} for _, r in ipairs(ns.Plan().rows) do n[r.id] = r.need end return n[12404], n[12643] end)()")
assert (weapons(15, 7), weapons(4, 7), weapons(4, 13)) == ((16, None), (8, 8), (None, 16))
assert ",12643:16:16" in K.eval("ns.Char().sim") and "12404" not in K.eval("ns.Char().sim")
# an oil takes the stone's place in the sim; a second click leaves nothing behind; old leftovers go once
SH = client(SMITH)
assert ',12404:8:8,3824:0:0,20750:0:0,18262:0:0' in SH.eval('ns.Char().sim') and '12643' not in SH.eval('ns.Char().sim'), SH.eval('ns.Char().sim')
SH.execute("ns.Toggle('Shopping') for _, b in ipairs(ConsumatesWindow.slots) do if b.item == 13452 then slot = b end end slot.scripts.OnClick(slot)"); assert SH.eval('ns.Char().off.Normal[13452]') is True
SH.execute('slot.scripts.OnClick(slot)'); assert SH.eval('ns.Char().off.Normal[13452] == nil')
SH.execute("ns.DB().worth = nil ns.Char().off.Normal = { [12217] = false, [13452] = true, flask = false, [279967] = false } Fire('PLAYER_LOGIN')")
assert SH.eval('(function() local o = ns.Char().off.Normal return o[12217] == nil and o[13452] and o.flask == false and o[279967] == false end)()')
# with the profession window open a click on something to craft shows its recipe
C = client(SMITH)
C.execute("""ns.Char().recipes[13452] = true PRICES[13452] = 9000000 Fire('TRADE_SKILL_SHOW') ns.Toggle('Shopping') Run(1)
for _, f in ipairs(allframes()) do if f.run and f.item == 13452 and f.shown ~= false and f.left and f.tip == 'Click to open the recipe' then f.run() break end end""")
assert C.eval("recipeShown and recipeShown[1]") == C.eval("ns.Recipes[13452].spell") and C.eval("recipeShown[2]") == 2485 and C.eval("crafted") is None, "shown, not crafted"
C.execute("Fire('TRADE_SKILL_CLOSE') Fire('BANKFRAME_OPENED') Run(1)"); assert C.eval("ns.Place()") == "Bank"
C.execute("ProfessionsFrame = CreateFrame('Frame')"); assert C.eval("ns.Place()") == "Craft" and C.eval("ns.AtBank()"), "a bank that never said it closed"
# campfire: learned by itself, a group of its own, a click opens its recipe, mates do not hear of it
F = client(RAIDER)
F.execute("ME.spells = { [1229745] = true } Fire('TRADE_SKILL_SHOW') Fire('TRADE_SKILL_LIST_UPDATE') ns.ReadRecipes() ns.Toggle('Shopping') Run(1)")
assert F.eval("(function() for _, g in ipairs(ns.Plan().groups) do if g.kind == 'Campfire' then return 1 end end end)()") is None, "off until ticked"
F.execute("for _, b in ipairs(ConsumatesWindow.slots) do if b.item == 279967 then b.scripts.OnClick(b) end end Run(1)")
assert F.eval("ns.Char().off.Normal[279967]") is False and F.eval("ns.Char().off.Cheap[279967]") is False, "whatever the budget"
assert F.eval("ns.Char().recipes[279967]") is True and F.eval("ns.ForRaid(279967)") and not F.eval("ns.ForRaid(279956)")
assert F.eval("(function() for _, g in ipairs(ns.Plan().groups) do if g.kind == 'Campfire' then return #g.rows, g.rows[1].id end end end)()") == (1, 279967)
F.execute("for _, f in ipairs(allframes()) do if f.run and f.item == 279967 and f.shown ~= false and f.left and f.tip == 'Click to open the recipe' then f.run() break end end")
assert F.eval("recipeShown[1]") == 1229745
assert F.eval("ns.KnownMessage('K')").endswith(":") and F.eval("ns.Base36(279967)") not in F.eval("ns.NeedMessage()")
F.execute("ns.DB().set.learn = true ns.Toggle('Recipes') Run(1) ns.Plan()")
# one craft makes two Shadow Oils: the list says how often to craft
O = client('{ "Rook", "Marsh", class = "SHAMAN", level = 60, spec = 2, alchemy = 300 }')
O.execute("ns.SimFor = function() return { dps = { [12404] = 1, [3824] = 5000 }, Normal = 800 } end ns.Char().recipes[3824] = true PRICES[3824], PRICES[3818], PRICES[3369] = 900000, 100, 100 ns.Toggle('Shopping') Run(1)")
assert O.eval("(function() for _, f in ipairs(allframes()) do if f.item == 3824 and f.shown ~= false and f.mid and f.mid.text ~= '' then return f.left.text, f.mid.text end end end)()")[1] == "craft 4x"
# a group of its own in Baganator's bags
G = client(RAIDER)
G.execute("Baganator = { API = { RegisterItemSetSource = function(label, id, info, names) set, sets = info, names end } } ns.Start()")
assert G.eval("sets()[1]") == "Raid Consumables" and G.eval("set(nil, nil, 'item:13452')[1].name") == "Raid Consumables"
assert G.eval("set(nil, nil, 'item:8831')") is None and G.eval("set(nil, nil, 'item:3824')") is None and G.eval("set(nil, nil, nil)") is None, "no herbs, nothing of other specs"
# a vendor with recipes: only missing ones, what this character needs first, each with its own button
V = client('{ "Rook", "Marsh", class = "SHAMAN", level = 60, spec = 2 }')
V.execute("""STOCK = { 250381, 250369, 250377, 13501, 13519, 250371 } LOCKED, FAVOR, orders = {}, 500, {}
MerchantFrame = CreateFrame('Frame')
GetMerchantNumItems = function() return #STOCK end
GetMerchantItemID = function(i) return STOCK[i] end
GetMoney = function() return 10000 end
GetMerchantItemCostInfo = function(i) return STOCK[i] == 13501 and 0 or 1 end
GetMerchantItemCostItem = function(i) return nil, 120, 'favor', "Merchant's Favor" end
C_CurrencyInfo = { GetCurrencyInfoFromLink = function() return { quantity = FAVOR } end }
C_MerchantFrame = { GetItemInfo = function(i) return { price = STOCK[i] == 13501 and 30000 or 0, stackCount = 1, numAvailable = -1, isPurchasable = not LOCKED[STOCK[i]] } end }
BuyMerchantItem = function(i, n) assert(n == nil) orders[#orders + 1] = STOCK[i] end
ns.Char().recipes = { [250335] = true } ns.Char().skills = { Alchemy = 299 }
function rows() local t = {} for _, b in ipairs(ConsumatesVendor.rows) do if b.shown then t[#t + 1] = b.row.scroll .. ':' .. (b.row.why or 'ok') end end return table.concat(t, ' ') end
LOCKED[250369] = true Fire('MERCHANT_SHOW') Run(1)""")
assert V.eval("rows()").split()[0] == "250377:ok", V.eval("rows()")
use = lambda i: V.eval(f"(function() local t = {{}} for _, u in ipairs(ns.RecipeUse({i})) do t[#t + 1] = u.text end return table.concat(t, '; ') end)()")
assert use(250341) == "For you; For Restoration Shamans" and use(250333) == "For Restoration Shamans" and use(250335) == "For staying alive, any class", use(250341)
V.execute("ns.Char().profile = 'Cheap' ConsumatesSim = { ['Rook Marsh|ENHANCEMENT'] = { dps = { [250341] = 1.4 } } }")
assert use(250341).startswith("For you, +1.4 DPS"), "a recipe is for good, whatever the budget says today"
V.eval("ns").OnMessage("Consumates", "S:Fen Harrow:ROGUE:", "CHANNEL", "Fen Harrow"); V.eval("ns").OnMessage("Consumates", "S:Some One:ROGUE:", "CHANNEL", "Fen Harrow")
assert use(250943) == "For Fen Harrow", "the vendor has one for rogues too"
V.eval("ns").OnMessage("Consumates", f"S:Fen Harrow:ROGUE:{V.eval('ns.Base36(250943)')}x105,zzzx3,1x99999,x", "CHANNEL", "Fen Harrow")
assert use(250943) == "For Fen Harrow, +10.5 DPS" and V.eval("(function() local n = 0 for _ in pairs(ns.DB().mates['Fen Harrow'].dps) do n = n + 1 end return n end)()") == 1, use(250943)
V.eval("ns").OnMessage("Consumates", "S:Fen Harrow:ROGUE:", "CHANNEL", "Fen Harrow")
V.execute("KEEP = ConsumatesSim ConsumatesSim = { ['Rook Marsh|ENHANCEMENT'] = { dps = {} } } for i = 1, 40 do ConsumatesSim['Rook Marsh|ENHANCEMENT'].dps[250000 + i] = i end ConsumatesSim['Rook Marsh|ENHANCEMENT'].dps[13454] = -3")
play = V.eval("ns.PlayMessage()"); assert 230 < len(play) <= 250 and play.startswith("S:Rook Marsh:ENHANCEMENT:" + V.eval("ns.Base36(250040)") + "x400,"), play
V.execute("ConsumatesSim = KEEP")
assert use(13934) == "For Fen Harrow" and "For Fen Harrow" in use(13452), use(13452)
V.execute("ns.Toggle('Recipes') Run(1)")
assert sorted(V.eval("rows()").split()[1:]) == sorted(["13501:" + V.eval("ns.Money(20000)"), "short", "13519:Alchemy", "300", "250369:Locked"]), V.eval("rows()")
assert V.eval("ConsumatesVendor.rows[1].price.text").startswith("120")
V.execute("local b = ConsumatesVendor.rows[1].buy table.remove(STOCK, 1) b.scripts.OnClick(b) b.scripts.OnClick(b)")
assert V.eval("#orders") == 1 and V.eval("orders[1]") == 250377, "one purchase, also after the list moved"
V.execute("bags[0] = { { 250377, 1 } } Fire('BAG_UPDATE_DELAYED') Run(1)"); assert "250377" not in V.eval("rows()"), "bought"
V.execute("FAVOR = 10 LOCKED = {} bags[0] = {} Fire('BAG_UPDATE_DELAYED') Run(5)"); assert "250377:110 short" in V.eval("rows()")
V.execute("FAVOR = 300 STOCK = { 250369, 250371, 250377 } ns.Char().recipes = {} ns.Changed() Run(1)")
assert V.eval("ConsumatesVendor.budget.text") == "You have 300, enough for 2 of 3, 60 short" and V.eval("rows()").count(":ok") == 3, V.eval("ConsumatesVendor.budget.text")
V.execute("FAVOR = 360 ns.Changed() Run(1)"); assert V.eval("ConsumatesVendor.budget.text") == "You have 360, enough for all 3"
V.execute("STOCK = { 13501 } ns.Changed() Run(1)"); assert V.eval("ConsumatesVendor.budget.text == 'You have ' .. ns.Money(10000) .. ', ' .. ns.Money(20000) .. ' short'")
V.execute("MerchantFrame:Hide() Fire('MERCHANT_CLOSED') Run(1)"); assert V.eval("ConsumatesVendor.shown") is False and V.eval("#orders") == 1
# overlapping windows: each one comes to the front when opened and when clicked
V.execute("ns.Toggle('Shopping')")
for name in ("ConsumatesWindow", "ConsumatesVendor"):
    V.execute(f"was = {name}.raised {name}.scripts.OnShow({name})"); assert V.eval(f"{name}.toplevel and {name}.raised == was + 1"), name
# what HerbRun may not sell: this shaman makes Mongoose and Natural Precision
K = client(SMITH)
K.execute("ns.DB().raid = 'hyjal' keep, uses = ConsumatesAPI.Keep(1)")
flask, need = K.eval("ns.Plan().rows[1].id"), K.eval("ns.Plan().rows[1].need")
assert flask == 13512 and need == 2, "nobody here can brew it, its herbs are kept all the same"
assert K.eval("keep[13463]") == 40 and K.eval("keep[13468]") == 2 and K.eval("keep[13466]") == 12 and K.eval("keep[13465]") == 12 + 12, "flask and Mongoose"
assert K.eval("keep[248821] == nil and keep[8846] == nil"), "no other flask, nothing for a recipe nobody has"
K.execute("bags[0] = { { 13512, 1 }, { 13463, 50 } } bags[-1] = { { 13463, 15 } } Fire('BANKFRAME_OPENED') Run(1) keep, uses, stored = ConsumatesAPI.Keep(2)")
assert K.eval("stored[13463] == ns.Char().bank[13463] and stored[13463] > 0")
assert K.eval("keep[13463]") == 3 * 20 - K.eval("ns.Char().bank[13463] or 0"), "less the finished flask and what the bank has"
assert K.eval("uses[13463][1].id == 13512 and uses[13463][1].n == 3 and uses[13463][1].mats == 60")
K.execute("PRICES[13452] = 100 keep = ConsumatesAPI.Keep(1)"); assert K.eval("keep[13466]") is None, "cheaper to buy than its herbs bring"
K.execute("keep = ConsumatesAPI.Keep(0)"); assert K.eval("next(keep)") is None
assert client(BANK).eval("ConsumatesAPI.Keep(4)") is None
# Ankhs: always 5, first in the strip and by name, not simmed and not for mates
K = client(SMITH)
row = "(function() for _, r in ipairs(ns.Plan().rows) do if r.id == 17030 then return r.need end end end)()"
K.execute("ns.Char().hours = 2 ns.Char().profile = 'Cheap' ns.DB().raid = 'onyxia'"); assert K.eval(row) == 5, "whatever the raid"
K.execute("bags[0] = { { 17030, 2 } } NAMES[17030] = 'Ankh' ZONE = 'Area 1637' Fire('BAG_UPDATE_DELAYED') Fire('ZONE_CHANGED_NEW_AREA') Run(1)")
assert K.eval("ConsumatesStrip.shown and ConsumatesStrip.icons[1].row.id") == 17030 and K.eval("ConsumatesStrip.label.text").startswith("|cffffc46b3 Ankh missing|r, "), K.eval("ConsumatesStrip.label.text")
assert "17030" not in K.eval("ns.Char().sim") and K.eval("(function() for _, m in ipairs(ns.Plan().stats.missing) do if m.id == 17030 then return 1 end end end)()") is None
assert K.eval("(function() for _, g in ipairs(ns.Plan().groups) do for _, r in ipairs(g.rows) do if r.id == 17030 then return g.kind .. r.n .. ':' .. r.cost end end end end)()") == "Vendor3:6000"
K.execute("bags[0] = { { 17030, 5 } } Fire('BAG_UPDATE_DELAYED') Run(1)"); assert "Ankh" not in K.eval("ConsumatesStrip.label.text"), "enough"
K.execute("bags[0] = {} bags[6] = { { 17030, 5 } } ns.DB().set.bank = false Fire('BANKFRAME_OPENED') Run(1)")
assert K.eval("ConsumatesStrip.label.text").startswith("|cffffc46b5 Ankh missing|r"), "in the bank they do not help"
assert client(RAIDER).eval(row) is None, "shamans only"
# the way to the vendors: the order, one item with a click, the next one after buying, never someone else's pin
R = client(SMITH); Q = R.eval
def stops(ids, x, y, city=1454): return [v[3] for v in Q(f"(ns.VendorStops({{{ids}}}, ns.Vendors[{city}], {x}, {y}))").values()]
assert stops("17030", .45, .56) == ["Horthus"] and stops("17030", .46, .41) == ["Magenius"], "the nearest"
assert stops("3371, 8925, 18256", .5, .8) == ["Shimra"], "one vendor for all of it"
assert stops("17030, 8925", .56, .33) == ["Kor'geld", "Magenius"] and stops("17030, 8925", .45, .57)[0] == "Horthus", "in the order of the way"
for city in Q("ns.Vendors"):
    assert len(stops("3371, 3372, 8925, 18256, 159, 2320, 4470, 17030", .5, .5, city)) >= 2, city
assert Q("select(2, ns.VendorStops({ 1 }, ns.Vendors[1454], 0, 0))[1]") == 1
R.execute("""NAMES[17030], NAMES[8925], NAMES[3371] = 'Ankh', 'Crystal Vial', 'Empty Vial'
WANT = { 17030, 8925 } PLAN = function() local rows = {} for _, id in ipairs(WANT) do rows[#rows + 1] = { id = id } end return { groups = { { kind = 'Vendor', rows = rows } } } end
MAP = 1 ns.StartRoute(WANT, PLAN)"""); assert Q("pin") is None and "capital" in Q("printed[#printed]")
R.execute("MAP, AT = 1454, { .56, .33 } ns.StartRoute({ 17030, 8925 }, PLAN) Run(1)")
assert Q("pin.position.x") == 0.5605 and "Kor'geld, Alchemy Supplies (Crystal Vial)" in Q("printed[#printed]"), Q("printed[#printed]")
R.execute("COMBAT = true WANT = { 17030 } AT = { .56, .34 } ns.Changed() Run(1)"); assert Q("pin.position.x") == 0.5605
R.execute("COMBAT = false ns.Changed() Run(1)"); assert "Reagents Vendor (Ankh)" in Q("printed[#printed]") and Q("pin.position.x") < 0.47
R.execute("WANT = {} ns.Changed() Run(1)"); assert Q("pin") is None and Q("ns.NextVendor()") is None and "last vendor" in Q("printed[#printed]")
R.execute("WANT = { 17030 } ns.StartRoute({ 17030 }, PLAN) pin = UiMapPoint.CreateFromCoordinates(1454, .1, .1) ns.StopRoute() Run(1)"); assert Q("pin.position.x") == 0.1
# in the window: who sells it, a click on the item, the button; the auction house keeps its own
R.execute("pin = nil ns.Toggle('Shopping') Run(1)")
LINE = "(function() for _, f in ipairs(allframes()) do if f.item == 17030 and f.run and f.left and f.shown ~= false then return f end end end)()"
assert "Sold by" in Q(LINE + ".tip") and "Reagents Vendor in Map 1454" in Q(LINE + ".tip") and "Click for the way" in Q(LINE + ".tip")
R.execute(LINE.join(["local f = ", " f.run() Run(1)"])); assert Q("ns.NextVendor()[4]") == "Reagents Vendor" and Q("ConsumatesWindow.foot.main.label.text") == "Stop route"
R.execute("ConsumatesWindow.foot.main.run() Run(1)"); assert Q("pin") is None and Q("ConsumatesWindow.foot.main.label.text") == "Vendor route"
R.execute("Fire('AUCTION_HOUSE_SHOW') Run(1)"); assert Q("ConsumatesWindow.foot.main.label.text") == "Search all" and Q("ConsumatesWindow.foot.second.label.text") == "Vendor route"
R.execute("ConsumatesWindow.foot.second.run() Fire('AUCTION_HOUSE_CLOSED') Run(1)"); assert Q("ns.NextVendor()") is not None and Q("pin") is not None
R.execute("ns.StopRoute() MAP = 1 Run(1)"); assert Q("ConsumatesWindow.foot.main.shown") is False and "Click" not in Q("(function() for _, f in ipairs(allframes()) do if f.item == 17030 and f.left and f.shown ~= false then return f.tip end end end)()")
# a low character without any raider
N = client(BANK)
N.execute("ns.Toggle() ns.Toggle('Orders') ns.Toggle('Options') ns.Toggle('Recipes') ns.Toggle('Sim')")
print("client ok")
