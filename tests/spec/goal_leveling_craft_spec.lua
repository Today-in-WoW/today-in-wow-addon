-- tests/spec/goal_leveling_craft_spec.lua  ·  profession leveling D11: the Craft button
-- (goals/leveling_craft.lua). The pure rules (state, count, the stop rule) run against
-- the real engine and plan; the button code runs against a frame stub that refuses a
-- protected change in combat, the way the client does (criterion 17d).
-- Run from the repo root: busted

local NOW = 1747776000
local ME = "Main-Realm"
local TAILORING, ENCHANTING = 197, 333
local PROF_SPELL = 3908

-- Game API shapes, from the Forever client's own UI source (wow.tools.local, build
-- 1.60.1.71309):
--   C_TradeSkillUI.CraftRecipe(recipeSpellID, numCasts, ...)        TradeSkillUIDocumentation, fdid 4637267
--   C_TradeSkillUI.GetBaseProfessionInfo() -> { professionID, ... } same file, struct in fdid 4637269
--   C_TradeSkillUI.CanTradeSkillShowCraftingUI(spellID)             same file
--   C_SpellBook.GetSpellBookItemInfo(slot, bank) -> { spellID, ... } SpellBookDocumentation, fdid 4637245
--   GetProfessionInfo(i) -> name, icon, rank, max, numSpells, spellOffset, skillLine
--                                                                   Camelot Blizzard_ProfessionsBook.lua, fdid 7580731
local function harness()
	local mock = dofile("tests/wow_mock.lua")
	mock.install(); mock.now = NOW
	_G.TiWDB = nil
	local game = {
		rank = 20, max = 75, level = 60, faction = "Alliance", known = { [2387] = true },
		windowShown = false, windowProfession = TAILORING,
		crafts = {}, stops = 0, remaining = 0, recipes = {}, casting = false, recipeCalls = {},
	}
	_G.UnitName = function() return "Main" end
	_G.GetRealmName = function() return "Realm" end
	_G.UnitLevel = function() return game.level end
	_G.UnitClass = function() return "Mage", "MAGE" end
	_G.UnitFactionGroup = function() return game.faction end
	_G.GetNumSavedInstances = nil; _G.C_CurrencyInfo = nil; _G.C_QuestLog = nil
	_G.GetProfessions = function() return 1 end
	_G.GetProfessionInfo = function(i)
		if i ~= 1 then return nil end
		return "Tailoring", nil, game.rank, game.max, 1, 100, TAILORING
	end
	_G.Enum.SpellBookSpellBank = { Player = 0 }
	_G.C_SpellBook = {
		IsSpellKnown = function(spell) return game.known[spell] == true end,
		GetSpellBookItemInfo = function(slot)
			if slot == 101 then return { spellID = PROF_SPELL, name = "Tailoring" } end
			return nil
		end,
	}
	_G.IsPlayerSpell = nil
	_G.C_TradeSkillUI = {
		CanTradeSkillShowCraftingUI = function(spell) return spell == PROF_SPELL end,
		GetBaseProfessionInfo = function() return { professionID = game.windowProfession } end,
		GetChildProfessionInfo = function() return { professionID = 0 } end,
		CraftRecipe = function(spell, n) game.crafts[#game.crafts + 1] = { spell = spell, n = n } end,
		GetRemainingRecasts = function() return game.remaining end,
		GetAllRecipeIDs = function()
			local ids = {}
			for id in pairs(game.recipes) do ids[#ids + 1] = id end
			table.sort(ids)
			return ids
		end,
		GetRecipeInfo = function(id)
			game.recipeCalls[#game.recipeCalls + 1] = id
			local r = game.recipes[id]
			return r and { recipeID = id, learned = r.learned } or nil
		end,
	}
	_G.ProfessionsFrame = { IsShown = function() return game.windowShown end }
	_G.SpellStopCasting = function() game.stops = game.stops + 1 end
	-- UnitCastingInfo returns name, displayName, textureID, startTimeMs, endTimeMs, isTradeskill, ...
	-- (UnitDocumentation, fdid 4637296). game.casting = true is a tradeskill cast, "other" is not.
	_G.UnitCastingInfo = function()
		if not game.casting then return nil end
		return "Linen Belt", "Linen Belt", 0, 0, 0, game.casting ~= "other"
	end
	local ns = {}
	ns.charKey = function() return ME end
	ns.char = {}
	for _, f in ipairs({
		"goals/registry.lua", "goals/leveling_plan.lua", "goals/store.lua", "goals/substrate.lua",
		"goals/engine.lua", "goals/evaluators/skill.lua", "goals/evaluators/item.lua",
		"goals/leveling_reader.lua", "goals/leveling_craft.lua",
	}) do
		assert(loadfile(f))("TiW", ns)
	end
	mock.fireEvent("ADDON_LOADED", "TiW")
	return ns, mock, game
end

-- craft 2387 (1 -> 40, 2 x item 2996 and 1 x item 2997 per craft), then craft 2389 (40 -> 75).
local function craftGoal(over)
	local g = {
		v = 3, id = "tiw:level", rev = 1, name = "Tailoring 1-75", kind = "leveling",
		scope = "perchar", profession = TAILORING, target = 75, steps = {},
		done = { evaluator = "skill", params = { profession = TAILORING, amount = 75 } },
		route = {
			{ type = "craft", spell = 2387, to = 40 },
			{ type = "craft", spell = 2389, to = 75 },
		},
		recipes = {
			[2387] = { out = 2575, n = 1, yellow = 40, grey = 80, reagents = { { 2996, 2 }, { 2997, 1 } } },
			[2389] = { out = 2576, n = 1, yellow = 60, grey = 100, reagents = { { 2998, 1 } } },
		},
		vendor = {},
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
local function view(ns, id) return ns.Goals.Engine.levelingView(id or "tiw:level") end

local function bags(mock, list)
	local slots = {}
	for i, pair in ipairs(list) do slots[i] = { itemID = pair[1], stackCount = pair[2] } end
	mock.bags[0] = slots
end

describe("Craft button state (criterion 17c)", function()
	after_each(function() _G.TiWDB = nil end)

	it("is nil when the current entry is not a craft entry", function()
		local ns, mock, game = harness()
		game.known = {}
		start(ns, mock, craftGoal({ route = {
			{ type = "rank", spell = 3908, cap = 150 },
			{ type = "learn", spell = 2387 },
			{ type = "craft", spell = 2387, to = 40 },
		} }))
		assert.equal(1, view(ns).current)          -- rank (max is 75, cap 150)
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))
		game.max = 150
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		assert.equal(2, view(ns).current)          -- learn
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is nil without a view, for a goal that cannot be planned, and for a finished goal", function()
		local ns, mock = harness()
		assert.is_nil(ns.Goals.LevelingCraft.state(nil))
		start(ns, mock, craftGoal({ recipes = {} }))
		assert.is_string(view(ns).error)
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))

		local ns2, mock2, game2 = harness()
		game2.rank = 75
		start(ns2, mock2, craftGoal())
		assert.is_true(view(ns2).complete)
		assert.is_nil(ns2.Goals.LevelingCraft.state(view(ns2)))
	end)

	it("is nil for enchanting (skill line 333), which needs a target item", function()
		local ns, mock, game = harness()
		_G.GetProfessionInfo = function() return "Enchanting", nil, game.rank, game.max, 1, 100, ENCHANTING end
		bags(mock, { { 2996, 40 }, { 2997, 20 } })
		start(ns, mock, craftGoal({ profession = ENCHANTING,
			done = { evaluator = "skill", params = { profession = ENCHANTING, amount = 75 } } }))
		assert.equal(1, view(ns).current)
		assert.equal("craft", view(ns).entries[1].type)
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is `open` while the profession window is closed and the bags hold one craft", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 2 }, { 2997, 1 } })
		start(ns, mock, craftGoal())
		assert.equal("open", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is `craft` with the window open and materials for one craft", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 2 }, { 2997, 1 } })
		game.windowShown = true
		start(ns, mock, craftGoal())
		assert.equal("craft", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is `disabled` with no materials for one craft, window open or closed", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 1 }, { 2997, 40 } })      -- one reagent short of a craft
		start(ns, mock, craftGoal())
		assert.equal("disabled", ns.Goals.LevelingCraft.state(view(ns)))
		game.windowShown = true
		assert.equal("disabled", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("counts the bags only: the bank does not make a craft possible", function()
		local ns, mock = harness()
		mock.bank[6] = { { itemID = 2996, stackCount = 40 }, { itemID = 2997, stackCount = 40 } }
		start(ns, mock, craftGoal())
		assert.equal("disabled", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is `open` when the window shows another profession", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 2 }, { 2997, 1 } })
		game.windowShown = true
		game.windowProfession = 171     -- alchemy
		start(ns, mock, craftGoal())
		assert.equal("open", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is only `open` when the client has no call to start a craft (spec D11)", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 2 }, { 2997, 1 } })
		game.windowShown = true
		_G.C_TradeSkillUI.CraftRecipe = nil
		start(ns, mock, craftGoal())
		assert.equal("open", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is `disabled` when the window is closed and the profession spell cannot be found", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 2 }, { 2997, 1 } })
		_G.C_SpellBook.GetSpellBookItemInfo = function() return nil end
		start(ns, mock, craftGoal())
		assert.equal("disabled", ns.Goals.LevelingCraft.state(view(ns)))
		assert.equal("spell", ns.Goals.LevelingCraft.info(view(ns)).why)
	end)

	it("finds the profession spell from the spellbook slots that follow spellOffset", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 2 }, { 2997, 1 } })
		start(ns, mock, craftGoal())
		assert.equal(PROF_SPELL, ns.Goals.LevelingCraft.info(view(ns)).openSpell)
	end)
end)

describe("Craft button count", function()
	after_each(function() _G.TiWDB = nil end)

	it("is the planned crafts when the bags hold more than enough", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 500 }, { 2997, 500 } })
		start(ns, mock, craftGoal())
		assert.equal(20, view(ns).entries[1].crafts)   -- skill 20 -> 40, all sure steps
		assert.equal(20, ns.Goals.LevelingCraft.count(view(ns)))
	end)

	it("is what the bags allow when that is fewer than planned", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 11 }, { 2997, 40 } })     -- 11 / 2 = 5 crafts of the first reagent
		start(ns, mock, craftGoal())
		assert.equal(5, ns.Goals.LevelingCraft.count(view(ns)))
	end)

	it("is limited by the scarcest reagent", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 40 }, { 2997, 3 } })
		start(ns, mock, craftGoal())
		assert.equal(3, ns.Goals.LevelingCraft.count(view(ns)))
	end)

	it("takes a bag table from the caller, so the rule can be read without the client", function()
		local ns, mock = harness()
		start(ns, mock, craftGoal())
		assert.equal(0, ns.Goals.LevelingCraft.count(view(ns), {}))
		assert.equal(4, ns.Goals.LevelingCraft.count(view(ns), { [2996] = 8, [2997] = 9 }))
		assert.equal(20, ns.Goals.LevelingCraft.count(view(ns), { [2996] = 800, [2997] = 900 }))
	end)

	-- A craft gives at most one skill point, so a press of this many crafts cannot run past the
	-- entry's `to` and does not depend on the addon's stop (in game on 2026-12-07 a press kept
	-- crafting past `to`).
	it("is never more than the skill points left to the entry's `to`", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 500 }, { 2997, 500 } })
		local g = craftGoal()
		g.recipes[2387] = { out = 2575, n = 1, yellow = 25, grey = 45, reagents = { { 2996, 2 }, { 2997, 1 } } }
		start(ns, mock, g)
		assert.is_true(view(ns).entries[1].crafts > 20)   -- padded for the yellow and green range
		assert.equal(20, ns.Goals.LevelingCraft.count(view(ns)))   -- skill 20, to 40
	end)

	it("crafts what later steps need once the skill has passed `to`", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 500 }, { 2997, 500 } })
		local g = craftGoal()
		g.recipes[2389] = { out = 2576, n = 1, yellow = 60, grey = 100, reagents = { { 2575, 1 } } }
		game.rank = 45
		start(ns, mock, g)
		assert.equal(1, view(ns).current)            -- skill 45 is past 40, but entry 2 needs Linen Belts
		local crafts = view(ns).entries[1].crafts
		assert.is_true(crafts > 0)
		assert.equal(crafts, ns.Goals.LevelingCraft.count(view(ns)))
	end)

	it("is 0 for a view with no craft entry", function()
		local ns = harness()
		assert.equal(0, ns.Goals.LevelingCraft.count(nil, {}))
	end)

	it("reads a recipe whose key came back as a string", function()
		local ns, mock = harness()
		bags(mock, { { 2996, 4 }, { 2997, 4 } })
		local g = craftGoal()
		g.recipes = { ["2387"] = g.recipes[2387], ["2389"] = g.recipes[2389] }
		start(ns, mock, g)
		assert.equal(2, ns.Goals.LevelingCraft.count(view(ns)))
	end)
end)

describe("Craft button press (criterion 17b)", function()
	after_each(function() _G.TiWDB = nil end)

	it("starts the recipe as many times as the bags allow, up to the planned count", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 11 }, { 2997, 40 } })
		game.windowShown = true
		start(ns, mock, craftGoal())
		assert.is_true(ns.Goals.LevelingCraft.press(view(ns)))
		assert.same({ { spell = 2387, n = 5 } }, game.crafts)
	end)

	it("crafts nothing unless the state is `craft`", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 11 }, { 2997, 40 } })
		start(ns, mock, craftGoal())
		assert.is_false(ns.Goals.LevelingCraft.press(view(ns)))       -- window closed: `open`
		game.windowShown = true
		mock.bags[0] = {}
		assert.is_false(ns.Goals.LevelingCraft.press(view(ns)))       -- no materials: `disabled`
		assert.same({}, game.crafts)
	end)

	it("falls back to `open` after the game refuses the call, and says so once", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 11 }, { 2997, 40 } })
		game.windowShown = true
		_G.C_TradeSkillUI.CraftRecipe = function() error("blocked") end
		local printed = {}
		local realPrint = _G.print
		_G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
		start(ns, mock, craftGoal())
		assert.is_false(ns.Goals.LevelingCraft.press(view(ns)))
		assert.is_false(ns.Goals.LevelingCraft.press(view(ns)))
		_G.print = realPrint
		assert.equal(1, #printed)
		assert.truthy(printed[1]:find("blocked", 1, true))
		assert.equal("open", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("falls back to `open` when the client reports the call as a blocked action", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 11 }, { 2997, 40 } })
		game.windowShown = true
		start(ns, mock, craftGoal())
		assert.equal("craft", ns.Goals.LevelingCraft.state(view(ns)))
		local printed = {}
		local realPrint = _G.print
		_G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
		mock.fireEvent("ADDON_ACTION_FORBIDDEN", "OtherAddon", "C_TradeSkillUI.CraftRecipe()")
		assert.equal("craft", ns.Goals.LevelingCraft.state(view(ns)))   -- not ours
		assert.equal(0, #printed)
		mock.fireEvent("ADDON_ACTION_FORBIDDEN", "TiW", "C_TradeSkillUI.CraftRecipe()")
		_G.print = realPrint
		assert.equal(1, #printed)
		assert.equal("open", ns.Goals.LevelingCraft.state(view(ns)))
	end)
end)

describe("Craft button stop rule (criterion 17b)", function()
	after_each(function() _G.TiWDB = nil end)

	local function running()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 200 }, { 2997, 200 } })
		game.windowShown = true
		start(ns, mock, craftGoal())
		assert.is_true(ns.Goals.LevelingCraft.press(view(ns)))
		return ns, mock, game
	end

	it("does nothing while no run is going", function()
		local ns, mock, game = harness()
		bags(mock, { { 2996, 200 }, { 2997, 200 } })
		game.rank = 40
		start(ns, mock, craftGoal())
		ns.Goals.LevelingCraft.onSkillOrBags(view(ns))
		assert.equal(0, game.stops)
	end)

	it("lets the run go on while the entry is still current", function()
		local ns, mock, game = running()
		game.rank = 30
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		assert.is_false(ns.Goals.LevelingCraft.onSkillOrBags(view(ns)))
		assert.equal(0, game.stops)
	end)

	it("stops the run once, when the skill reaches the entry's `to`", function()
		local ns, mock, game = running()
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		assert.equal("done", view(ns).entries[1].state)
		assert.is_true(ns.Goals.LevelingCraft.onSkillOrBags(view(ns)))
		assert.equal(1, game.stops)
		ns.Goals.LevelingCraft.onSkillOrBags(view(ns))
		ns.Goals.LevelingCraft.onSkillOrBags(view(ns))
		assert.equal(1, game.stops)
	end)

	it("reads the plan, not a count: a bag change alone does not stop it", function()
		local ns, mock, game = running()
		mock.bags[0] = { { itemID = 2996, stackCount = 150 }, { itemID = 2997, stackCount = 150 } }
		mock.fireEvent("BAG_UPDATE_DELAYED"); settle(ns, mock)
		assert.is_false(ns.Goals.LevelingCraft.onSkillOrBags(view(ns)))
		assert.equal(0, game.stops)
	end)

	it("stops when the plan moved to another entry, and when the goal is complete", function()
		local ns, mock, game = running()
		game.rank = 75
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		assert.is_true(view(ns).complete)
		assert.is_true(ns.Goals.LevelingCraft.onSkillOrBags(view(ns)))
		assert.equal(1, game.stops)
	end)

	it("holds on a view that has an error or no view, and for another goal's view", function()
		local ns, _, game = running()
		ns.Goals.LevelingCraft.onSkillOrBags(nil)
		ns.Goals.LevelingCraft.onSkillOrBags({ goalId = "tiw:level", error = "x", entries = {} })
		ns.Goals.LevelingCraft.onSkillOrBags({ goalId = "tiw:other", current = 9, entries = {} })
		assert.equal(0, game.stops)
	end)

	it("onPass reads the run's goal from the engine", function()
		local ns, mock, game = running()
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		ns.Goals.LevelingCraft.onPass()
		assert.equal(1, game.stops)
	end)

	it("does not end the run when the game's cast queue reads 0 or nothing mid-run (17b)", function()
		for _, reading in ipairs({ 0, false }) do
			local ns, mock, game = running()
			_G.C_TradeSkillUI.GetRemainingRecasts = function() return reading or nil end
			mock.fireEvent("UPDATE_TRADESKILL_CAST_STOPPED", false)
			game.rank = 40
			mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
			ns.Goals.LevelingCraft.onPass()
			assert.equal(1, game.stops, tostring(reading))
		end
		local ns, mock, game = running()
		_G.C_TradeSkillUI.GetRemainingRecasts = nil          -- the client has no such call
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		ns.Goals.LevelingCraft.onPass()
		assert.equal(1, game.stops)
	end)

	it("ends the run at its time bound, without a stop", function()
		local ns, mock, game = running()
		local Craft = ns.Goals.LevelingCraft
		mock.advance(20 * Craft.SECONDS_PER_CRAFT + Craft.RUN_SLACK + 1)
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		Craft.onPass()
		assert.equal(0, game.stops)
	end)

	it("keeps the run inside its time bound", function()
		local ns, mock, game = running()
		local Craft = ns.Goals.LevelingCraft
		mock.advance(20 * Craft.SECONDS_PER_CRAFT)
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		Craft.onPass()
		assert.equal(1, game.stops)
	end)

	it("a refused craft ends the run and says so once", function()
		local ns, mock, game = running()
		local printed = {}
		local realPrint = _G.print
		_G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
		mock.fireEvent("ADDON_ACTION_FORBIDDEN", "TiW", "C_TradeSkillUI.CraftRecipe()")
		mock.fireEvent("ADDON_ACTION_BLOCKED", "TiW", "C_TradeSkillUI.CraftRecipe()")
		_G.print = realPrint
		assert.equal(1, #printed)
		assert.truthy(printed[1]:find("CraftRecipe", 1, true))
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		ns.Goals.LevelingCraft.onPass()
		assert.equal(0, game.stops)
	end)

	it("a second press while the run is crafting does not issue the craft again", function()
		local ns, _, game = running()
		local Craft = ns.Goals.LevelingCraft
		game.remaining = 3
		assert.equal("disabled", Craft.state(view(ns)))
		assert.equal("crafting", Craft.info(view(ns)).why)
		assert.is_false(Craft.press(view(ns)))
		assert.equal(1, #game.crafts)
		-- the queue reads 0 on the last cast, but a cast is going
		game.remaining, game.casting = 0, true
		assert.equal("disabled", Craft.state(view(ns)))
		assert.is_false(Craft.press(view(ns)))
		-- the batch is over
		game.casting = false
		assert.equal("craft", Craft.state(view(ns)))
		assert.is_true(Craft.press(view(ns)))
		assert.equal(2, #game.crafts)
		assert.truthy(Craft.tooltip({ state = "disabled", why = "crafting", spell = 2387 })[1]:find("Crafting", 1, true))
	end)

	it("a cast that is not a tradeskill cast is not a craft of ours", function()
		local ns, _, game = running()
		local Craft = ns.Goals.LevelingCraft
		game.remaining, game.casting = 0, "other"   -- the player is casting something else
		assert.equal("craft", Craft.state(view(ns)))
		game.casting = true
		assert.equal("disabled", Craft.state(view(ns)))
	end)

	it("ends the run when the profession window closes or combat starts", function()
		for _, event in ipairs({ "TRADE_SKILL_CLOSE", "PLAYER_REGEN_DISABLED" }) do
			local ns, mock, game = running()
			mock.fireEvent(event)
			game.rank = 40
			mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
			ns.Goals.LevelingCraft.onPass()
			assert.equal(0, game.stops, event)
		end
	end)
end)

-- ---------------------------------------------------------------------------
-- The Learn state: a learn or rank entry at an open trainer (Forever Blizzard_TrainerUI.lua,
-- fdid 8124439): GetNumTrainerServices(), GetTrainerServiceInfo(i) -> name, serviceType
-- ("available" | "unavailable" | "used"), texture, reqLevel, serviceSubText, category, and
-- BuyTrainerService(i). TRAINER_SHOW / TRAINER_UPDATE / TRAINER_CLOSED (TrainerDocumentation,
-- fdid 4637271).
-- ---------------------------------------------------------------------------

describe("Learn at a trainer", function()
	local SPELL_NAME = { [2387] = "Linen Belt", [2389] = "Linen Cloak", [3908] = "Tailoring", [3909] = "Tailoring" }
	local SPELL_SUB = { [3908] = "Apprentice", [3909] = "Journeyman" }

	-- skill 40: the Linen Belt step is done, the current entry is "learn Linen Cloak".
	local function learnGoal()
		return craftGoal({ route = {
			{ type = "craft", spell = 2387, to = 40 },
			{ type = "learn", spell = 2389, label = "Tailoring trainer" },
			{ type = "craft", spell = 2389, to = 75 },
		} })
	end

	local function setup(goal)
		local ns, mock, game = harness()
		game.rank = 40
		game.trainer = nil        -- { { name, type, sub }, ... } while a trainer window is open
		game.bought = {}
		_G.C_Spell = {
			GetSpellName = function(id) return SPELL_NAME[id] end,
			GetSpellSubtext = function(id) return SPELL_SUB[id] end,
		}
		_G.GetNumTrainerServices = function() return game.trainer and #game.trainer or 0 end
		_G.GetTrainerServiceInfo = function(i)
			local s = game.trainer and game.trainer[i]
			if not s then return nil end
			return s.name, s.type, nil, 0, s.sub or "", ""
		end
		_G.BuyTrainerService = function(i) game.bought[#game.bought + 1] = i end
		start(ns, mock, goal or learnGoal())
		return ns, mock, game
	end

	local function openTrainer(mock, game, services)
		game.trainer = services
		mock.fireEvent("TRAINER_SHOW")
	end

	after_each(function()
		_G.TiWDB = nil; _G.C_Spell = nil
		_G.GetNumTrainerServices = nil; _G.GetTrainerServiceInfo = nil; _G.BuyTrainerService = nil
	end)

	it("has no button on a learn entry while no trainer window is open", function()
		local ns = setup()
		assert.equal(2, view(ns).current)
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("is `learn` at a trainer that lists the recipe as available, and a press buys that service", function()
		local ns, mock, game = setup()
		openTrainer(mock, game, {
			{ name = "Heavy Gloves", type = "available" },
			{ name = "Linen Cloak", type = "available" },
		})
		assert.equal("learn", ns.Goals.LevelingCraft.state(view(ns)))
		assert.is_true(ns.Goals.LevelingCraft.press(view(ns)))
		assert.same({ 2 }, game.bought)
	end)

	it("is `disabled` when the trainer cannot teach it yet, and has no button when the trainer does not list it", function()
		local ns, mock, game = setup()
		openTrainer(mock, game, { { name = "Linen Cloak", type = "unavailable" } })
		assert.equal("disabled", ns.Goals.LevelingCraft.state(view(ns)))
		assert.is_false(ns.Goals.LevelingCraft.press(view(ns)))
		game.trainer = { { name = "Heavy Gloves", type = "available" } }
		mock.fireEvent("TRAINER_UPDATE")
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))
		assert.same({}, game.bought)
	end)

	it("has no button after the trainer window closes", function()
		local ns, mock, game = setup()
		openTrainer(mock, game, { { name = "Linen Cloak", type = "available" } })
		assert.equal("learn", ns.Goals.LevelingCraft.state(view(ns)))
		game.trainer = nil
		mock.fireEvent("TRAINER_CLOSED")
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("matches a rank entry to the profession's service by its rank, named either way", function()
		local ns, mock, game = setup(craftGoal({ route = {
			{ type = "rank", spell = 3909, cap = 150 },
			{ type = "craft", spell = 2389, to = 100 },
		} }))
		game.rank, game.max = 70, 75
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		assert.equal(1, view(ns).current)
		openTrainer(mock, game, { { name = "Tailoring", type = "available", sub = "Apprentice" },
		                          { name = "Tailoring", type = "available", sub = "Journeyman" } })
		assert.equal("learn", ns.Goals.LevelingCraft.state(view(ns)))
		ns.Goals.LevelingCraft.press(view(ns))
		assert.same({ 2 }, game.bought)
		openTrainer(mock, game, { { name = "Journeyman Tailoring", type = "available" } })
		assert.equal("learn", ns.Goals.LevelingCraft.state(view(ns)))
	end)

	it("records a recipe learned from NEW_RECIPE_LEARNED, so the learn step completes with the profession window closed", function()
		local ns, mock = setup()
		assert.equal(2, view(ns).current)
		mock.fireEvent("NEW_RECIPE_LEARNED", 2389)
		settle(ns, mock)
		assert.equal(3, view(ns).current)
	end)

	it("ignores NEW_RECIPE_LEARNED for a spell no active route learns", function()
		local ns, mock = setup()
		mock.fireEvent("NEW_RECIPE_LEARNED", 99999)
		settle(ns, mock)
		assert.equal(2, view(ns).current)
	end)

	it("says so once and offers no Learn when the game refuses the call", function()
		local ns, mock, game = setup()
		_G.BuyTrainerService = function() error("blocked") end
		openTrainer(mock, game, { { name = "Linen Cloak", type = "available" } })
		assert.is_false(ns.Goals.LevelingCraft.press(view(ns)))
		assert.is_nil(ns.Goals.LevelingCraft.state(view(ns)))
	end)
end)

describe("known recipes recorded from the profession window", function()
	after_each(function() _G.TiWDB = nil end)

	local function learnRoute()
		return craftGoal({ route = {
			{ type = "learn", spell = 2387 },
			{ type = "craft", spell = 2387, to = 40 },
		} })
	end

	it("a learn entry the known-spell call denies is done once the window lists the recipe as learned", function()
		local ns, mock, game = harness()
		game.known = {}                                   -- the call answers false for a recipe
		start(ns, mock, learnRoute())
		assert.equal(1, view(ns).current)
		game.recipes = { [2387] = { learned = true }, [2389] = { learned = false } }
		mock.fireEvent("TRADE_SKILL_SHOW")
		mock.advance(ns.Goals.LevelingCraft.RECORD_DELAY); settle(ns, mock)
		assert.equal(2, view(ns).current)
		assert.same({ [2387] = true }, ns.char.knownRecipes[TAILORING])
	end)

	it("records on a recipe-list update and on a learned recipe, once per burst", function()
		local ns, mock, game = harness()
		game.known = {}
		start(ns, mock, learnRoute())
		game.recipes = { [2387] = { learned = true } }
		mock.fireEvent("TRADE_SKILL_LIST_UPDATE")
		mock.fireEvent("TRADE_SKILL_LIST_UPDATE")
		mock.fireEvent("NEW_RECIPE_LEARNED", 2387)
		mock.advance(ns.Goals.LevelingCraft.RECORD_DELAY)
		assert.same({ 2387 }, game.recipeCalls)
	end)

	it("asks only for the learn spells of the active routes of the window's profession", function()
		local ns, mock, game = harness()
		start(ns, mock, craftGoal({ route = {
			{ type = "learn", spell = 2387 }, { type = "craft", spell = 2387, to = 40 },
			{ type = "learn", spell = 2389 },
		} }))
		game.recipes = { [2387] = { learned = true }, [2389] = { learned = false }, [9999] = { learned = true } }
		assert.is_true(ns.Goals.LevelingCraft.recordKnown())
		assert.same({ 2387, 2389 }, game.recipeCalls)
		assert.same({ [2387] = true }, ns.char.knownRecipes[TAILORING])
	end)

	it("reads nothing without an active leveling goal for the profession", function()
		local ns, mock, game = harness()
		game.recipes = { [2387] = { learned = true } }
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())          -- no goal installed
		start(ns, mock, learnRoute())
		ns.Goals.Store.setActive("tiw:level", false)
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())          -- inactive
		ns.Goals.Store.setActive("tiw:level", true)
		game.windowProfession = 171
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())          -- another profession's window
		assert.same({}, game.recipeCalls)
		assert.is_nil(ns.char.knownRecipes)
	end)

	it("never forgets a recipe it recorded", function()
		local ns, mock, game = harness()
		start(ns, mock, craftGoal({ route = {
			{ type = "learn", spell = 2387 }, { type = "learn", spell = 2389 },
			{ type = "craft", spell = 2387, to = 40 },
		} }))
		game.recipes = { [2387] = { learned = true }, [2389] = { learned = false } }
		assert.is_true(ns.Goals.LevelingCraft.recordKnown())
		game.recipes = { [2387] = { learned = false }, [2389] = { learned = true } }
		assert.is_true(ns.Goals.LevelingCraft.recordKnown())
		assert.same({ [2387] = true, [2389] = true }, ns.char.knownRecipes[TAILORING])
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())
	end)

	it("records nothing when the window shows no profession or the client lacks the calls", function()
		local ns, mock, game = harness()
		start(ns, mock, learnRoute())
		game.recipes = { [2387] = { learned = true } }
		game.windowProfession = 0
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())
		game.windowProfession = TAILORING
		_G.C_TradeSkillUI.GetRecipeInfo = nil
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())
		_G.C_TradeSkillUI = nil
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())
		assert.is_nil(ns.char.knownRecipes)
	end)

	it("an API error while recording goes to the log and raises nothing", function()
		local ns, mock, game = harness()
		local logged = {}
		ns.dbg = function(msg) logged[#logged + 1] = msg end
		game.known = {}
		start(ns, mock, learnRoute())
		_G.C_TradeSkillUI.GetRecipeInfo = function() error("boom") end
		mock.fireEvent("TRADE_SKILL_SHOW")
		assert.has_no.errors(function() mock.advance(ns.Goals.LevelingCraft.RECORD_DELAY) end)
		assert.equal(1, #logged)
		assert.truthy(logged[1]:find("boom", 1, true))
	end)

	it("is a no-op before the character record is bound", function()
		local ns, mock, game = harness()
		start(ns, mock, learnRoute())
		ns.char = nil
		game.recipes = { [2387] = { learned = true } }
		assert.is_false(ns.Goals.LevelingCraft.recordKnown())
	end)
end)

-- ---------------------------------------------------------------------------
-- The button itself, against a frame stub that behaves like the client in combat:
-- a protected frame refuses Show, Hide, SetPoint, SetAttribute and the like.
-- ---------------------------------------------------------------------------

local PROTECTED_CALLS = {
	Show = true, Hide = true, SetShown = true, SetPoint = true, ClearAllPoints = true,
	SetSize = true, SetWidth = true, SetHeight = true, SetAttribute = true,
	SetFrameStrata = true, SetFrameLevel = true, RegisterForClicks = true, SetParent = true,
}

local function stubFrames(mock)
	local made = {}
	local function newFrame(kind, _, parent, template)
		local f = { _kind = kind, _parent = parent, _attrs = {}, _scripts = {}, _events = {},
		            _shown = true, _calls = {}, _template = template, _points = {} }
		f._protected = type(template) == "string" and template:find("SecureActionButtonTemplate", 1, true) ~= nil
		local own = {}
		own.GetAttribute = function(self, k) return self._attrs[k] end
		own.SetScript = function(self, k, fn) self._scripts[k] = fn end
		own.GetScript = function(self, k) return self._scripts[k] end
		own.HookScript = function(self, k, fn) self._scripts[k] = fn end
		own.RegisterEvent = function(self, ev) self._events[ev] = true end
		own.UnregisterEvent = function(self, ev) self._events[ev] = nil end
		own.UnregisterAllEvents = function(self) self._events = {} end
		own.IsShown = function(self) return self._shown end
		own.IsVisible = function(self) return self._visible ~= false and self._shown end
		own.GetEffectiveScale = function() return 1 end
		own.GetStringWidth = function() return 30 end
		own.GetFrameStrata = function() return "MEDIUM" end
		own.GetFrameLevel = function() return 5 end
		own.CreateFontString = function() return setmetatable({}, { __index = function() return function() end end }) end
		own.CreateTexture = own.CreateFontString
		own.GetHighlightTexture = own.CreateFontString
		own.GetLeft = function(self) return self.rect and self.rect.l end
		own.GetRight = function(self) return self.rect and self.rect.r end
		own.GetTop = function(self) return self.rect and self.rect.t end
		own.GetBottom = function(self) return self.rect and self.rect.b end
		own.SetAttribute = function(self, k, v) self._attrs[k] = v end
		own.Show = function(self) self._shown = true end
		own.Hide = function(self) self._shown = false end
		own.SetShown = function(self, v) self._shown = v and true or false end
		own.SetPoint = function(self, ...) self._points[#self._points + 1] = { ... } end
		own.ClearAllPoints = function(self) self._points = {} end
		own.Enable = function(self) self._enabled = true end
		own.Disable = function(self) self._enabled = false end
		setmetatable(f, { __index = function(_, name)
			if own[name] then
				if PROTECTED_CALLS[name] then
					return function(self, ...)
						if f._protected and mock.inCombat then
							error("ADDON_ACTION_BLOCKED: " .. name .. " on a protected frame in combat", 2)
						end
						f._calls[#f._calls + 1] = name
						return own[name](self, ...)
					end
				end
				return own[name]
			end
			-- A method the stub does not know is a no-op; any other name is a plain field.
			if type(name) == "string" and name:match("^%u") then return function() end end
			return nil
		end })
		made[#made + 1] = f
		mock.frames[#mock.frames + 1] = f
		return f
	end
	_G.CreateFrame = newFrame
	_G.UIParent = newFrame("Frame")
	return made
end

-- A row of the tracker or the /tiw window, placed in screen units.
local function row(rect, visible)
	local r = _G.CreateFrame("Frame")
	r.rect = rect
	r._visible = visible
	return r
end

describe("Craft button frame (criterion 17d)", function()
	after_each(function() _G.TiWDB = nil end)

	local function setup(opts)
		opts = opts or {}
		local ns, mock, game = harness()
		local made = stubFrames(mock)
		bags(mock, { { 2996, 11 }, { 2997, 40 } })
		game.windowShown = opts.windowShown or false
		start(ns, mock, craftGoal())
		local clip = row({ l = 0, r = 300, t = 500, b = 300 })
		local line = row({ l = 10, r = 290, t = 480, b = 464 })
		return ns, mock, game, made, clip, line
	end

	local function buttons(made)
		local list = {}
		for _, f in ipairs(made) do
			if f._protected then list[#list + 1] = f end
		end
		return list
	end

	it("builds one secure button per target, once, and reuses it", function()
		local ns, _, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		Craft.update()
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		assert.equal(1, #buttons(made))
		assert.is_true(buttons(made)[1]:IsShown())
	end)

	it("anchors to UIParent in screen units at the row's top right, not to the row", function()
		local ns, _, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local b = buttons(made)[1]
		local p = b._points[#b._points]
		assert.equal("TOPRIGHT", p[1])
		assert.equal(_G.UIParent, p[2])
		assert.equal("BOTTOMLEFT", p[3])
		assert.equal(288, p[4])      -- row right 290, 2 in
		assert.equal(479, p[5])      -- row top 480, 1 down
	end)

	it("hides when its row scrolls out of the viewport, the row hides, or the target goes", function()
		local ns, _, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local b = buttons(made)[1]
		assert.is_true(b:IsShown())
		line.rect = { l = 10, r = 290, t = 310, b = 294 }       -- below the viewport bottom
		Craft.update()
		assert.is_false(b:IsShown())
		line.rect = { l = 10, r = 290, t = 480, b = 464 }
		Craft.update()
		assert.is_true(b:IsShown())
		line._visible = false
		Craft.update()
		assert.is_false(b:IsShown())
		line._visible = true
		Craft.update()
		assert.is_true(b:IsShown())
		Craft.setTargets("tracker", clip, {})
		Craft.update()
		assert.is_false(b:IsShown())
	end)

	it("hides for an entry that is not a craft entry", function()
		local ns, mock, game, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local b = buttons(made)[1]
		assert.is_true(b:IsShown())
		game.rank = 75
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		Craft.update()
		assert.is_false(b:IsShown())
	end)

	it("sets its secure action from the live state when it is pressed: the profession spell while the window is closed", function()
		local ns, _, game, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local b = buttons(made)[1]
		b._scripts.PreClick(b)
		assert.equal("spell", b:GetAttribute("type"))
		assert.equal(PROF_SPELL, b:GetAttribute("spell"))
		b._scripts.PostClick(b)
		assert.same({}, game.crafts)           -- opening is the secure cast's job
		assert.is_nil(b:GetAttribute("type"))   -- the secure action lives for one click only
		assert.is_nil(b:GetAttribute("spell"))
	end)

	-- SecureActionButton_OnClick (Blizzard_FrameXML/SecureTemplates.lua, fdid 7430850) runs the
	-- action on key down when useOnKeyDown is unset and the ActionButtonUseKeyDown CVar is on (the
	-- default). The button registers LeftButtonUp only, so it must say useOnKeyDown = false or the
	-- secure cast never runs.
	it("acts on the button-up click it registers for", function()
		local ns, _, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		assert.is_false(buttons(made)[1]:GetAttribute("useOnKeyDown"))
	end)

	it("scans the spellbook once per profession until the spellbook changes", function()
		local ns, mock, _, _, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		local scans = 0
		local real = _G.C_SpellBook.GetSpellBookItemInfo
		_G.C_SpellBook.GetSpellBookItemInfo = function(...) scans = scans + 1; return real(...) end
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update(); Craft.update(); Craft.update()
		assert.equal(1, scans)
		mock.fireEvent("SPELLS_CHANGED")
		Craft.update()
		assert.equal(2, scans)
	end)

	it("scans the spellbook once for a profession it cannot find, until the spellbook changes", function()
		local ns, mock, _, _, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		local scans = 0
		_G.C_SpellBook.GetSpellBookItemInfo = function() scans = scans + 1; return nil end
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update(); Craft.update(); Craft.update()
		assert.equal(1, scans)
		mock.fireEvent("SPELLS_CHANGED")
		Craft.update()
		assert.equal(2, scans)
	end)

	it("crafts from PostClick while the window is open, with no secure action set", function()
		local ns, _, game, made, clip, line = setup({ windowShown = true })
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local b = buttons(made)[1]
		b:SetAttribute("type", "spell")        -- left over from an earlier press
		b._scripts.PreClick(b)
		assert.is_nil(b:GetAttribute("type"))
		assert.is_nil(b:GetAttribute("spell"))
		b._scripts.PostClick(b)
		assert.same({ { spell = 2387, n = 5 } }, game.crafts)
	end)

	it("a disabled button casts and crafts nothing", function()
		local ns, mock, game, made, clip, line = setup({ windowShown = true })
		mock.bags[0] = {}
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		mock.fireEvent("BAG_UPDATE_DELAYED"); settle(ns, mock)
		Craft.update()
		local b = buttons(made)[1]
		assert.is_false(b._enabled)
		b._scripts.PreClick(b)
		b._scripts.PostClick(b)
		assert.is_nil(b:GetAttribute("type"))
		assert.same({}, game.crafts)
	end)

	it("never touches the protected button in combat: no show, hide, move, attribute or click setup", function()
		local ns, mock, game, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local b = buttons(made)[1]
		local before = #b._calls
		mock.inCombat = true
		-- The pinned section changes while the fight goes on: the target moves, the entry changes.
		line.rect = { l = 10, r = 290, t = 400, b = 384 }
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		game.rank = 40
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		assert.has_no.errors(function()
			Craft.update()
			b._scripts.PreClick(b)
			b._scripts.PostClick(b)
			mock.fireEvent("UPDATE_TRADESKILL_CAST_STOPPED", false)
		end)
		assert.equal(before, #b._calls)
		mock.inCombat = false
	end)

	it("hides the button as combat starts, when the client still allows it, and returns it after combat", function()
		local ns, mock, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local b = buttons(made)[1]
		assert.is_true(b:IsShown())
		mock.fireEvent("PLAYER_REGEN_DISABLED")     -- the lockdown has not begun yet
		assert.is_false(b:IsShown())
		mock.inCombat = true
		Craft.update()                              -- stays out of the way during the fight
		mock.inCombat = false
		mock.fireEvent("PLAYER_REGEN_ENABLED")
		Craft.update()
		assert.is_true(b:IsShown())
	end)

	it("does not raise when combat has already begun at PLAYER_REGEN_DISABLED", function()
		local ns, mock, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		mock.inCombat = true
		assert.has_no.errors(function() mock.fireEvent("PLAYER_REGEN_DISABLED") end)
		assert.is_true(buttons(made)[1]:IsShown())  -- could not hide it; it is left as it is
		mock.inCombat = false
	end)

	it("builds no button while combat is on, and builds it after", function()
		local ns, mock, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		mock.inCombat = true
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		assert.has_no.errors(function() Craft.update() end)
		assert.equal(0, #buttons(made))
		mock.inCombat = false
		Craft.update()
		assert.equal(1, #buttons(made))
	end)

	it("keeps one button per target, in order, across surfaces", function()
		local ns, _, _, made, clip, line = setup()
		local Craft = ns.Goals.LevelingCraft
		local line2 = row({ l = 10, r = 290, t = 440, b = 424 })
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" }, { row = line2, goalId = "tiw:level" } })
		Craft.setTargets("main", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		assert.equal(3, #buttons(made))
		Craft.setTargets("tracker", clip, { { row = line, goalId = "tiw:level" } })
		Craft.update()
		local shown = 0
		for _, b in ipairs(buttons(made)) do if b:IsShown() then shown = shown + 1 end end
		assert.equal(2, shown)
	end)

	it("reserves room on the row only while the entry has a button", function()
		local ns, mock, game = setup()
		local Craft = ns.Goals.LevelingCraft
		assert.equal(Craft.BUTTON_W + 4, Craft.reserveWidth("tiw:level"))
		game.rank = 75
		mock.fireEvent("SKILL_LINES_CHANGED"); settle(ns, mock)
		assert.equal(0, Craft.reserveWidth("tiw:level"))
		assert.equal(0, Craft.reserveWidth("tiw:nope"))
	end)

	it("describes each state for the tooltip", function()
		local ns, mock, game = setup()
		local Craft = ns.Goals.LevelingCraft
		local open = Craft.tooltip(Craft.info(view(ns)))
		assert.truthy(open[1]:find("Open", 1, true))
		game.windowShown = true
		local craft = Craft.tooltip(Craft.info(view(ns)))
		assert.truthy(craft[1]:find("5", 1, true))
		mock.bags[0] = {}
		local off = Craft.tooltip(Craft.info(view(ns)))
		assert.truthy(off[1]:find("material", 1, true))
	end)
end)
