-- tests/spec/eval_skill_spec.lua  ·  the `skill` evaluator (profession leveling D7)
-- Behavior spec for goals/evaluators/skill.lua and Substrate.skillFor.
-- Live character (charKey nil) reads GetProfessions / GetProfessionInfo; an
-- offline character reads meta.skills from the substrate.
-- Run from the repo root: busted

local NOW = 1747776000
local ALT = "Alt-Realm"
local TAILORING = 197

-- GetProfessionInfo return order, from the Forever client's Camelot ProfessionsBook
-- (fdid 7580731): name, texture, rank, maxRank, numSpells, spellOffset, skillLine.
local function stubProfessions(list)
	_G.GetProfessions = function()
		local idx = {}
		for i = 1, #list do idx[i] = i end
		return unpack(idx)
	end
	_G.GetProfessionInfo = function(i)
		local p = list[i]
		if not p then return nil end
		return p.name or "P", nil, p.rank, p.max, 0, 0, p.line
	end
end

local function harness()
	local mock = dofile("tests/wow_mock.lua")
	mock.install(); mock.now = NOW
	_G.TiWDB = nil
	_G.UnitName = function() return "Main" end
	_G.GetRealmName = function() return "Realm" end
	_G.UnitLevel = function() return 80 end
	_G.UnitClass = function() return "Mage", "MAGE" end
	_G.GetNumSavedInstances = nil; _G.C_CurrencyInfo = nil; _G.C_QuestLog = nil
	_G.GetProfessions = nil; _G.GetProfessionInfo = nil
	local ns = {}
	ns.charKey = function() return UnitName("player") .. "-" .. GetRealmName() end
	for _, f in ipairs({
		"goals/registry.lua", "goals/store.lua", "goals/substrate.lua",
		"goals/evaluators/skill.lua",
	}) do
		assert(loadfile(f))("TiW", ns)
	end
	mock.fireEvent("ADDON_LOADED", "TiW")
	return ns, mock, ns.Goals.Registry.get("skill")
end

describe("skill validate (strict)", function()
	local ev
	before_each(function() local _; _, _, ev = harness() end)

	it("accepts profession + amount", function()
		assert.is_true(ev.validate({ profession = TAILORING, amount = 300 }))
	end)

	it("rejects a missing param, a wrong type and an unknown key", function()
		assert.is_nil((ev.validate({ profession = TAILORING })))
		assert.is_nil((ev.validate({ amount = 300 })))
		assert.is_nil((ev.validate({ profession = "197", amount = 300 })))
		assert.is_nil((ev.validate({ profession = TAILORING, amount = 300, extra = 1 })))
	end)

	it("listens to SKILL_LINES_CHANGED", function()
		assert.same({ "SKILL_LINES_CHANGED" }, ev.events)
	end)
end)

describe("skill evaluate — live character", function()
	it("143 of 300: progress 143, not done", function()
		local _, _, ev = harness()
		stubProfessions({ { line = TAILORING, rank = 143, max = 150 } })
		local r = ev.evaluate({ profession = TAILORING, amount = 300 })
		assert.is_false(r.done)
		assert.equal(143, r.progress)
		assert.equal(300, r.max)
		assert.is_nil(r.stale)
	end)

	it("at the target: done", function()
		local _, _, ev = harness()
		stubProfessions({ { line = TAILORING, rank = 300, max = 300 } })
		local r = ev.evaluate({ profession = TAILORING, amount = 300 })
		assert.is_true(r.done)
		assert.equal(300, r.progress)
		assert.equal(300, r.max)
	end)

	it("reads the right line among several", function()
		local _, _, ev = harness()
		stubProfessions({ { line = 164, rank = 75, max = 75 }, { line = TAILORING, rank = 12, max = 75 } })
		assert.equal(12, ev.evaluate({ profession = TAILORING, amount = 300 }).progress)
	end)

	it("a profession the character does not have reads 0, not stale", function()
		local _, _, ev = harness()
		stubProfessions({ { line = 164, rank = 75, max = 75 } })
		local r = ev.evaluate({ profession = TAILORING, amount = 300 })
		assert.is_false(r.done)
		assert.equal(0, r.progress)
		assert.is_nil(r.stale)
	end)

	it("no profession API: stale, never an error", function()
		local _, _, ev = harness()
		assert.same({ done = false, stale = true }, ev.evaluate({ profession = TAILORING, amount = 300 }))
	end)
end)

describe("skill evaluate — offline character (charKey)", function()
	local function seed(ns, skills)
		ns.Goals.Store.writeSubstrate(ALT, {
			seen = NOW - 100,
			meta = { level = 60, class = "MAGE", professions = { TAILORING }, skills = skills },
			lockouts = {}, currencies = {}, quests = "",
		})
	end

	it("reads the substrate: 143 of 300, not done", function()
		local ns, _, ev = harness()
		seed(ns, { [TAILORING] = { rank = 143, max = 150 } })
		local r = ev.evaluate({ profession = TAILORING, amount = 300 }, ALT)
		assert.is_false(r.done)
		assert.equal(143, r.progress)
		assert.equal(300, r.max)
	end)

	it("the substrate at the target: done", function()
		local ns, _, ev = harness()
		seed(ns, { [TAILORING] = { rank = 300, max = 300 } })
		assert.is_true(ev.evaluate({ profession = TAILORING, amount = 300 }, ALT).done)
	end)

	it("a snapshot without that profession reads 0, not stale", function()
		local ns, _, ev = harness()
		seed(ns, { [164] = { rank = 75, max = 75 } })
		local r = ev.evaluate({ profession = TAILORING, amount = 300 }, ALT)
		assert.is_false(r.done)
		assert.equal(0, r.progress)
		assert.is_nil(r.stale)
	end)

	it("a snapshot taken before skills were recorded is stale, not 0", function()
		local ns, _, ev = harness()
		seed(ns, nil)
		assert.same({ done = false, stale = true }, ev.evaluate({ profession = TAILORING, amount = 300 }, ALT))
	end)

	it("no substrate at all: stale", function()
		local _, _, ev = harness()
		assert.same({ done = false, stale = true }, ev.evaluate({ profession = TAILORING, amount = 300 }, "Nobody-Realm"))
	end)

	it("ignores the live client", function()
		local ns, _, ev = harness()
		stubProfessions({ { line = TAILORING, rank = 300, max = 300 } })
		seed(ns, { [TAILORING] = { rank = 10, max = 75 } })
		assert.equal(10, ev.evaluate({ profession = TAILORING, amount = 300 }, ALT).progress)
	end)
end)

describe("Substrate.skillFor", function()
	it("live: rank, max of the skill line", function()
		local ns = harness()
		stubProfessions({ { line = TAILORING, rank = 143, max = 150 } })
		local rank, max = ns.Goals.Substrate.skillFor(nil, TAILORING)
		assert.equal(143, rank); assert.equal(150, max)
	end)

	it("live: an unknown profession is 0, 0", function()
		local ns = harness()
		stubProfessions({})
		local rank, max = ns.Goals.Substrate.skillFor(nil, TAILORING)
		assert.equal(0, rank); assert.equal(0, max)
	end)

	it("live: no API is nil", function()
		local ns = harness()
		assert.is_nil((ns.Goals.Substrate.skillFor(nil, TAILORING)))
	end)

	it("offline: rank, max from the substrate row", function()
		local ns = harness()
		ns.Goals.Store.writeSubstrate(ALT, { seen = NOW, meta = { skills = { [TAILORING] = { rank = 143, max = 150 } } } })
		local rank, max = ns.Goals.Substrate.skillFor(ALT, TAILORING)
		assert.equal(143, rank); assert.equal(150, max)
	end)

	it("offline: no row, or a row without skills, is nil", function()
		local ns = harness()
		ns.Goals.Store.writeSubstrate(ALT, { seen = NOW, meta = {} })
		assert.is_nil((ns.Goals.Substrate.skillFor(ALT, TAILORING)))
		assert.is_nil((ns.Goals.Substrate.skillFor("Nobody-Realm", TAILORING)))
	end)
end)
