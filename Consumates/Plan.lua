-- The shopping list itself: pure functions, no game calls, so tests can run them.
local _, ns = ...

for id, recipe in pairs(ns.Camp) do ns.Recipes[id] = recipe end -- made like the rest, but without a profession to learn here

local CLOSE, CLOSE_SHARE = 3, 0.005 -- DPS, or share of the simmed total: flasks this close count as equal

-- Damage: most DPS. Safe: most health first. Among flasks that are about as good, the cheapest one.
-- total: the raider's simmed DPS, if known
function ns.PickFlask(spec, raid, focus, price, sim, total)
	local options, health, dps = {}, 0, 0
	for _, flask in ipairs(ns.Flasks) do
		local id = flask[1]
		if (flask.healer or false) == (spec == "RESTORATION") or flask.health >= 1200 then
			local o = { id = id, dps = 0, cost = price(id) or math.huge, health = focus == "Safe" and flask.health or 0 }
			if not flask.natural or raid.natural then o.dps = (sim or { [id] = flask.dps[spec] })[id] or 0 end
			-- Safe inside Hyjal: a Natural flask's 300 health counts like the big one, it brings damage too
			if raid.natural and spec ~= "RESTORATION" then o.health = math.min(o.health, 300) end
			options[#options + 1] = o
			health = math.max(health, o.health)
		end
	end
	for _, o in ipairs(options) do if o.health == health then dps = math.max(dps, o.dps) end end
	local close, best = total and total * CLOSE_SHARE or CLOSE, nil
	for _, o in ipairs(options) do
		if o.health == health and o.dps >= dps - close and (not best or o.cost < best.cost or (o.cost == best.cost and o.dps > best.dps)) then best = o end
	end
	return best and best.id
end

-- What a raid of an item costs in gold, nil without a price. Per four hours: a shorter raid needs less but gains for less long.
local function raidGold(id, amount, price)
	local p = price(id)
	return p and p * amount / 10000
end

-- Of items that exclude each other, the one with the most DPS left after a point off for every gold it costs
local GOLD_PER_DPS = 1
function ns.PickSwap(list, group, cheap, stones, price, sim)
	local first, best, most
	for _, e in ipairs(list) do
		local amount = e.swap == group and ns.Amount(e[1], cheap and e[3] or e[2], stones) or 0
		if amount > 0 then
			first = first or e
			local gold = raidGold(e[1], amount, price)
			local net = sim and sim[first[1]] and sim[e[1]] and gold and sim[e[1]] - gold / GOLD_PER_DPS
			if net and (not best or net > most) then best, most = e, net end
		end
	end
	return best or first
end

-- opts: spec, raid, profile ("Normal"/"Cheap"), focus ("Damage"/"Safe"), hours, off = { [key] = bool }, price, sim, total, stones, camp = { ids }
-- returns { { id, need, key, on, off, weak } }; key is the item id, "flask" or a swap group. off: whether it is off until clicked,
-- weak: because the sim says it brings next to nothing for its price: the gold it costs a raid
function ns.BuildList(opts)
	local rows, off = {}, opts.off or {}
	local cheap = opts.profile == "Cheap"
	local function add(id, need, key, offByDefault, weak)
		local isOff = off[key]
		if isOff == nil then isOff = offByDefault or false end
		rows[#rows + 1] = { id = id, need = need, key = key, on = not isOff, off = offByDefault or false, weak = weak }
	end
	local flask = ns.PickFlask(opts.spec, opts.raid, opts.focus, opts.price, opts.sim, opts.total)
	if flask then add(flask, math.ceil(opts.hours / 2), "flask", cheap) end
	local listed = {} -- Safe and the raid can name an item the list already has
	local function addAll(list)
		for _, e in ipairs(list or {}) do
			local amount = ns.Amount(e[1], cheap and e[3] or e[2], opts.stones)
			if e.swap and e ~= ns.PickSwap(list, e.swap, cheap, opts.stones, opts.price, opts.sim) then amount = 0 end
			if amount > 0 and not listed[e[1]] then
				listed[e[1]] = true
				local dps, gold = opts.sim and opts.sim[e[1]], raidGold(e[1], amount, opts.price)
				local weak = dps and gold and dps < (opts.total and opts.total * CLOSE_SHARE or CLOSE) and dps < gold / GOLD_PER_DPS
				add(e[1], math.max(1, math.ceil(amount * opts.hours / 4)), e.swap or e[1], weak or false, weak and gold or nil)
			end
		end
	end
	addAll(ns.Lists[opts.spec])
	if opts.focus == "Safe" then addAll(ns.Safe) end
	addAll(ns.ByRaid[opts.raid.key])
	for id, need in pairs(ns.Reagents[opts.spec] or {}) do add(id, need, id) end
	for _, id in ipairs(opts.camp or {}) do add(id, 1, id, true) end
	return rows
end

function ns.CraftCost(id, price)
	local recipe = ns.Recipes[id]
	if not recipe then return nil end
	local sum = 0
	for _, m in ipairs(recipe.mats) do
		local p = ns.VENDOR[m[1]] or price(m[1])
		if not p then return nil end
		sum = sum + p * m[2]
	end
	return sum / recipe.makes
end

local function count(holder, where, id) return holder[where] and holder[where][id] or 0 end

-- input:
--   rows      from BuildList
--   target    the raider's name, viewer: the character playing now
--   chars     { [name] = { bags, bank, mail = { [id] = n } } }: this account's characters
--   crafters  { [name] = { own = bool, items = { [id] = true } } }
--   price(id), minSaving (copper an order must save), reserved { [id] = n } in the viewer's bags for others
--   sent      { [id] = n }: already ordered, on its way
-- returns groups { { kind, name, rows = { { key, id, n, cost, saves, mat } } } },
-- orders { [friend] = { to, saves, buy, mats, items } }, stats
function ns.MakePlan(input)
	local groups, index = {}, {}
	local function push(kind, name, row)
		local key = kind .. (name or "")
		if not index[key] then
			index[key] = { kind = kind, name = name, rows = {} }
			groups[#groups + 1] = index[key]
		end
		for _, r in ipairs(index[key].rows) do
			if r.id == row.id and r.mat == row.mat then
				r.n, r.cost = r.n + row.n, (r.cost or 0) + (row.cost or 0)
				return
			end
		end
		row.key = key .. ":" .. row.id .. (row.mat and "m" or "")
		table.insert(index[key].rows, row)
	end

	local chars, viewer, target = input.chars, input.viewer, input.target
	local left = {} -- stock still free to plan with, per character and place
	for name, c in pairs(chars) do
		left[name] = { bags = {}, bank = {}, mail = {} }
		for where, t in pairs(left[name]) do
			for id, n in pairs(c[where] or {}) do t[id] = n end
		end
	end
	for id, n in pairs(input.reserved or {}) do
		if left[viewer] then left[viewer].bags[id] = math.max(0, count(left[viewer], "bags", id) - n) end
	end
	local others = {}
	for name in pairs(chars) do
		if name ~= target and name ~= viewer then others[#others + 1] = name end
	end
	table.sort(others)

	local function take(name, where, id, want)
		local n = left[name] and math.min(want, count(left[name], where, id)) or 0
		if n > 0 then left[name][where][id] = left[name][where][id] - n end
		return n
	end

	-- Uses up what the account already has; returns what is still missing. holder: who needs it in the end.
	local function fromStock(id, want, holder, mat)
		local miss = want - take(holder, "bags", id, want)
		local function from(name, where, kind, label)
			if miss <= 0 then return end
			local n = take(name, where, id, miss)
			if n > 0 then push(kind, label, { id = id, n = n, mat = mat }); miss = miss - n end
		end
		if holder == viewer then
			from(holder, "mail", "Mailbox")
			from(holder, "bank", "Bank")
		else
			miss = miss - take(holder, "mail", id, miss) -- on its way, nothing to do here
			miss = miss - take(holder, "bank", id, miss)
			from(viewer, "bags", "Mail", holder)
			from(viewer, "mail", "Mailbox")
			from(viewer, "bank", "Bank")
		end
		for _, name in ipairs(others) do
			if name ~= holder then
				for _, where in ipairs({ "bags", "mail", "bank" }) do from(name, where, "Char", name) end
			end
		end
		return miss
	end

	local price = input.price
	local function buy(id, n, mat)
		local vendor = ns.VENDOR[id]
		push(vendor and "Vendor" or "Auction House", nil, { id = id, n = n, cost = (vendor or price(id) or 0) * n,
			unknown = not (vendor or price(id)) or nil, mat = mat })
	end

	local stocked, total, missing = 0, 0, {}
	local crafts, orders = {}, {}
	for _, row in ipairs(input.rows) do
		if row.on then
			total = total + 1
			if ns.Have(chars[target], row.id) >= row.need then stocked = stocked + 1 end
			local twin, want = ns.Twins[row.id], row.need
			if twin then
				want = want - take(target, "bags", twin, want)
				local n = take(target, "bank", twin, want)
				if n > 0 and target == viewer then push("Bank", nil, { id = twin, n = n }) end
				want = want - n
			end
			local miss = fromStock(row.id, want, target)
			miss = miss - math.min(miss, input.sent and input.sent[row.id] or 0)
			if miss > 0 then
				local camp = ns.Camp[row.id]
				local reagent = (ns.Reagents[(chars[target] or {}).spec] or {})[row.id]
				if not camp and not reagent then missing[#missing + 1] = { id = row.id, n = miss } end -- mates have nothing to do with it
				local ah, craft = price(row.id), ns.CraftCost(row.id, price)
				local own, friend
				for name, c in pairs(input.crafters or {}) do
					if c.items[row.id] then
						if c.own then if not own or name == viewer then own = name end
						elseif not friend or name < friend then friend = name end
					end
				end
				if own and (camp or craft and (not ah or craft < ah)) then
					crafts[#crafts + 1] = { id = row.id, n = miss, by = own }
				elseif friend and craft and ah and craft < ah then
					orders[friend] = orders[friend] or { to = friend, saves = 0, buy = 0, mats = 0, items = {} }
					local o = orders[friend]
					o.saves, o.buy, o.mats = o.saves + (ah - craft) * miss, o.buy + ah * miss, o.mats + craft * miss
					o.items[#o.items + 1] = { id = row.id, n = miss, saves = (ah - craft) * miss }
				else
					buy(row.id, miss)
				end
			end
		end
	end

	local function mats(items, holder)
		local need, sorted = {}, {}
		for _, it in ipairs(items) do
			for _, m in ipairs(ns.Recipes[it.id].mats) do
				if not need[m[1]] then sorted[#sorted + 1] = m[1] end
				need[m[1]] = (need[m[1]] or 0) + m[2] * math.ceil(it.n / ns.Recipes[it.id].makes)
			end
		end
		for _, id in ipairs(sorted) do
			local miss = fromStock(id, need[id], holder, true)
			if miss > 0 then buy(id, miss, true) end
		end
	end
	local byCrafter = {}
	for _, c in ipairs(crafts) do
		push(ns.Camp[c.id] and "Campfire" or "Craft", c.by ~= viewer and c.by or nil, { id = c.id, n = c.n })
		byCrafter[c.by] = byCrafter[c.by] or {}
		table.insert(byCrafter[c.by], c)
	end
	for who, items in pairs(byCrafter) do mats(items, who) end

	for who, o in pairs(orders) do
		if o.saves < (input.minSaving or 0) then
			for _, it in ipairs(o.items) do buy(it.id, it.n) end
			orders[who] = nil
		else
			for _, it in ipairs(o.items) do push("Order", o.to, { id = it.id, n = it.n, saves = it.saves }) end
			mats(o.items, viewer)
		end
	end

	local cost = 0
	for _, g in ipairs(groups) do for _, r in ipairs(g.rows) do cost = cost + (r.cost or 0) end end
	return groups, orders, { stocked = stocked, total = total, missing = missing, cost = cost }
end

-------------------------------------------------------------------------------
-- Mail text: a plain list a person can work from, and one line for the add-on.
-- C = please craft, D = done, here it is.
-------------------------------------------------------------------------------
function ns.MailText(kind, who, items, id, nameOf)
	local lines, code = { (kind == "C" and "CRAFT for " or "DONE for ") .. who }, {}
	for _, it in ipairs(items) do
		lines[#lines + 1] = it.n .. "x " .. nameOf(it.id)
		code[#code + 1] = it.id .. "x" .. it.n
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = ("CM1:%s:%s:%s:%s"):format(kind, id, who, table.concat(code, ","))
	return table.concat(lines, "\n")
end

-- returns { kind, id, who, items } or nil; mail text comes from other players, so anything odd is refused
function ns.ParseMail(text)
	if type(text) ~= "string" then return nil end
	local kind, id, who, list = text:match("CM1:([CD]):(%w+):([^:\n|]+):([%dx,]+)")
	if not kind or #who > 60 or #id > 12 then return nil end
	local items = {}
	for part in list:gmatch("[^,]+") do
		local item, n = part:match("^(%d+)x(%d+)$")
		item, n = tonumber(item), tonumber(n)
		if not item or not ns.Recipes[item] or n < 1 or n > 100 or #items >= 12 then return nil end
		items[#items + 1] = { id = item, n = n }
	end
	if #items == 0 then return nil end
	return { kind = kind, id = id, who = who, items = items }
end

function ns.MatsFor(items)
	local need = {}
	for _, it in ipairs(items) do
		local recipe = ns.Recipes[it.id]
		for _, m in ipairs(recipe.mats) do need[m[1]] = (need[m[1]] or 0) + m[2] * math.ceil(it.n / recipe.makes) end
	end
	return need
end

-- Of an order, what the bags hold complete material for, and that material
function ns.FitOrder(items, bags)
	local free, fit = {}, {}
	for id, n in pairs(bags) do free[id] = n end
	for _, it in ipairs(items) do
		local recipe = ns.Recipes[it.id]
		local crafts = math.ceil(it.n / recipe.makes)
		for _, m in ipairs(recipe.mats) do crafts = math.min(crafts, math.floor((free[m[1]] or 0) / m[2])) end
		if crafts > 0 then
			for _, m in ipairs(recipe.mats) do free[m[1]] = free[m[1]] - crafts * m[2] end
			fit[#fit + 1] = { id = it.id, n = math.min(it.n, crafts * recipe.makes) }
		end
	end
	return fit, ns.MatsFor(fit)
end

-- Which stacks to attach for need = { [id] = n }: whole ones first, then one to split.
-- stacks: { { bag, slot, id, n } }. Returns steps, or nil with the reason.
function ns.AttachSteps(need, stacks, maxAttachments)
	local steps, ids = {}, {}
	for id in pairs(need) do ids[#ids + 1] = id end
	table.sort(ids)
	table.sort(stacks, function(a, b) return a.n > b.n end)
	for _, id in ipairs(ids) do
		local want = need[id]
		for _, s in ipairs(stacks) do
			if s.id == id and want >= s.n then
				steps[#steps + 1] = { bag = s.bag, slot = s.slot, id = id, n = s.n }
				want, s.used = want - s.n, true
			end
		end
		for i = #stacks, 1, -1 do
			local s = stacks[i]
			if want > 0 and s.id == id and not s.used and s.n > want then
				steps[#steps + 1] = { bag = s.bag, slot = s.slot, id = id, n = want, split = true }
				want, s.used = 0, true
			end
		end
		if want > 0 then return nil, "missing", id end
	end
	if #steps > maxAttachments then return nil, "too many" end
	return steps
end
