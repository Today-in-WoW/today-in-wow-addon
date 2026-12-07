-- goal_leveling_plan_spec.lua  ·  leveling plan function parity.
--
-- Runs the SHARED vector set (tiw-backend/tests/fixtures/leveling_plan_vectors.json)
-- through goals/leveling_plan.lua, so the Lua port and the backend's
-- app/core/leveling_plan.py return the same plan for the same input. The vectors
-- live in the backend repo (the source of truth); this spec reads the sibling
-- checkout when present and marks itself pending when it is not, so the addon's
-- own CI (which checks out only this repo) stays green.
-- Run from the repo root: busted

local VECTORS_PATH = "../TodayInWoW/tiw-backend/tests/fixtures/leveling_plan_vectors.json"

local function loadPlan()
	local ns = {}
	assert(loadfile("goals/leveling_plan.lua"))("TiW", ns)
	return ns.Goals.LevelingPlan
end

local function loadVectors()
	local f = io.open(VECTORS_PATH, "r")
	if not f then return nil, "vectors file not found at " .. VECTORS_PATH end
	local content = f:read("*a"); f:close()
	local ok, json = pcall(require, "dkjson")
	if not ok then return nil, "dkjson not available" end
	-- The file is there and dkjson loaded: a file that does not decode is a failure, not a skip.
	local data = json.decode(content)
	assert(type(data) == "table" and type(data.vectors) == "table", "the plan vectors file did not decode")
	assert(#data.vectors > 0, "the plan vectors file holds no vector")
	return data.vectors
end

local vectors, why = loadVectors()

describe("leveling plan parity (shared vectors)", function()
	local LevelingPlan = loadPlan()

	if not vectors then
		pending("shared vectors unavailable (" .. tostring(why) .. ") - skipping parity run")
		return
	end

	for _, v in ipairs(vectors) do
		it("matches vector " .. v.name, function()
			local plan, err = LevelingPlan.plan(v.route, v.recipes, v.char, v.bags, v.bank)
			assert.is_nil(err)
			-- assert.same treats a key with no value (JSON null decodes to nil) as absent.
			assert.same(v.expect, plan)
		end)
	end
end)

describe("leveling plan", function()
	local LevelingPlan = loadPlan()

	it("d4 table", function()
		-- Skill 70 to 90, yellow 80, grey 120: 10 sure crafts + 1.1 * 11.342 = 22.476 -> 23.
		assert.equals(23, LevelingPlan.planned(70, 90, 80, 120))
		-- Elixir of Greater Defense, 265 to 300 (yellow 280, grey 320): 42.2 expected, 45 planned.
		assert.equals(45, LevelingPlan.planned(265, 300, 280, 320))
	end)

	it("counts nothing for an empty span", function()
		assert.equals(0, LevelingPlan.planned(90, 90, 80, 120))
	end)

	it("refuses a span that reaches the grey threshold", function()
		local n, err = LevelingPlan.planned(110, 125, 80, 120)
		assert.is_nil(n)
		assert.is_string(err)
	end)

	it("string recipe keys", function()
		local recipes = { ["2334"] = { out = "2458", n = "1", yellow = "80", grey = "120", reagents = { { "2449", "2" } } } }
		local out = LevelingPlan.normalizeRecipes(recipes)
		assert.same({ [2334] = { out = 2458, n = 1, yellow = 80, grey = 120, reagents = { { 2449, 2 } } } }, out)
		assert.is_nil(recipes[2334])
		assert.is_not_nil(recipes["2334"])
	end)

	it("plans with numeric and string recipe and count keys alike", function()
		local route = { { type = "craft", spell = 2334, to = 90 } }
		local char = { skill = 70, max = 75, known = {}, level = 20 }
		local num = { [2334] = { out = 2458, n = 1, yellow = 80, grey = 120, reagents = { { 2449, 2 } } } }
		local str = { ["2334"] = { out = 2458, n = 1, yellow = 80, grey = 120, reagents = { { 2449, 2 } } } }
		local a = LevelingPlan.plan(route, num, char, { [2449] = 5 }, {})
		local b = LevelingPlan.plan(route, str, char, { ["2449"] = 5 }, {})
		assert.same(a, b)
	end)

	it("returns nil and a message, not an error, for a bad route", function()
		local char = { skill = 70, max = 75, known = {} }
		local plan, err = LevelingPlan.plan({ { type = "craft", spell = 999, to = 90 } }, {}, char, {}, {})
		assert.is_nil(plan)
		assert.is_truthy(err:find("999", 1, true))

		plan, err = LevelingPlan.plan({ { type = "dance" } }, {}, char, {}, {})
		assert.is_nil(plan)
		assert.is_truthy(err:find("dance", 1, true))
	end)

	it("leaves needsLevel off when the character has no level", function()
		local route = { { type = "learn", spell = 5, level = 40 } }
		local plan = LevelingPlan.plan(route, {}, { skill = 1, max = 75, known = {} }, {}, {})
		assert.is_nil(plan.entries[1].needsLevel)
	end)
end)
