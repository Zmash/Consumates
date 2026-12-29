-- The way to the vendors: a map pin on the next one, moved on as soon as its things are bought. PathLab follows the pin.
local _, ns = ...

-- Vendors to visit, in order, for all items at the shortest way. vendors as in ns.Vendors, x and y: where to start.
-- Items nobody here sells come back as second value. shortcut: straight lines, walls do not count.
function ns.VendorStops(ids, vendors, x, y)
	local need, open, missing = {}, 0, {}
	for _, id in ipairs(ids) do
		local sold = false
		for _, v in ipairs(vendors) do for _, item in ipairs(v[5]) do sold = sold or item == id end end
		if not sold then missing[#missing + 1] = id
		elseif not need[id] then need[id], open = true, open + 1 end
	end
	local best, least, path = {}, math.huge, {}
	local function go(px, py, way, left)
		if way >= least then return end
		if left == 0 then
			least, best = way, { unpack(path) }
			return
		end
		for _, v in ipairs(vendors) do
			local got = {}
			for _, item in ipairs(v[5]) do if need[item] then got[#got + 1] = item end end
			if #got > 0 then
				for _, item in ipairs(got) do need[item] = nil end
				path[#path + 1] = v
				local dx, dy = (v[1] - px) * 1.5, v[2] - py -- maps are 3 to 2
				go(v[1], v[2], way + math.sqrt(dx * dx + dy * dy), left - #got)
				path[#path] = nil
				for _, item in ipairs(got) do need[item] = true end
			end
		end
	end
	go(x, y, 0, open)
	return best, missing
end

local function position(map)
	local p = map and C_Map.GetPlayerMapPosition(map, "player")
	if p then return p:GetXY() end
end

-- The city's map if the player is in one
function ns.VendorCity()
	local map = C_Map.GetBestMapForUnit("player")
	return map and ns.Vendors[map] and map or nil
end

-- Who sells it: the nearest one here, elsewhere one in Orgrimmar or Stormwind. Returns the vendor and the city's name.
function ns.Seller(id)
	local map = ns.VendorCity() or UnitFactionGroup("player") == "Alliance" and 1453 or 1454
	local x, y = position(map)
	local stop = ns.VendorStops({ id }, ns.Vendors[map], x or 0.5, y or 0.5)[1]
	local info = stop and C_Map.GetMapInfo(map)
	return stop, info and info.name
end

local route -- { map, ids = still to buy, plan = function, next = vendor, pinned = vendor }
function ns.NextVendor() return route and route.next end

function ns.StopRoute()
	if not route then return end
	local pin, at = C_Map.GetUserWaypoint(), route.pinned
	if pin and at and pin.uiMapID == route.map and math.abs(pin.position.x - at[1]) < 0.001 and math.abs(pin.position.y - at[2]) < 0.001 then
		C_Map.ClearUserWaypoint() -- only our own
	end
	route = nil
	ns.Changed()
end

local function setPin()
	local to = route.next
	if route.pinned == to or InCombatLockdown() then return end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(route.map, to[1], to[2]))
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
	route.pinned = to
	local names = {}
	for _, id in ipairs(to[5]) do if tContains(route.ids, id) then names[#names + 1] = ns.Name(id) end end
	ns.Print(("Next: %s, %s (%s)"):format(to[3], to[4], table.concat(names, ", ")))
end

local function aim()
	local x, y = position(route.map)
	if not x and route.next then x, y = route.next[1], route.next[2] end
	route.next = ns.VendorStops(route.ids, ns.Vendors[route.map], x or 0.5, y or 0.5)[1]
	setPin()
end

-- getPlan: the list they are bought for, asked again after every purchase
function ns.StartRoute(ids, getPlan)
	if InCombatLockdown() then return ns.Print("Not in combat.") end
	local map = ns.VendorCity()
	if not map then return ns.Print("The way to a vendor works in the capital cities.") end
	local stops, missing = ns.VendorStops(ids, ns.Vendors[map], 0.5, 0.5)
	for _, id in ipairs(missing) do ns.Print("Nobody here sells " .. ns.Name(id) .. ".") end
	if #stops == 0 then return end
	local here = {}
	for _, id in ipairs(ids) do if not tContains(missing, id) then here[#here + 1] = id end end
	route = { map = map, ids = here, plan = getPlan }
	aim()
	ns.Changed()
end

ns.OnChange(function()
	if not route then return end
	local plan, want, left = route.plan(), {}, {}
	for _, g in ipairs(plan and plan.groups or {}) do
		if g.kind == "Vendor" then for _, r in ipairs(g.rows) do want[r.id] = true end end
	end
	for _, id in ipairs(route.ids) do if want[id] then left[#left + 1] = id end end
	if #left == 0 then
		ns.StopRoute()
		return ns.Print("That was the last vendor.")
	end
	if #left < #route.ids then
		route.ids = left
		aim()
	else setPin() end -- if a fight was in the way
end)
