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

	it("rejects schema versions other than 1 or 2 (v2 = §3a showif)", function()
		local got, err = decodeMutated(function(g) g.v = 3 end)
		assert.is_nil(got)
		assert.matches("version", err)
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
