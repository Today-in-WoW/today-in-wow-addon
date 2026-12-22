local _, ns = ...

-- ===========================================================================
-- goals/presenter.lua  ·  view-model assembly for the two display surfaces
--                         (contest-roadmap §6 display layer)
--
-- Pure shaping over already-evaluated data — NO frames here (the frame layer
-- consumes these tables) and NO new evaluation of the live character (that is
-- the Engine's job; its flat view-model is threaded in). The only evaluation
-- the presenter triggers is offline-alt reads via ns.Goals.Offline, which the
-- Engine never does.
--
--   Presenter.pinned(flatVM) → the always-on panel: current character's
--     pinned+active goals, grouped with aggregate progress + a next-alt hint.
--   Presenter.matrix(flatVM) → the goals×characters grid opened from the menu.
--
-- flatVM is the Engine's render payload: an array of { id, index, label,
--   result } rows for the CURRENT character's active goals (result follows the
--   §5 conventions: { done, progress?, max?, stale? }). Threading it keeps the
--   current-character column consistent with the live panel and avoids a second
--   evaluator that could diverge from the Engine.
--
-- Characters the user hid (Store.setCharHidden) are absent from every
-- multi-character surface here: matrix columns, goalChars rows and the nextAlt
-- hint. Store.chars() already filters them; the assignment-derived column sets
-- check Store.isCharHidden directly.
--
-- Sources: ns.Goals.Store (installed goals, state, assignment, Store.chars),
--   ns.Goals.Offline (alt columns / the hint), ns.Goals.Substrate.charKey()
--   (who "current" is). Per-step `require` filtering for the CURRENT character
--   is NOT applied in v1 (the Engine evaluates every step) — offline columns DO
--   honor it via Offline. Rare in practice; documented, not a silent gap.
-- ===========================================================================

ns.Goals = ns.Goals or {}
local Presenter = {}
ns.Goals.Presenter = Presenter

-- Cell / goal aggregate states (matrix cells and pinned goal headers):
--   done       all eligible steps complete (or goal-level `done` is true)
--   partial    some but not all complete  (carries done/total)
--   todo       eligible & assigned, nothing complete
--   ineligible assigned but fails goal-level require (e.g. level)
--   nodata     assigned & eligibility-unknown: alt has no substrate yet
--   stale      assigned & eligible, but the answer is unreadable (§5 stale)
--   unassigned not assigned to this character (§6a)
--   inactive   every step showif-hidden for this character (§3a): the goal's
--              rotation isn't up — a blank cell, not a todo
-- (matrix only emits `unassigned`/`inactive`; the pinned panel only lists
-- assigned goals and HIDES a goal whose steps are all hidden.)

-- "all" assignment, or a { [charKey] = true } set that names this character.
local function isAssigned(chars, key)
	if chars == "all" then return true end
	if type(chars) == "table" then return chars[key] == true end
	return false
end

-- Current "Name-Realm" (same key scheme the Substrate stamps).
local function currentKey()
	return ns.Goals.Substrate.charKey()
end

-- Display metadata for a character column/row: name, realm, class token, level.
-- The current character reads live; alts read their substrate meta.
local function charMeta(key, isCurrent)
	local name = key:match("^[^-]+") or key
	local realm = key:match("%-(.+)$")
	local class, level
	if isCurrent then
		class = select(2, UnitClass("player"))
		level = UnitLevel("player")
	else
		local s = ns.Goals.Substrate.get(key)
		if s and s.meta then class, level = s.meta.class, s.meta.level end
	end
	return name, realm, class, level
end

-- Goal-level `done` evaluated LIVE (charKey = nil) — account-wide truth that
-- overrides any per-step state (e.g. the mount is already collected). The result
-- table, or nil when the goal declares no `done` or the evaluator is unknown.
local function goalLevelResult(goal)
	if not goal.done then return nil end
	local def = ns.Goals.Registry.get(goal.done.evaluator)
	if not def then return nil end
	return def.evaluate(goal.done.params, nil)
end

-- Is it done? false when the goal declares no `done`, the evaluator is unknown,
-- or it reads stale.
local function goalLevelDone(goal)
	local r = goalLevelResult(goal)
	return r ~= nil and r.done == true, r
end

-- Does step `index` of `goal` weigh on the goal's aggregate? Not when its
-- evaluator says it never counts (a waypoint is a place to go, not a task).
local function stepCounts(goal, index)
	local step = goal and goal.steps[index]
	return not step or ns.Goals.Registry.countsTowardGoal(step.evaluator)
end

-- Is an offline character's goal fully done? All ELIGIBLE, visible, non-ignored,
-- counting steps complete (and at least one such step). The §3 reset/stale
-- handling already happened in Offline. `ignored` is the goal's account-wide
-- ignored set.
local function offlineComplete(goal, g, ignored)
	local any = false
	for _, row in ipairs(g.steps) do
		if not row.ineligible and row.visible ~= false and not (ignored and ignored[row.index])
			and stepCounts(goal, row.index) then
			any = true
			local r = row.result
			if not (r and r.done) then return false end
		end
	end
	return any
end

-- Collapse an ordered list of step results into a goal-level aggregate.
-- Returns { state, done, total, progress?, max? }. `eligible` gates ineligible;
-- `goalDone` (goal-level `done` evaluated true) forces "done". progress/max are
-- surfaced only for single-step goals (currency-style n/m in one cell).
local function aggregate(results, eligible, goalDone)
	local total = #results
	local done, anyStale = 0, false
	for i = 1, total do
		local r = results[i]
		if r then
			if r.done then done = done + 1 end
			if r.stale then anyStale = true end
		end
	end

	local agg = { done = done, total = total }
	if total == 1 and results[1] then
		agg.progress = results[1].progress
		agg.max = results[1].max
	end

	if goalDone then
		agg.state, agg.done = "done", total
	elseif not eligible then
		agg.state = "ineligible"
	elseif total > 0 and done == total then
		agg.state = "done"
	elseif done > 0 then
		agg.state = "partial"
	elseif anyStale then
		agg.state = "stale"
	else
		agg.state = "todo"
	end
	return agg
end

-- A leveling goal has no counting step, so nothing to count in its cell: the
-- goal-level `done` result is the number worth showing: progress / max (143 / 300),
-- `partial` once it has started and `stale` when the skill cannot be read. A goal
-- without `kind` keeps the cell its steps give it, whatever its `done` reports.
local function withDoneProgress(goal, agg, r)
	if goal.kind ~= "leveling" then return agg end
	if agg.total ~= 0 or not r or agg.state == "done" or agg.state == "ineligible" then return agg end
	if r.progress ~= nil and r.max ~= nil then
		agg.progress, agg.max = r.progress, r.max
		if r.progress > 0 then agg.state = "partial" end
	elseif r.stale then
		agg.state = "stale"
	end
	return agg
end

-- flatVM rows grouped by goal id, each list sorted into step (index) order.
local function groupByGoal(flatVM)
	local byId = {}
	for _, r in ipairs(flatVM) do
		local list = byId[r.id]
		if not list then list = {}; byId[r.id] = list end
		list[#list + 1] = r
	end
	for _, list in pairs(byId) do
		table.sort(list, function(a, b) return a.index < b.index end)
	end
	return byId
end

-- Step results for a goal aggregate, EXCLUDING account-wide ignored steps,
-- §3a showif-hidden ones (visible == false; a hidden step doesn't exist right
-- now, so it never weighs on the aggregate), steps whose evaluator never counts
-- toward a goal and, for offline rows, `require`-ineligible ones. Works for
-- both the threaded flatVM rows (current char) and Offline.goalFor rows — both
-- carry `.index`.
local function effectiveResults(goalId, rows)
	local ignored = ns.Goals.Store.ignoredSet(goalId)
	local rec = ns.Goals.Store.get(goalId)
	local goal = rec and rec.goal
	local out = {}
	for _, r in ipairs(rows or {}) do
		if not r.ineligible and r.visible ~= false and not ignored[r.index]
			and stepCounts(goal, r.index) then
			out[#out + 1] = r.result
		end
	end
	return out
end

-- §3a: rows exist but every one is showif-hidden — the goal's rotation isn't
-- up for this character. Drives the pinned-panel goal hide and the matrix
-- `inactive` cell. No rows / no hidden rows → false.
local function allHidden(rows)
	if not rows or #rows == 0 then return false end
	for _, r in ipairs(rows) do
		if r.visible ~= false then return false end
	end
	return true
end

-- Does the live (current) character know the profession `id` (skillLineID)?
-- skillLine is the 7th return of GetProfessionInfo.
local function currentHasProfession(id)
	if not GetProfessions or not GetProfessionInfo then return false end
	local function chk(idx) return idx ~= nil and select(7, GetProfessionInfo(idx)) == id end
	local p1, p2, arch, fish, cook = GetProfessions()
	return chk(p1) or chk(p2) or chk(arch) or chk(fish) or chk(cook)
end

-- Current character's goal-level eligibility: live UnitLevel + professions vs
-- `require` (v1: level + profession).
local function currentEligible(goal)
	local req = goal.require
	if not req then return true end
	if req.level and (UnitLevel("player") or 0) < req.level then return false end
	if req.profession and not currentHasProfession(req.profession) then return false end
	return true
end

-- An offline character's aggregate for one goal (`g` = Offline.goalFor's row).
-- A leveling goal's `done` is that character's own answer (goalFor evaluates it
-- with charKey), so a profession skill does not inherit the live character's.
-- Any other goal takes the live goal-level `done` (`goalDone`) on every column.
local function offlineAggregate(goal, g, goalDone)
	if goal.kind ~= "leveling" then
		return aggregate(effectiveResults(goal.id, g.steps), g.eligible, goalDone)
	end
	local r = g.done
	return withDoneProgress(goal,
		aggregate(effectiveResults(goal.id, g.steps), g.eligible, r ~= nil and r.done == true), r)
end

-- Shared per-goal view-model entry for the display surfaces. `rows` = the current
-- character's flatVM rows for this goal; `goalDone` = goal-level `done` (live).
-- Goal-level done completes the goal "regardless of per-character step state"
-- (§2): when true, steps render struck (result forced done) so a done goal isn't
-- an active checklist under a 1/1 header. nextAlt is added by the caller.
local routeTarget   -- a leveling goal's current route spot; defined with the leveling display below

local function goalEntry(goal, rows, goalDone, doneResult)
	local agg = aggregate(effectiveResults(goal.id, rows), currentEligible(goal), goalDone)
	-- A leveling goal has no steps: its count is the skill (143 / 300), as in the matrix.
	if goal.kind == "leveling" then
		agg = withDoneProgress(goal, agg, doneResult or goalLevelResult(goal))
	end
	local ignored = ns.Goals.Store.ignoredSet(goal.id)
	local steps = {}
	for i = 1, #(rows or {}) do
		-- §3a showif-hidden steps don't exist right now: no row on any surface
		-- (unlike ignored steps, which the detail window keeps for their checkbox).
		if rows[i].visible ~= false then
			local idx = rows[i].index
			local def = goal.steps[idx] or {}
			steps[#steps + 1] = { index = idx, ignored = ignored[idx] == true,
			             label = rows[i].label,
			             result = goalDone and { done = true } or rows[i].result,
			             icon = def.icon, tooltip = def.tooltip,
			             note = def.note, resets = def.resets, at = def.at }
		end
	end
	return {
		id = goal.id, name = goal.name, scope = goal.scope,
		icon = goal.icon, tooltip = goal.tooltip,
		category = goal.category, desc = goal.desc, at = goal.at,
		state = agg.state, done = agg.done, total = agg.total,
		progress = agg.progress, max = agg.max,
		steps = steps,
		allHidden = allHidden(rows),   -- §3a: every step showif-hidden right now
		routeAt = goal.kind == "leveling" and routeTarget(goal) or nil,
	}
end

-- ---------------------------------------------------------------------------
-- Leveling goals (profession leveling D8). A leveling goal has no steps, so the
-- two surfaces draw from Engine.levelingView instead of the flat rows:
--   Presenter.levelingPinned(vm) → { header, current? }       the pinned section
--   Presenter.levelingDetail(vm) → { header, materials, entries }   the /tiw window
-- Both return nil for no view, and { header, error } for a goal that cannot be
-- planned. Every number is the vm's own: a failed craft lowers `have` and raises
-- `missing` in the plan, and nothing here recomputes it.
--
-- Names come from the client, never from the goal: spell names and rank subtext
-- (C_Spell.GetSpellName, GetSpellSubtext; SpellDocumentation, fdid 4637244) and item
-- names (C_Item.GetItemNameByID; ItemDocumentation, fdid 4637136). Data the client
-- has not cached reads nil; it shows as "spell 123" / "item 456", is requested once
-- (RequestLoadSpellData, RequestLoadItemDataByID), and the UI redraws when
-- SPELL_DATA_LOAD_RESULT / GET_ITEM_INFO_RECEIVED fires. Every rank spell is named
-- "Tailoring", so a rank entry takes its rank name from the spell's subtext.
-- ---------------------------------------------------------------------------

local requestedSpells, requestedItems = {}, {}   -- asked once each: a name that never comes must not loop

local function requestSpell(id)
	if requestedSpells[id] then return end
	requestedSpells[id] = true
	local S = C_Spell
	if S and S.RequestLoadSpellData then S.RequestLoadSpellData(id) end
end

-- Did a leveling display ask the client to load this spell? The UI redraws on the load
-- events of those spells only.
function Presenter.spellRequested(id)
	return requestedSpells[id] == true
end

local function spellName(id)
	local S = C_Spell
	local name = S and S.GetSpellName and S.GetSpellName(id)
	if type(name) == "string" and name ~= "" then return name end
	requestSpell(id)
	return nil
end

-- The rank name of a profession spell ("Journeyman"); nil while it is not cached.
local function spellRank(id)
	local S = C_Spell
	local sub = S and S.GetSpellSubtext and S.GetSpellSubtext(id)
	if type(sub) == "string" and sub ~= "" then return sub end
	requestSpell(id)
	return nil
end

local function itemName(id)
	local CI = C_Item
	local name
	if CI and CI.GetItemNameByID then name = CI.GetItemNameByID(id)
	elseif CI and CI.GetItemInfo then name = CI.GetItemInfo(id) end
	if type(name) == "string" and name ~= "" then return name end
	if not requestedItems[id] then
		requestedItems[id] = true
		if CI and CI.RequestLoadItemDataByID then CI.RequestLoadItemDataByID(id) end
	end
	return nil
end

local function itemLabel(id) return itemName(id) or ("item " .. tostring(id)) end

local function levelingHeader(vm)
	local rec = ns.Goals.Store.get(vm.goalId)
	return { name = rec and rec.goal.name or vm.goalId, skill = vm.skill, target = vm.target }
end

-- The label of the entry's closest location (a trainer per city). The adapter picks by the
-- player's position; without the map API (no adapter) the first location stands for it.
-- nil when the entry has no `at`, or the chosen location has no label.
local function locationLabel(e)
	if type(e.at) ~= "table" then return nil end
	local Adapter = ns.Goals.DirectionsAdapter
	local location
	if Adapter and Adapter.nearest then
		location = Adapter.nearest(e.at)
	else
		local Directions = ns.Goals.Directions
		location = Directions and Directions.locations(e.at)[1]
	end
	local label = location and location.label
	return (type(label) == "string" and label ~= "") and label or nil
end

-- The entry's line, generated from the client's names, and the author's label beside it
-- (a trainer: "Learn Journeyman Tailoring  Sellandus (Stormwind)"):
--   rank  → "Learn Journeyman Tailoring"   craft → "Linen Belt to 40"   learn → "Learn Silk Hood"
-- Returns text, label. When the generated name is not available (no rank name, an
-- uncached spell) a non-empty label becomes the text, and there is no second label.
local function entryText(e)
	local label = locationLabel(e) or ((type(e.label) == "string" and e.label ~= "") and e.label or nil)
	local name = spellName(e.spell)
	if e.type == "rank" then
		local rank = spellRank(e.spell)
		if label and not (name and rank) then return label, nil end
		return "Learn " .. (rank and (rank .. " ") or "") .. (name or ("spell " .. tostring(e.spell))), label
	end
	if label and not name then return label, nil end
	name = name or ("spell " .. tostring(e.spell))
	if e.type == "learn" then return "Learn " .. name, label end
	return name .. (e.to and (" to " .. tostring(e.to)) or ""), label
end

-- The craft count is an estimate, so it always says "about".
local function craftsText(e)
	local n = e.type == "craft" and e.crafts
	if type(n) ~= "number" or n <= 0 then return nil end
	return "about " .. n .. (n == 1 and " more craft" or " more crafts")
end

-- A craft entry stays current past its own `to` while later entries need its output
-- (Bolt of Woolen Cloth to 80, at 80, still making bolts for Woolen Cape). Say so, or
-- the step reads as stuck.
local function feedsText(e, skill)
	if e.type ~= "craft" or not (e.feeds and #e.feeds > 0) then return nil end
	if type(skill) ~= "number" or type(e.to) ~= "number" or skill < e.to then return nil end
	if type(e.crafts) ~= "number" or e.crafts <= 0 then return nil end
	local names = {}
	for _, spell in ipairs(e.feeds) do names[#names + 1] = spellName(spell) or ("spell " .. tostring(spell)) end
	return "skill reached: the rest is for " .. table.concat(names, ", ")
end

local function missingText(prefix, missing)
	if not missing or #missing == 0 then return nil end
	local parts = {}
	for _, m in ipairs(missing) do parts[#parts + 1] = m.count .. " " .. itemLabel(m.item) end
	return prefix .. table.concat(parts, ", ")
end

local function levelText(e)
	return e.needsLevel and ("needs level " .. e.needsLevel) or nil
end

-- The spot of a leveling goal's current route entry, for Directions:
-- { index = <route index>, at, label } with label the entry's label (the trainer or
-- vendor) or else its text. nil with no plan, a complete goal, or a current entry
-- without `at`.
routeTarget = function(goal)
	local Engine = ns.Goals.Engine
	local vm = Engine and Engine.levelingView and Engine.levelingView(goal.id)
	if not (vm and vm.current) or vm.complete then return nil end
	for _, e in ipairs(vm.entries) do
		if e.index == vm.current then
			if not e.at then return nil end
			local text, label = entryText(e)
			return { index = e.index, at = e.at, label = label or text }
		end
	end
	return nil
end

-- The pinned section: the header and the entry that is current now, nothing else.
function Presenter.levelingPinned(vm)
	if not vm then return nil end
	local out = { header = levelingHeader(vm) }
	if vm.error then out.error = vm.error; return out end
	if vm.complete then return out end
	for _, e in ipairs(vm.entries) do
		if e.index == vm.current then
			local text, label = entryText(e)
			out.current = { text = text, label = label, crafts = craftsText(e), feedsText = feedsText(e, vm.skill),
			                missingText = missingText("missing: ", e.missing),
			                needsLevel = e.needsLevel, levelText = levelText(e) }
			break
		end
	end
	return out
end

local MARK = { done = "x", current = ">" }

-- The /tiw window: the materials list, then every visible entry marked done, current or waiting.
function Presenter.levelingDetail(vm)
	if not vm then return nil end
	local out = { header = levelingHeader(vm), materials = {}, entries = {} }
	if vm.error then out.error = vm.error; return out end
	for _, m in ipairs(vm.materials) do
		out.materials[#out.materials + 1] = { name = itemLabel(m.item), item = m.item, have = m.have,
			need = m.need, vendor = m.vendor == true, covered = m.have >= m.need }
	end
	for _, e in ipairs(vm.entries) do
		local text, label = entryText(e)
		out.entries[#out.entries + 1] = { index = e.index, mark = MARK[e.state] or " ",
			text = text, label = label, note = e.note,
			crafts = e.state == "current" and craftsText(e) or nil,
			feedsText = e.state == "current" and feedsText(e, vm.skill) or nil,
			missingText = missingText("missing in bags: ", e.missing),
			needsLevel = e.needsLevel, levelText = levelText(e) }
	end
	return out
end

-- The last view the engine gave, per goal. The engine has no view for about a
-- debounce after every activation change; the panel keeps what it drew until the
-- next plan arrives. An inactive goal has no plan to keep. The kept view belongs to the
-- goal table it was planned from: an update or a reinstall installs a new table, so an
-- edited route never shows its old view.
local lastLevelingView = {}   -- goal id -> { goal = goal table, vm = view }

local function levelingViewFor(rec)
	local id = rec.goal.id
	local Engine = ns.Goals.Engine
	local vm = Engine and Engine.levelingView and Engine.levelingView(id)
	if vm then lastLevelingView[id] = { goal = rec.goal, vm = vm }; return vm end
	local kept = lastLevelingView[id]
	return rec.state.active and kept and kept.goal == rec.goal and kept.vm or nil
end

-- Hang the surface's leveling content on a goal entry (nothing for a goal without kind).
-- surface: "pinned" or "detail".
local function withLeveling(entry, rec, surface)
	local goal = rec.goal
	if goal.kind ~= "leveling" then return entry end
	local vm = levelingViewFor(rec)
	if not vm then
		-- An inactive goal is never planned: it says how to get a route, not that one is coming.
		entry.leveling = { header = { name = goal.name, target = goal.target }, notPlanned = true,
		                   inactive = not rec.state.active }
	elseif surface == "pinned" then
		entry.leveling = Presenter.levelingPinned(vm)
	else
		entry.leveling = Presenter.levelingDetail(vm)
	end
	return entry
end

-- "3 steps", or "1 route entry": the size of a goal for the import preview. A leveling
-- goal has no steps; it counts route entries.
function Presenter.sizeText(goal)
	local count, one, many = #goal.steps, "step", "steps"
	if goal.kind == "leveling" then count, one, many = #goal.route, "route entry", "route entries" end
	return count .. " " .. (count == 1 and one or many)
end

-- First OTHER known character assigned, eligible, and not yet done for a perchar
-- goal — the "do it here next" nudge. nil for account goals, an account-wide-done
-- goal, or when no such character exists.
local function nextAltFor(goal, st, goalDone, current)
	if goal.scope == "account" or goalDone then return nil end
	local ignored = ns.Goals.Store.ignoredSet(goal.id)
	for _, key in ipairs(ns.Goals.Store.chars()) do
		if key ~= current and isAssigned(st.chars, key) then
			local g = ns.Goals.Offline.goalFor(key, goal)
			-- an all-hidden (§3a inactive) alt has nothing actionable — never the hint
			if not g.noData and g.eligible and not allHidden(g.steps)
				and not offlineComplete(goal, g, ignored) then
				return key
			end
		end
	end
end

-- A goal's optional `date` gate hides it from the pinned list while out of
-- season (goal-format-v1 §2). Import/eligibility are unaffected — only the
-- always-on panel honors it. No Season module (some specs) → no gate.
local function inSeason(goal)
	local S = ns.Goals.Season
	if not S then return true end
	return S.active(goal.date)
end

-- Display prefs that shape the pinned HUD (goals/settings_model.lua owns them).
-- Absent accessor (some specs don't load the model) → no hiding, so raw shaping
-- specs see every step/goal.
local function pref(key)
	local G = ns.Goals
	if G.GetPref then return G.GetPref(key) end
	return false
end

-- Drop a goal's completed steps, keeping the unfinished ones. The header's
-- aggregate (done/total) is computed before this, so the count stays full.
local function dropDoneSteps(entry)
	local kept = {}
	for _, s in ipairs(entry.steps) do
		if not (s.result and s.result.done) then kept[#kept + 1] = s end
	end
	entry.steps = kept
end

-- Drop account-wide ignored steps: on the HUD an unchecked step doesn't exist
-- (it's already out of the aggregate computed in goalEntry). The detail window
-- keeps them — that's where their checkbox lives — so this is HUD-only.
local function dropIgnoredSteps(entry)
	local kept = {}
	for _, s in ipairs(entry.steps) do
		if not s.ignored then kept[#kept + 1] = s end
	end
	entry.steps = kept
end

-- The always-on panel. Returns { goals = { <goalEntry> + nextAlt, ... } } —
-- pinned && active && in-season goals only, in display order (Store.ordered).
-- Two display prefs shape it: "Hide completed goals" — a goal done on the CURRENT
-- character is hidden if no other character still needs it, otherwise demoted to
-- the bottom (a "do it on an alt" tier); the stored order is untouched. "Hide
-- completed steps" renders only a goal's unfinished step lines.
function Presenter.pinned(flatVM)
	local current = currentKey()
	local byId = groupByGoal(flatVM)
	local hideGoals = pref("hideCompletedGoals")
	local hideSteps = pref("hideCompletedSteps")
	local out = { goals = {} }
	local demoted = {}   -- done here but an alt still needs it: a lower-priority tier
	for _, rec in ipairs(ns.Goals.Store.ordered().pinned) do
		-- §3a: a goal whose steps are ALL showif-hidden hides header and all —
		-- its rotation isn't up, there is nothing actionable to show.
		if rec.state.active and inSeason(rec.goal) and not allHidden(byId[rec.goal.id]) then
			local goal = rec.goal
			local goalDone, doneResult = goalLevelDone(goal)
			local entry = goalEntry(goal, byId[goal.id], goalDone, doneResult)
			withLeveling(entry, rec, "pinned")
			-- A leveling goal shows its header and current entry only: no alt hint.
			if goal.kind ~= "leveling" then
				entry.nextAlt = nextAltFor(goal, rec.state, goalDone, current)
			end
			local doneHere = hideGoals and entry.state == "done"
			-- done here + nobody else needs it -> hidden; done here + an alt needs it
			-- -> kept but demoted to the bottom (store order is untouched).
			if not (doneHere and not entry.nextAlt) then
				dropIgnoredSteps(entry)
				if hideSteps then dropDoneSteps(entry) end
				if doneHere then
					demoted[#demoted + 1] = entry
				else
					out.goals[#out.goals + 1] = entry
				end
			end
		end
	end
	for _, entry in ipairs(demoted) do out.goals[#out.goals + 1] = entry end
	return out
end

-- The goals window's two-section library, in display order (Store.ordered):
-- { pinned = { <goalEntry>... }, available = { <goalEntry>... } }. Both sections
-- carry full step detail for the right-hand detail panel; nextAlt is a
-- pinned-panel concern, omitted here.
function Presenter.library(flatVM)
	local byId = groupByGoal(flatVM)
	local ord = ns.Goals.Store.ordered()
	local function section(recs)
		local list = {}
		for _, rec in ipairs(recs) do
			list[#list + 1] = withLeveling(
				goalEntry(rec.goal, byId[rec.goal.id], goalLevelDone(rec.goal)), rec, "detail")
		end
		return list
	end
	return { pinned = section(ord.pinned), available = section(ord.available) }
end

-- The current character's entry for ONE installed goal, as the pinned panel and
-- the goals window build it (same aggregate, same step list). nil when the goal
-- is not installed, or flatVM holds no row for it and it is not a leveling goal
-- (which has no steps, so no rows).
function Presenter.goalEntryFor(flatVM, goalId)
	local rec = ns.Goals.Store.get(goalId)
	if not rec then return nil end
	local rows = groupByGoal(flatVM)[goalId]
	if not rows and rec.goal.kind ~= "leveling" then return nil end
	return goalEntry(rec.goal, rows, goalLevelDone(rec.goal))
end

-- The goals×characters grid. Returns {
--   chars = { { key, current = bool }, ... },   -- current first, then id-sorted
--   goals = { { id, name, scope,
--               cells = { [charKey] = { state, done, total, progress?, max? } },
--             }, ... },                          -- active goals, Store id order
-- }. Current-character cells come from flatVM; other columns from
-- Offline.goalFor. Account-scope goals evaluate identically across columns
-- (the evaluators ignore charKey for account-wide checks).
function Presenter.matrix(flatVM)
	local Store = ns.Goals.Store
	local current = currentKey()
	local byId = groupByGoal(flatVM)

	-- Active goals in display order: pinned section first, then available, each by
	-- arranged `order` — the same order as the goals window (Store.ordered).
	local active = {}
	local ord = Store.ordered()
	for _, rec in ipairs(ord.pinned) do if rec.state.active then active[#active + 1] = rec end end
	for _, rec in ipairs(ord.available) do if rec.state.active then active[#active + 1] = rec end end

	-- Columns: current first, then id-sorted others. "Others" = every known
	-- character (substrate keys) plus any charKey a goal is explicitly assigned
	-- to — an assigned-but-unseen alt is a column that needs data (nodata).
	local colSet = {}
	for _, key in ipairs(Store.chars()) do
		if key ~= current then colSet[key] = true end
	end
	for _, rec in ipairs(active) do
		if type(rec.state.chars) == "table" then
			for key in pairs(rec.state.chars) do
				-- assignment can name a character Store.chars() never returns
				-- (unseen alt) — hidden ones stay out either way
				if key ~= current and not Store.isCharHidden(key) then colSet[key] = true end
			end
		end
	end
	local others = {}
	for key in pairs(colSet) do others[#others + 1] = key end
	table.sort(others)

	local cn, cr, cc, cl = charMeta(current, true)
	local chars = { { key = current, current = true, name = cn, realm = cr, class = cc, level = cl } }
	for _, key in ipairs(others) do
		local n, r, c, l = charMeta(key, false)
		chars[#chars + 1] = { key = key, name = n, realm = r, class = c, level = l }
	end

	-- Cells per goal × column. A column whose steps are ALL §3a showif-hidden is
	-- `inactive` (blank); the goal's ROW survives while ANY assigned column has
	-- a visible step, and drops only when the rotation is down for everyone.
	local goals = {}
	for _, rec in ipairs(active) do
		local goal = rec.goal
		local goalDone, doneResult = goalLevelDone(goal)
		local currentInactive = allHidden(byId[goal.id])
		local currentCell = currentInactive and { state = "inactive" } or withDoneProgress(goal, aggregate(
			effectiveResults(goal.id, byId[goal.id]), currentEligible(goal), goalDone), doneResult)

		local cells, anyActive, anyInactive = {}, false, false
		for _, col in ipairs(chars) do
			local key = col.key
			if not isAssigned(rec.state.chars, key) then
				cells[key] = { state = "unassigned" }
			elseif col.current or goal.scope == "account" then
				-- Current column is the live truth; account goals broadcast that
				-- one account-wide answer identically to every column — except a
				-- known-ineligible character, which is locked out of the goal.
				if goal.scope == "account" and not col.current
					and not ns.Goals.Offline.eligible(key, goal) then
					cells[key] = { state = "ineligible" }
				else
					cells[key] = currentCell
				end
			else
				local g = ns.Goals.Offline.goalFor(key, goal)
				if g.noData then
					cells[key] = { state = "nodata" }
				elseif allHidden(g.steps) then
					cells[key] = { state = "inactive" }
				else
					cells[key] = offlineAggregate(goal, g, goalDone)
				end
			end
			local s = cells[key].state
			if s == "inactive" then anyInactive = true
			elseif s ~= "unassigned" then anyActive = true end
		end

		-- Drop the row only when §3a hiding is what emptied it (inactive for
		-- everyone assigned); an all-unassigned row keeps its existing behavior.
		if anyActive or not anyInactive then
			goals[#goals + 1] = {
				id = goal.id, name = goal.name, scope = goal.scope,
				icon = goal.icon, tooltip = goal.tooltip, cells = cells,
			}
		end
	end

	return { chars = chars, goals = goals }
end

-- Per-goal character progress for the detail panel (the matrix narrowed to ONE
-- goal): every character this goal is assigned to, current first then id-sorted,
-- each carrying { key, name, realm, class, current, state, done, total, progress, max }
-- (progress / max as in a matrix cell: nil when the goal has no number of its own). class
-- (token, e.g. "MAGE") drives the class-color of the name — live UnitClass for
-- the current character, substrate meta.class for alts. Account-scope goals
-- broadcast the one account-wide answer to every column (same rule as matrix).
-- Empty for an unknown goal id.
function Presenter.goalChars(flatVM, goalId)
	local Store = ns.Goals.Store
	local rec = Store.get(goalId)
	if not rec then return {} end
	local goal, st = rec.goal, rec.state
	local current = currentKey()
	local byId = groupByGoal(flatVM)
	local goalDone, doneResult = goalLevelDone(goal)
	local currentCell = allHidden(byId[goalId]) and { state = "inactive" } or withDoneProgress(goal, aggregate(
		effectiveResults(goalId, byId[goalId]), currentEligible(goal), goalDone), doneResult)

	-- Assigned columns: current first (when assigned), then id-sorted others —
	-- known substrate characters plus any explicitly-assigned-but-unseen alt.
	local seen = {}
	local others = {}
	local function consider(key)
		if key == current or seen[key] or not isAssigned(st.chars, key) then return end
		if Store.isCharHidden(key) then return end
		seen[key] = true
		others[#others + 1] = key
	end
	for _, key in ipairs(Store.chars()) do consider(key) end
	if type(st.chars) == "table" then
		for key in pairs(st.chars) do consider(key) end
	end
	table.sort(others)

	local cols = {}
	if isAssigned(st.chars, current) then cols[#cols + 1] = current end
	for _, key in ipairs(others) do cols[#cols + 1] = key end

	local out = {}
	for _, key in ipairs(cols) do
		local cell
		if key == current or goal.scope == "account" then
			-- Account-wide answer broadcasts, but a known-ineligible character is
			-- locked out of the goal (same rule as the matrix).
			if goal.scope == "account" and key ~= current
				and not ns.Goals.Offline.eligible(key, goal) then
				cell = { state = "ineligible" }
			else
				cell = currentCell
			end
		else
			local g = ns.Goals.Offline.goalFor(key, goal)
			if g.noData then
				cell = { state = "nodata" }
			elseif allHidden(g.steps) then
				cell = { state = "inactive" }
			else
				cell = offlineAggregate(goal, g, goalDone)
			end
		end
		local class
		if key == current then
			class = select(2, UnitClass("player"))
		else
			local sub = ns.Goals.Substrate.get(key)
			class = sub and sub.meta and sub.meta.class
		end
		out[#out + 1] = {
			key = key, name = key:match("^[^-]+") or key, realm = key:match("%-(.+)$"),
			class = class, current = (key == current),
			state = cell.state, done = cell.done, total = cell.total,
			progress = cell.progress, max = cell.max,
		}
	end
	return out
end

-- The Browse Catalog tab's view-model from ns.Goals.Catalog. Pure shaping over
-- the shipped catalog + installed state (no flatVM, no evaluation — the catalog
-- only needs to know which entries are already installed). Returns {
--   buckets = { { key, label, icon, desc, total, imported }, ... },  -- sidebar order
--   byBucket = { [key] = { { id, name, icon, desc, tag, reward, popular,
--                            scope, require, imported }, ... } },     -- catalog order
-- }. `imported` = the goal id is in the Store; bucket counts aggregate it. A bucket that
-- holds no goal of this game's catalog is left out (the Forever catalog fills few of them).
function Presenter.catalog()
	local Catalog = ns.Goals.Catalog
	local buckets, byKey = {}, {}
	for _, b in ipairs(Catalog.buckets()) do
		local vm = { key = b.key, label = b.label, icon = b.icon, desc = b.desc,
		             total = 0, imported = 0 }
		buckets[#buckets + 1] = vm
		byKey[b.key] = vm
		byKey[b.key].entries = {}
	end

	for _, e in ipairs(Catalog.entries()) do
		local b = byKey[e.bucket]
		if b then
			local g = e.goal
			local imported = ns.Goals.Store.get(g.id) ~= nil
			b.total = b.total + 1
			if imported then b.imported = b.imported + 1 end
			b.entries[#b.entries + 1] = {
				id = g.id, name = g.name, icon = g.icon, desc = g.desc,
				tag = e.tag, reward = e.reward, popular = e.popular,
				scope = g.scope, require = g.require, imported = imported,
			}
		end
	end

	local shown, byBucket = {}, {}
	for _, b in ipairs(buckets) do
		if b.total > 0 then
			byBucket[b.key] = b.entries
			shown[#shown + 1] = b
		end
		b.entries = nil
	end
	return { buckets = shown, byBucket = byBucket }
end

return ns
