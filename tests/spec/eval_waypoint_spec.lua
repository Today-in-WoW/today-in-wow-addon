-- tests/spec/eval_waypoint_spec.lua  ·  the `waypoint` evaluator (goal-directions D2, B1, B4, B5).
-- A waypoint step is a place to go: done while its arrival rule is met, never
-- counted toward the goal. The adapter is stubbed here; its own game calls are
-- covered in goal_directions_spec.lua.
-- Run from the repo root: busted

local ME = "Main-Realm"
local AT = { map = 2248, x = 1200, y = 3400, enter = 2501 }

local function harness()
	local mock = dofile("tests/wow_mock.lua")
	mock.install()
	_G.TiWDB = nil
	_G.UnitName = function() return "Main" end
	_G.GetRealmName = function() return "Realm" end
	_G.UnitLevel = function() return 80 end
	_G.UnitClass = function() return "Mage", "MAGE" end
	local ns = {}
	ns.charKey = function() return UnitName("player") .. "-" .. GetRealmName() end
	for _, f in ipairs({
		"goals/registry.lua", "goals/store.lua", "goals/substrate.lua",
		"goals/offline.lua", "goals/season.lua", "goals/presenter.lua",
		"goals/evaluators/flag.lua", "goals/evaluators/waypoint.lua",
	}) do
		assert(loadfile(f))("TiW", ns)
	end
	mock.fireEvent("ADDON_LOADED", "TiW")
	return ns
end

-- A stub adapter whose arrival answer the spec flips.
local function stubAdapter(ns)
	local adapter = { inside = false, asked = {} }
	function adapter.arrivedNow(at)
		adapter.asked[#adapter.asked + 1] = at
		return adapter.inside
	end
	ns.Goals.DirectionsAdapter = adapter
	return adapter
end

local function evaluator(ns) return ns.Goals.Registry.get("waypoint") end

describe("waypoint.validate", function()
	it("accepts empty params", function()
		assert.is_true(evaluator(harness()).validate({}))
	end)

	it("rejects any param key", function()
		local ok, err = evaluator(harness()).validate({ map = 1 })
		assert.is_nil(ok)
		assert.is_string(err)
	end)

	it("rejects params that are not a table", function()
		local ok, err = evaluator(harness()).validate(nil)
		assert.is_nil(ok)
		assert.is_string(err)
	end)

	it("listens to the map-change events and does not count toward the goal", function()
		local ns = harness()
		local def = evaluator(ns)
		assert.same({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" },
			def.events)
		assert.is_false(ns.Goals.Registry.countsTowardGoal("waypoint"))
	end)
end)

describe("waypoint.evaluate", function()
	it("done while the arrival rule is met", function()
		local ns = harness()
		local adapter = stubAdapter(ns)
		adapter.inside = true
		local r = evaluator(ns).evaluate({}, nil, { at = AT })
		assert.is_true(r.done)
		assert.is_nil(r.stale)
		assert.equal(AT, adapter.asked[1])
	end)

	it("not done after the player leaves", function()
		local ns = harness()
		local adapter = stubAdapter(ns)
		adapter.inside = true
		assert.is_true(evaluator(ns).evaluate({}, nil, { at = AT }).done)
		adapter.inside = false
		local r = evaluator(ns).evaluate({}, nil, { at = AT })
		assert.is_false(r.done)
		assert.is_nil(r.stale)
	end)

	it("not done for an offline character", function()
		local ns = harness()
		local adapter = stubAdapter(ns)
		adapter.inside = true
		local r = evaluator(ns).evaluate({}, ME, { at = AT })
		assert.same({ done = false }, r)
		assert.equal(0, #adapter.asked)
	end)

	it("not done without at", function()
		local ns = harness()
		local adapter = stubAdapter(ns)
		adapter.inside = true
		assert.same({ done = false }, evaluator(ns).evaluate({}, nil, {}))
		assert.same({ done = false }, evaluator(ns).evaluate({}, nil, nil))
		assert.equal(0, #adapter.asked)
	end)

	it("done while the player stands at either location of a list at", function()
		local ns = harness()
		assert(loadfile("goals/directions.lua"))("TiW", ns)
		local D = ns.Goals.Directions
		-- Map id = inst; x and y scale down by 10 to yards.
		local function resolve(at) return { inst = at.map, x = at.x / 10, y = at.y / 10 } end
		local here
		ns.Goals.DirectionsAdapter = { arrivedNow = function(at) return D.arrived(at, here, resolve) end }
		local step = { at = { { map = 10, x = 1000, y = 1000 }, { map = 20, x = 5000, y = 5000 } } }
		here = { point = { inst = 10, x = 100, y = 100 } }
		assert.is_true(evaluator(ns).evaluate({}, nil, step).done)
		here = { point = { inst = 20, x = 500, y = 500 } }
		assert.is_true(evaluator(ns).evaluate({}, nil, step).done)
		here = { point = { inst = 10, x = 500, y = 500 } }
		assert.is_false(evaluator(ns).evaluate({}, nil, step).done)
	end)

	it("stale without the adapter", function()
		local ns = harness()
		assert.is_nil(ns.Goals.DirectionsAdapter)
		assert.same({ done = false, stale = true }, evaluator(ns).evaluate({}, nil, { at = AT }))
	end)
end)

describe("waypoint in the presenter", function()
	local function goal()
		return { v = 1, id = "g:wp", rev = 1, name = "Waypoint goal", scope = "perchar",
			steps = {
				{ label = "Real", evaluator = "flag", params = { quest = 1 } },
				{ label = "Enter the citadel", evaluator = "waypoint", params = {}, at = AT },
			} }
	end

	it("does not count toward the goal", function()
		local ns = harness()
		ns.Goals.Store.install(goal())
		local flat = {
			{ id = "g:wp", index = 1, label = "Real", result = { done = true } },
			{ id = "g:wp", index = 2, label = "Enter the citadel", result = { done = false } },
		}
		local entry = ns.Goals.Presenter.library(flat).available[1]
		assert.equal("done", entry.state)
		assert.equal(1, entry.done)
		assert.equal(1, entry.total)
		assert.equal(2, #entry.steps)
		assert.equal("Enter the citadel", entry.steps[2].label)
		assert.equal(AT, entry.steps[2].at)
	end)
end)
