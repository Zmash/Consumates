-- One place beside the auction house, shared by HerbRun, Consumates and StormScore: a tab each, one window at a time.
-- The same file lies in all three add-ons, each runs without the others. Change it in one: copy it to the rest, raise VERSION.
local VERSION = 1
local Dock = ZmashAuctionDock or { tabs = {} }
if (Dock.version or 0) >= VERSION then return end
Dock.version = VERSION
ZmashAuctionDock = Dock

local BAR, GAP, WAIT = 26, 4, 0.5 -- WAIT: seconds for all add-ons to say whether they have something to show

local function house() return AuctionHouseFrame and AuctionHouseFrame:IsShown() and AuctionHouseFrame or nil end
local function accent()
	if EllesmereUI and EllesmereUI.GetAccentColor then return EllesmereUI.GetAccentColor() end
	return 12 / 255, 210 / 255, 157 / 255
end

-- tab: key, order, label, open() shows its window, frame() is that window or nil, db() is where it saves
function Dock:Add(tab)
	self.tabs[#self.tabs + 1] = tab
	table.sort(self.tabs, function(a, b) return a.order < b.order end)
end

local function find(key)
	for _, tab in ipairs(Dock.tabs) do if tab.key == key then return tab end end
end

-- Place and last tab lie with every add-on, so any one of them is enough; the newest counts
local function saved()
	local best
	for _, tab in ipairs(Dock.tabs) do
		local s = tab.db().auctionDock
		if s and (not best or s.at > best.at) then best = s end
	end
	return best or { x = GAP, y = 0, at = 0 }
end
local function save(x, y, last)
	for _, tab in ipairs(Dock.tabs) do tab.db().auctionDock = { x = x, y = y, last = last, at = time() } end
end

local function place()
	local s = saved()
	Dock.bar:ClearAllPoints()
	Dock.bar:SetPoint("TOPLEFT", house(), "TOPRIGHT", s.x, s.y)
end

local function startDrag() Dock.bar:StartMoving() end
local function stopDrag()
	local bar, ah = Dock.bar, house()
	bar:StopMovingOrSizing()
	local left, top = bar:GetLeft(), bar:GetTop() -- before the points go: without them a frame has no place
	if not (ah and left and top) then return end
	local scale = ah:GetEffectiveScale() / bar:GetEffectiveScale()
	save(left - ah:GetRight() * scale, top - ah:GetTop() * scale, saved().last)
	place()
end

local function draggable(f)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", startDrag)
	f:SetScript("OnDragStop", stopDrag)
end

local function button(i)
	local b = CreateFrame("Button", nil, Dock.bar)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetHeight(2)
	b.line:SetPoint("TOPLEFT")
	b.line:SetPoint("TOPRIGHT")
	if EllesmereUI and EllesmereUI.MakeFont then
		b.label = EllesmereUI.MakeFont(b, 12, nil, 1, 1, 1)
	else
		b.label = b:CreateFontString(nil, "OVERLAY")
		b.label:SetFont(STANDARD_TEXT_FONT, 12, "")
	end
	b.label:SetPoint("CENTER")
	b:SetScript("OnClick", function(self)
		if Dock.current == self.key then return end
		local s = saved()
		save(s.x, s.y, self.key)
		find(self.key).open()
	end)
	b:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1, 1) end)
	b:SetScript("OnLeave", function(self) self.label:SetTextColor(1, 1, 1, self.key == Dock.current and 1 or 0.53) end)
	draggable(b)
	Dock.buttons[i] = b
	return b
end

local function draw(frame)
	local bar, n, width = Dock.bar, #Dock.tabs, frame:GetWidth()
	local height = n > 1 and BAR or 1 -- alone there is nothing to switch, the bar only holds the place
	bar:SetSize(width, height)
	bar:SetClampRectInsets(0, 0, 0, -frame:GetHeight()) -- the window below stays on the screen too
	for i, tab in ipairs(Dock.tabs) do
		local b = Dock.buttons[i] or button(i)
		local on = tab.key == Dock.current
		b.key = tab.key
		b:SetSize(width / n - 1, height)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", (i - 1) * width / n, 0)
		b.label:SetText(tab.label)
		b.label:SetTextColor(1, 1, 1, on and 1 or 0.53)
		b.bg:SetColorTexture(0.077, 0.068, 0.058, on and 0.97 or 0.75)
		local r, g, bl = accent()
		b.line:SetColorTexture(r, g, bl, on and 0.85 or 0)
		b:SetShown(n > 1)
	end
end

-- Called by an add-on once its window is shown. False away from the auction house: the window goes where it always does.
function Dock:Take(key)
	if not house() then return false end
	if not self.bar then
		self.bar, self.buttons = CreateFrame("Frame", nil, UIParent), {}
		self.bar:SetFrameStrata("HIGH")
		self.bar:SetMovable(true)
		self.bar:SetClampedToScreen(true)
		draggable(self.bar)
	end
	self.current = key -- first: hiding the others is then no closing
	for _, tab in ipairs(self.tabs) do
		local other = tab.key ~= key and tab.frame()
		if other and other:IsShown() then other:Hide() end
	end
	local tab = find(key)
	local frame = tab.frame()
	if not tab.hooked then
		tab.hooked = true
		frame:HookScript("OnHide", function()
			if frame:IsShown() or Dock.current ~= tab.key then return end -- Alt+Z hides everything, that is no closing
			Dock.current, Dock.closed = nil, true
			Dock.bar:Hide()
		end)
		frame:HookScript("OnSizeChanged", function() if Dock.current == tab.key then draw(frame) end end)
	end
	draw(frame)
	place()
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", self.bar, #self.tabs > 1 and "BOTTOMLEFT" or "TOPLEFT")
	self.bar:Show()
	return true
end

function Dock:Holds(frame)
	local tab = self.current and find(self.current)
	return tab and tab.frame() == frame or false
end

-- For the windows' own OnDragStart and OnDragStop: true if the whole place moved instead
function Dock:Drag(frame)
	if not self:Holds(frame) then return false end
	startDrag()
	return true
end
function Dock:Drop(frame)
	if not self:Holds(frame) then return false end
	stopDrag()
	return true
end

-- An add-on would open by itself: the tab used last goes first, then the order. Closed by hand it stays closed.
function Dock:Offer(key)
	if self.current or self.closed then return end
	if self.offers then self.offers[key] = true return end
	self.offers = { [key] = true }
	C_Timer.After(WAIT, function()
		local offers = self.offers
		self.offers = nil
		if not offers or not house() or self.current or self.closed then return end
		local last = saved().last
		if last and offers[last] and find(last) then return find(last).open() end
		for _, tab in ipairs(self.tabs) do if offers[tab.key] then return tab.open() end end
	end)
end

function Dock:Reset()
	self.current, self.closed, self.offers = nil, nil, nil
	if self.bar then self.bar:Hide() end
end

Dock.events = Dock.events or CreateFrame("Frame")
Dock.events:RegisterEvent("AUCTION_HOUSE_CLOSED")
Dock.events:SetScript("OnEvent", function() Dock:Reset() end)
