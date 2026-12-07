local _, ns = ...
ns = ns or {}
ns.Goals = ns.Goals or {}

-- ===========================================================================
-- goals/leveling_reader.lua  ·  the game inputs of a leveling plan
--
-- The thin edge around goals/leveling_plan.lua (which calls no game API). For the
-- LIVE character only:
--
--   LevelingReader.read(goal) -> char, bags, bank        or  nil, message
--     char = { skill, max, known = {spell ids}, level, faction }
--     bags, bank = { [itemID] = count } for the items on the goal's route (reagents
--                  and crafted outputs). The numbers go to the plan as they are: a
--                  failed craft lowers `have` by itself, nothing is adjusted here.
--     nil, message when the skill or the bag counts cannot be read.
--
-- Where each input comes from (Forever client, wow.tools.local, build 1.60.1.71309):
--   skill, max   Substrate.skillFor(nil, line): GetProfessions / GetProfessionInfo
--                (Camelot Blizzard_ProfessionsBook.lua, fdid 7580731). A profession the
--                character lacks reads 0, 0.
--   known        C_SpellBook.IsSpellKnown(spellID) (SpellBookDocumentation, fdid
--                4637245; the client's own UI calls it, e.g. fdid 5612498). The global
--                IsPlayerSpell is only a deprecation fallback there (Deprecated_SpellBook,
--                fdid 7275890, behind a CVar), so it is the second choice. With neither
--                call no recipe reads as known, and a `learn` entry stays not done.
--                Only the route's `learn` spells are asked. A spell also counts as known
--                when the character's record has it (recordKnown, below): the Craft button
--                module writes that record from the profession window's recipe list, so a
--                client that answers false for a recipe spell cannot block a route for ever.
--   level        UnitLevel("player")
--   faction      UnitFactionGroup("player") tag: "Alliance" -> "A", "Horde" -> "H",
--                anything else (Neutral) -> nil, which shows every entry.
--   bags         C_Item.GetItemCount(itemID) (ItemDocumentation, fdid 4637136), or the
--                global GetItemCount: the same call the `item` evaluator makes.
--   bank         The open bank read live (Substrate.liveBank), else the current
--                character's snapshot (substrate inventory.bank): the item evaluator's
--                source. A bank never opened counts as nothing.
--
-- NOT verified in game: that C_SpellBook.IsSpellKnown answers true for a profession
-- recipe before the profession window has been opened (the record above is the answer
-- when it does not).
-- ===========================================================================

local LevelingReader = {}
ns.Goals.LevelingReader = LevelingReader

-- A function spell -> boolean, or nil when the client has no known-spell call.
local function knownSpellCall()
	local book = C_SpellBook
	if book and book.IsSpellKnown then
		return function(spell) return book.IsSpellKnown(spell) == true end
	end
	if IsPlayerSpell then
		return function(spell) return IsPlayerSpell(spell) == true end
	end
	return nil
end

-- The distinct item ids a goal's recipes read or make, in the order met.
local function routeItems(recipes)
	local items, seen = {}, {}
	local function add(value)
		local id = tonumber(value)
		if id and id > 0 and not seen[id] then   -- out 0: an enchant makes no item
			seen[id] = true
			items[#items + 1] = id
		end
	end
	if type(recipes) ~= "table" then return items end
	for _, recipe in pairs(recipes) do
		if type(recipe) == "table" then
			add(recipe.out)
			if type(recipe.reagents) == "table" then
				for _, pair in ipairs(recipe.reagents) do
					if type(pair) == "table" then add(pair[1]) end
				end
			end
		end
	end
	return items
end

-- The spells the character's record holds for one profession, as a set.
local function recordedKnown(skillLine)
	local char = ns.char
	local all = type(char) == "table" and char.knownRecipes
	return type(all) == "table" and type(all[skillLine]) == "table" and all[skillLine] or {}
end

local function factionOf()
	local tag = UnitFactionGroup and UnitFactionGroup("player")
	if tag == "Alliance" then return "A" end
	if tag == "Horde" then return "H" end
	return nil
end

function LevelingReader.read(goal)
	local Substrate = ns.Goals.Substrate
	local skill, max = Substrate.skillFor(nil, goal.profession)
	if skill == nil then return nil, "profession skill cannot be read" end

	local count = (C_Item and C_Item.GetItemCount) or GetItemCount
	if not count then return nil, "bag counts cannot be read" end

	local known = {}
	local isKnown = knownSpellCall()
	local recorded = recordedKnown(goal.profession)
	for _, entry in ipairs(goal.route or {}) do
		if entry.type == "learn"
			and ((isKnown and isKnown(entry.spell)) or recorded[tonumber(entry.spell)]) then
			known[#known + 1] = entry.spell
		end
	end

	local bankItems = Substrate.liveBank()
	if not bankItems then
		local rec = Substrate.get(Substrate.charKey())
		bankItems = rec and rec.inventory and rec.inventory.bank
	end

	local bags, bank = {}, {}
	for _, item in ipairs(routeItems(goal.recipes)) do
		local inBags = count(item) or 0
		if inBags > 0 then bags[item] = inBags end
		local inBank = bankItems and bankItems[item] or 0
		if inBank > 0 then bank[item] = inBank end
	end

	local char = { skill = skill, max = max, known = known, level = UnitLevel("player"), faction = factionOf() }
	return char, bags, bank
end

-- Record recipe spells the player knows for one profession (skill line id), in the
-- character's saved data: ns.char.knownRecipes[skillLine] = { [spell] = true }. Add-only:
-- a recipe seen as learned stays known. Returns true when something new was recorded, and
-- then marks the leveling plans dirty so a `learn` entry moves on without a reload.
-- ns.char is bound at PLAYER_LOGIN (core/session.lua); before that this does nothing.
function LevelingReader.recordKnown(skillLine, spells)
	local char = ns.char
	if type(char) ~= "table" or not skillLine then return false end
	local all = type(char.knownRecipes) == "table" and char.knownRecipes or {}
	local set = all[skillLine] or {}
	local changed = false
	for _, spell in ipairs(spells or {}) do
		spell = tonumber(spell)
		if spell and not set[spell] then
			set[spell] = true
			changed = true
		end
	end
	if changed then
		all[skillLine] = set
		char.knownRecipes = all
	end
	if changed and ns.Goals.Engine and ns.Goals.Engine.markLevelingDirty then
		ns.Goals.Engine.markLevelingDirty()
	end
	return changed
end

return ns
