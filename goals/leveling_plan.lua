local _, ns = ...
ns = ns or {}
ns.Goals = ns.Goals or {}

-- ===========================================================================
-- goals/leveling_plan.lua  ·  crafts per route entry and one materials list
--
-- Pure: no WoW API call. The Lua twin of tiw-backend/app/core/leveling_plan.py;
-- both read tiw-backend/tests/fixtures/leveling_plan_vectors.json, so a change in
-- one changes the vectors and the other in the same step.
--
--   route   = list of entries: rank {spell, cap} | learn {spell} | craft {spell, to}
--             Any entry may also carry faction ("A" or "H"), level, note, at, label, item.
--   recipes = { [spell] = { out, n, yellow, grey, reagents = { {item, qty}, ... } } }
--             Keys and ids may be numbers or numeric strings.
--   char    = { skill, max, known = {spell ids}, level, faction }
--             faction is "A", "H" or nil (every entry counts). level is only read for an
--             entry that has a level; with no char.level no entry gets needsLevel.
--   bags, bank = { [item] = count }   (keys may be numeric strings)
--
--   plan(...) -> { current?, entries = { {index, state, crafts, needsLevel?} },
--                  materials = { {item, need, have} }, missing = { {item, count} } }
--   or nil, <message> for a route the plan cannot read (no recipe, unknown entry
--   type, a craft span that reaches the grey threshold). It never raises on those,
--   so a bad route cannot break the goal display. Python raises ValueError instead.
--
-- Float rules shared with the Python twin: sums run in ascending skill order, each
-- unguaranteed step adds 1.0 / ((grey - s) / (grey - yellow)), and every ceil
-- subtracts 1e-9 first.
-- ===========================================================================

local LevelingPlan = {}
ns.Goals.LevelingPlan = LevelingPlan

local EPS = 1e-9
local PAD = 1.1

local function ceil(x)
	return math.ceil(x - EPS)
end

-- Recipe map with numeric spell keys, numeric item ids and { item, qty } reagent pairs.
-- Returns a new table; the input is not changed.
function LevelingPlan.normalizeRecipes(recipes)
	local out = {}
	for spell, r in pairs(recipes) do
		local reagents = {}
		for k, pair in ipairs(r.reagents) do
			reagents[k] = { tonumber(pair[1]), tonumber(pair[2]) }
		end
		out[tonumber(spell)] = {
			out = tonumber(r.out),
			n = tonumber(r.n),
			yellow = tonumber(r.yellow),
			grey = tonumber(r.grey),
			reagents = reagents,
		}
	end
	return out
end

local function normalizeCounts(counts)
	local out = {}
	for item, n in pairs(counts or {}) do
		out[tonumber(item)] = tonumber(n)
	end
	return out
end

-- Crafts to go from skill a to skill b: the sure part plus 1.1 times the chance part,
-- rounded up. Returns nil, message when a step is at or above grey (no skill point is
-- possible there).
function LevelingPlan.planned(a, b, yellow, grey)
	local sure, chancePart = 0, 0.0
	for s = a, b - 1 do
		if s < yellow then
			sure = sure + 1
		elseif s < grey then
			chancePart = chancePart + 1.0 / ((grey - s) / (grey - yellow))
		else
			return nil, "skill " .. s .. " is at or above the grey threshold " .. grey .. ": no skill point is possible"
		end
	end
	return ceil(sure + PAD * chancePart)
end

local function visible(entry, faction)
	return entry.faction == nil or faction == nil or entry.faction == faction
end

function LevelingPlan.plan(route, recipes, char, bags, bank)
	recipes = LevelingPlan.normalizeRecipes(recipes)
	bags = normalizeCounts(bags)
	bank = normalizeCounts(bank)
	local skill = char.skill
	local known = {}
	for _, s in ipairs(char.known or {}) do known[tonumber(s)] = true end

	local function held(item)
		return (bags[item] or 0) + (bank[item] or 0)
	end

	-- vis[pos] = route index. Craft entries get their recipe up front.
	local vis, recipeOf = {}, {}
	for i, e in ipairs(route) do
		if visible(e, char.faction) then
			vis[#vis + 1] = i
			if e.type == "craft" then
				local spell = tonumber(e.spell)
				if not recipes[spell] then
					return nil, "no recipe for spell " .. tostring(e.spell)
				end
				recipeOf[i] = recipes[spell]
			elseif e.type ~= "rank" and e.type ~= "learn" then
				return nil, "unknown route entry type " .. tostring(e.type)
			end
		end
	end

	local crafts, done = {}, {}
	local demand = {}  -- route index -> count of that entry's output that later entries use
	local uses = {}    -- route index -> { {item, amount, producer index or nil} } per reagent
	for pos = #vis, 1, -1 do
		local i = vis[pos]
		local e = route[i]
		if e.type == "rank" then
			crafts[i] = 0
			done[i] = char.max >= e.cap
		elseif e.type == "learn" then
			crafts[i] = 0
			done[i] = known[tonumber(e.spell)] == true
		else
			local r = recipeOf[i]
			local earlier = {}
			for p = 1, pos - 1 do
				if route[vis[p]].type == "craft" then earlier[#earlier + 1] = vis[p] end
			end
			local fromSkill = skill
			if #earlier > 0 then fromSkill = math.max(skill, route[earlier[#earlier]].to) end
			local levelCrafts = 0
			if fromSkill < e.to then
				local n, err = LevelingPlan.planned(fromSkill, e.to, r.yellow, r.grey)
				if not n then return nil, err end
				levelCrafts = n
			end
			local feedCrafts = ceil(math.max(0, (demand[i] or 0) - held(r.out)) / r.n)
			crafts[i] = math.max(levelCrafts, feedCrafts)
			done[i] = skill >= e.to and crafts[i] == 0
			uses[i] = {}
			if not done[i] then
				for _, reagent in ipairs(r.reagents) do
					local item, qty = reagent[1], reagent[2]
					local amount = crafts[i] * qty
					local producer
					for k = #earlier, 1, -1 do
						if recipeOf[earlier[k]].out == item then producer = earlier[k]; break end
					end
					uses[i][#uses[i] + 1] = { item, amount, producer }
					if producer then demand[producer] = (demand[producer] or 0) + amount end
				end
			end
		end
	end

	-- A reagent a not-done earlier entry produces is demand on it, not a raw need.
	local need, order = {}, {}
	for _, i in ipairs(vis) do
		for _, use in ipairs(uses[i] or {}) do
			local item, amount, producer = use[1], use[2], use[3]
			if producer == nil or done[producer] then
				if need[item] == nil then order[#order + 1] = item; need[item] = 0 end
				need[item] = need[item] + amount
			end
		end
	end
	local materials = {}
	for _, item in ipairs(order) do
		if need[item] > 0 then
			materials[#materials + 1] = { item = item, need = need[item], have = held(item) }
		end
	end

	local current
	for _, i in ipairs(vis) do
		if not done[i] then current = i; break end
	end
	local entries = {}
	for _, i in ipairs(vis) do
		local e = route[i]
		local state = done[i] and "done" or (i == current and "current" or "waiting")
		local entry = { index = i, state = state, crafts = crafts[i] }
		if e.level ~= nil and char.level ~= nil and e.level > char.level then
			entry.needsLevel = e.level
		end
		entries[#entries + 1] = entry
	end

	local missing = {}
	if current and route[current].type == "craft" then
		for _, reagent in ipairs(recipeOf[current].reagents) do
			local item, qty = reagent[1], reagent[2]
			local short = crafts[current] * qty - (bags[item] or 0)
			if short > 0 then missing[#missing + 1] = { item = item, count = short } end
		end
	end

	local plan = { entries = entries, materials = materials, missing = missing }
	plan.current = current
	return plan
end

return ns
