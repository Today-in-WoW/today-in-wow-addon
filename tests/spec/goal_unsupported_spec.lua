-- tests/spec/goal_unsupported_spec.lua  ·  goal-format §4 forward safety.
-- A step whose evaluator is KNOWN but whose params fail validate (a key a newer
-- format added) is unsupported: it must never be evaluated with a guessed
-- meaning, live (Engine) or offline (Offline.goalFor). Same outcome as an
-- unknown evaluator: the engine builds no ref, offline answers stale.
-- Run from the repo root: busted

local NOW = 1747776000
local KEY = "Alt-Area52"

local function harness()
	local mock = dofile("tests/wow_mock.lua")
	mock.install()
	mock.now = NOW
	_G.TiWDB = nil
	_G.UnitName = function() return "Main" end
	_G.GetRealmName = function() return "Area52" end
	local ns = {}
	for _, f in ipairs({
		"goals/registry.lua", "goals/store.lua", "goals/substrate.lua",
		"goals/offline.lua", "goals/engine.lua",
	}) do
		assert(loadfile(f))("TiW", ns)
	end
	mock.fireEvent("ADDON_LOADED", "TiW")
	return ns, mock
end

-- A strict evaluator: only { quest = number } validates; every evaluate call is
-- recorded so a test can prove a step was never read.
local function strictEvaluator(ns, name, event)
	local spy = { seen = {} }
	ns.Goals.Registry.register(name, {
		events = { event },
		validate = function(params)
			return ns.Goals.Registry.checkParams(params, { required = { quest = "number" } })
		end,
		evaluate = function(params)
			spy.seen[#spy.seen + 1] = params
			return { done = true }
		end,
	})
	return spy
end

local function byIndex(vm)
	local m = {}
	for _, r in ipairs(vm) do m[r.index] = r end
	return m
end

describe("Engine.Start — unsupported steps are never evaluated", function()
	after_each(function() _G.TiWDB = nil end)

	local function goalWith(step2)
		return { v = 2, id = "tiw:u", rev = 1, name = "u", scope = "account",
			steps = {
				{ label = "good", evaluator = "strict", params = { quest = 1 } },
				step2,
			} }
	end

	local function run(ns, mock, goal)
		ns.Goals.Store.install(goal)
		local lastVM
		ns.Goals.Engine.SetRender(function(vm) lastVM = vm end)
		ns.Goals.Engine.Start()
		mock.advance(1)
		return lastVM
	end

	it("known evaluator + params that fail validate: no row, no evaluate call", function()
		local ns, mock = harness()
		local spy = strictEvaluator(ns, "strict", "EV_STRICT")
		local goal = goalWith({ label = "bad", evaluator = "strict",
			params = { quest = 2, modifier = "shift" } })
		local vm = run(ns, mock, goal)

		assert.same({ 2 }, ns.Goals.Store.list()[1].state.unsupported)
		local rows = byIndex(vm)
		assert.is_table(rows[1])
		assert.is_nil(rows[2])
		assert.same(1, #spy.seen)
		assert.same({ quest = 1 }, spy.seen[1])
	end)

	it("unknown evaluator behaves the same (no row, no evaluate call)", function()
		local ns, mock = harness()
		local spy = strictEvaluator(ns, "strict", "EV_STRICT")
		local vm = run(ns, mock, goalWith({ label = "bad", evaluator = "from_the_future",
			params = {} }))
		assert.is_nil(byIndex(vm)[2])
		assert.same(1, #spy.seen)
	end)

	it("a showif condition that fails validate drops its step, never evaluates either", function()
		local ns, mock = harness()
		local spy = strictEvaluator(ns, "strict", "EV_STRICT")
		local goal = goalWith({ label = "gated", evaluator = "strict", params = { quest = 3 },
			showif = { evaluator = "strict", params = { quest = 4, extra = true } } })
		local vm = run(ns, mock, goal)

		assert.is_nil(byIndex(vm)[2])
		assert.same(1, #spy.seen)
		assert.same({ quest = 1 }, spy.seen[1])
	end)

	it("registers no event for a dropped step", function()
		local ns, mock = harness()
		strictEvaluator(ns, "strict", "EV_STRICT")
		strictEvaluator(ns, "only_bad", "EV_ONLY_BAD")
		ns.Goals.Store.install(goalWith({ label = "bad", evaluator = "only_bad",
			params = { quest = 2, modifier = "shift" } }))
		ns.Goals.Engine.Start()
		local listening = false
		for _, f in ipairs(mock.frames) do
			if f._events["EV_ONLY_BAD"] then listening = true end
		end
		assert.is_false(listening)
	end)

	it("stays correct when the stored unsupported list is stale (addon upgrade)", function()
		local ns, mock = harness()
		local spy = strictEvaluator(ns, "strict", "EV_STRICT")
		ns.Goals.Store.install(goalWith({ label = "bad", evaluator = "strict",
			params = { quest = 2, modifier = "shift" } }))
		ns.Goals.Store.list()[1].state.unsupported = {}   -- list says "all supported"
		ns.Goals.Engine.SetRender(function() end)
		ns.Goals.Engine.Start()
		mock.advance(1)
		assert.same(1, #spy.seen)
	end)
end)

describe("Offline.goalFor — unsupported steps answer stale, never evaluate", function()
	after_each(function() _G.TiWDB = nil end)

	local function seeded()
		local ns, mock = harness()
		local spy = strictEvaluator(ns, "strict", "EV_STRICT")
		ns.Goals.Store.writeSubstrate(KEY, { seen = NOW - 100,
			meta = { level = 80 }, lockouts = {}, currencies = {}, quests = "" })
		return ns, mock, spy
	end

	it("params that fail validate → stale row, evaluator never called", function()
		local ns, _, spy = seeded()
		local goal = { v = 1, id = "tiw:u", rev = 1, name = "u", scope = "perchar",
			steps = { { label = "bad", evaluator = "strict",
			            params = { quest = 2, modifier = "shift" } } } }
		local row = ns.Goals.Offline.goalFor(KEY, goal).steps[1]
		assert.is_false(row.result.done)
		assert.is_true(row.result.stale)
		assert.same(0, #spy.seen)
	end)

	it("stays stale even when the step declares resets", function()
		local ns, mock, spy = seeded()
		mock.secondsToWeeklyReset = 259200
		local goal = { v = 1, id = "tiw:u", rev = 1, name = "u", scope = "perchar",
			steps = { { label = "bad", evaluator = "strict", resets = "weekly",
			            params = { quest = 2, modifier = "shift" } } } }
		local row = ns.Goals.Offline.goalFor(KEY, goal).steps[1]
		assert.is_true(row.result.stale)
		assert.same(0, #spy.seen)
	end)

	it("a showif that fails validate: step is not evaluated, nothing is hidden by a guess", function()
		local ns, _, spy = seeded()
		local goal = { v = 2, id = "tiw:u", rev = 1, name = "u", scope = "perchar",
			steps = { { label = "gated", evaluator = "strict", params = { quest = 3 },
			            showif = { evaluator = "strict", params = { quest = 4, extra = true } } } } }
		local row = ns.Goals.Offline.goalFor(KEY, goal).steps[1]
		assert.is_nil(row.visible)
		assert.is_true(row.result.stale)
		assert.same(0, #spy.seen)
	end)

	it("a supported step beside an unsupported one still evaluates", function()
		local ns, _, spy = seeded()
		local goal = { v = 1, id = "tiw:u", rev = 1, name = "u", scope = "perchar",
			steps = {
				{ label = "good", evaluator = "strict", params = { quest = 1 } },
				{ label = "bad", evaluator = "strict", params = { quest = 2, modifier = "shift" } },
			} }
		local steps = ns.Goals.Offline.goalFor(KEY, goal).steps
		assert.is_true(steps[1].result.done)
		assert.is_true(steps[2].result.stale)
		assert.same(1, #spy.seen)
	end)
end)
