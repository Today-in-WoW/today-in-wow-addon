-- goal_codec_spec.lua  ·  goal-format-v1 §1 (encoding) + §2/§3 (shape) +
-- §8 guardrails. Round-trips through the REAL vendored libs, like export_spec.
-- Run from the repo root: busted

local savedArg = _G.arg
_G.arg = nil
assert(loadfile("Libs/LibStub/LibStub.lua"))()
assert(loadfile("Libs/LibDeflate/LibDeflate.lua"))()
assert(loadfile("Libs/AceSerializer-3.0/AceSerializer-3.0.lua"))()
_G.arg = savedArg

local fixtures = dofile("tests/fixtures/goal_fixtures.lua")

local function loadCodec()
	local ns = {}
	assert(loadfile("goals/codec.lua"))("TiW", ns)
	assert(loadfile("goals/leveling_plan.lua"))("TiW", ns)   -- v3 install normalizes recipe keys through it
	return ns.Goals.Codec
end

-- Raw pipeline WITHOUT Codec.encode's shape check — lets us hand decode()
-- arbitrary payloads (hostile/garbage strings don't come from our encoder).
local function rawEncode(tbl, prefix)
	local Ace = LibStub("AceSerializer-3.0")
	local LD = LibStub("LibDeflate")
	return (prefix or "!TIWG:1!") .. LD:EncodeForPrint(LD:CompressDeflate(Ace:Serialize(tbl)))
end

describe("goal codec §1 encoding", function()
	it("encode → decode round-trips every fixture goal byte-perfectly", function()
		local Codec = loadCodec()
		for name, goal in pairs(fixtures()) do
			local str, err = Codec.encode(goal)
			assert.is_string(str, name .. ": " .. tostring(err))
			assert.equal("!TIWG:1!", str:sub(1, 8), name)
			assert.same(goal, (Codec.decode(str)), name)
		end
	end)

	it("round-trips the v1 additions byte-perfectly (group nesting, questlog, vault, require.profession)", function()
		local Codec = loadCodec()
		local goal = {
			v = 1, id = "tiw:complex", rev = 1, name = "Complex", scope = "perchar",
			require = { level = 80, profession = 164 },
			steps = {
				{ label = "Pick up & finish a weekly", evaluator = "group",
				  params = { need = 1, of = {
					{ evaluator = "questlog", params = { quest = 93784, ready = true } },
					{ evaluator = "flag", params = { quest = 93784 } },
				  } }, resets = "weekly" },
				{ label = "Unlock 2 vault slots", evaluator = "vault",
				  params = { track = "any", slots = 2, ilvl = 600 } },
			},
		}
		local str = assert(Codec.encode(goal))
		assert.same(goal, (Codec.decode(str)))
	end)

	it("rejects non-strings and unrecognized strings with nil, err — never a Lua error", function()
		local Codec = loadCodec()
		for _, bad in ipairs({ 42, {}, "garbage", "" }) do
			local got, err = Codec.decode(bad)
			assert.is_nil(got)
			assert.is_string(err)
		end
	end)

	it("rejects a DATA-export string ('!TIW:1!…') as not a goal string", function()
		local Codec = loadCodec()
		local dataExport = rawEncode({ v = 1, account = {} }, "!TIW:1!")
		local got, err = Codec.decode(dataExport)
		assert.is_nil(got)
		assert.is_string(err)
	end)

	it("accepts step.resets = 'weekly' / 'daily' and round-trips them (§3)", function()
		local Codec = loadCodec()
		local goal = fixtures().mount_account
		goal.steps[1].resets = "weekly"
		local str = assert(Codec.encode(goal))
		assert.equal("weekly", Codec.decode(str).steps[1].resets)
		goal.steps[1].resets = "daily"
		assert.is_string(Codec.encode(goal))
	end)

	it("rejects step.resets outside daily/weekly — bad value and bad type (§3)", function()
		local Codec = loadCodec()
		for _, bad in ipairs({ "monthly", true, 7 }) do
			local goal = fixtures().mount_account
			goal.steps[1].resets = bad
			local ok, err = Codec.encode(goal)
			assert.is_nil(ok, tostring(bad))
			assert.is_string(err)
			local got, derr = Codec.decode(rawEncode(goal))
			assert.is_nil(got, tostring(bad))
			assert.is_string(derr)
		end
	end)

	it("accepts optional goal + step icon (fileDataID) and tooltip, round-tripping (§2/§3)", function()
		local Codec = loadCodec()
		local goal = fixtures().mount_account
		goal.icon = 134400
		goal.tooltip = "The rarest mount in the game."
		goal.steps[1].icon = 237272
		goal.steps[1].tooltip = "Drops from the final boss."
		local back = Codec.decode(assert(Codec.encode(goal)))
		assert.equal(134400, back.icon)
		assert.equal("The rarest mount in the game.", back.tooltip)
		assert.equal(237272, back.steps[1].icon)
		assert.equal("Drops from the final boss.", back.steps[1].tooltip)
	end)

	it("accepts optional goal desc + category strings, round-tripping (§2)", function()
		local Codec = loadCodec()
		local goal = fixtures().mount_account
		goal.desc = "Arthas' beloved steed, raised into undeath."
		goal.category = "Icecrown Citadel • Mount"
		local back = Codec.decode(assert(Codec.encode(goal)))
		assert.equal("Arthas' beloved steed, raised into undeath.", back.desc)
		assert.equal("Icecrown Citadel • Mount", back.category)
	end)

	it("rejects a non-string desc or category (§2)", function()
		local Codec = loadCodec()
		for _, mutate in ipairs({
			function(g) g.desc = 5 end,
			function(g) g.category = {} end,
		}) do
			local goal = fixtures().mount_account
			mutate(goal)
			local ok, err = Codec.encode(goal)
			assert.is_nil(ok)
			assert.is_string(err)
			local got, derr = Codec.decode(rawEncode(goal))
			assert.is_nil(got)
			assert.is_string(derr)
		end
	end)

	it("accepts a string icon name (fileDataID or Interface\\Icons name), at goal and step level (§2/§3)", function()
		local Codec = loadCodec()
		local goal = fixtures().mount_account
		goal.icon = "inv_1205_voidforge_sovereignvoidcores_midnight"
		goal.steps[1].icon = "achievement_boss_lichking"
		local back = Codec.decode(assert(Codec.encode(goal)))
		assert.equal("inv_1205_voidforge_sovereignvoidcores_midnight", back.icon)
		assert.equal("achievement_boss_lichking", back.steps[1].icon)
	end)

	it("rejects an invalid icon type and non-string tooltip, at goal and step level (§2/§3)", function()
		local Codec = loadCodec()
		local cases = {
			function(g) g.icon = true end,              -- goal icon must be fileDataID or name
			function(g) g.tooltip = 5 end,              -- goal tooltip must be string
			function(g) g.steps[1].icon = {} end,       -- step icon must be fileDataID or name
			function(g) g.steps[1].tooltip = {} end,    -- step tooltip must be string
		}
		for _, mutate in ipairs(cases) do
			local goal = fixtures().mount_account
			mutate(goal)
			local ok, err = Codec.encode(goal)
			assert.is_nil(ok)
			assert.is_string(err)
			local got, derr = Codec.decode(rawEncode(goal))
			assert.is_nil(got)
			assert.is_string(derr)
		end
	end)

	it("rejects a future transport version cleanly", function()
		local Codec = loadCodec()
		local got, err = Codec.decode("!TIWG:9!AAAA")
		assert.is_nil(got)
		assert.matches("version", err)
	end)

	it("rejects a corrupt body (bad print-encoding / bad deflate)", function()
		local Codec = loadCodec()
		local got, err = Codec.decode("!TIWG:1!@@@not-print-safe@@@")
		assert.is_nil(got)
		assert.is_string(err)
	end)
end)

describe("goal codec §2/§3 shape", function()
	local function decodeMutated(mutate)
		local Codec = loadCodec()
		local goal = fixtures().invincible_farm
		mutate(goal)
		return Codec.decode(rawEncode(goal))
	end

	it("rejects schema versions other than 1, 2 or 3 (v2 = §3a showif, v3 = leveling)", function()
		local got, err = decodeMutated(function(g) g.v = 4 end)
		assert.is_nil(got)
		assert.matches("version", err)
		got, err = decodeMutated(function(g) g.v = 3 end)   -- v3 needs a kind
		assert.is_nil(got)
		assert.matches("unsupported goal schema version", err)
	end)

	it("rejects missing/invalid required fields (id, rev, name, scope, steps)", function()
		local cases = {
			function(g) g.id = nil end,
			function(g) g.rev = "one" end,
			function(g) g.name = nil end,
			function(g) g.scope = "raid" end,          -- only "account" | "perchar"
			function(g) g.steps = nil end,
			function(g) g.steps = {} end,              -- zero steps is not a goal
		}
		for i, mutate in ipairs(cases) do
			local got, err = decodeMutated(mutate)
			assert.is_nil(got, "case " .. i)
			assert.is_string(err, "case " .. i)
		end
	end)

	it("rejects malformed steps (label/evaluator/params)", function()
		local cases = {
			function(g) g.steps[1].label = nil end,
			function(g) g.steps[1].evaluator = nil end,
			function(g) g.steps[1].evaluator = 42 end,
			function(g) g.steps[1].params = "not-a-table" end,
		}
		for i, mutate in ipairs(cases) do
			local got, err = decodeMutated(mutate)
			assert.is_nil(got, "case " .. i)
			assert.is_string(err, "case " .. i)
		end
	end)

	it("decode does NOT reject unknown evaluator names — capability is install-time (§4)", function()
		local got = decodeMutated(function(g) g.steps[1].evaluator = "from_the_future" end)
		assert.is_table(got)
		assert.equal("from_the_future", got.steps[1].evaluator)
	end)

	it("encode refuses to emit a goal it would reject", function()
		local Codec = loadCodec()
		local got, err = Codec.encode({ v = 1, id = "x" })   -- missing the rest
		assert.is_nil(got)
		assert.is_string(err)
	end)
end)

describe("goal codec §2 date (seasonal gate)", function()
	local function withDate(date)
		local g = fixtures().invincible_farm
		g.date = date
		return g
	end

	it("round-trips each date mode byte-perfectly", function()
		local Codec = loadCodec()
		for _, date in ipairs({
			{ event = 341 },
			{ from = "06-21", to = "07-05" },             -- annual (no year)
			{ from = "2026-06-21", to = "2026-07-05" },   -- absolute (with year)
			{ from = "12-16", to = "01-02" },             -- wraps the year boundary
		}) do
			local g = withDate(date)
			assert.same(g, (Codec.decode(assert(Codec.encode(g)))))
		end
	end)

	it("a goal with no date is valid (date is optional)", function()
		local Codec = loadCodec()
		assert.is_table((Codec.decode(rawEncode(fixtures().invincible_farm))))
	end)

	it("rejects malformed date fields", function()
		local Codec = loadCodec()
		local cases = {
			"not-a-table",
			{ event = "341" },                              -- event must be a number
			{ event = 341, from = "06-21", to = "07-05" },  -- not both modes
			{ from = "06-21" },                             -- needs both from and to
			{ from = "06-21", to = "2026-07-05" },          -- mixed formats
			{ from = "13-40", to = "06-21" },               -- invalid month/day
			{ from = "june", to = "july" },                 -- unparseable
			{ season = "summer" },                          -- unknown key
		}
		for i, date in ipairs(cases) do
			local got, err = Codec.decode(rawEncode(withDate(date)))
			assert.is_nil(got, "case " .. i)
			assert.is_string(err, "case " .. i)
		end
	end)
end)

describe("at", function()
	local AT = { map = 118, x = 5380, y = 8710 }

	local function copy(t)
		local out = {}
		for k, v in pairs(t) do out[k] = v end
		return out
	end

	-- A goal with `goalAt` on the goal and `stepAt` on its first step.
	local function withAt(goalAt, stepAt)
		local g = fixtures().invincible_farm
		g.at = goalAt
		g.steps[1].at = stepAt
		return g
	end

	local function rejects(goal, message)
		local Codec = loadCodec()
		local got, err = Codec.decode(rawEncode(goal))
		assert.is_nil(got)
		assert.equal(message, err)
		local str, eerr = Codec.encode(goal)
		assert.is_nil(str)
		assert.equal(message, eerr)
	end

	it("round-trips an at on the goal and on a step", function()
		local Codec = loadCodec()
		local stepAt = copy(AT)
		stepAt.enter = 631
		local g = withAt(copy(AT), stepAt)
		assert.same(g, (Codec.decode(assert(Codec.encode(g)))))
	end)

	it("accepts the coordinate bounds", function()
		local Codec = loadCodec()
		local g = withAt({ map = 1, x = 0, y = 10000 }, nil)
		assert.same(g, (Codec.decode(assert(Codec.encode(g)))))
	end)

	it("rejects an at that is not a table", function()
		rejects(withAt("118", nil), "goal at must be a table")
	end)

	it("rejects an unknown key", function()
		local at = copy(AT)
		at.z = 1
		rejects(withAt(at, nil), "goal at has an unknown key 'z'")
	end)

	it("rejects a missing map, x or y, in that order", function()
		rejects(withAt(nil, { x = 5380, y = 8710 }), "step 1 at is missing 'map'")
		rejects(withAt(nil, { map = 118, y = 8710 }), "step 1 at is missing 'x'")
		rejects(withAt(nil, { map = 118, x = 5380 }), "step 1 at is missing 'y'")
		rejects(withAt({}, nil), "goal at is missing 'map'")
	end)

	it("rejects a map that is not a positive integer", function()
		for _, bad in ipairs({ 0, -3, 1.5, "118", true }) do
			local at = copy(AT)
			at.map = bad
			rejects(withAt(at, nil), "goal at map must be a positive integer")
		end
	end)

	it("rejects an x or y that is not an integer from 0 to 10000", function()
		for _, bad in ipairs({ -1, 10001, 87.5, "5", true }) do
			local at = copy(AT)
			at.x = bad
			rejects(withAt(at, nil), "goal at x must be an integer from 0 to 10000")
			at = copy(AT)
			at.y = bad
			rejects(withAt(nil, at), "step 1 at y must be an integer from 0 to 10000")
		end
	end)

	it("rejects an infinite map, enter, x or y", function()
		-- Lua only: JSON has no infinity, so the shared vectors cannot hold it.
		local inf = math.huge
		rejects(withAt({ map = inf, x = 1, y = 1 }, nil), "goal at map must be a positive integer")
		rejects(withAt({ map = 1, x = 1, y = 1, enter = inf }, nil), "goal at enter must be a positive integer")
		rejects(withAt({ map = 1, x = inf, y = 1 }, nil), "goal at x must be an integer from 0 to 10000")
		rejects(withAt({ map = 1, x = 1, y = -inf }, nil), "goal at y must be an integer from 0 to 10000")
	end)

	it("rejects an enter that is not a positive integer", function()
		for _, bad in ipairs({ 0, -5, 1.5, "631", true }) do
			local at = copy(AT)
			at.enter = bad
			rejects(withAt(nil, at), "step 1 at enter must be a positive integer")
		end
	end)

	it("treats a table with both [1] and a string key as a location", function()
		local at = copy(AT)
		at[1] = copy(AT)
		rejects(withAt(nil, at), "step 1 at has an unknown key '1'")
	end)

	it("rejects a list with a gap as an unknown key", function()
		rejects(withAt(nil, { [1] = copy(AT), [3] = copy(AT) }), "step 1 at has an unknown key '3'")
	end)

	it("rejects a list of non-tables", function()
		rejects(withAt({ 118, 5380, 8710 }, nil), "goal at[1] must be a table")
	end)

	it("exposes the list cap", function()
		assert.equal(16, loadCodec().MAX_AT_LOCATIONS)
	end)

	it("round-trips a list of 16 locations and rejects 17", function()
		local Codec = loadCodec()
		local list = {}
		for i = 1, 16 do list[i] = copy(AT) end
		local g = withAt(nil, list)
		assert.same(g, (Codec.decode(assert(Codec.encode(g)))))
		list[17] = copy(AT)
		rejects(withAt(nil, list), "step 1 at must hold 1 to 16 locations")
	end)

	it("names the list item in a location error", function()
		local bad = copy(AT)
		bad.x = 10001
		rejects(withAt(nil, { copy(AT), bad }), "step 1 at[2] x must be an integer from 0 to 10000")
	end)

	it("counts a label in characters, not bytes", function()
		local Codec = loadCodec()
		local ok120 = copy(AT)
		ok120.label = string.rep("\195\169", 120)       -- 120 x "é": 240 bytes
		local g = withAt(nil, ok120)
		assert.same(g, (Codec.decode(assert(Codec.encode(g)))))
		local long = copy(AT)
		long.label = string.rep("\195\169", 121)
		rejects(withAt(nil, long), "step 1 at label must be a non-empty string of at most 120 characters")
	end)

	it("rejects an empty or non-string label", function()
		for _, bad in ipairs({ "", 5, true }) do
			local at = copy(AT)
			at.label = bad
			rejects(withAt(nil, at), "step 1 at label must be a non-empty string of at most 120 characters")
		end
	end)
end)

describe("goal codec §8 guardrails", function()
	it("rejects oversized input before inflating (MAX_INPUT)", function()
		local Codec = loadCodec()
		local huge = "!TIWG:1!" .. string.rep("A", Codec.MAX_INPUT + 1)
		local got, err = Codec.decode(huge)
		assert.is_nil(got)
		assert.matches("large", err)
	end)

	it("rejects a small string that inflates past MAX_DECODED (the bomb line)", function()
		local Codec = loadCodec()
		local goal = fixtures().mount_account
		goal.desc = string.rep("x", Codec.MAX_DECODED + 1024)   -- compresses tiny
		local str = rawEncode(goal)
		assert.is_true(#str < Codec.MAX_INPUT)                  -- passes the input cap…
		local got, err = Codec.decode(str)                      -- …must die at the decoded cap
		assert.is_nil(got)
		assert.matches("large", err)
	end)

	it("rejects more than MAX_STEPS steps", function()
		local Codec = loadCodec()
		local goal = fixtures().mount_account
		for i = 2, Codec.MAX_STEPS + 1 do
			goal.steps[i] = { label = "s" .. i, evaluator = "flag", params = { quest = i } }
		end
		local got, err = Codec.decode(rawEncode(goal))
		assert.is_nil(got)
		assert.matches("steps", err)
	end)
end)

-- ---------------------------------------------------------------------------
-- v3: leveling goals (kind = "leveling"). Mirrors tiw-backend/app/core/leveling_route.py
-- (structure only: the grey-threshold rule is the site's alone).
-- ---------------------------------------------------------------------------
describe("goal codec v3 leveling goals", function()
	local function levelingGoal()
		return {
			v = 3, id = "tiw:level", rev = 1, name = "Tailoring 1-300", kind = "leveling",
			scope = "perchar", profession = 197, target = 300, steps = {},
			done = { evaluator = "skill", params = { profession = 197, amount = 300 } },
			route = {
				{ type = "rank", spell = 3908, cap = 75, faction = "A", note = "Trainer", label = "Apprentice" },
				{ type = "learn", spell = 2387, item = 2598, level = 5 },
				{ type = "craft", spell = 2387, to = 40, at = { map = 1453, x = 5380, y = 8710 } },
				{ type = "craft", spell = 2389, to = 75 },
			},
			recipes = {
				["2387"] = { out = 2575, n = 1, yellow = 40, grey = 80, reagents = { { 2996, 1 } } },
				["2389"] = { out = "2576", n = 1, yellow = 60, grey = 100, reagents = { { "2996", 2 }, { 2318, 1 } } },
			},
			vendor = { 2320, 2321 },
		}
	end

	local function refused(mutate, needle)
		local Codec = loadCodec()
		local goal = levelingGoal()
		mutate(goal)
		local ok, err = Codec.validateGoal(goal)
		assert.is_nil(ok)
		assert.is_string(err)
		assert.is_truthy(err:find(needle, 1, true), "expected '" .. needle .. "', got: " .. tostring(err))
		local str, eerr = Codec.encode(goal)
		assert.is_nil(str)
		assert.equal(err, eerr)
		local dgoal, derr = Codec.decode(rawEncode(goal))
		assert.is_nil(dgoal)
		assert.equal(err, derr)
	end

	it("accepts a leveling goal and decodes recipes with numeric keys", function()
		local Codec = loadCodec()
		local str, err = Codec.encode(levelingGoal())
		assert.is_string(str, tostring(err))
		local goal = assert(Codec.decode(str))
		assert.is_nil(goal.recipes["2387"])
		assert.same({ out = 2575, n = 1, yellow = 40, grey = 80, reagents = { { 2996, 1 } } }, goal.recipes[2387])
		assert.same({ out = 2576, n = 1, yellow = 60, grey = 100, reagents = { { 2996, 2 }, { 2318, 1 } } }, goal.recipes[2389])
		assert.same(levelingGoal().route, goal.route)
	end)

	it("encode leaves the caller's recipe keys alone", function()
		local Codec = loadCodec()
		local goal = levelingGoal()
		assert.is_string(Codec.encode(goal))
		assert.is_table(goal.recipes["2387"])
	end)

	it("validateGoal replaces the recipes with their numeric-key form (the sync install path)", function()
		local Codec = loadCodec()
		local goal = levelingGoal()
		assert.is_true(Codec.validateGoal(goal))
		assert.is_nil(goal.recipes["2387"])
		assert.equal(2575, goal.recipes[2387].out)
		assert.equal(2576, goal.recipes[2389].out)
	end)

	it("accepts a goal with no recipes and no vendor, and a craft past the recipe's grey (site-only rule)", function()
		local Codec = loadCodec()
		local goal = levelingGoal()
		goal.recipes, goal.vendor = nil, nil
		assert.is_true(Codec.validateGoal(goal))
		goal = levelingGoal()
		goal.recipes["2387"].grey = 30   -- the craft goes to 40, past grey: the site refuses, the addon does not check
		assert.is_true(Codec.validateGoal(goal))
	end)

	it("refuses a craft whose spell has no recipe when recipes are present", function()
		refused(function(g) g.recipes["2389"] = nil end, "route[4] craft spell 2389 has no recipe")
	end)

	it("refuses malformed recipes without raising", function()
		refused(function(g) g.recipes = "x" end, "leveling goal recipes must be a table")
		refused(function(g) g.recipes["2387"] = "x" end, "leveling goal recipes are malformed")
		refused(function(g) g.recipes["2387"].reagents = nil end, "leveling goal recipes are malformed")
		refused(function(g) g.recipes["2387"].reagents = { { 2996 } } end, "leveling goal recipes are malformed")
		refused(function(g) g.recipes["2387"].grey = "soon" end, "leveling goal recipes are malformed")
		refused(function(g) g.recipes["abc"] = g.recipes["2387"] end, "leveling goal recipes are malformed")
	end)

	it("refuses skill numbers over 1000, so a pasted string cannot make the plan loop for ever", function()
		refused(function(g) g.route[3].to = 2000000000; g.recipes["2387"].grey = 2000000001 end,
			"route[3] to must be at most 1000")
		refused(function(g) g.target = 1001; g.done.params.amount = 1001 end, "leveling goal target must be at most 1000")
		refused(function(g) g.recipes["2387"].grey = 1001 end, "leveling goal recipes are malformed")
		refused(function(g) g.recipes["2387"].grey = "2000000001" end, "leveling goal recipes are malformed")
		refused(function(g) g.recipes["2387"].yellow = -1 end, "leveling goal recipes are malformed")
		refused(function(g) g.route[4].to = 301 end, "route[4] to must be at most the goal target (300)")
	end)

	-- The site refuses the same lengths. Without a cap, tonumber turns a huge string into inf.
	describe("digit strings in recipes", function()
		local D15, D16 = string.rep("1", 15), string.rep("1", 16)
		local ZEROS = string.rep("0", 13)   -- pads a small number to the length under test
		local FIELDS = {
			{ "spell key", function(g, long) g.recipes[long and D16 or D15] = g.recipes["2387"] end },
			{ "out", function(g, long) g.recipes["2387"].out = long and D16 or D15 end },
			{ "n", function(g, long) g.recipes["2387"].n = long and D16 or D15 end },
			{ "yellow", function(g, long) g.recipes["2387"].yellow = ZEROS .. (long and "040" or "40") end },
			{ "grey", function(g, long) g.recipes["2387"].grey = ZEROS .. (long and "080" or "80") end },
			{ "reagent item", function(g, long) g.recipes["2387"].reagents = { { long and D16 or D15, 1 } } end },
			{ "reagent count", function(g, long) g.recipes["2387"].reagents = { { 2996, long and D16 or D15 } } end },
		}
		for _, field in ipairs(FIELDS) do
			local name, set = field[1], field[2]
			it("accepts 15 digits in " .. name, function()
				local goal = levelingGoal()
				set(goal, false)
				assert.is_true(loadCodec().validateGoal(goal))
			end)
			it("refuses 16 digits in " .. name, function()
				refused(function(g) set(g, true) end, "leveling goal recipes are malformed")
			end)
		end

		it("does not count the minus sign as a digit", function()
			local goal = levelingGoal()
			goal.recipes["2387"].out = "-" .. D15
			assert.is_true(loadCodec().validateGoal(goal))
			refused(function(g) g.recipes["2387"].out = "-" .. D16 end, "leveling goal recipes are malformed")
		end)
	end)

	it("accepts skill numbers at the bound", function()
		local Codec = loadCodec()
		local g = levelingGoal()
		g.target, g.done.params.amount = 1000, 1000
		g.route[4].to = 1000
		g.recipes["2389"].grey = 1000
		g.recipes["2389"].yellow = 0
		assert.is_true(Codec.validateGoal(g))
	end)

	it("refuses a recipe that makes less than one item", function()
		refused(function(g) g.recipes["2387"].n = 0 end, "leveling goal recipes are malformed")
		refused(function(g) g.recipes["2387"].n = "0" end, "leveling goal recipes are malformed")
	end)

	it("refuses a route over 200 entries (criterion 30)", function()
		local g = levelingGoal()
		g.route = {}
		for i = 1, 201 do g.route[i] = { type = "learn", spell = i } end
		g.recipes = nil
		local Codec = loadCodec()
		local ok, err = Codec.validateGoal(g)
		assert.is_nil(ok)
		assert.equal("route has too many entries", err)
		g.route[201] = nil
		assert.is_true(Codec.validateGoal(g))
	end)

	it("refuses a 301-character note and a 121-character label, counting characters not bytes", function()
		refused(function(g) g.route[1].note = string.rep("n", 301) end, "route[1] note is too long")
		refused(function(g) g.route[1].label = string.rep("l", 121) end, "route[1] label is too long")
		local Codec = loadCodec()
		local g = levelingGoal()
		g.route[1].note = string.rep("n", 300)
		g.route[1].label = string.rep("\195\169", 120)   -- 120 two-byte characters
		assert.is_true(Codec.validateGoal(g))
	end)

	it("refuses kind on a v2 goal and v3 without a kind", function()
		refused(function(g) g.v = 2 end, "goal kind requires schema version 3")
		refused(function(g) g.v = 1 end, "goal kind requires schema version 3")
		refused(function(g) g.v = 4 end, "unsupported goal schema version")
		refused(function(g) g.kind = nil end, "unsupported goal schema version")
		refused(function(g) g.kind = "gathering" end, "goal kind must be 'leveling'")
	end)

	it("refuses a bad scope, steps, profession, target, done and vendor", function()
		refused(function(g) g.scope = "account" end, "leveling goal scope must be 'perchar'")
		refused(function(g) g.steps = { { label = "L", evaluator = "flag", params = {} } } end, "leveling goal steps must be empty")
		refused(function(g) g.steps = nil end, "leveling goal steps must be empty")
		refused(function(g) g.profession = true end, "leveling goal profession must be a positive integer")
		refused(function(g) g.target = 1.5 end, "leveling goal target must be a positive integer")
		refused(function(g) g.done = nil end, "leveling goal done must be the skill evaluator")
		refused(function(g) g.done.params.amount = 225 end, "leveling goal done must be the skill evaluator")
		refused(function(g) g.done.params.extra = 1 end, "leveling goal done must be the skill evaluator")
		refused(function(g) g.vendor = { 2320, "x" } end, "leveling goal vendor must be a list of item ids")
		refused(function(g) g.vendor = { a = 1 } end, "leveling goal vendor must be a list of item ids")
	end)

	it("refuses bad route entries with the entry's index", function()
		refused(function(g) g.route = nil end, "leveling goal route must be a list")
		refused(function(g) g.route = {} end, "leveling goal route needs at least one entry")
		refused(function(g) g.route = { a = 1 } end, "leveling goal route must be a list")
		refused(function(g) g.route[2] = "x" end, "route[2] must be a table")
		refused(function(g) g.route[2].type = "dance" end, "route[2] has an unknown type 'dance'")
		refused(function(g) g.route[2].type = nil end, "route[2] has an unknown type")
		refused(function(g) g.route[2].color = "red" end, "route[2] has an unknown key 'color'")
		refused(function(g) g.route[1].to = 5 end, "route[1] has an unknown key 'to'")
		refused(function(g) g.route[2].spell = 0 end, "route[2] spell must be a positive integer")
		refused(function(g) g.route[1].cap = 100 end, "route[1] cap must be 75, 150, 225 or 300")
		refused(function(g) g.route[3].to = nil end, "route[3] to must be a positive integer")
		refused(function(g) g.route[2].item = -1 end, "route[2] item must be a positive integer")
		refused(function(g) g.route[1].faction = "X" end, "route[1] faction must be 'A' or 'H'")
		refused(function(g) g.route[2].level = 0 end, "route[2] level must be a positive integer")
		refused(function(g) g.route[1].note = 5 end, "route[1] note must be a string")
		refused(function(g) g.route[3].at = { map = 1 } end, "route[3] at is missing 'x'")
		refused(function(g) g.route[4].to = 40 end, "route[4] to must be above the previous craft entry's to (40)")
	end)

	it("accepts the pack member form but not a v3 bundle wrapper, and normalizes member recipes", function()
		local Codec = loadCodec()
		local bundle = { v = 2, id = "pack:lv", rev = 1, name = "P", goals = { levelingGoal() } }
		local str, err = Codec.encodeBundle(bundle)
		assert.is_string(str, tostring(err))
		local got = assert(Codec.decodeBundle(str))
		assert.is_nil(got.goals[1].recipes["2387"])
		assert.equal(2575, got.goals[1].recipes[2387].out)
		bundle.v = 3
		local nope, nerr = Codec.encodeBundle(bundle)
		assert.is_nil(nope)
		assert.equal("unsupported pack schema version", nerr)
	end)

	it("keeps accepting v1 and v2 goals", function()
		local Codec = loadCodec()
		for name, goal in pairs(fixtures()) do
			assert.is_true(Codec.validateGoal(goal), name)
		end
	end)
end)

-- Criterion 14: a released addon (tag v2.1.0) refuses the v3 string by version.
describe("goal codec v3 against the released codec (v2.1.0)", function()
	local function releasedCodec()
		local pipe = io.popen("git show v2.1.0:goals/codec.lua 2>&1")
		if not pipe then return nil end
		local src = pipe:read("*a")
		pipe:close()
		if not src or not src:find("^local _, ns = %.%.%.") then return nil end
		local tmp = os.tmpname()
		local fh = assert(io.open(tmp, "wb"))
		fh:write(src)
		fh:close()
		local ns = {}
		local chunk = assert(loadfile(tmp))
		os.remove(tmp)
		chunk("TiW", ns)
		return ns.Goals.Codec
	end

	it("refuses the v3 import string with 'unsupported goal schema version'", function()
		local old = releasedCodec()
		if not old then
			pending("tag v2.1.0 is not available here (git show failed)")
			return
		end
		local goal = {
			v = 3, id = "tiw:level", rev = 1, name = "Tailoring 1-300", kind = "leveling",
			scope = "perchar", profession = 197, target = 300, steps = {},
			done = { evaluator = "skill", params = { profession = 197, amount = 300 } },
			route = { { type = "craft", spell = 2387, to = 40 } },
		}
		local got, err = old.decode(rawEncode(goal))
		assert.is_nil(got)
		assert.equal("unsupported goal schema version", err)
	end)
end)
