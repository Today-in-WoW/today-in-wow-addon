-- tests/spec/goal_leveling_engine_spec.lua  ·  profession leveling D8: the reader
-- (goals/leveling_reader.lua) and the engine pass (Engine.levelingView).
-- The plan itself is pure and covered by goal_leveling_plan_spec.lua; this spec checks
-- what the engine feeds it, when it runs it, and the view model it keeps.
-- Run from the repo root: busted

local NOW = 1747776000
local ME = "Main-Realm"
local TAILORING = 197

-- Game API shapes, from the Forever client's own UI source (wow.tools.local, build
-- 1.60.1.71309): GetProfessionInfo returns name, texture, rank, maxRank, numSpells,
-- spellOffset, skillLine (Camelot Blizzard_ProfessionsBook.lua, fdid 7580731);
-- C_SpellBook.IsSpellKnown(spellID) (SpellBookDocumentation, fdid 4637245);
-- UnitFactionGroup returns the tag first: "Alliance", "Horde" or "Neutral" (fdid 4637296).
local function harness()
	local mock = dofile("tests/wow_mock.lua")
	mock.install(); mock.now = NOW
	_G.TiWDB = nil
	local game = { rank = 1, max = 75, level = 60, faction = "Alliance", known = {} }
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
	_G.IsPlayerSpell = nil
	local ns = {}
	ns.charKey = function() return ME end
	for _, f in ipairs({
		"goals/registry.lua", "goals/leveling_plan.lua", "goals/store.lua", "goals/substrate.lua",
		"goals/engine.lua", "goals/evaluators/skill.lua", "goals/evaluators/item.lua",
		"goals/leveling_reader.lua",
	}) do
		assert(loadfile(f))("TiW", ns)
	end
	mock.fireEvent("ADDON_LOADED", "TiW")
	return ns, mock, game
end

-- rank 75, learn, craft 1-40, rank 150, craft 40-75. 2387 uses item 2996; 2389 uses 2997
-- (so the 2996 numbers below come from one entry).
local function levelingGoal(over)
	local g = {
		v = 3, id = "tiw:level", rev = 1, name = "Tailoring 1-75", kind = "leveling",
		scope = "perchar", profession = TAILORING, target = 75, steps = {},
		done = { evaluator = "skill", params = { profession = TAILORING, amount = 75 } },
		route = {
			{ type = "rank", spell = 3908, cap = 75 },
			{ type = "learn", spell = 2387, item = 2598 },
			{ type = "craft", spell = 2387, to = 40 },
			{ type = "rank", spell = 3909, cap = 150 },
			{ type = "craft", spell = 2389, to = 75 },
		},
		recipes = {
			[2387] = { out = 2575, n = 1, yellow = 40, grey = 80, reagents = { { 2996, 1 } } },
			[2389] = { out = 2576, n = 1, yellow = 60, grey = 100, reagents = { { 2997, 1 } } },
		},
		vendor = { 2997 },
	}
	for k, v in pairs(over or {}) do g[k] = v end
	return g
end

local function start(ns, mock, goal)
	assert.equal("installed", ns.Goals.Store.install(goal))
	ns.Goals.Engine.Start()
	mock.advance(1)
end

local function settle(ns, mock) mock.advance(ns.Goals.Engine.DEBOUNCE) end

-- Counts calls of the plan function through the table the engine reads at call time.
local function countPlans(ns)
	local counter = { n = 0 }
	local real = ns.Goals.LevelingPlan.plan
	ns.Goals.LevelingPlan.plan = function(...)
		counter.n = counter.n + 1
		return real(...)
	end
	return counter
end

local function view(ns, id) return ns.Goals.Engine.levelingView(id or "tiw:level") end

describe("leveling reader", function()
	after_each(function() _G.TiWDB = nil end)

	it("reads skill, max, level, faction and the learn entries' known recipes", function()
		local ns, _, game = harness()
		game.rank, game.max, game.level = 120, 150, 33
		game.known[2387] = true
		local char = ns.Goals.LevelingReader.read(levelingGoal())
		assert.equal(120, char.skill)
		assert.equal(150, char.max)
		assert.equal(33, char.level)
		assert.equal("A", char.faction)
		assert.same({ 2387 }, char.known)
	end)

	it("maps Horde to H, and Neutral to no faction", function()
		local ns, _, game = harness()
		game.faction = "Horde"
		assert.equal("H", ns.Goals.LevelingReader.read(levelingGoal()).faction)
		game.faction = "Neutral"
		assert.is_nil(ns.Goals.LevelingReader.read(levelingGoal()).faction)
	end)

	it("a profession the character lacks reads skill 0 and max 0", function()
		local ns = harness()
		_G.GetProfessions = function() return nil end
		local char = ns.Goals.LevelingReader.read(levelingGoal())
		assert.equal(0, char.skill)
		assert.equal(0, char.max)
	end)

	it("counts the route's items in the bags, live", function()
		local ns, mock = harness()
		mock.bags[0] = { { itemID = 2996, stackCount = 8 }, { itemID = 2997, stackCount = 3 },
		                 { itemID = 9999, stackCount = 50 } }
		local _, bags = ns.Goals.LevelingReader.read(levelingGoal())
		assert.equal(8, bags[2996])
		assert.equal(3, bags[2997])
		assert.is_nil(bags[9999])   -- not on the route
	end)

	it("reads the open bank live, and the snapshot while the bank is closed", function()
		local ns, mock = harness()
		ns.Goals.Store.writeSubstrate(ME, { seen = NOW, meta = {}, inventory = { bags = {}, bank = { [2996] = 20 } } })
		local _, _, closed = ns.Goals.LevelingReader.read(levelingGoal())
		assert.equal(20, closed[2996])
		mock.bank[6] = { { itemID = 2996, stackCount = 7 } }
		mock.fireEvent("BANKFRAME_OPENED")
		local _, _, open = ns.Goals.LevelingReader.read(levelingGoal())
		assert.equal(7, open[2996])
	end)

	it("a bank never opened counts as nothing, not as unknown", function()
		local ns = harness()
		local _, bags, bank = ns.Goals.LevelingReader.read(levelingGoal())
		assert.same({}, bank)
		assert.is_table(bags)
	end)

	it("knows recipes through the global IsPlayerSpell when C_SpellBook is missing", function()
		local ns, _, game = harness()
		_G.C_SpellBook = nil
		_G.IsPlayerSpell = function(spell) return game.known[spell] == true end
		game.known[2387] = true
		assert.same({ 2387 }, ns.Goals.LevelingReader.read(levelingGoal()).known)
		_G.IsPlayerSpell = nil
	end)

	it("knows no recipe when the client has no known-spell call", function()
		local ns, _, game = harness()
		_G.C_SpellBook = nil
		game.known[2387] = true
		assert.same({}, ns.Goals.LevelingReader.read(levelingGoal()).known)
	end)

	it("counts a learn spell as known when the character's record has it, even if the call says no", function()
		local ns = harness()
		ns.char = { knownRecipes = { [TAILORING] = { [2387] = true } } }
		assert.same({ 2387 }, ns.Goals.LevelingReader.read(levelingGoal()).known)
	end)

	it("counts a recorded spell as known when the client has no known-spell call", function()
		local ns = harness()
		_G.C_SpellBook = nil
		ns.char = { knownRecipes = { [TAILORING] = { [2387] = true } } }
		assert.same({ 2387 }, ns.Goals.LevelingReader.read(levelingGoal()).known)
	end)

	it("reads only the record of the goal's own profession", function()
		local ns = harness()
		ns.char = { knownRecipes = { [171] = { [2387] = true } } }
		assert.same({}, ns.Goals.LevelingReader.read(levelingGoal()).known)
	end)

	it("reads on without a character record", function()
		local ns = harness()
		ns.char = nil
		assert.same({}, ns.Goals.LevelingReader.read(levelingGoal()).known)
	end)

	it("recordKnown stores spells per skill line, tells whether anything is new, and ignores junk", function()
		local ns = harness()
		ns.char = {}
		local Reader = ns.Goals.LevelingReader
		assert.is_true(Reader.recordKnown(TAILORING, { 2387, "2389", "x" }))
		assert.same({ [TAILORING] = { [2387] = true, [2389] = true } }, ns.char.knownRecipes)
		assert.is_false(Reader.recordKnown(TAILORING, { 2387 }))
		assert.is_true(Reader.recordKnown(171, { 2330 }))
		assert.same({ [2330] = true }, ns.char.knownRecipes[171])
		assert.is_false(Reader.recordKnown(TAILORING, {}))
		assert.is_false(Reader.recordKnown(nil, { 1 }))
	end)

	it("recordKnown does nothing before the character record is bound", function()
		local ns = harness()
		ns.char = nil
		assert.is_false(ns.Goals.LevelingReader.recordKnown(TAILORING, { 2387 }))
	end)

	it("a new record marks the plan dirty, so a learn entry moves on without a reload", function()
		local ns, mock = harness()
		ns.char = {}
		start(ns, mock, levelingGoal())
		assert.equal(2, view(ns).current)          -- the learn entry blocks
		local plans = countPlans(ns)
		ns.Goals.LevelingReader.recordKnown(TAILORING, { 2387 })
		assert.equal(0, plans.n)                   -- the mark only arms the debounce
		settle(ns, mock)
		assert.equal(1, plans.n)
		assert.equal(3, view(ns).current)
		ns.Goals.LevelingReader.recordKnown(TAILORING, { 2387 })    -- nothing new: no pass
		settle(ns, mock)
		assert.equal(1, plans.n)
	end)

	it("markLevelingDirty does nothing without an active leveling goal", function()
		local ns, mock = harness()
		local plans = countPlans(ns)
		ns.Goals.Engine.Start()
		mock.advance(1)
		ns.Goals.Engine.markLevelingDirty()
		settle(ns, mock)
		assert.equal(0, plans.n)
	end)

	it("returns nil and a message when the skill cannot be read", function()
		local ns = harness()
		_G.GetProfessions = nil
		local char, msg = ns.Goals.LevelingReader.read(levelingGoal())
		assert.is_nil(char)
		assert.is_string(msg)
	end)
end)

describe("leveling engine: the current entry (criteria 15, 16)", function()
	after_each(function() _G.TiWDB = nil end)

	it("has no view before the first pass, and none for an unknown or plain goal", function()
		local ns, mock = harness()
		ns.Goals.Store.install(levelingGoal())
		ns.Goals.Engine.Start()
		assert.is_nil(view(ns))
		mock.advance(1)
		assert.is_table(view(ns))
		assert.is_nil(view(ns, "tiw:nope"))
	end)

	it("a learn entry blocks the crafts after it until the recipe is known", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal())
		local vm = view(ns)
		assert.equal(2, vm.current)
		assert.equal("done", vm.entries[1].state)
		assert.equal("current", vm.entries[2].state)
		assert.equal("waiting", vm.entries[3].state)
	end)

	it("moves to the next entry when a recipe is learned, with no reload", function()
		local ns, mock, game = harness()
		start(ns, mock, levelingGoal())
		assert.equal(2, view(ns).current)
		game.known[2387] = true
		mock.fireEvent("LEARNED_SPELL_IN_SKILL_LINE", 2387, 1, false)
		settle(ns, mock)
		assert.equal(3, view(ns).current)
	end)

	it("also moves on NEW_RECIPE_LEARNED and SPELLS_CHANGED", function()
		local ns, mock, game = harness()
		start(ns, mock, levelingGoal())
		game.known[2387] = true
		mock.fireEvent("NEW_RECIPE_LEARNED", 2387)
		settle(ns, mock)
		assert.equal(3, view(ns).current)

		local ns2, mock2, game2 = harness()
		start(ns2, mock2, levelingGoal())
		game2.known[2387] = true
		mock2.fireEvent("SPELLS_CHANGED")
		settle(ns2, mock2)
		assert.equal(3, view(ns2).current)
	end)

	it("moves to the next entry when the skill passes `to`", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		start(ns, mock, levelingGoal())
		assert.equal(3, view(ns).current)
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED")
		settle(ns, mock)
		local vm = view(ns)
		assert.equal(4, vm.current)
		assert.equal(40, vm.skill)
		assert.equal("done", vm.entries[3].state)
	end)

	it("moves to the next entry when the maximum skill rises (a rank is trained)", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		game.rank = 40
		start(ns, mock, levelingGoal())
		local vm = view(ns)
		assert.equal(4, vm.current)
		assert.equal(75, vm.max)
		game.max = 150
		mock.fireEvent("SKILL_LINES_CHANGED")
		settle(ns, mock)
		assert.equal(5, view(ns).current)
		assert.equal(150, view(ns).max)
	end)

	it("a character who starts mid-way sees the earlier entries done at once", function()
		local ns, mock, game = harness()
		game.rank, game.max = 50, 150
		game.known[2387] = true
		start(ns, mock, levelingGoal())
		local vm = view(ns)
		for i = 1, 4 do assert.equal("done", vm.entries[i].state, "entry " .. i) end
		assert.equal(5, vm.current)
		assert.equal("current", vm.entries[5].state)
	end)

	it("the level-up event refreshes needsLevel", function()
		local ns, mock, game = harness()
		game.level = 5
		local goal = levelingGoal()
		goal.route[2].level = 10
		start(ns, mock, goal)
		assert.equal(10, view(ns).entries[2].needsLevel)
		game.level = 10
		mock.fireEvent("PLAYER_LEVEL_UP", 10)
		settle(ns, mock)
		assert.is_nil(view(ns).entries[2].needsLevel)
	end)
end)

describe("leveling engine: the goal completes at the target (criterion 21)", function()
	after_each(function() _G.TiWDB = nil end)

	it("complete flips when the skill reaches the target, and the done result follows", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		game.rank, game.max = 74, 150
		start(ns, mock, levelingGoal())
		assert.is_false(view(ns).complete)
		assert.equal(75, view(ns).target)
		game.rank = 75
		mock.fireEvent("SKILL_LINES_CHANGED")
		settle(ns, mock)
		local vm = view(ns)
		assert.is_true(vm.complete)
		assert.equal(75, vm.skill)
		assert.equal(TAILORING, vm.profession)
		assert.equal("tiw:level", vm.goalId)
	end)
end)

describe("leveling engine: the view model", function()
	after_each(function() _G.TiWDB = nil end)

	it("carries each route entry's own fields beside its plan state", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		local goal = levelingGoal()
		goal.route[3].note = "Buy the thread first"
		goal.route[3].label = "Craft linen bolts"
		start(ns, mock, goal)
		local e = view(ns).entries[3]
		assert.equal(3, e.index)
		assert.equal("craft", e.type)
		assert.equal(2387, e.spell)
		assert.equal("current", e.state)
		assert.equal(39, e.crafts)
		assert.equal("Buy the thread first", e.note)
		assert.equal("Craft linen bolts", e.label)
		assert.equal(2598, view(ns).entries[2].item)
	end)

	it("carries `to` on a craft entry and `cap` on a rank entry", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal())
		local vm = view(ns)
		assert.equal(75, vm.entries[1].cap)
		assert.is_nil(vm.entries[1].to)
		assert.equal(40, vm.entries[3].to)
		assert.is_nil(vm.entries[3].cap)
		assert.equal(150, vm.entries[4].cap)
		assert.equal(75, vm.entries[5].to)
		assert.is_nil(vm.entries[2].to)   -- a learn entry has neither
	end)

	it("an entry for the other faction is left out; an entry above the level shows needsLevel", function()
		local ns, mock = harness()
		local goal = levelingGoal()
		goal.route[1].faction = "H"
		goal.route[2].level = 70
		start(ns, mock, goal)
		local vm = view(ns)
		assert.equal(4, #vm.entries)
		assert.equal(2, vm.entries[1].index)    -- route[1] is Horde only
		assert.equal(70, vm.entries[1].needsLevel)
	end)

	it("missing counts the bags only; materials count the bags plus the bank snapshot", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		ns.Goals.Store.writeSubstrate(ME, { seen = NOW, meta = {}, inventory = { bags = {}, bank = { [2996] = 20 } } })
		mock.bags[0] = { { itemID = 2996, stackCount = 10 } }
		start(ns, mock, levelingGoal())
		local vm = view(ns)
		local current = vm.entries[vm.current]
		assert.same({ { item = 2996, count = 29 } }, current.missing)   -- 39 crafts - 10 in the bags
		local mat
		for _, m in ipairs(vm.materials) do if m.item == 2996 then mat = m end end
		assert.equal(39, mat.need)
		assert.equal(30, mat.have)                                       -- 10 bags + 20 bank
		assert.is_nil(vm.entries[1].missing)                             -- the current entry only
		assert.is_nil(vm.entries[4].missing)
	end)

	it("a failed craft lowers have and raises missing, and never raises need", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		mock.bags[0] = { { itemID = 2996, stackCount = 39 } }
		start(ns, mock, levelingGoal())
		local function mat(vm, item)
			for _, m in ipairs(vm.materials) do if m.item == item then return m end end
		end
		local vm = view(ns)
		assert.equal(39, mat(vm, 2996).need)
		assert.equal(39, mat(vm, 2996).have)
		assert.same({}, vm.entries[vm.current].missing)
		-- A craft spends 5 thread and the skill does not move.
		mock.bags[0] = { { itemID = 2996, stackCount = 34 } }
		mock.fireEvent("BAG_UPDATE_DELAYED")
		settle(ns, mock)
		vm = view(ns)
		assert.equal(39, mat(vm, 2996).need)
		assert.equal(34, mat(vm, 2996).have)
		assert.same({ { item = 2996, count = 5 } }, vm.entries[vm.current].missing)
	end)

	it("marks a material a vendor sells", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		game.rank, game.max = 40, 150
		start(ns, mock, levelingGoal())
		local byItem = {}
		for _, m in ipairs(view(ns).materials) do byItem[m.item] = m end
		assert.is_true(byItem[2997].vendor)
	end)

	it("a material from no vendor is marked false", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		start(ns, mock, levelingGoal())
		local byItem = {}
		for _, m in ipairs(view(ns).materials) do byItem[m.item] = m end
		assert.is_false(byItem[2996].vendor)
	end)
end)

describe("leveling engine: when the plan runs (criterion 22)", function()
	after_each(function() _G.TiWDB = nil end)

	it("a burst of skill, recipe and bag events runs the plan once", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal())
		local plans = countPlans(ns)
		mock.fireEvent("SKILL_LINES_CHANGED")
		mock.fireEvent("SKILL_LINES_CHANGED")
		mock.fireEvent("LEARNED_SPELL_IN_SKILL_LINE", 2387, 1, false)
		mock.fireEvent("BAG_UPDATE_DELAYED")
		mock.fireEvent("BAG_UPDATE_DELAYED")
		assert.equal(0, plans.n)               -- events only mark dirty
		settle(ns, mock)
		assert.equal(1, plans.n)
	end)

	it("a zone change redraws the display once, so the step line can name the closest trainer", function()
		for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
			local ns, mock = harness()
			local renders = 0
			ns.Goals.Engine.SetRender(function() renders = renders + 1 end)
			start(ns, mock, levelingGoal())
			local base = renders
			mock.fireEvent(event)
			mock.fireEvent(event)
			assert.equal(base, renders, event)    -- the event only arms the debounce
			settle(ns, mock)
			assert.equal(base + 1, renders, event)
			settle(ns, mock)
			assert.equal(base + 1, renders, event)
		end
	end)

	it("a zone change does not run the plan for a view that did not move", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal())
		local plans = countPlans(ns)
		mock.fireEvent("ZONE_CHANGED_NEW_AREA")
		settle(ns, mock)
		assert.equal(0, plans.n)
	end)

	it("a zone change with no active leveling goal does not redraw", function()
		local ns, mock = harness()
		local renders = 0
		ns.Goals.Engine.SetRender(function() renders = renders + 1 end)
		ns.Goals.Store.install({ v = 1, id = "tiw:a", rev = 1, name = "a", scope = "account", steps = {} })
		ns.Goals.Engine.Start(); mock.advance(1)
		local base = renders
		mock.fireEvent("ZONE_CHANGED_NEW_AREA")
		settle(ns, mock)
		assert.equal(base, renders)
	end)

	it("an unrelated event runs the plan zero times", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal())
		local plans = countPlans(ns)
		mock.fireEvent("QUEST_ACCEPTED")
		mock.fireEvent("CURRENCY_DISPLAY_UPDATE")
		settle(ns, mock)
		assert.equal(0, plans.n)
	end)

	it("an event of another goal's evaluator runs the plan zero times", function()
		local ns, mock = harness()
		ns.Goals.Registry.register("fake", {
			events = { "EV_ONE" }, validate = function() return true end,
			evaluate = function() return { done = false } end,
		})
		ns.Goals.Store.install({ v = 1, id = "tiw:a", rev = 1, name = "a", scope = "account",
			steps = { { label = "s", evaluator = "fake", params = {} } } })
		start(ns, mock, levelingGoal())
		local plans = countPlans(ns)
		mock.fireEvent("EV_ONE")
		settle(ns, mock)
		assert.equal(0, plans.n)
	end)

	it("an inactive leveling goal is not planned, and listens to nothing", function()
		local ns, mock = harness()
		ns.Goals.Store.install(levelingGoal())
		ns.Goals.Store.setActive("tiw:level", false)
		ns.Goals.Engine.Start()
		mock.advance(1)
		assert.is_nil(view(ns))
		local plans = countPlans(ns)
		mock.fireEvent("SKILL_LINES_CHANGED")
		mock.fireEvent("BAG_UPDATE_DELAYED")
		settle(ns, mock)
		assert.equal(0, plans.n)
	end)

	it("two leveling goals share the pass: one plan each", function()
		local ns, mock = harness()
		ns.Goals.Store.install(levelingGoal({ id = "tiw:two" }))
		start(ns, mock, levelingGoal())
		local plans = countPlans(ns)
		mock.fireEvent("SKILL_LINES_CHANGED")
		settle(ns, mock)
		assert.equal(2, plans.n)
	end)

	it("renders only when the view changed", function()
		local ns, mock = harness()
		local renders = 0
		ns.Goals.Engine.SetRender(function() renders = renders + 1 end)
		start(ns, mock, levelingGoal())
		assert.is_true(renders >= 1)
		local base = renders
		mock.fireEvent("BAG_UPDATE_DELAYED")      -- plan runs, nothing moved
		settle(ns, mock)
		assert.equal(base, renders)
		mock.bags[0] = { { itemID = 2996, stackCount = 4 } }
		mock.fireEvent("BAG_UPDATE_DELAYED")      -- have moved
		settle(ns, mock)
		assert.equal(base + 1, renders)
	end)
end)

describe("leveling engine: a bad goal breaks nothing else", function()
	after_each(function() _G.TiWDB = nil end)

	local function otherGoal(ns)
		local state = { calls = 0 }
		ns.Goals.Registry.register("fake", {
			events = { "SKILL_LINES_CHANGED" }, validate = function() return true end,
			evaluate = function() state.calls = state.calls + 1; return { done = false } end,
		})
		ns.Goals.Store.install({ v = 1, id = "tiw:a", rev = 1, name = "a", scope = "account",
			steps = { { label = "s", evaluator = "fake", params = {} } } })
		return state
	end

	it("a craft with no recipe reports the plan's message as vm.error", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		local state = otherGoal(ns)
		start(ns, mock, levelingGoal({ recipes = {} }))
		local vm = view(ns)
		assert.is_string(vm.error)
		assert.is_truthy(vm.error:find("no recipe for spell 2387", 1, true))
		assert.same({}, vm.entries)
		assert.same({}, vm.materials)
		assert.is_nil(vm.current)
		assert.is_false(vm.complete)
		assert.equal("tiw:level", vm.goalId)
		assert.is_true(state.calls >= 1)
	end)

	it("a malformed recipe does not raise out of the pass", function()
		local ns, mock, game = harness()
		game.known[2387] = true
		local state = otherGoal(ns)
		local goal = levelingGoal()
		goal.recipes[2387].reagents = nil
		start(ns, mock, goal)
		assert.is_string(view(ns).error)
		state.calls = 0
		mock.fireEvent("SKILL_LINES_CHANGED")
		assert.has_no.errors(function() settle(ns, mock) end)
		assert.equal(1, state.calls)
	end)

	it("a goal with no recipes table reports an error and does not raise", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal({ recipes = false }))
		assert.is_string(view(ns).error)
	end)

	it("a reader that raises does not raise out of the pass", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal())
		ns.Goals.LevelingReader.read = function() error("boom") end
		mock.fireEvent("SKILL_LINES_CHANGED")
		assert.has_no.errors(function() settle(ns, mock) end)
		assert.is_truthy(view(ns).error:find("boom", 1, true))
	end)

	it("a stored goal whose view cannot be built reports an error and does not raise", function()
		local ns, mock = harness()
		start(ns, mock, levelingGoal())
		ns.Goals.Store.get("tiw:level").goal.vendor = 5   -- reached the store another way: ipairs(5) raises
		mock.fireEvent("SKILL_LINES_CHANGED")
		assert.has_no.errors(function() settle(ns, mock) end)
		assert.is_string(view(ns).error)
	end)

	it("a view with an error is still complete when the goal's done reports done", function()
		local ns, mock, game = harness()
		game.rank, game.max = 75, 75
		start(ns, mock, levelingGoal({ recipes = {} }))
		assert.is_string(view(ns).error)
		assert.is_true(view(ns).complete)
	end)

	it("an unreadable skill reports an error", function()
		local ns, mock = harness()
		_G.GetProfessions = nil
		start(ns, mock, levelingGoal())
		assert.is_string(view(ns).error)
	end)

	it("recovers on the next pass once the data is readable", function()
		local ns, mock = harness()
		_G.GetProfessions = nil
		start(ns, mock, levelingGoal())
		assert.is_string(view(ns).error)
		_G.GetProfessions = function() return 1 end
		mock.fireEvent("SKILL_LINES_CHANGED")
		settle(ns, mock)
		assert.is_nil(view(ns).error)
		assert.equal(2, view(ns).current)
	end)
end)
