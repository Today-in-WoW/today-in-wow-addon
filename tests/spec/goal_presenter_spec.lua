-- tests/spec/goal_presenter_spec.lua  ·  goals/presenter.lua.
-- View-model assembly for the two display surfaces: Presenter.pinned (always-on
-- panel) and Presenter.matrix (goals×characters grid). Pure shaping over a
-- threaded Engine flatVM (current char) + Offline substrate reads (alts).
-- Run from the repo root: busted

local NOW = 1747776000
local ME = "Main-Realm"

-- Not-collected mount journal (goal-level `done` evaluates false) unless a test
-- overrides it; keeps step-level states from being masked by goalDone.
local NOT_COLLECTED = { GetMountInfoByID = function()
	return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
end }
local COLLECTED = { GetMountInfoByID = function()
	return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, true
end }

local function harness(cfg)
	cfg = cfg or {}
	local mock = dofile("tests/wow_mock.lua")
	mock.install()
	mock.now = NOW
	_G.TiWDB = nil
	_G.UnitName = function() return "Main" end
	_G.GetRealmName = function() return "Realm" end
	_G.UnitLevel = function() return cfg.level or 80 end
	_G.UnitClass = function() return "Mage", "MAGE" end
	_G.C_MountJournal = cfg.mount or NOT_COLLECTED
	-- current-char step APIs are NOT used: the presenter takes the current
	-- char's step results from the threaded flatVM, never re-evaluates them.
	local ns = {}
	ns.charKey = function() return UnitName("player") .. "-" .. GetRealmName() end   -- the retail key core/namespace.lua builds
	for _, f in ipairs({
		"goals/registry.lua", "goals/store.lua", "goals/substrate.lua",
		"goals/offline.lua", "goals/season.lua", "goals/presenter.lua",
		"goals/evaluators/lockout.lua", "goals/evaluators/currency.lua",
		"goals/evaluators/flag.lua", "goals/evaluators/collected.lua",
		"goals/evaluators/skill.lua", "goals/evaluators/group.lua", "goals/evaluators/waypoint.lua",
		"goals/ui_matrix.lua",
	}) do
		assert(loadfile(f))("TiW", ns)
	end
	mock.fireEvent("ADDON_LOADED", "TiW")
	return ns, mock
end

-- Goal builders -------------------------------------------------------------
local function gFarm()   -- perchar, require 80, lockout boss 12, goal-level done = mount
	return { v = 1, id = "g:farm", rev = 1, name = "Farm Invincible", scope = "perchar",
		require = { level = 80 },
		done = { evaluator = "collected", params = { mount = 363 } },
		steps = { { label = "Kill LK", evaluator = "lockout",
		            params = { instance = 631, difficulty = 6, encounter = 12 } } } }
end
local function gCrests()  -- perchar, single currency-cap step
	return { v = 1, id = "g:crests", rev = 1, name = "Weekly Crests", scope = "perchar",
		steps = { { label = "Cap", evaluator = "currency",
		            params = { currency = 3418, cap = true } } } }
end
local function gMount()   -- account, single collected step
	return { v = 1, id = "g:mount", rev = 1, name = "Collect Mount", scope = "account",
		steps = { { label = "Obtain", evaluator = "collected", params = { mount = 999 } } } }
end
local function gSeasonal(date)  -- account, gated by a `date` window
	return { v = 1, id = "g:seasonal", rev = 1, name = "Seasonal", scope = "account",
		date = date,
		steps = { { label = "Do it", evaluator = "collected", params = { mount = 555 } } } }
end

-- Substrate seeding for alts -------------------------------------------------
local function seedAlt(ns, key, over)
	over = over or {}
	ns.Goals.Store.writeSubstrate(key, {
		seen = NOW - 100,
		meta = { level = over.level or 80, class = "MAGE" },
		lockouts = over.lockouts or {},
		currencies = over.currencies or {},
		quests = over.quests or "",
	})
end

local function iccRow(bossKilled)
	local kills = {}
	for j = 1, 12 do kills[j] = false end
	kills[12] = bossKilled and true or false
	return { instance = 631, difficulty = 6, locked = true,
	         expiry = NOW + 100000, progress = 6, kills = kills }
end

-- flatVM row helper: result table per §5.
local function row(id, index, label, result)
	return { id = id, index = index, label = label, result = result }
end

-- ===========================================================================
-- Presenter.pinned
-- ===========================================================================

describe("Presenter.pinned — selection & grouping", function()
	it("includes only pinned && active goals, in display order (pinned-section arrangement)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm());  S.setPinned("g:farm", true)    -- pinned first
		S.install(gCrests()); S.setPinned("g:crests", true) -- pinned second
		S.install(gMount())   -- active but NOT pinned
		local flat = {
			row("g:farm", 1, "Kill LK", { done = true }),
			row("g:crests", 1, "Cap", { done = false, progress = 14, max = 16 }),
		}
		local vm = ns.Goals.Presenter.pinned(flat)
		local ids = {}
		for _, g in ipairs(vm.goals) do ids[#ids + 1] = g.id end
		assert.same({ "g:farm", "g:crests" }, ids)
	end)

	it("respects an explicit section order set via Store.setSectionOrder", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.install(gCrests())
		S.setSectionOrder(true, { "g:crests", "g:farm" })   -- pin both, crests first
		local vm = ns.Goals.Presenter.pinned({
			row("g:farm", 1, "Kill LK", { done = true }),
			row("g:crests", 1, "Cap", { done = false }),
		})
		local ids = {}
		for _, g in ipairs(vm.goals) do ids[#ids + 1] = g.id end
		assert.same({ "g:crests", "g:farm" }, ids)
	end)

	it("a pinned but INACTIVE goal is excluded", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests()); S.setPinned("g:crests", true); S.setActive("g:crests", false)
		assert.same({}, ns.Goals.Presenter.pinned({}).goals)
	end)

	it("a pinned goal OUT OF SEASON (date window) is excluded", function()
		local ns = harness()
		_G.C_DateAndTime.GetCurrentCalendarTime = function()
			return { year = 2026, month = 8, monthDay = 1 }
		end
		local S = ns.Goals.Store
		S.install(gSeasonal({ from = "2026-06-21", to = "2026-07-05" }))
		S.setPinned("g:seasonal", true)
		assert.same({}, ns.Goals.Presenter.pinned({}).goals)
	end)

	it("a pinned goal IN SEASON is included", function()
		local ns = harness()
		_G.C_DateAndTime.GetCurrentCalendarTime = function()
			return { year = 2026, month = 6, monthDay = 25 }
		end
		local S = ns.Goals.Store
		S.install(gSeasonal({ from = "2026-06-21", to = "2026-07-05" }))
		S.setPinned("g:seasonal", true)
		local vm = ns.Goals.Presenter.pinned({ row("g:seasonal", 1, "Do it", { done = false }) })
		assert.equal(1, #vm.goals)
		assert.equal("g:seasonal", vm.goals[1].id)
	end)

	it("groups flatVM rows into a goal's steps in index order, carrying name + scope", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests()); S.setPinned("g:crests", true)
		local g = ns.Goals.Presenter.pinned({
			row("g:crests", 1, "Cap", { done = false, progress = 14, max = 16 }),
		}).goals[1]
		assert.equal("Weekly Crests", g.name)
		assert.equal("perchar", g.scope)
		assert.equal(1, #g.steps)
		assert.equal("Cap", g.steps[1].label)
		assert.equal(14, g.steps[1].result.progress)
	end)
end)

describe("Presenter.pinned — aggregate state", function()
	local function pinnedFarm(ns, stepResult, mount)
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		return ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", stepResult) }).goals[1]
	end

	it("all steps done → state 'done', done/total = 1/1", function()
		local ns = harness()
		local g = pinnedFarm(ns, { done = true })
		assert.equal("done", g.state)
		assert.equal(1, g.done)
		assert.equal(1, g.total)
	end)

	it("no steps done → state 'todo'", function()
		local ns = harness()
		assert.equal("todo", pinnedFarm(ns, { done = false }).state)
	end)

	it("single-step goal surfaces progress/max on the header (currency n/m)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests()); S.setPinned("g:crests", true)
		local g = ns.Goals.Presenter.pinned({
			row("g:crests", 1, "Cap", { done = false, progress = 14, max = 16 }),
		}).goals[1]
		assert.equal(14, g.progress)
		assert.equal(16, g.max)
	end)

	it("goal-level `done` (mount collected) forces 'done' regardless of step state", function()
		local ns = harness({ mount = COLLECTED })
		assert.equal("done", pinnedFarm(ns, { done = false }).state)
	end)

	it("goal-level `done` also resolves every step to done (struck), not just the header", function()
		local ns = harness({ mount = COLLECTED })
		local g = pinnedFarm(ns, { done = false })
		assert.equal("done", g.state)
		assert.is_true(g.steps[1].result.done)
	end)

	it("a stale step with nothing done → state 'stale'", function()
		local ns = harness()
		assert.equal("stale", pinnedFarm(ns, { done = false, stale = true }).state)
	end)
end)

describe("Presenter.pinned — nextAlt hint", function()
	it("points at the first other assigned+eligible+not-done character (id order)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)   -- chars = "all"
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(true) } })   -- done
		seedAlt(ns, "Bbb-Realm", { lockouts = { iccRow(false) } })  -- not done
		local g = ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", { done = true }) }).goals[1]
		assert.equal("Bbb-Realm", g.nextAlt)
	end)

	it("nil when every other character is already done", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(true) } })
		local g = ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", { done = true }) }).goals[1]
		assert.is_nil(g.nextAlt)
	end)

	it("skips an ineligible alt (below the goal's require.level)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		seedAlt(ns, "Aaa-Realm", { level = 70, lockouts = { iccRow(false) } })  -- ineligible
		seedAlt(ns, "Bbb-Realm", { level = 80, lockouts = { iccRow(false) } })  -- eligible, todo
		local g = ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", { done = true }) }).goals[1]
		assert.equal("Bbb-Realm", g.nextAlt)
	end)

	it("skips an unassigned alt (assignment is a charKey set, not 'all')", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		S.setChars("g:farm", { [ME] = true, ["Bbb-Realm"] = true })   -- Aaa not assigned
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(false) } })
		seedAlt(ns, "Bbb-Realm", { lockouts = { iccRow(false) } })
		local g = ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", { done = true }) }).goals[1]
		assert.equal("Bbb-Realm", g.nextAlt)
	end)

	it("nil for an account-scope goal (no per-character farm)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gMount()); S.setPinned("g:mount", true)
		seedAlt(ns, "Aaa-Realm", {})
		local g = ns.Goals.Presenter.pinned({ row("g:mount", 1, "Obtain", { done = false }) }).goals[1]
		assert.is_nil(g.nextAlt)
	end)

	it("nil when goal-level done is true (account-wide complete → nobody farms)", function()
		local ns = harness({ mount = COLLECTED })
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(false) } })
		local g = ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", { done = false }) }).goals[1]
		assert.is_nil(g.nextAlt)
	end)
end)

describe("Presenter.pinned — completed-step/goal hiding (display prefs)", function()
	local function gTwo()
		return { v = 1, id = "g:two", rev = 1, name = "Two Steps", scope = "perchar",
			steps = {
				{ label = "A", evaluator = "flag", params = { quest = 1 } },
				{ label = "B", evaluator = "flag", params = { quest = 2 } },
			} }
	end

	it("hideCompletedSteps renders only unfinished steps; header count stays full", function()
		local ns = harness()
		ns.Goals.GetPref = function(k) return k == "hideCompletedSteps" end
		local S = ns.Goals.Store
		S.install(gTwo()); S.setPinned("g:two", true)
		local g = ns.Goals.Presenter.pinned({
			row("g:two", 1, "A", { done = true }),
			row("g:two", 2, "B", { done = false }),
		}).goals[1]
		assert.equal(1, #g.steps)
		assert.equal("B", g.steps[1].label)
		assert.equal(1, g.done)   -- aggregate header count is unchanged
		assert.equal(2, g.total)
	end)

	it("hideCompletedGoals drops a done goal with no next-character nudge", function()
		local ns = harness()
		ns.Goals.GetPref = function(k) return k == "hideCompletedGoals" end
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)   -- no alts → nextAlt nil
		assert.same({}, ns.Goals.Presenter.pinned({
			row("g:farm", 1, "Kill LK", { done = true }) }).goals)
	end)

	it("hideCompletedGoals demotes (not hides) a done goal another character still needs", function()
		local ns = harness()
		ns.Goals.GetPref = function(k) return k == "hideCompletedGoals" end
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		S.install(gMount()); S.setPinned("g:mount", true)
		S.setSectionOrder(true, { "g:farm", "g:mount" })            -- farm ordered above mount
		seedAlt(ns, "Bbb-Realm", { lockouts = { iccRow(false) } })   -- alt still needs farm
		-- farm is done on the current char but an alt needs it -> kept, but sunk
		-- below the still-active mount goal despite being first in store order.
		local vm = ns.Goals.Presenter.pinned({
			row("g:farm", 1, "Kill LK", { done = true }),
			row("g:mount", 1, "Obtain", { done = false }),
		})
		assert.equal(2, #vm.goals)
		assert.equal("g:mount", vm.goals[1].id)
		assert.equal("g:farm", vm.goals[2].id)
		assert.equal("Bbb-Realm", vm.goals[2].nextAlt)
	end)

	it("no pref accessor → nothing hidden (raw shaping for other specs)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		local vm = ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", { done = true }) })
		assert.equal(1, #vm.goals)            -- done goal still present
		assert.equal(1, #vm.goals[1].steps)   -- done step still present
	end)
end)

describe("Presenter — account-wide ignored steps (per-step checkbox)", function()
	local function gTwo()
		return { v = 1, id = "g:two", rev = 1, name = "Two Steps", scope = "perchar",
			steps = {
				{ label = "A", evaluator = "flag", params = { quest = 1 } },
				{ label = "B", evaluator = "flag", params = { quest = 2 } },
			} }
	end
	local twoRows = function()
		return {
			row("g:two", 1, "A", { done = true }),
			row("g:two", 2, "B", { done = false }),
		}
	end

	it("pinned: an ignored step leaves the aggregate AND the HUD step list", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gTwo()); S.setPinned("g:two", true)
		S.setIgnored("g:two", 2, true)                   -- drop the unfinished step
		local g = ns.Goals.Presenter.pinned(twoRows()).goals[1]
		assert.equal(1, g.done)
		assert.equal(1, g.total)                         -- 1/1, not 1/2
		assert.equal("done", g.state)                    -- only step A counts, and it's done
		assert.equal(1, #g.steps)                        -- ignored step is gone from the HUD
		assert.equal("A", g.steps[1].label)
	end)

	it("library: the detail keeps the ignored step (tagged), but it's out of the count", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gTwo())                                -- available section
		S.setIgnored("g:two", 2, true)
		local entry = ns.Goals.Presenter.library(twoRows()).available[1]
		assert.equal(2, #entry.steps)                    -- both rows still shown (for the checkbox)
		assert.is_true(entry.steps[2].ignored)
		assert.is_nil(entry.steps[1].ignored or nil)     -- step A still tracked
		assert.equal(1, entry.total)                     -- but the count excludes B
		assert.equal(1, entry.done)
	end)

	it("matrix: the current cell count drops the ignored step", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gTwo())
		S.setIgnored("g:two", 2, true)
		local c = ns.Goals.Presenter.matrix({
			row("g:two", 1, "A", { done = true }),
			row("g:two", 2, "B", { done = true }),
		}).goals[1].cells[ME]
		assert.equal(1, c.done)
		assert.equal(1, c.total)                         -- 1/1, not 2/2
	end)
end)

-- ===========================================================================
-- Presenter.matrix
-- ===========================================================================

describe("Presenter.pinned — icon/tooltip passthrough", function()
	it("carries goal-level icon + tooltip from the installed goal", function()
		local ns = harness()
		local S = ns.Goals.Store
		local g = gCrests(); g.icon = 111; g.tooltip = "the crest cap"
		S.install(g); S.setPinned("g:crests", true)
		local vm = ns.Goals.Presenter.pinned({ row("g:crests", 1, "Cap", { done = false }) }).goals[1]
		assert.equal(111, vm.icon)
		assert.equal("the crest cap", vm.tooltip)
	end)

	it("carries per-step icon + tooltip by index from the installed goal", function()
		local ns = harness()
		local S = ns.Goals.Store
		local g = gCrests(); g.steps[1].icon = 222; g.steps[1].tooltip = "cap it weekly"
		S.install(g); S.setPinned("g:crests", true)
		local step = ns.Goals.Presenter.pinned({ row("g:crests", 1, "Cap", { done = false }) }).goals[1].steps[1]
		assert.equal(222, step.icon)
		assert.equal("cap it weekly", step.tooltip)
	end)

	it("icon/tooltip are nil when the goal/step omits them (optional)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests()); S.setPinned("g:crests", true)
		local vm = ns.Goals.Presenter.pinned({ row("g:crests", 1, "Cap", { done = false }) }).goals[1]
		assert.is_nil(vm.icon)
		assert.is_nil(vm.tooltip)
		assert.is_nil(vm.steps[1].icon)
		assert.is_nil(vm.steps[1].tooltip)
	end)
end)

describe("Presenter.matrix — goal icon passthrough", function()
	it("carries goal-level icon + tooltip on each goal row", function()
		local ns = harness()
		local g = gMount(); g.icon = 333; g.tooltip = "account-wide mount"
		ns.Goals.Store.install(g)
		local goalRow = ns.Goals.Presenter.matrix({}).goals[1]
		assert.equal(333, goalRow.icon)
		assert.equal("account-wide mount", goalRow.tooltip)
	end)
end)

describe("Presenter.library — category/desc passthrough", function()
	it("carries goal-level category + desc onto the entry", function()
		local ns = harness()
		local g = gCrests(); g.category = "Midnight • Currency"; g.desc = "Cap your crests."
		ns.Goals.Store.install(g)
		local entry = ns.Goals.Presenter.library({
			row("g:crests", 1, "Cap", { done = false }),
		}).available[1]
		assert.equal("Midnight • Currency", entry.category)
		assert.equal("Cap your crests.", entry.desc)
	end)

	it("carries per-step note + resets onto each step", function()
		local ns = harness()
		local g = gFarm(); g.steps[1].note = "Solo viable"; g.steps[1].resets = "weekly"
		ns.Goals.Store.install(g)
		local step = ns.Goals.Presenter.library({
			row("g:farm", 1, "Kill LK", { done = false }),
		}).available[1].steps[1]
		assert.equal("Solo viable", step.note)
		assert.equal("weekly", step.resets)
	end)
end)

describe("Presenter.goalChars — per-goal character progress (detail panel)", function()
	it("returns {} for an unknown goal id", function()
		local ns = harness()
		assert.same({}, ns.Goals.Presenter.goalChars({}, "g:nope"))
	end)

	it("current character first, carrying class + live cell state", function()
		local ns = harness()
		ns.Goals.Store.install(gFarm())   -- chars = "all"
		local list = ns.Goals.Presenter.goalChars(
			{ row("g:farm", 1, "Kill LK", { done = true }) }, "g:farm")
		assert.equal(ME, list[1].key)
		assert.equal("Main", list[1].name)
		assert.equal("Realm", list[1].realm)
		assert.equal("MAGE", list[1].class)
		assert.is_true(list[1].current)
		assert.equal("done", list[1].state)
	end)

	it("alts follow id-sorted, each with substrate-derived state + class", function()
		local ns = harness()
		ns.Goals.Store.install(gFarm())
		seedAlt(ns, "Zed-Realm", { lockouts = { iccRow(false) } })   -- todo
		seedAlt(ns, "Abe-Realm", { lockouts = { iccRow(true) } })    -- done
		local list = ns.Goals.Presenter.goalChars(
			{ row("g:farm", 1, "Kill LK", { done = false }) }, "g:farm")
		assert.equal(ME, list[1].key)
		assert.equal("Abe-Realm", list[2].key)
		assert.equal("done", list[2].state)
		assert.equal("MAGE", list[2].class)
		assert.equal("Zed-Realm", list[3].key)
		assert.equal("todo", list[3].state)
	end)

	it("excludes characters the goal is not assigned to", function()
		local ns = harness()
		ns.Goals.Store.install(gFarm())
		ns.Goals.Store.setChars("g:farm", { [ME] = true })   -- only the main
		seedAlt(ns, "Abe-Realm", { lockouts = { iccRow(false) } })
		local list = ns.Goals.Presenter.goalChars(
			{ row("g:farm", 1, "Kill LK", { done = false }) }, "g:farm")
		assert.equal(1, #list)
		assert.equal(ME, list[1].key)
	end)

	it("an assigned-but-unseen alt appears as nodata", function()
		local ns = harness()
		ns.Goals.Store.install(gFarm())
		ns.Goals.Store.setChars("g:farm", { [ME] = true, ["Ghost-Realm"] = true })
		local list = ns.Goals.Presenter.goalChars(
			{ row("g:farm", 1, "Kill LK", { done = false }) }, "g:farm")
		assert.equal("Ghost-Realm", list[2].key)
		assert.equal("nodata", list[2].state)
	end)

	it("account-scope goal broadcasts the one answer to every assigned column", function()
		local ns = harness()   -- mount 999 not collected → todo
		ns.Goals.Store.install(gMount())
		seedAlt(ns, "Abe-Realm", {})
		local list = ns.Goals.Presenter.goalChars(
			{ row("g:mount", 1, "Obtain", { done = false }) }, "g:mount")
		assert.equal("todo", list[1].state)
		assert.equal("todo", list[2].state)
	end)
end)

describe("Presenter.library — the goals window's two sections", function()
	local function ids(t)
		local o = {}
		for _, g in ipairs(t) do o[#o + 1] = g.id end
		return o
	end

	it("splits installed goals into pinned and available, each in display order", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		S.install(gCrests())   -- available
		S.install(gMount())    -- available
		local lib = ns.Goals.Presenter.library({})
		assert.same({ "g:farm" }, ids(lib.pinned))
		assert.same({ "g:crests", "g:mount" }, ids(lib.available))
	end)

	it("carries name/icon/scope/steps for the detail panel", function()
		local ns = harness()
		local g = gCrests(); g.icon = 555
		ns.Goals.Store.install(g)
		local entry = ns.Goals.Presenter.library({
			row("g:crests", 1, "Cap", { done = false, progress = 14, max = 16 }),
		}).available[1]
		assert.equal("Weekly Crests", entry.name)
		assert.equal(555, entry.icon)
		assert.equal("perchar", entry.scope)
		assert.equal("Cap", entry.steps[1].label)
		assert.equal(14, entry.steps[1].result.progress)
	end)

	it("available section honors an explicit arranged order", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gMount()); S.install(gFarm()); S.install(gCrests())
		S.setSectionOrder(false, { "g:crests", "g:mount", "g:farm" })
		assert.same({ "g:crests", "g:mount", "g:farm" }, ids(ns.Goals.Presenter.library({}).available))
	end)
end)

describe("Presenter.matrix — axes", function()
	it("current character is the first column; others follow id-sorted", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests())
		seedAlt(ns, "Zed-Realm", {})
		seedAlt(ns, "Abe-Realm", {})
		local vm = ns.Goals.Presenter.matrix({})
		assert.equal(ME, vm.chars[1].key)
		assert.is_true(vm.chars[1].current)
		assert.equal("Abe-Realm", vm.chars[2].key)
		assert.equal("Zed-Realm", vm.chars[3].key)
	end)

	it("the current character is a column even with no substrate of its own", function()
		local ns = harness()
		ns.Goals.Store.install(gCrests())
		local vm = ns.Goals.Presenter.matrix({})
		assert.equal(ME, vm.chars[1].key)
	end)

	it("columns carry display meta: name, realm, class, level", function()
		local ns = harness()
		ns.Goals.Store.install(gCrests())
		seedAlt(ns, "Abe-Realm", { level = 70 })
		local vm = ns.Goals.Presenter.matrix({})
		assert.equal("Main", vm.chars[1].name)
		assert.equal("Realm", vm.chars[1].realm)
		assert.equal("MAGE", vm.chars[1].class)   -- live UnitClass stub
		assert.equal(80, vm.chars[1].level)
		assert.equal("Abe", vm.chars[2].name)
		assert.equal("MAGE", vm.chars[2].class)   -- substrate meta.class
		assert.equal(70, vm.chars[2].level)
	end)

	it("goals follow display order (install order when unarranged)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gMount()); S.install(gFarm()); S.install(gCrests())
		local ids = {}
		for _, g in ipairs(ns.Goals.Presenter.matrix({}).goals) do ids[#ids + 1] = g.id end
		assert.same({ "g:mount", "g:farm", "g:crests" }, ids)
	end)

	it("goals are pinned-section first, then available — matching the goals window", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gMount()); S.install(gFarm()); S.install(gCrests())
		S.setPinned("g:crests", true)   -- crests jumps to the pinned section
		local ids = {}
		for _, g in ipairs(ns.Goals.Presenter.matrix({}).goals) do ids[#ids + 1] = g.id end
		assert.same({ "g:crests", "g:mount", "g:farm" }, ids)
	end)
end)

describe("Presenter — hidden characters", function()
	it("a hidden character is not a matrix column", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests())
		seedAlt(ns, "Abe-Realm", {})
		seedAlt(ns, "Zed-Realm", {})
		S.setCharHidden("Abe-Realm", true)
		local vm = ns.Goals.Presenter.matrix({})
		assert.equal(2, #vm.chars)
		assert.equal(ME, vm.chars[1].key)
		assert.equal("Zed-Realm", vm.chars[2].key)
	end)

	it("stays out even when a goal names it in its assignment set", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests())
		S.setChars("g:crests", { [ME] = true, ["Abe-Realm"] = true })
		S.setCharHidden("Abe-Realm", true)
		local vm = ns.Goals.Presenter.matrix({})
		assert.equal(1, #vm.chars)
		assert.equal(ME, vm.chars[1].key)
	end)

	it("is never the nextAlt hint", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm()); S.setPinned("g:farm", true)
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(false) } })   -- todo, but hidden
		seedAlt(ns, "Bbb-Realm", { lockouts = { iccRow(false) } })   -- todo
		S.setCharHidden("Aaa-Realm", true)
		local g = ns.Goals.Presenter.pinned({ row("g:farm", 1, "Kill LK", { done = true }) }).goals[1]
		assert.equal("Bbb-Realm", g.nextAlt)
	end)

	it("is not a goalChars row (per-goal detail panel)", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gFarm())
		seedAlt(ns, "Abe-Realm", { lockouts = { iccRow(false) } })
		S.setCharHidden("Abe-Realm", true)
		local list = ns.Goals.Presenter.goalChars(
			{ row("g:farm", 1, "Kill LK", { done = false }) }, "g:farm")
		assert.equal(1, #list)
		assert.equal(ME, list[1].key)
	end)

	it("unhiding brings the column back", function()
		local ns = harness()
		local S = ns.Goals.Store
		S.install(gCrests())
		seedAlt(ns, "Abe-Realm", {})
		S.setCharHidden("Abe-Realm", true)
		S.setCharHidden("Abe-Realm", false)
		local vm = ns.Goals.Presenter.matrix({})
		assert.equal("Abe-Realm", vm.chars[2].key)
	end)
end)

describe("Presenter.matrix — cell states", function()
	-- Build a matrix with gFarm + a set of alts, return the goal's cells.
	local function farmCells(ns, flat)
		ns.Goals.Store.install(gFarm())
		local vm = ns.Goals.Presenter.matrix(flat)
		return vm.goals[1].cells
	end

	it("current column comes from flatVM; 'done' when its step is done", function()
		local ns = harness()
		local cells = farmCells(ns, { row("g:farm", 1, "Kill LK", { done = true }) })
		assert.equal("done", cells[ME].state)
	end)

	it("alt column 'done' when its substrate boss kill is recorded (retroactive)", function()
		local ns = harness()
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(true) } })
		local cells = farmCells(ns, { row("g:farm", 1, "Kill LK", { done = false }) })
		assert.equal("done", cells["Aaa-Realm"].state)
	end)

	it("alt column 'todo' when assigned, eligible, nothing done", function()
		local ns = harness()
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(false) } })
		local cells = farmCells(ns, { row("g:farm", 1, "Kill LK", { done = false }) })
		assert.equal("todo", cells["Aaa-Realm"].state)
	end)

	it("alt column 'ineligible' when below the goal require.level", function()
		local ns = harness()
		seedAlt(ns, "Aaa-Realm", { level = 70, lockouts = { iccRow(false) } })
		local cells = farmCells(ns, { row("g:farm", 1, "Kill LK", { done = false }) })
		assert.equal("ineligible", cells["Aaa-Realm"].state)
	end)

	it("alt column 'nodata' when the character has no substrate", function()
		local ns = harness()
		-- Aaa is a known column only because we name it; make it known via a
		-- different goal's assignment but give it no substrate.
		ns.Goals.Store.writeSubstrate("Aaa-Realm", nil)   -- explicit: no record
		seedAlt(ns, "Bbb-Realm", { lockouts = { iccRow(false) } })
		-- Bbb is known; Aaa is not seeded, so it won't appear unless assigned —
		-- assign farm to Aaa explicitly so it becomes a column needing data.
		ns.Goals.Store.install(gFarm())
		ns.Goals.Store.setChars("g:farm", { [ME] = true, ["Aaa-Realm"] = true, ["Bbb-Realm"] = true })
		local vm = ns.Goals.Presenter.matrix({ row("g:farm", 1, "Kill LK", { done = false }) })
		assert.equal("nodata", vm.goals[1].cells["Aaa-Realm"].state)
	end)

	it("'unassigned' when the goal is assigned to a charKey set excluding that column", function()
		local ns = harness()
		seedAlt(ns, "Aaa-Realm", { lockouts = { iccRow(false) } })
		ns.Goals.Store.install(gFarm())
		ns.Goals.Store.setChars("g:farm", { [ME] = true })   -- only the main
		local vm = ns.Goals.Presenter.matrix({ row("g:farm", 1, "Kill LK", { done = true }) })
		assert.equal("unassigned", vm.goals[1].cells["Aaa-Realm"].state)
	end)

	it("account-scope goal: identical cells across every column", function()
		local ns = harness()   -- mount 999 not collected
		seedAlt(ns, "Aaa-Realm", {})
		seedAlt(ns, "Bbb-Realm", {})
		ns.Goals.Store.install(gMount())
		local vm = ns.Goals.Presenter.matrix({ row("g:mount", 1, "Obtain", { done = false }) })
		local cells = vm.goals[1].cells
		assert.equal("todo", cells[ME].state)
		assert.equal("todo", cells["Aaa-Realm"].state)
		assert.equal("todo", cells["Bbb-Realm"].state)
	end)

	it("account-scope done broadcasts 'done' to all columns", function()
		local ns = harness({ mount = COLLECTED })
		seedAlt(ns, "Aaa-Realm", {})
		ns.Goals.Store.install(gMount())
		-- collected returns done for mount 999 too (COLLECTED stub ignores id)
		local vm = ns.Goals.Presenter.matrix({ row("g:mount", 1, "Obtain", { done = true }) })
		assert.equal("done", vm.goals[1].cells[ME].state)
		assert.equal("done", vm.goals[1].cells["Aaa-Realm"].state)
	end)

	it("account-scope goal locks out a known-ineligible (low-level) column; eligible columns still broadcast", function()
		local ns = harness({ level = 90 })   -- current char meets require
		local g = gMount(); g.require = { level = 90 }
		seedAlt(ns, "Hi-Realm", { level = 90 })   -- eligible → gets the broadcast
		seedAlt(ns, "Lo-Realm", { level = 80 })   -- below require → locked out
		ns.Goals.Store.install(g)
		local cells = (ns.Goals.Presenter.matrix({ row("g:mount", 1, "Obtain", { done = false }) })).goals[1].cells
		assert.equal("todo", cells[ME].state)
		assert.equal("todo", cells["Hi-Realm"].state)
		assert.equal("ineligible", cells["Lo-Realm"].state)
	end)
end)

describe("Presenter.matrix — partial / multi-step aggregate", function()
	local function gTwoStep()
		return { v = 1, id = "g:two", rev = 1, name = "Two", scope = "perchar",
			steps = {
				{ label = "A", evaluator = "flag", params = { quest = 1 } },
				{ label = "B", evaluator = "flag", params = { quest = 2 } },
			} }
	end

	it("current column: one of two steps done → 'partial', done/total = 1/2", function()
		local ns = harness()
		ns.Goals.Store.install(gTwoStep())
		local vm = ns.Goals.Presenter.matrix({
			row("g:two", 1, "A", { done = true }),
			row("g:two", 2, "B", { done = false }),
		})
		local c = vm.goals[1].cells[ME]
		assert.equal("partial", c.state)
		assert.equal(1, c.done)
		assert.equal(2, c.total)
	end)

	it("alt column: aggregates substrate quest flags across steps", function()
		local ns = harness()
		seedAlt(ns, "Aaa-Realm", { quests = "1" })   -- quest 1 done, 2 not
		ns.Goals.Store.install(gTwoStep())
		local c = ns.Goals.Presenter.matrix({}).goals[1].cells["Aaa-Realm"]
		assert.equal("partial", c.state)
		assert.equal(1, c.done)
		assert.equal(2, c.total)
	end)
end)

-- ===========================================================================
-- Non-counting steps (`countsTowardGoal = false`), `at`, goalEntryFor
-- ===========================================================================

describe("Presenter — steps that do not count toward the goal", function()
	local function withNocount(ns)
		ns.Goals.Registry.register("nocount", {
			events = {},
			countsTowardGoal = false,
			validate = function() return true end,
			evaluate = function() return { done = false } end,
		})
	end

	local function gNoCount()
		return { v = 1, id = "g:nc", rev = 1, name = "NC", scope = "perchar",
			at = { map = 2248, x = 5000, y = 4000 },
			steps = {
				{ label = "Real", evaluator = "flag", params = { quest = 1 } },
				{ label = "Go there", evaluator = "nocount", params = {},
				  at = { map = 2248, x = 1200, y = 3400, enter = 2501 } },
			} }
	end

	local function flatNC(realDone)
		return {
			row("g:nc", 1, "Real", { done = realDone }),
			row("g:nc", 2, "Go there", { done = false }),
		}
	end

	it("current character: the goal is done when the counted step is done", function()
		local ns = harness()
		withNocount(ns)
		ns.Goals.Store.install(gNoCount())
		local entry = ns.Goals.Presenter.library(flatNC(true)).available[1]
		assert.equal("done", entry.state)
		assert.equal(1, entry.done)
		assert.equal(1, entry.total)
		assert.equal(2, #entry.steps)             -- the waypoint still shows
	end)

	it("matrix current column ignores the non-counting step", function()
		local ns = harness()
		withNocount(ns)
		ns.Goals.Store.install(gNoCount())
		local c = ns.Goals.Presenter.matrix(flatNC(true)).goals[1].cells[ME]
		assert.equal("done", c.state)
		assert.equal(1, c.total)
	end)

	it("offline alt column ignores the non-counting step", function()
		local ns = harness()
		withNocount(ns)
		seedAlt(ns, "Aaa-Realm", { quests = "1" })
		ns.Goals.Store.install(gNoCount())
		local c = ns.Goals.Presenter.matrix({}).goals[1].cells["Aaa-Realm"]
		assert.equal("done", c.state)
		assert.equal(1, c.total)
	end)

	it("an alt that finished the counted step is not the nextAlt", function()
		local ns = harness()
		withNocount(ns)
		seedAlt(ns, "Aaa-Realm", { quests = "1" })
		ns.Goals.Store.install(gNoCount())
		ns.Goals.Store.setPinned("g:nc", true)
		local entry = ns.Goals.Presenter.pinned(flatNC(false)).goals[1]
		assert.is_nil(entry.nextAlt)
	end)

	it("an alt that has not finished the counted step is the nextAlt", function()
		local ns = harness()
		withNocount(ns)
		seedAlt(ns, "Aaa-Realm", { quests = "" })
		ns.Goals.Store.install(gNoCount())
		ns.Goals.Store.setPinned("g:nc", true)
		local entry = ns.Goals.Presenter.pinned(flatNC(false)).goals[1]
		assert.equal("Aaa-Realm", entry.nextAlt)
	end)

	it("goalChars counts only the counted step", function()
		local ns = harness()
		withNocount(ns)
		ns.Goals.Store.install(gNoCount())
		local cols = ns.Goals.Presenter.goalChars(flatNC(true), "g:nc")
		assert.equal("done", cols[1].state)
		assert.equal(1, cols[1].total)
	end)

	it("a goal with only non-counting steps has no counted steps", function()
		local ns = harness()
		withNocount(ns)
		local g = gNoCount()
		g.steps = { g.steps[2] }
		ns.Goals.Store.install(g)
		local entry = ns.Goals.Presenter.library({
			row("g:nc", 1, "Go there", { done = false }),
		}).available[1]
		assert.equal(0, entry.total)
		assert.equal(1, #entry.steps)
	end)
end)

describe("Presenter — at on goal and step entries", function()
	it("carries the goal's at and each step's at", function()
		local ns = harness()
		local g = { v = 1, id = "g:at", rev = 1, name = "At", scope = "perchar",
			at = { map = 2248, x = 5000, y = 4000 },
			steps = {
				{ label = "A", evaluator = "flag", params = { quest = 1 },
				  at = { map = 2248, x = 1200, y = 3400, enter = 2501 } },
				{ label = "B", evaluator = "flag", params = { quest = 2 } },
			} }
		ns.Goals.Store.install(g)
		local entry = ns.Goals.Presenter.library({
			row("g:at", 1, "A", { done = false }),
			row("g:at", 2, "B", { done = false }),
		}).available[1]
		assert.same({ map = 2248, x = 5000, y = 4000 }, entry.at)
		assert.same({ map = 2248, x = 1200, y = 3400, enter = 2501 }, entry.steps[1].at)
		assert.is_nil(entry.steps[2].at)
	end)
end)

describe("Presenter.goalEntryFor", function()
	local function gTwo()
		return { v = 1, id = "g:two", rev = 1, name = "Two", scope = "perchar",
			at = { map = 2248, x = 5000, y = 4000 },
			steps = {
				{ label = "A", evaluator = "flag", params = { quest = 1 },
				  at = { map = 2248, x = 1200, y = 3400 } },
				{ label = "B", evaluator = "flag", params = { quest = 2 } },
			} }
	end

	it("builds the current character's entry for one goal", function()
		local ns = harness()
		ns.Goals.Store.install(gTwo())
		ns.Goals.Store.install(gCrests())
		local entry = ns.Goals.Presenter.goalEntryFor({
			row("g:two", 2, "B", { done = false }),
			row("g:two", 1, "A", { done = true }),
			row("g:crests", 1, "Cap", { done = false }),
		}, "g:two")
		assert.equal("g:two", entry.id)
		assert.equal("partial", entry.state)
		assert.equal(1, entry.done)
		assert.equal(2, entry.total)
		assert.same({ map = 2248, x = 5000, y = 4000 }, entry.at)
		assert.equal(2, #entry.steps)
		assert.equal(1, entry.steps[1].index)       -- step order, not row order
		assert.equal("A", entry.steps[1].label)
		assert.is_false(entry.steps[1].ignored)
		assert.same({ done = true }, entry.steps[1].result)
		assert.same({ map = 2248, x = 1200, y = 3400 }, entry.steps[1].at)
	end)

	it("applies goal-level done like the other surfaces", function()
		local ns = harness({ mount = COLLECTED })
		ns.Goals.Store.install(gFarm())
		local entry = ns.Goals.Presenter.goalEntryFor({
			row("g:farm", 1, "Kill LK", { done = false }),
		}, "g:farm")
		assert.equal("done", entry.state)
		assert.same({ done = true }, entry.steps[1].result)
	end)

	it("is nil for a goal that is not installed", function()
		local ns = harness()
		assert.is_nil(ns.Goals.Presenter.goalEntryFor({
			row("g:two", 1, "A", { done = false }),
		}, "g:two"))
	end)

	it("is nil for an installed goal with no rows in the view model", function()
		local ns = harness()
		ns.Goals.Store.install(gTwo())
		ns.Goals.Store.install(gCrests())
		assert.is_nil(ns.Goals.Presenter.goalEntryFor({
			row("g:crests", 1, "Cap", { done = false }),
		}, "g:two"))
	end)
end)

-- ===========================================================================
-- Criterion 26: a goal without `kind` behaves as before the leveling feature.
-- The goal-level `done` of such a goal is the LIVE answer on every column, and
-- it adds no progress / partial state to a cell that has no counting step.
-- ===========================================================================

describe("goals without kind keep their cells (criterion 26)", function()
	local QUEST = 777
	local function liveQuests(flagged)
		_G.C_QuestLog = { IsQuestFlaggedCompleted = function(q) return flagged[q] == true end }
	end
	local function gFlagDone()   -- perchar, goal-level done = a quest flag, one counting step
		return { v = 1, id = "g:weekly", rev = 1, name = "Weekly", scope = "perchar",
			done = { evaluator = "flag", params = { quest = QUEST } },
			steps = { { label = "Kill", evaluator = "lockout",
			            params = { instance = 631, difficulty = 6, encounter = 12 } } } }
	end
	local function gWaypointGroupDone()   -- steps are waypoints only (they never count)
		return { v = 2, id = "g:travel", rev = 1, name = "Travel", scope = "perchar",
			done = { evaluator = "group", params = { need = 2, of = {
				{ evaluator = "flag", params = { quest = QUEST } },
				{ evaluator = "flag", params = { quest = 888 } } } } },
			steps = { { label = "Go", evaluator = "waypoint", params = {},
			            at = { map = 1, x = 0.5, y = 0.5 } } } }
	end
	after_each(function() _G.C_QuestLog = nil end)

	it("an alt's cell takes the live goal-level done: done 1/1", function()
		local ns = harness()
		liveQuests({ [QUEST] = true })
		ns.Goals.Store.install(gFlagDone())
		seedAlt(ns, "Alt-Realm")
		local cell = ns.Goals.Presenter.matrix({}).goals[1].cells["Alt-Realm"]
		assert.equal("done", cell.state)
		assert.equal(1, cell.done)
		assert.equal(1, cell.total)
	end)

	it("goalChars gives the alt the live goal-level done as well", function()
		local ns = harness()
		liveQuests({ [QUEST] = true })
		ns.Goals.Store.install(gFlagDone())
		seedAlt(ns, "Alt-Realm")
		local alt
		for _, c in ipairs(ns.Goals.Presenter.goalChars({}, "g:weekly")) do
			if c.key == "Alt-Realm" then alt = c end
		end
		assert.equal("done", alt.state)
		assert.equal(1, alt.done)
	end)

	it("a goal of waypoints with a group done stays todo on the current character", function()
		local ns = harness()
		liveQuests({ [QUEST] = true })   -- the group is 1 of 2: progress, but no counting step
		ns.Goals.Store.install(gWaypointGroupDone())
		local cell = ns.Goals.Presenter.matrix({}).goals[1].cells[ME]
		assert.equal("todo", cell.state)
		assert.is_nil(cell.progress)
		assert.is_nil(cell.max)
	end)

	it("an alt does not evaluate the goal-level done for itself", function()
		local ns = harness()
		ns.Goals.Store.install(gFlagDone())
		seedAlt(ns, "Alt-Realm")
		assert.is_nil(ns.Goals.Offline.goalFor("Alt-Realm", ns.Goals.Store.get("g:weekly").goal).done)
	end)
end)

describe("Presenter.sizeText (the import preview's count)", function()
	it("counts steps for a plain goal and route entries for a leveling goal, with the right noun", function()
		local ns = harness()
		local P = ns.Goals.Presenter
		assert.equal("1 step", P.sizeText({ steps = { {} } }))
		assert.equal("3 steps", P.sizeText({ steps = { {}, {}, {} } }))
		assert.equal("1 route entry", P.sizeText({ kind = "leveling", steps = {}, route = { {} } }))
		assert.equal("4 route entries", P.sizeText({ kind = "leveling", steps = {}, route = { {}, {}, {}, {} } }))
	end)
end)

-- ===========================================================================
-- Presenter.matrix — a goal with no steps and a skill `done` (a leveling goal)
-- ===========================================================================

describe("Presenter.matrix — skill progress of a goal with no steps", function()
	local TAILORING = 197
	local function gLeveling()
		return { v = 3, kind = "leveling", id = "g:lvl", rev = 1, name = "Tailoring 1-300",
			scope = "perchar", steps = {},
			done = { evaluator = "skill", params = { profession = TAILORING, amount = 300 } } }
	end
	local function seedSkill(ns, key, skills)
		ns.Goals.Store.writeSubstrate(key, {
			seen = NOW - 100,
			meta = { level = 60, class = "MAGE", professions = { TAILORING }, skills = skills },
			lockouts = {}, currencies = {}, quests = "",
		})
	end
	local function liveSkill(rank, max)
		_G.GetProfessions = function() return 1 end
		_G.GetProfessionInfo = function() return "Tailoring", nil, rank, max, 0, 0, TAILORING end
	end
	after_each(function() _G.GetProfessions = nil; _G.GetProfessionInfo = nil end)

	it("an offline character shows its skill: 143 / 300", function()
		local ns = harness()
		ns.Goals.Store.install(gLeveling())
		seedSkill(ns, "Aaa-Realm", { [TAILORING] = { rank = 143, max = 150 } })
		local cell = ns.Goals.Presenter.matrix({}).goals[1].cells["Aaa-Realm"]
		assert.equal("partial", cell.state)
		assert.equal(143, cell.progress)
		assert.equal(300, cell.max)
		assert.truthy(ns.Goals.UIMatrix.cellText(cell):find("143 / 300", 1, true))
	end)

	it("an offline character at the target is done", function()
		local ns = harness()
		ns.Goals.Store.install(gLeveling())
		seedSkill(ns, "Aaa-Realm", { [TAILORING] = { rank = 300, max = 300 } })
		assert.equal("done", ns.Goals.Presenter.matrix({}).goals[1].cells["Aaa-Realm"].state)
	end)

	it("an offline character with no skill yet is todo, with 0 / 300", function()
		local ns = harness()
		ns.Goals.Store.install(gLeveling())
		seedSkill(ns, "Aaa-Realm", {})
		local cell = ns.Goals.Presenter.matrix({}).goals[1].cells["Aaa-Realm"]
		assert.equal("todo", cell.state)
		assert.equal(0, cell.progress)
		assert.equal(300, cell.max)
	end)

	it("a snapshot from before skills were recorded is stale, not 0", function()
		local ns = harness()
		ns.Goals.Store.install(gLeveling())
		seedSkill(ns, "Aaa-Realm", nil)
		assert.equal("stale", ns.Goals.Presenter.matrix({}).goals[1].cells["Aaa-Realm"].state)
	end)

	it("the current character shows its live skill the same way", function()
		local ns = harness()
		ns.Goals.Store.install(gLeveling())
		liveSkill(143, 150)
		local cell = ns.Goals.Presenter.matrix({}).goals[1].cells[ME]
		assert.equal("partial", cell.state)
		assert.equal(143, cell.progress)
		assert.equal(300, cell.max)
	end)

	-- The detail panel's character rows: the same numbers as the matrix cells above.
	local function statusText(ns, c)
		assert(loadfile("goals/ui_main.lua"))("TiW", ns)
		return ns.Goals.UIMain.charStatusText(c)
	end

	it("goalChars gives the current character its live skill: 143 / 300", function()
		local ns = harness()
		ns.Goals.Store.install(gLeveling())
		liveSkill(143, 150)
		local me = ns.Goals.Presenter.goalChars({}, "g:lvl")[1]
		assert.is_true(me.current)
		assert.equal("partial", me.state)
		assert.equal(143, me.progress)
		assert.equal(300, me.max)
		assert.truthy(statusText(ns, me):find("143 / 300", 1, true))
	end)

	it("goalChars gives an offline character its recorded skill: 143 / 300", function()
		local ns = harness()
		ns.Goals.Store.install(gLeveling())
		seedSkill(ns, "Aaa-Realm", { [TAILORING] = { rank = 143, max = 150 } })
		local alt = ns.Goals.Presenter.goalChars({}, "g:lvl")[2]
		assert.equal("Aaa-Realm", alt.key)
		assert.equal("partial", alt.state)
		assert.truthy(statusText(ns, alt):find("143 / 300", 1, true))
	end)

	it("a goalChars row without a number of its own keeps the state's words", function()
		local ns = harness()
		assert.truthy(statusText(ns, { state = "partial", done = 1, total = 3 }):find("In Progress", 1, true))
		assert.truthy(statusText(ns, { state = "todo", progress = 0, max = 300 }):find("Not Started", 1, true))
		assert.truthy(statusText(ns, { state = "done", progress = 300, max = 300 }):find("Done", 1, true))
	end)

	it("a goal with real steps keeps its step-count cell", function()
		local ns = harness()
		local g = gCrests()
		g.done = { evaluator = "skill", params = { profession = TAILORING, amount = 300 } }
		ns.Goals.Store.install(g)
		liveSkill(143, 150)
		local cell = ns.Goals.Presenter.matrix({ row("g:crests", 1, "Cap", { done = false }) }).goals[1].cells[ME]
		assert.equal("todo", cell.state)
		assert.is_nil(cell.progress)
	end)
end)

-- ===========================================================================
-- Presenter.levelingPinned / levelingDetail — a leveling goal on the pinned
-- section and in the /tiw window (profession leveling D8, criteria 17-21).
-- The vm is the REAL Engine.levelingView of a goal planned from a mocked
-- character, so each criterion is checked through the whole read-plan-present
-- chain. Names come from the client: C_Spell.GetSpellName / GetSpellSubtext
-- (SpellDocumentation, fdid 4637244) and C_Item.GetItemNameByID (ItemDocumentation,
-- fdid 4637136), both Forever client API files; nil while the data is not cached.
-- ===========================================================================

describe("leveling goal display", function()
	local TAILORING = 197
	local ID = "tiw:level"

	local SPELL_NAME = {
		[3908] = "Tailoring", [3909] = "Tailoring",
		[2387] = "Linen Belt", [2389] = "Linen Cloak", [2393] = "Heavy Gloves", [2395] = "Silk Hood",
	}
	local SPELL_SUB = { [3908] = "Apprentice", [3909] = "Journeyman" }
	local ITEM_NAME = { [2996] = "Linen Cloth", [2997] = "Wool Cloth", [2320] = "Coarse Thread" }

	-- rank 75 | craft 2387 to 40 (note) | craft 2389 to 75 | rank 150 (level 10) |
	-- craft 2393 to 100 (Horde) | learn 2395 (Alliance, trainer label)
	local function levelingGoal()
		return {
			v = 3, id = ID, rev = 1, name = "Tailoring 1-150", kind = "leveling",
			scope = "perchar", profession = TAILORING, target = 150, steps = {},
			done = { evaluator = "skill", params = { profession = TAILORING, amount = 150 } },
			route = {
				{ type = "rank", spell = 3908, cap = 75 },
				{ type = "craft", spell = 2387, to = 40, note = "Use the cheap cloth." },
				{ type = "craft", spell = 2389, to = 75 },
				{ type = "rank", spell = 3909, cap = 150, level = 10 },
				{ type = "craft", spell = 2393, to = 100, faction = "H" },
				{ type = "learn", spell = 2395, item = 2600, faction = "A", label = "Qia, Winterspring" },
			},
			recipes = {
				[2387] = { out = 2575, n = 1, yellow = 40, grey = 80, reagents = { { 2996, 2 } } },
				[2389] = { out = 2576, n = 1, yellow = 60, grey = 100, reagents = { { 2997, 1 }, { 2320, 1 } } },
				[2393] = { out = 2577, n = 1, yellow = 90, grey = 120, reagents = { { 2997, 1 } } },
			},
			vendor = { 2320 },
		}
	end

	-- The ids the client was asked to load: { spells = {...}, items = {...} }.
	local function lvHarness(over)
		over = over or {}
		local mock = dofile("tests/wow_mock.lua")
		mock.install(); mock.now = NOW
		_G.TiWDB = nil
		local game = { rank = 20, max = 75, level = 5, faction = "Alliance", known = {} }
		_G.UnitName = function() return "Main" end
		_G.GetRealmName = function() return "Realm" end
		_G.UnitLevel = function() return game.level end
		_G.UnitClass = function() return "Mage", "MAGE" end
		_G.UnitFactionGroup = function() return game.faction end
		_G.GetNumSavedInstances = nil; _G.C_CurrencyInfo = nil; _G.C_QuestLog = nil
		_G.GetProfessions = function() return 1 end
		_G.GetProfessionInfo = function(i)
			if i ~= 1 then return nil end
			return "Tailoring", nil, game.rank, game.max, 0, 0, TAILORING
		end
		_G.C_SpellBook = { IsSpellKnown = function(spell) return game.known[spell] == true end }
		local loads = { spells = {}, items = {} }
		local spellNames = over.noNames and {} or SPELL_NAME
		local itemNames = over.noNames and {} or ITEM_NAME
		_G.C_Spell = {
			GetSpellName = function(id) return spellNames[id] end,
			GetSpellSubtext = function(id) return over.noNames and nil or SPELL_SUB[id] end,
			RequestLoadSpellData = function(id) loads.spells[#loads.spells + 1] = id end,
		}
		_G.C_Item.GetItemNameByID = function(id) return itemNames[id] end
		_G.C_Item.RequestLoadItemDataByID = function(id) loads.items[#loads.items + 1] = id end
		local ns = {}
		ns.charKey = function() return ME end
		for _, f in ipairs({
			"goals/registry.lua", "goals/leveling_plan.lua", "goals/store.lua", "goals/substrate.lua",
			"goals/offline.lua", "goals/season.lua", "goals/engine.lua", "goals/evaluators/skill.lua",
			"goals/evaluators/item.lua", "goals/leveling_reader.lua", "goals/presenter.lua",
		}) do
			assert(loadfile(f))("TiW", ns)
		end
		mock.fireEvent("ADDON_LOADED", "TiW")
		return ns, mock, game, loads
	end

	-- Installs the goal, pins it, starts the engine and lets the first pass plan it.
	local function start(ns, mock, goal)
		assert.equal("installed", ns.Goals.Store.install(goal or levelingGoal()))
		ns.Goals.Store.setPinned(ID, true)
		ns.Goals.Engine.Start()
		mock.advance(1)
	end
	local function settle(ns, mock) mock.advance(ns.Goals.Engine.DEBOUNCE) end
	local function vmOf(ns) return ns.Goals.Engine.levelingView(ID) end
	local function pinned(ns) return ns.Goals.Presenter.levelingPinned(vmOf(ns)) end
	local function detail(ns) return ns.Goals.Presenter.levelingDetail(vmOf(ns)) end
	-- The text of each row the detail panel (goals/ui_main.lua) lays out for a leveling entry.
	local function detailRowTexts(ns, leveling)
		assert(loadfile("goals/ui_main.lua"))("TiW", ns)
		local texts = {}
		for i, spec in ipairs(ns.Goals.UIMain.levelingRowSpecs(leveling)) do texts[i] = spec.text end
		return texts
	end

	after_each(function()
		_G.TiWDB = nil
		_G.GetProfessions = nil; _G.GetProfessionInfo = nil
		_G.C_SpellBook = nil; _G.C_Spell = nil; _G.UnitFactionGroup = nil
	end)

	describe("Presenter.levelingPinned (criteria 17, 17a)", function()
		it("holds the header and the current entry only: no done entry, no waiting entry, no note, no materials", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local p = pinned(ns)
			assert.same({ name = "Tailoring 1-150", skill = 20, target = 150 }, p.header)
			-- entry 1 (rank 75) is done, entry 2 is current, 3 and 4 wait: only entry 2 shows
			assert.equal("Linen Belt to 40", p.current.text)
			assert.is_nil(p.entries)
			assert.is_nil(p.materials)
			assert.is_nil(p.current.note)
			local keys = {}
			for k in pairs(p) do keys[#keys + 1] = k end
			table.sort(keys)
			assert.same({ "current", "header" }, keys)
		end)

		it("the current craft line says about N more crafts and lists the reagents missing from the bags", function()
			local ns, mock = lvHarness()
			mock.bags[0] = { { itemID = 2996, stackCount = 10 } }
			start(ns, mock)
			local c = pinned(ns).current
			assert.equal("about 20 more crafts", c.crafts)
			-- 20 crafts x 2 Linen Cloth = 40, 10 held
			assert.equal("missing: 30 Linen Cloth", c.missingText)
		end)

		it("names every missing reagent, in recipe order, and none when the bags hold enough", function()
			local ns, mock, game = lvHarness()
			game.rank = 41                    -- entry 3 is current: 2997 and 2320, one of each per craft
			start(ns, mock)
			local c = pinned(ns).current
			local n = vmOf(ns).entries[3].crafts
			assert.equal("Linen Cloak to 75", c.text)
			assert.equal("about " .. n .. " more crafts", c.crafts)
			assert.equal("missing: " .. n .. " Wool Cloth, " .. n .. " Coarse Thread", c.missingText)
			mock.bags[0] = { { itemID = 2997, stackCount = 40 }, { itemID = 2320, stackCount = 40 } }
			mock.fireEvent("BAG_UPDATE_DELAYED")
			settle(ns, mock)
			assert.is_nil(pinned(ns).current.missingText)
		end)

		it("says one more craft in the singular, and always says about", function()
			local ns, mock, game = lvHarness()
			game.rank = 39
			start(ns, mock)
			assert.equal("about 1 more craft", pinned(ns).current.crafts)
		end)

		-- Linen Cloak takes a Linen Belt, so Linen Belt to 40 stays current past 40
		-- until the bags hold the belts the cloaks use.
		local function feedingGoal()
			local goal = levelingGoal()
			goal.recipes[2389].reagents = { { 2575, 1 }, { 2320, 1 } }
			return goal
		end

		it("a craft entry past its skill says the rest is for the later entries that use its output", function()
			local ns, mock, game = lvHarness()
			game.rank = 40
			start(ns, mock, feedingGoal())
			local c = pinned(ns).current
			assert.equal("Linen Belt to 40", c.text)
			assert.equal("about " .. vmOf(ns).entries[2].crafts .. " more crafts", c.crafts)
			assert.equal("skill reached: the rest is for Linen Cloak", c.feedsText)
			local d = detail(ns)
			assert.equal("skill reached: the rest is for Linen Cloak", d.entries[2].feedsText)
			assert.is_nil(d.entries[3].feedsText)
		end)

		it("says nothing about later entries while the skill is below the entry's own to", function()
			local ns, mock, game = lvHarness()
			game.rank = 20
			start(ns, mock, feedingGoal())
			assert.equal("Linen Belt to 40", pinned(ns).current.text)
			assert.is_nil(pinned(ns).current.feedsText)
			assert.is_nil(detail(ns).entries[2].feedsText)
		end)

		it("an entry whose output the bags already cover is done and says nothing", function()
			local ns, mock, game = lvHarness()
			game.rank = 40
			mock.bags[0] = { { itemID = 2575, stackCount = 200 } }
			start(ns, mock, feedingGoal())
			local c = pinned(ns).current
			assert.equal("Linen Cloak to 75", c.text)
			assert.is_nil(c.feedsText)
		end)

		it("a rank entry reads Learn <rank> <profession>, with no craft count", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 75
			game.known[2395] = true
			start(ns, mock)
			local p = pinned(ns)
			assert.equal(4, vmOf(ns).current)
			assert.equal("Learn Journeyman Tailoring", p.current.text)
			assert.is_nil(p.current.crafts)
			assert.is_nil(p.current.missingText)
		end)

		it("a rank entry above the character's level shows needs level N", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 75
			start(ns, mock)
			local c = pinned(ns).current
			assert.equal(10, c.needsLevel)
			assert.equal("needs level 10", c.levelText)
		end)

		it("a label shows beside the generated text, it does not replace it", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 150
			start(ns, mock)
			assert.equal(6, vmOf(ns).current)
			local c = pinned(ns).current
			assert.equal("Learn Silk Hood", c.text)
			assert.equal("Qia, Winterspring", c.label)
		end)

		it("a rank entry keeps its generated text and shows the trainer label beside it", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 75
			local goal = levelingGoal()
			goal.route[4].label = "Sellandus (Stormwind)"
			start(ns, mock, goal)
			local c = pinned(ns).current
			assert.equal("Learn Journeyman Tailoring", c.text)
			assert.equal("Sellandus (Stormwind)", c.label)
		end)

		it("a craft entry reads <recipe> to <to> from the vm, with its label beside it", function()
			local ns, mock = lvHarness()
			local goal = levelingGoal()
			goal.route[2].label = "Buy cloth first"
			start(ns, mock, goal)
			local c = pinned(ns).current
			assert.equal("Linen Belt to 40", c.text)
			assert.equal("Buy cloth first", c.label)
		end)

		it("with no generated name the label is the main text and there is no second label", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 75
			_G.C_Spell.GetSpellSubtext = function() return "" end      -- rank name not cached
			local goal = levelingGoal()
			goal.route[4].label = "Sellandus (Stormwind)"
			start(ns, mock, goal)
			local c = pinned(ns).current
			assert.equal("Sellandus (Stormwind)", c.text)
			assert.is_nil(c.label)
		end)

		it("an uncached spell with a label shows the label as the main text", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 150
			_G.C_Spell.GetSpellName = function() return nil end
			start(ns, mock)
			local c = pinned(ns).current
			assert.equal("Qia, Winterspring", c.text)
			assert.is_nil(c.label)
		end)

		it("a learn entry without a label reads Learn <recipe>", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 150
			local goal = levelingGoal()
			goal.route[6].label = nil
			start(ns, mock, goal)
			local c = pinned(ns).current
			assert.equal("Learn Silk Hood", c.text)
			assert.is_nil(c.label)
		end)

		it("complete_goal_pins_header_only", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 150, 150
			start(ns, mock)
			assert.is_true(vmOf(ns).complete)
			local p = pinned(ns)
			assert.same({ name = "Tailoring 1-150", skill = 150, target = 150 }, p.header)
			assert.is_nil(p.current)
		end)

		it("a name the client has not cached reads as a placeholder, and the load is requested", function()
			local ns, mock, _, loads = lvHarness({ noNames = true })
			start(ns, mock)
			assert.equal("spell 2387 to 40", pinned(ns).current.text)
			assert.truthy(#loads.spells > 0)
			assert.equal(2387, loads.spells[1])
			assert.truthy(pinned(ns).current.missingText:find("item 2996", 1, true))
			assert.truthy(#loads.items > 0)
		end)

		it("a rank with no cached subtext reads Learn <profession>", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 75, 75
			_G.C_Spell.GetSpellSubtext = function() return "" end
			start(ns, mock)
			assert.equal("Learn Tailoring", pinned(ns).current.text)
		end)

		it("an unplannable goal shows its message and no current entry", function()
			local ns, mock = lvHarness()
			local goal = levelingGoal()
			goal.recipes[2387] = nil
			start(ns, mock, goal)
			local p = pinned(ns)
			assert.is_string(p.error)
			assert.is_nil(p.current)
			assert.equal("Tailoring 1-150", p.header.name)
		end)

		it("returns nil for no view", function()
			local ns = lvHarness()
			assert.is_nil(ns.Goals.Presenter.levelingPinned(nil))
			assert.is_nil(ns.Goals.Presenter.levelingDetail(nil))
		end)
	end)

	describe("Presenter.levelingDetail (criteria 18-20)", function()
		it("lists every visible entry in route order with its mark", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local d = detail(ns)
			local marks, texts = {}, {}
			for i, e in ipairs(d.entries) do marks[i] = e.mark; texts[i] = e.text end
			-- entry 5 is Horde only and absent
			assert.same({ "x", ">", " ", " ", " " }, marks)
			assert.same({ "Learn Apprentice Tailoring", "Linen Belt to 40", "Linen Cloak to 75",
				"Learn Journeyman Tailoring", "Learn Silk Hood" }, texts)
			assert.equal("Qia, Winterspring", d.entries[5].label)
			assert.is_nil(d.entries[1].label)
			assert.same({ name = "Tailoring 1-150", skill = 20, target = 150 }, d.header)
		end)

		it("only the current entry carries the craft count and the missing line", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local d = detail(ns)
			assert.equal("about 20 more crafts", d.entries[2].crafts)
			assert.equal("missing in bags: 40 Linen Cloth", d.entries[2].missingText)
			for _, i in ipairs({ 1, 3, 4, 5 }) do
				assert.is_nil(d.entries[i].crafts, "entry " .. i)
				assert.is_nil(d.entries[i].missingText, "entry " .. i)
			end
		end)

		it("an entry for the other faction is absent", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			for _, e in ipairs(detail(ns).entries) do
				assert.is_not.equal("Heavy Gloves to 100", e.text)
			end
			assert.equal(5, #detail(ns).entries)
		end)

		it("rank_entry_below_level_shows_needs_level", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local rank = detail(ns).entries[4]
			assert.equal("Learn Journeyman Tailoring", rank.text)
			assert.equal(10, rank.needsLevel)
			assert.equal("needs level 10", rank.levelText)
			assert.is_nil(detail(ns).entries[2].needsLevel)
		end)

		it("a note sits under its entry, on a done entry too", function()
			local ns, mock, game = lvHarness()
			game.rank = 50
			start(ns, mock)
			local d = detail(ns)
			assert.equal("x", d.entries[2].mark)
			assert.equal("Use the cheap cloth.", d.entries[2].note)
			assert.is_nil(d.entries[3].note)
		end)

		it("the materials list gives name, have, need, vendor and covered, from the vm numbers", function()
			local ns, mock = lvHarness()
			mock.bags[0] = { { itemID = 2996, stackCount = 50 }, { itemID = 2320, stackCount = 5 } }
			start(ns, mock)
			local d = detail(ns)
			local byName = {}
			for _, m in ipairs(d.materials) do byName[m.name] = m end
			local vm = vmOf(ns)
			local vmByItem = {}
			for _, m in ipairs(vm.materials) do vmByItem[m.item] = m end
			assert.equal(#vm.materials, #d.materials)
			assert.same({ name = "Linen Cloth", item = 2996, have = 50, need = 40, vendor = false, covered = true },
				byName["Linen Cloth"])
			assert.equal(vmByItem[2997].need, byName["Wool Cloth"].need)
			assert.is_false(byName["Wool Cloth"].covered)
			assert.is_true(byName["Coarse Thread"].vendor)
			assert.equal(5, byName["Coarse Thread"].have)
			assert.is_false(byName["Coarse Thread"].covered)
		end)

		it("the materials list changes when the bags change", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local function have(name)
				for _, m in ipairs(detail(ns).materials) do
					if m.name == name then return m.have, m.covered end
				end
			end
			assert.equal(0, have("Linen Cloth"))
			mock.bags[0] = { { itemID = 2996, stackCount = 60 } }
			mock.fireEvent("BAG_UPDATE_DELAYED")
			settle(ns, mock)
			local h, covered = have("Linen Cloth")
			assert.equal(60, h)
			assert.is_true(covered)
		end)

		it("a failed craft lowers have and never changes need", function()
			local ns, mock = lvHarness()
			mock.bags[0] = { { itemID = 2996, stackCount = 50 } }
			start(ns, mock)
			local function linen()
				for _, m in ipairs(detail(ns).materials) do if m.name == "Linen Cloth" then return m end end
			end
			local before = linen()
			mock.bags[0] = { { itemID = 2996, stackCount = 48 } }
			mock.fireEvent("BAG_UPDATE_DELAYED")
			settle(ns, mock)
			assert.equal(before.need, linen().need)
			assert.equal(48, linen().have)
		end)

		it("a complete goal still lists every entry, all done", function()
			local ns, mock, game = lvHarness()
			game.rank, game.max = 150, 150
			game.known[2395] = true
			start(ns, mock)
			local d = detail(ns)
			assert.is_true(#d.entries > 0)
			assert.same({}, d.materials)
		end)

		it("an unplannable goal shows its message and no list", function()
			local ns, mock = lvHarness()
			local goal = levelingGoal()
			goal.recipes[2389] = nil
			start(ns, mock, goal)
			local d = detail(ns)
			assert.is_string(d.error)
			assert.same({}, d.entries)
			assert.same({}, d.materials)
		end)
	end)

	describe("the goal entries the panels read", function()
		it("Presenter.pinned hangs the pinned shape on the entry, with the skill as the header count", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local g = ns.Goals.Presenter.pinned({}).goals[1]
			assert.equal(ID, g.id)
			assert.same({}, g.steps)
			assert.equal("Linen Belt to 40", g.leveling.current.text)
			assert.is_nil(g.leveling.entries)
			assert.equal(20, g.progress)
			assert.equal(150, g.max)
			assert.equal("partial", g.state)
			assert.is_nil(g.nextAlt)
		end)

		it("Presenter.library hangs the detail shape", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local lib = ns.Goals.Presenter.library({})
			assert.equal(5, #lib.pinned[1].leveling.entries)
			assert.is_nil(lib.pinned[1].leveling.current)
		end)

		it("routeAt is the current entry's spot, with its label (or its text) for Directions", function()
			local ns, mock = lvHarness()
			local goal = levelingGoal()
			local AT = { map = 1453, x = 5330, y = 8150 }
			goal.route[2].at = AT                  -- Linen Belt to 40: the current entry
			goal.route[3].at = { map = 1453, x = 1, y = 1 }
			start(ns, mock, goal)
			local entry = ns.Goals.Presenter.goalEntryFor({}, ID)
			assert.same({ index = 2, at = AT, label = "Linen Belt to 40" }, entry.routeAt)
			goal = levelingGoal(); goal.rev = 2
			goal.route[2].at = AT; goal.route[2].label = "Trainer (Stormwind)"
			assert.equal("updated", ns.Goals.Store.install(goal))
			ns.Goals.Engine.Start(); mock.advance(1)
			assert.equal("Trainer (Stormwind)", ns.Goals.Presenter.goalEntryFor({}, ID).routeAt.label)
		end)

		describe("an entry whose `at` is a list of named locations", function()
			local SNANG = { map = 1454, x = 3800, y = 3600, label = "Snang (Orgrimmar)" }
			local VICTOR = { map = 1458, x = 5600, y = 6300, label = "Victor Ward (Undercity)" }
			local AT = { SNANG, VICTOR }

			-- The rank entry (route index 1) is current while the cap is not reached.
			local function listGoal(entryLabel, at)
				local goal = levelingGoal()
				goal.route[1].at = at or AT
				goal.route[1].label = entryLabel
				return goal
			end

			-- The adapter stub returns `pick(at)`; nil leaves ns.Goals.DirectionsAdapter unset.
			local function listHarness(goal, pick)
				local ns, mock, game = lvHarness()
				local dirs = assert(loadfile("goals/directions.lua"))
				dirs("TiW", ns)
				game.rank, game.max = 20, 20
				if pick then
					ns.Goals.DirectionsAdapter = { nearest = function(at) return pick(at) end }
				end
				start(ns, mock, goal)
				assert.equal(1, vmOf(ns).current)
				return ns
			end

			it("the current rank line carries the label of the closest location", function()
				local ns = listHarness(listGoal(), function() return VICTOR end)
				assert.equal("Learn Apprentice Tailoring", pinned(ns).current.text)
				assert.equal("Victor Ward (Undercity)", pinned(ns).current.label)
				ns = listHarness(listGoal(), function() return SNANG end)
				assert.equal("Snang (Orgrimmar)", pinned(ns).current.label)
			end)

			it("hands the adapter the entry's raw list", function()
				local seen
				local ns = listHarness(listGoal(), function(at) seen = at; return SNANG end)
				pinned(ns)
				assert.equal(AT, seen)
			end)

			it("with no directions adapter the label is the first location's", function()
				local ns = listHarness(listGoal(), nil)
				assert.is_nil(ns.Goals.DirectionsAdapter)
				assert.equal("Snang (Orgrimmar)", pinned(ns).current.label)
				assert.equal("Snang (Orgrimmar)", detail(ns).entries[1].label)
			end)

			it("the location's label wins over the entry label", function()
				local ns = listHarness(listGoal("Any trainer"), function() return VICTOR end)
				assert.equal("Victor Ward (Undercity)", pinned(ns).current.label)
			end)

			it("a chosen location with no label shows the entry label", function()
				local bare = { map = 1458, x = 5600, y = 6300 }
				local ns = listHarness(listGoal("Any trainer", { SNANG, bare }), function() return bare end)
				assert.equal("Any trainer", pinned(ns).current.label)
			end)

			it("a single labelled location shows its label too", function()
				local one = { map = 1454, x = 3800, y = 3600, label = "Snang (Orgrimmar)" }
				local ns = listHarness(listGoal("Any trainer", one), function(at) return at end)
				assert.equal("Snang (Orgrimmar)", pinned(ns).current.label)
			end)

			it("routeAt carries the raw list and the chosen label", function()
				local ns = listHarness(listGoal(), function() return VICTOR end)
				local routeAt = ns.Goals.Presenter.goalEntryFor({}, ID).routeAt
				assert.equal(1, routeAt.index)
				assert.equal(AT, routeAt.at)
				assert.equal("Victor Ward (Undercity)", routeAt.label)
			end)
		end)

		it("routeAt is nil when the current entry has no spot", function()
			local ns, mock = lvHarness()
			local goal = levelingGoal()
			goal.route[3].at = { map = 1453, x = 5330, y = 8150 }   -- a waiting entry only
			start(ns, mock, goal)
			assert.is_nil(ns.Goals.Presenter.goalEntryFor({}, ID).routeAt)
			assert.is_nil(ns.Goals.Presenter.pinned({}).goals[1].routeAt)
		end)

		it("a goal without kind has no leveling field", function()
			local ns = lvHarness()
			ns.Goals.Store.install(gCrests()); ns.Goals.Store.setPinned("g:crests", true)
			local g = ns.Goals.Presenter.pinned({ row("g:crests", 1, "Cap", { done = false }) }).goals[1]
			assert.is_nil(g.leveling)
		end)

		it("the last content stays while the engine has no view (just after an activation change)", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			local first = ns.Goals.Presenter.pinned({}).goals[1].leveling
			ns.Goals.Engine.Start()          -- clears the views; the next pass replans after the debounce
			assert.is_nil(vmOf(ns))
			local during = ns.Goals.Presenter.pinned({}).goals[1].leveling
			assert.same(first, during)
			assert.equal(ID, ns.Goals.Presenter.library({}).pinned[1].id)
			assert.equal(5, #ns.Goals.Presenter.library({}).pinned[1].leveling.entries)
			mock.advance(1)
			assert.is_table(vmOf(ns))
		end)

		it("an inactive goal has no plan coming: the entry says it is inactive", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			ns.Goals.Store.setActive(ID, false)
			ns.Goals.Engine.Start()
			mock.advance(1)
			local g = ns.Goals.Presenter.library({}).pinned[1]
			assert.is_true(g.leveling.notPlanned)
			assert.is_true(g.leveling.inactive)
			assert.same({ "Turn this goal on to see its route." }, detailRowTexts(ns, g.leveling))
		end)

		it("an active goal waiting for its first plan is not marked inactive", function()
			local ns = lvHarness()
			assert.equal("installed", ns.Goals.Store.install(levelingGoal()))
			ns.Goals.Store.setPinned(ID, true)
			assert.is_false(ns.Goals.Presenter.pinned({}).goals[1].leveling.inactive)
			assert.same({ "Planning the route..." },
				detailRowTexts(ns, ns.Goals.Presenter.library({}).pinned[1].leveling))
		end)

		it("an edited route never shows the old route while its new plan is pending", function()
			local ns, mock = lvHarness()
			start(ns, mock)
			assert.equal(5, #ns.Goals.Presenter.library({}).pinned[1].leveling.entries)
			local edited = levelingGoal()
			edited.rev = 2
			edited.route = { { type = "craft", spell = 2387, to = 40 } }
			assert.equal("updated", ns.Goals.Store.install(edited))
			ns.Goals.Engine.Start()          -- clears the views; the new plan comes after the debounce
			assert.is_nil(vmOf(ns))
			local g = ns.Goals.Presenter.library({}).pinned[1]
			assert.is_true(g.leveling.notPlanned)
			assert.is_nil(g.leveling.entries)
			mock.advance(1)
			assert.equal(1, #ns.Goals.Presenter.library({}).pinned[1].leveling.entries)
		end)

		it("before any plan exists the entry says so and holds the header from the goal", function()
			local ns = lvHarness()
			assert.equal("installed", ns.Goals.Store.install(levelingGoal()))
			ns.Goals.Store.setPinned(ID, true)
			local g = ns.Goals.Presenter.pinned({}).goals[1]
			assert.is_true(g.leveling.notPlanned)
			assert.equal("Tailoring 1-150", g.leveling.header.name)
			assert.equal(150, g.leveling.header.target)
			assert.is_nil(g.leveling.current)
		end)
	end)
end)
