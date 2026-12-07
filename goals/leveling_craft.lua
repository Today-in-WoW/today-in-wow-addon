local addonName, ns = ...
ns = ns or {}
ns.Goals = ns.Goals or {}

-- ===========================================================================
-- goals/leveling_craft.lua  ·  the Craft button of the current leveling step (D11)
--
-- One press crafts the current recipe as many times as the bags allow, up to the planned
-- count and the skill points left to the entry's `to`, so no material goes to a craft the
-- route does not need (the addon cannot stop a repeat: see onSkillOrBags). The window must be open to
-- craft; with it closed the press opens it and the next press crafts (CraftRecipe with the
-- window closed returns without an error and crafts nothing: checked in game 2026-12-07).
-- On a learn or rank entry the button shows only while a trainer window lists it: then it
-- reads Learn and buys the service (BuyTrainerService).
--
-- Pure rules (no frame, readable from a view model):
--   info(vm)               { state, entry, count, spell, openSpell?, why? } or nil
--   state(vm)              "craft" | "open" | "learn" | "disabled" | nil   (nil: no button)
--   count(vm, bags?)       crafts the bags allow, capped at the planned crafts and the skill points left
--   press(vm)              start the craft (state "craft"; begins a run) or buy the service ("learn")
--   onSkillOrBags(vm)      the end rule: the run's entry is no longer current -> the run ends, once
--   onPass()               onSkillOrBags for the run's goal, from the engine's render
--
-- Game API (Forever client, wow.tools.local, build 1.60.1.71309):
--   C_TradeSkillUI.CraftRecipe(recipeSpellID, numCasts, ...)      TradeSkillUIDocumentation,
--       fdid 4637267. The client's own Create buttons call it with the count (Blizzard_Professions
--       ProfessionsCraftingPageMixin:CreateInternal, fdid 4280179, via ProfessionsRecipeTransactionMixin
--       :CraftRecipe, fdid 4484327). Its docs carry no protected or hardware-event flag; whether an
--       insecure click may call it is NOT verified in game. press() calls it inside pcall, and an
--       ADDON_ACTION_FORBIDDEN / ADDON_ACTION_BLOCKED event for it turns the button into `open` only.
--   Stop: none. SpellStopCasting() (what Esc runs for a craft, fdid 8124350) is protected: an addon call
--       raises ADDON_ACTION_FORBIDDEN (in game, 2026-12-07).
--   Remaining casts: C_TradeSkillUI.GetRemainingRecasts() (same doc); events TRADE_SKILL_SHOW,
--       TRADE_SKILL_CLOSE, TRADE_SKILL_LIST_UPDATE, NEW_RECIPE_LEARNED. (UPDATE_TRADESKILL_CAST_STOPPED is not
--       used: a run does not end on it, see the run note below.)
--   Window open: ProfessionsFrame:IsShown() and C_TradeSkillUI.GetBaseProfessionInfo() /
--       GetChildProfessionInfo() (professionID, parentProfessionID; Professions.GetEffectiveSkillLineID,
--       fdid 4484343).
--   Open the window: the client's own profession book casts the profession spell with
--       C_SpellBook.CastSpellBookItem (ProfessionSpellButtonMixin:OnClick, fdid 5751993), a spell cast
--       an addon may only start from a secure button. So the open action is a SecureActionButton with
--       type "spell". The spell id comes from the spellbook slots after GetProfessionInfo's spellOffset
--       (C_SpellBook.GetSpellBookItemInfo, fdid 4637245), the one C_TradeSkillUI.CanTradeSkillShowCraftingUI
--       accepts (the same pair the book calls).
--   Known recipes: C_TradeSkillUI.GetRecipeInfo(spell).learned (TradeSkillRecipeInfo, fdid 4637269), asked
--       only for the `learn` spells of active leveling routes of the open profession.
--
-- Combat (criterion 17d). A protected button cannot be shown, hidden, moved or given an attribute
-- from addon code in combat, and a frame anchored to it cannot be moved either. So:
--   * the button is NOT a child of a pooled row and is NOT anchored to one. It is a child of UIParent,
--     placed in screen units from the row's rectangle, so a layout change cannot touch it;
--   * a ticker out of combat moves, shows and hides it (the row scrolled away, the tab changed ...);
--   * it is hidden as combat starts (PLAYER_REGEN_DISABLED) and shown again after combat;
--   * in combat nothing here touches it, and its secure attributes are set only in PreClick, out of combat.
-- Crafting is not possible in combat, so nothing is lost.
-- ===========================================================================

local LevelingCraft = {}
ns.Goals.LevelingCraft = LevelingCraft

local ENCHANTING = 333                  -- enchanting uses another window and needs a target item
LevelingCraft.RECORD_DELAY = 0.5        -- seconds after the last recipe-list event before the record
LevelingCraft.BUTTON_W = 46
local BUTTON_H = 16
local TICK = 0.1

local run                   -- { goalId, index, expires } while a press of ours may still be crafting
local craftRefused = false  -- the game refused the call: the button only opens the window
local learnRefused = false  -- the game refused BuyTrainerService: no Learn button from now on
local spellCache = {}       -- skill line -> the spell that opens its window (cleared on SPELLS_CHANGED)
local trainer               -- while a trainer window is open: its services, { { name, type, sub }, ... }

-- A run (the record that keeps a second press from issuing the craft again) ends on: the plan says
-- its entry is done, the window closes, combat starts, or this time bound. It does NOT end when the
-- game's cast queue looks empty: that reading can be 0 between two queued casts.
LevelingCraft.SECONDS_PER_CRAFT = 10
LevelingCraft.RUN_SLACK = 30

-- ---------------------------------------------------------------------------
-- Pure rules
-- ---------------------------------------------------------------------------

-- The current entry of a planned goal, or nil.
local function currentEntry(vm)
	if not vm or vm.error or vm.complete or not vm.current then return nil end
	for _, entry in ipairs(vm.entries or {}) do
		if entry.index == vm.current then
			return entry.state == "current" and entry or nil
		end
	end
	return nil
end

-- The entry the craft button is for: the current entry, when it is a craft.
local function craftEntry(vm)
	if not vm or vm.profession == ENCHANTING then return nil end
	local entry = currentEntry(vm)
	return entry and entry.type == "craft" and entry or nil
end

local function spellName(id)
	return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or nil
end

-- The trainer's services, read when its window opens or updates (GetTrainerServiceInfo returns
-- name, serviceType, texture, reqLevel, serviceSubText, category; Forever Blizzard_TrainerUI.lua,
-- fdid 8124439). The list follows the window's own type filter.
local function readTrainer()
	local services = {}
	local n = GetNumTrainerServices and GetNumTrainerServices() or 0
	for i = 1, n do
		local name, serviceType, _, _, sub = GetTrainerServiceInfo(i)
		if name then services[#services + 1] = { index = i, name = name, type = serviceType, sub = sub } end
	end
	return services
end

-- The open trainer's service for a learn or rank entry, or nil. A learn entry is the recipe's
-- own name. A rank entry is its profession spell's name with the rank as subtext ("Tailoring",
-- "Journeyman"), or both in the name ("Journeyman Tailoring").
local function trainerService(entry)
	if not trainer or not (entry.type == "learn" or entry.type == "rank") then return nil end
	local name = spellName(entry.spell)
	if not name then return nil end
	local rank = entry.type == "rank" and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(entry.spell) or nil
	if entry.type == "rank" and not rank then return nil end
	for _, s in ipairs(trainer) do
		if entry.type == "learn" and s.name == name then return s end
		if entry.type == "rank" and ((s.name == name and s.sub == rank) or s.name == rank .. " " .. name) then
			return s
		end
	end
	return nil
end

-- The embedded recipe of an entry (keys may be numbers or numeric strings).
local function recipeOf(vm, entry)
	local rec = ns.Goals.Store.get(vm.goalId)
	local recipes = rec and rec.goal and rec.goal.recipes
	if type(recipes) ~= "table" then return nil end
	return recipes[entry.spell] or recipes[tostring(entry.spell)]
end

local function bagCount(item)
	local count = (C_Item and C_Item.GetItemCount) or GetItemCount
	return count and count(item) or 0
end

-- Crafts the bags allow for the current craft entry, at most the planned crafts, and at most the
-- skill points left to the entry's `to`: a craft gives at most one point, so a press never runs past
-- `to` even when the stop does not end the client's repeat (in game on 2026-12-07 a press of the
-- planned count kept crafting past `to`). A craft that gives no point leaves the step current, and
-- the next press crafts the rest. Once the skill is past `to`, the entry is current only for what
-- later steps use, and a press crafts all of it. `bags` is { [item] = count }; without it the live
-- bags are read. The bank does not count: the game crafts from the bags.
function LevelingCraft.count(vm, bags)
	local entry = craftEntry(vm)
	if not entry then return 0 end
	local recipe = recipeOf(vm, entry)
	if not recipe then return 0 end
	local allowed = math.huge
	for _, pair in ipairs(recipe.reagents or {}) do
		local item, qty = tonumber(pair[1]), tonumber(pair[2])
		if item and qty and qty > 0 then
			local have = bags and (bags[item] or bags[tostring(item)] or 0) or bagCount(item)
			allowed = math.min(allowed, math.floor(have / qty))
		end
	end
	local count = math.min(allowed, entry.crafts or 0)
	local left = (tonumber(entry.to) or 0) - (tonumber(vm.skill) or 0)
	if left > 0 then count = math.min(count, left) end
	return count
end

-- True while the profession window shows `profession` (a skill line id).
local function windowOpen(profession)
	local frame = _G.ProfessionsFrame
	if not (frame and frame:IsShown()) then return false end
	local api = C_TradeSkillUI
	if not (api and api.GetBaseProfessionInfo) then return false end
	local infos = { api.GetBaseProfessionInfo() or false,
	                api.GetChildProfessionInfo and api.GetChildProfessionInfo() or false }
	for i = 1, 2 do
		local info = infos[i]
		if info and (info.professionID == profession or info.parentProfessionID == profession) then
			return true
		end
	end
	return false
end

-- The spell that opens a profession's window: the spellbook slot after `spellOffset` that the
-- client says can show the crafting UI, else the first spell of the profession.
local function scanProfessionSpell(profession)
	if not (GetProfessions and GetProfessionInfo and C_SpellBook and C_SpellBook.GetSpellBookItemInfo) then
		return nil
	end
	local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
	if bank == nil then return nil end
	local indexes = { GetProfessions() }
	for i = 1, 6 do
		local index = indexes[i]
		if index then
			local _, _, _, _, numSpells, offset, skillLine = GetProfessionInfo(index)
			if skillLine == profession then
				local first
				for k = 1, numSpells or 0 do
					local info = C_SpellBook.GetSpellBookItemInfo(offset + k, bank)
					if info and info.spellID then
						first = first or info.spellID
						if C_TradeSkillUI and C_TradeSkillUI.CanTradeSkillShowCraftingUI
							and C_TradeSkillUI.CanTradeSkillShowCraftingUI(info.spellID) then
							return info.spellID
						end
					end
				end
				return first
			end
		end
	end
	return nil
end

-- The scan walks the spellbook; the answer only changes with the spellbook, so it is kept per
-- profession until SPELLS_CHANGED. A miss is kept too (as false): a character without the
-- profession would otherwise walk the spellbook on every update.
local function professionSpell(profession)
	local spell = spellCache[profession]
	if spell == nil then
		spell = scanProfessionSpell(profession) or false
		spellCache[profession] = spell
	end
	return spell or nil
end

-- True while a press of ours for this goal is crafting: the run is inside its time bound and the
-- game has casts queued or a tradeskill cast going. UnitCastingInfo returns name, displayName,
-- textureID, startTimeMs, endTimeMs, isTradeskill, ... (UnitDocumentation, fdid 4637296): another
-- cast, a mount or a hearthstone, is not a craft.
local function crafting(vm)
	if not run or run.goalId ~= vm.goalId or GetTime() > run.expires then return false end
	local remaining = C_TradeSkillUI and C_TradeSkillUI.GetRemainingRecasts and C_TradeSkillUI.GetRemainingRecasts()
	if remaining and remaining > 0 then return true end
	if UnitCastingInfo == nil then return false end
	local name, _, _, _, _, isTradeskill = UnitCastingInfo("player")
	return name ~= nil and isTradeskill == true
end

local function canStartCraft()
	return not craftRefused and C_TradeSkillUI ~= nil and C_TradeSkillUI.CraftRecipe ~= nil
end

-- What the button is and does for a view model; nil when there is no button.
--   "disabled"  a press of ours is still crafting (why = "crafting": a second press would issue the
--               craft again; Esc stops it), no materials for one craft (why = "materials"), or the
--               window is closed and the profession spell is unknown (why = "spell")
--   "craft"     the window shows the profession and the bags hold one craft: a press crafts
--   "open"      anything else: a press opens the window (or, when the client does not let an
--               addon start a craft, it is all the button does)
--   "learn"     a learn or rank entry, and the open trainer lists it as available: a press buys it
--               (the same entry it lists as not available yet is "disabled", why = "trainer")
function LevelingCraft.info(vm)
	local current = currentEntry(vm)
	if current and (current.type == "learn" or current.type == "rank") then
		local service = not learnRefused and trainerService(current)
		if not service or service.type == "used" then return nil end
		local info = { entry = current, spell = current.spell, service = service.index }
		if service.type == "available" then
			info.state = "learn"
		else
			info.state, info.why = "disabled", "trainer"
		end
		return info
	end
	local entry = craftEntry(vm)
	if not entry then return nil end
	local info = { entry = entry, spell = entry.spell, count = LevelingCraft.count(vm) }
	if crafting(vm) then
		info.state, info.why = "disabled", "crafting"
	elseif info.count < 1 then
		info.state, info.why = "disabled", "materials"
	elseif canStartCraft() and windowOpen(vm.profession) then
		info.state = "craft"
	else
		info.openSpell = professionSpell(vm.profession)
		if info.openSpell then
			info.state = "open"
		else
			info.state, info.why = "disabled", "spell"
		end
	end
	return info
end

function LevelingCraft.state(vm)
	local info = LevelingCraft.info(vm)
	return info and info.state
end

-- The tooltip lines of a button, from LevelingCraft.info.
function LevelingCraft.tooltip(info)
	if not info then return {} end
	local name = spellName(info.spell) or ("spell " .. tostring(info.spell))
	if info.state == "learn" then
		return { "Learn " .. name, "From the trainer whose window is open." }
	elseif info.why == "trainer" then
		return { "The trainer cannot teach " .. name .. " yet.", "Check the trainer window for what it needs." }
	elseif info.state == "craft" then
		return { "Craft " .. info.count .. " x " .. name,
			"At most one per skill point left. If some give no point, press again." }
	elseif info.state == "open" then
		if canStartCraft() then
			return { "Open the profession window", "Press again there to craft " .. name .. "." }
		end
		return { "Open the profession window", "The game does not let an addon start a craft here." }
	elseif info.why == "spell" then
		return { "Cannot find the profession spell to open its window." }
	elseif info.why == "crafting" then
		return { "Crafting " .. name .. ".", "Press Esc to stop." }
	end
	return { "Not enough materials in the bags for one craft of " .. name .. "." }
end

-- ---------------------------------------------------------------------------
-- A press, and the run it starts
-- ---------------------------------------------------------------------------

-- Start the craft for the current entry: the recipe, as many times as the bags allow up to the
-- planned count. Only in state "craft". Returns true when the game took the call.
function LevelingCraft.press(vm)
	local info = LevelingCraft.info(vm)
	if info and info.state == "learn" then
		local ok, err = pcall(BuyTrainerService, info.service)
		if not ok then LevelingCraft.refuseLearn(err) end
		return ok
	end
	if not info or info.state ~= "craft" then return false end
	local ok, err = pcall(C_TradeSkillUI.CraftRecipe, info.spell, info.count)
	if not ok then
		LevelingCraft.refuse(err)
		return false
	end
	run = { goalId = vm.goalId, index = info.entry.index,
	        expires = GetTime() + info.count * LevelingCraft.SECONDS_PER_CRAFT + LevelingCraft.RUN_SLACK }
	return true
end

-- The game did not let the addon start a craft (the call raised, or the client reported a blocked
-- action): the button only opens the window from now on, and the run ends. Says so once.
function LevelingCraft.refuse(reason)
	run = nil
	if craftRefused then return end
	craftRefused = true
	print("|cff66ccff[TiW]|r The game did not let the addon start the craft (" .. tostring(reason)
		.. "). The Craft button now only opens the profession window.")
end

-- The game did not let the addon buy a trainer service: no Learn button from now on. Says so once.
function LevelingCraft.refuseLearn(reason)
	if learnRefused then return end
	learnRefused = true
	print("|cff66ccff[TiW]|r The game did not let the addon learn from the trainer (" .. tostring(reason)
		.. "). Learn it in the trainer window.")
end

-- True while a press of ours may still be crafting (the run's record; the client's own queue is
-- read by `crafting`).
function LevelingCraft.running()
	return run ~= nil
end

-- The end rule. It reads the plan: the run's entry is done (or the plan moved on, or the goal is
-- complete) -> the run's record ends, once, and the button is free again. It does not stop the
-- client's repeat: SpellStopCasting is protected (ADDON_ACTION_FORBIDDEN in game, 2026-12-07), so
-- a press asks for no more crafts than the skill points left (see LevelingCraft.count). A view the
-- plan could not make leaves the run alone.
function LevelingCraft.onSkillOrBags(vm)
	if run and GetTime() > run.expires then run = nil end
	if not run or not vm or vm.error or vm.goalId ~= run.goalId then return false end
	local finished = vm.complete or vm.current ~= run.index
	if not finished then
		for _, entry in ipairs(vm.entries or {}) do
			if entry.index == run.index then finished = entry.state == "done"; break end
		end
	end
	if not finished then return false end
	run = nil
	return true
end

-- Called after every engine pass that rendered (Panel.render).
function LevelingCraft.onPass()
	if run then LevelingCraft.onSkillOrBags(ns.Goals.Engine.levelingView(run.goalId)) end
end

-- ---------------------------------------------------------------------------
-- Known recipes (spec section 6 fallback): the profession window's list, in the character's record
-- ---------------------------------------------------------------------------

-- The `learn` spells of the installed, active leveling routes of one profession.
local function wantedSpells(profession)
	local wanted, list = {}, {}
	for _, rec in ipairs(ns.Goals.Store.list()) do
		local goal = rec.goal
		if rec.state.active and goal.kind == "leveling" and goal.profession == profession then
			for _, entry in ipairs(goal.route or {}) do
				local spell = entry.type == "learn" and tonumber(entry.spell)
				if spell and not wanted[spell] then
					wanted[spell] = true
					list[#list + 1] = spell
				end
			end
		end
	end
	return list
end

-- Record which of the routes' `learn` recipes the open profession window lists as learned
-- (TradeSkillRecipeInfo.learned, fdid 4637269). Only those spells are asked: nothing is read for a
-- profession with no active leveling goal. Returns true when the record gained one (the plan is
-- then marked dirty by LevelingReader.recordKnown).
function LevelingCraft.recordKnown()
	local api = C_TradeSkillUI
	if not (api and api.GetBaseProfessionInfo and api.GetRecipeInfo) then return false end
	local base = api.GetBaseProfessionInfo()
	local line = base and base.professionID
	if not line or line == 0 then return false end
	local wanted = wantedSpells(line)
	if #wanted == 0 then return false end
	local learned = {}
	for _, spell in ipairs(wanted) do
		local info = api.GetRecipeInfo(spell)
		if info and info.learned then learned[#learned + 1] = spell end
	end
	return ns.Goals.LevelingReader.recordKnown(line, learned)
end

-- ---------------------------------------------------------------------------
-- The button
-- ---------------------------------------------------------------------------

local surfaces = {}   -- name -> { clip = frame, targets = { {row, goalId}, ... }, buttons = { [i] = button }, top = highest i }
local tickFrame

-- The width a row gives up to its button while the entry has one.
function LevelingCraft.reserveWidth(goalId)
	local vm = ns.Goals.Engine.levelingView(goalId)
	return LevelingCraft.state(vm) and (LevelingCraft.BUTTON_W + 4) or 0
end

local function onPreClick(self)
	self.pressInfo = nil
	-- The secure attributes cannot change in combat; the button is hidden there anyway.
	if InCombatLockdown() then return end
	local info = LevelingCraft.info(ns.Goals.Engine.levelingView(self.goalId))
	self.pressInfo = info
	if info and info.state == "open" and info.openSpell then
		self:SetAttribute("type", "spell")
		self:SetAttribute("spell", info.openSpell)
	else
		self:SetAttribute("type", nil)
		self:SetAttribute("spell", nil)
	end
end

local function onPostClick(self)
	local info = self.pressInfo
	self.pressInfo = nil
	-- The secure action exists for one click only.
	if not InCombatLockdown() then
		self:SetAttribute("type", nil)
		self:SetAttribute("spell", nil)
	end
	if info and (info.state == "craft" or info.state == "learn") then
		LevelingCraft.press(ns.Goals.Engine.levelingView(self.goalId))
	end
end

local function onEnter(self)
	local lines = LevelingCraft.tooltip(LevelingCraft.info(ns.Goals.Engine.levelingView(self.goalId)))
	if #lines == 0 then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(lines[1], 1, 1, 1)
	for i = 2, #lines do GameTooltip:AddLine(lines[i], 0.8, 0.8, 0.8, true) end
	GameTooltip:Show()
end

-- Built out of combat only. Not a child of any row: see the header.
local function createButton()
	local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	b:SetSize(LevelingCraft.BUTTON_W, BUTTON_H)
	b:RegisterForClicks("LeftButtonUp")
	-- SecureActionButton_OnClick (SecureTemplates.lua, fdid 7430850) acts on key down when this is
	-- unset and the ActionButtonUseKeyDown CVar is on (the default): an up click would do nothing.
	b:SetAttribute("useOnKeyDown", false)
	local rim = b:CreateTexture(nil, "BACKGROUND")
	rim:SetAllPoints()
	rim:SetColorTexture(0.5, 0.5, 0.55, 0.9)
	local fill = b:CreateTexture(nil, "BORDER")
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", -1, 1)
	fill:SetColorTexture(0.16, 0.16, 0.2, 0.95)
	local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("CENTER")
	b.label = label
	b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
	local hl = b:GetHighlightTexture()
	if hl then hl:SetVertexColor(1, 1, 1, 0.18) end
	b:SetScript("PreClick", onPreClick)
	b:SetScript("PostClick", onPostClick)
	b:SetScript("OnEnter", onEnter)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:Hide()
	return b
end

-- Screen-space rectangle of a frame in UIParent units; nil before it has a place.
local function rect(frame)
	local l, r, t, bt = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
	if not (l and r and t and bt) then return nil end
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * k, r * k, t * k, bt * k
end

-- Show, place and label one button for one target; hide it when the target has no button now.
local function place(surface, i, target)
	local button = surface.buttons[i]
	local info = target and target.row:IsVisible() and LevelingCraft.info(ns.Goals.Engine.levelingView(target.goalId))
	local x, y
	if info then
		local _, right, top = rect(target.row)
		if right then
			x, y = right - 2, top - 1
			if surface.clip then
				local _, _, clipTop, clipBottom = rect(surface.clip)
				if not clipTop or y > clipTop + 0.5 or y - BUTTON_H < clipBottom - 0.5 then x = nil end
			end
		end
	end
	if not x then
		if button and button:IsShown() then button:Hide() end
		return
	end
	if not button then
		button = createButton()
		surface.buttons[i] = button
		surface.top = math.max(surface.top or 0, i)
	end
	button.goalId = target.goalId
	local learnEntry = info.entry.type ~= "craft"
	button.label:SetText(info.state == "open" and "Open" or (learnEntry and "Learn") or "Craft")
	if info.state == "disabled" then
		button:Disable()
		button.label:SetTextColor(0.5, 0.5, 0.5)
	else
		button:Enable()
		button.label:SetTextColor(1, 0.82, 0)
	end
	if button.px ~= x or button.py ~= y then
		button:ClearAllPoints()
		button:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x, y)
		button.px, button.py = x, y
	end
	local level = target.row:GetFrameLevel() + 20
	if button.level ~= level then
		button:SetFrameStrata(target.row:GetFrameStrata())
		button:SetFrameLevel(level)
		button.level = level
	end
	if not button:IsShown() then button:Show() end
end

-- One tick: bring every button to its target. Out of combat only.
function LevelingCraft.update()
	if InCombatLockdown() then return end
	for _, surface in pairs(surfaces) do
		for i = 1, math.max(#surface.targets, surface.top or 0) do
			place(surface, i, surface.targets[i])
		end
	end
end

local function ensureTicker()
	if tickFrame then return end
	tickFrame = CreateFrame("Frame")
	local elapsed = 0
	tickFrame:SetScript("OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed < TICK then return end
		elapsed = 0
		LevelingCraft.update()
	end)
end

-- The display says where the current entry's row is. `clip` is the scroll frame that cuts the row
-- off (nil: nothing cuts it), `targets` is { { row = frame, goalId = id }, ... }. Called after every
-- layout, in combat too: it only stores the answer.
function LevelingCraft.setTargets(name, clip, targets)
	local surface = surfaces[name]
	if not surface then
		surface = { buttons = {} }
		surfaces[name] = surface
	end
	surface.clip, surface.targets = clip, targets or {}
	if #surface.targets > 0 then ensureTicker() end
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

local recordPending = false
local function scheduleRecord()
	if recordPending then return end
	recordPending = true
	C_Timer.After(LevelingCraft.RECORD_DELAY, function()
		recordPending = false
		-- An API error here must not pop a Lua error at the player; it goes to the /tiw log.
		local ok, err = pcall(LevelingCraft.recordKnown)
		if not ok and ns.dbg then ns.dbg("leveling_craft recordKnown failed: " .. tostring(err)) end
	end)
end

-- A recipe just learned (NEW_RECIPE_LEARNED: recipeID, ...; TradeSkillUIDocumentation, fdid 4637267)
-- goes into the record of each active leveling route that has a `learn` entry for it, so the step
-- completes with the profession window closed (a recipe bought at a trainer). Returns true when the
-- record gained it.
function LevelingCraft.recordLearned(spell)
	spell = tonumber(spell)
	if not spell then return false end
	local gained = false
	for _, rec in ipairs(ns.Goals.Store.list()) do
		local goal = rec.goal
		if rec.state.active and goal.kind == "leveling" then
			for _, entry in ipairs(goal.route or {}) do
				if entry.type == "learn" and tonumber(entry.spell) == spell then
					gained = ns.Goals.LevelingReader.recordKnown(goal.profession, { spell }) or gained
					break
				end
			end
		end
	end
	return gained
end

local EVENTS = {
	"TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED",
	"SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED",
	"TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED",
}

local function onEvent(_, event, arg1, arg2)
	if event == "NEW_RECIPE_LEARNED" then
		local ok, err = pcall(LevelingCraft.recordLearned, arg1)
		if not ok and ns.dbg then ns.dbg("leveling_craft recordLearned failed: " .. tostring(err)) end
		scheduleRecord()
	elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" or event == "TRAINER_CLOSED" then
		if event == "TRAINER_CLOSED" then
			trainer = nil
		else
			local ok, services = pcall(readTrainer)
			trainer = ok and services or nil
		end
		-- The rows keep room for the button only while it exists: lay them out again.
		if ns.Goals.Engine and ns.Goals.Engine.rerender then ns.Goals.Engine.rerender() end
	elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
		scheduleRecord()
	elseif event == "TRADE_SKILL_CLOSE" then
		run = nil
	elseif event == "SPELLS_CHANGED" then
		spellCache = {}
	elseif event == "PLAYER_REGEN_DISABLED" then
		run = nil
		-- Hide the protected buttons before the lockdown; if it has begun, leave them as they are.
		if not InCombatLockdown() then
			for _, surface in pairs(surfaces) do
				for _, button in pairs(surface.buttons) do
					if button:IsShown() then button:Hide() end
				end
			end
		end
	elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
		if arg1 == addonName and type(arg2) == "string" and arg2:find("CraftRecipe", 1, true) then
			LevelingCraft.refuse(arg2)
		elseif arg1 == addonName and type(arg2) == "string" and arg2:find("BuyTrainerService", 1, true) then
			LevelingCraft.refuseLearn(arg2)
		end
	end
end

local listener = CreateFrame("Frame")
for _, event in ipairs(EVENTS) do pcall(listener.RegisterEvent, listener, event) end
listener:SetScript("OnEvent", onEvent)

return ns
