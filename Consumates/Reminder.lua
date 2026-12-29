-- Sets up EllesmereUI's AuraBuff Reminders from the current list, for raids only.
-- Every item becomes one of its custom consumables (item and buff), so flask, elixirs and
-- chili all work the same way. Whatever the player added there stays untouched.
local _, ns = ...

-- Nutritious Food and Drink: up only while eating, the buff after it is Well Fed, which EllesmereUI reminds of itself
local EATING = { [1248400] = true, [1249515] = true, [1249925] = true }

local function settings()
	local ui = _G._EABR_AceDB
	return ui and ui.profile and ui.profile.forever
end

function ns.ApplyReminder(on)
	local fo, db = settings(), ns.DB()
	if not fo then return ns.Print("EllesmereUI AuraBuff Reminders is not loaded.") end
	if InCombatLockdown() then return ns.Print("Not in combat.") end
	fo.customConsumables = fo.customConsumables or {}
	local list, mine = fo.customConsumables, db.reminderItems or {}
	for i = #list, 1, -1 do
		if mine[list[i].itemID] or EATING[list[i].buffSpellID or 0] then table.remove(list, i) end
	end
	db.reminderItems = nil
	if on then
		local taken, added, plan = {}, {}, ns.Plan()
		for _, e in ipairs(list) do taken[e.itemID] = true end
		for _, row in ipairs(plan and plan.target == ns.Me() and plan.rows or {}) do
			if row.on and ns.Buff[row.id] and not EATING[ns.Buff[row.id]] and not taken[row.id] then
				table.insert(list, { itemID = row.id, buffSpellID = ns.Buff[row.id], instance = "raid" })
				added[row.id] = true
			end
		end
		db.reminderItems = added
	end
	db.set.reminder = on
	if _G._EABR_RequestRefresh then _G._EABR_RequestRefresh() end
end

-- The list changed (raid, profile, spec): keep the reminders in step, outside of combat
local last
ns.OnChange(function()
	local db = ns.DB()
	if not (db.set.reminder and settings()) or InCombatLockdown() then return end
	local plan, ids = ns.Plan(), {}
	if not plan or plan.target ~= ns.Me() then return end
	for _, row in ipairs(plan.rows) do if row.on then ids[#ids + 1] = row.id end end
	local key = table.concat(ids, ",")
	if key ~= last then
		last = key
		ns.ApplyReminder(true)
	end
end)
