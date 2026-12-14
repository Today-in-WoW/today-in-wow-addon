local _, ns = ...
ns = ns or {}

-- ===========================================================================
-- goals/engine.lua  ·  event-driven dirty flags + debounced evaluation
--                      (contest-roadmap §6 "Update flow")
--
-- Events NEVER cause evaluation — they only mark steps stale:
--   1. Start() unions the ACTIVE goals' evaluators' `events` lists and
--      registers exactly that set on one router frame (deactivate the last
--      currency goal → the addon stops listening to currency events).
--   2. Event fires → steps whose evaluator listens are marked dirty. Nothing
--      else happens in the handler (CURRENCY_DISPLAY_UPDATE arrives in bursts).
--   3. A debounced pass (DEBOUNCE after the last dirty mark, via C_Timer)
--      re-evaluates DIRTY steps only, recomputes goal aggregates, and calls
--      the render callback ONLY if something actually changed.
--   4. PLAYER_ENTERING_WORLD marks everything dirty — login is just "all
--      dirty", one code path for startup and steady state.
--
-- The render seam is the display contract: Engine never touches frames; the
-- display layer never evaluates. SetRender(fn) receives a ready view-model.
-- ===========================================================================

ns.Goals = ns.Goals or {}
local Engine = {}
ns.Goals.Engine = Engine

Engine.DEBOUNCE = 0.3   -- seconds after the last dirty mark before the pass

local frame                 -- the single router frame
local steps = {}            -- list of step refs for the ACTIVE goals
local doneRefs = {}         -- goal-level `done` refs (change-detection only)
local showRefs = {}         -- §3a `showif` refs (visibility; one per gated step)
local eventMap = {}         -- event name -> { ref, ... } (step / done / show refs)
local dirty = {}            -- set of refs needing re-evaluation
local results = {}          -- last result table per ref (change detection)
local timerScheduled = false

-- ---- leveling goals (profession leveling D8) --------------------------------
-- A leveling goal has no steps. Its `done` ref is an ordinary `skill` ref; on top of
-- that the engine keeps one "leveling ref" per active leveling goal. The pass re-runs
-- the plan for a leveling ref only when it is dirty, and keeps the result as the view
-- model that Engine.levelingView hands out.
local levelers = {}             -- leveling refs of the ACTIVE leveling goals
local levelingViews = {}        -- goal id -> view model of the last plan
-- Events that change a plan input: skill and maximum skill, a learned recipe (also
-- SPELLS_CHANGED, which tells that the spellbook moved), the bags and the bank (the
-- `item` evaluator's list), and the character level (an entry's needsLevel).
-- Event facts: SKILL_LINES_CHANGED (SkillInfoDocumentation, fdid 4637242),
-- LEARNED_SPELL_IN_SKILL_LINE and SPELLS_CHANGED (SpellBookDocumentation, fdid 4637245),
-- NEW_RECIPE_LEARNED (TradeSkillUIDocumentation, fdid 4637267), PLAYER_LEVEL_UP
-- (UnitDocumentation, fdid 4637296).
local LEVELING_EVENTS = {
	"SKILL_LINES_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "NEW_RECIPE_LEARNED", "SPELLS_CHANGED",
	"BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_LEVEL_UP",
}

-- A zone change does not change the plan, but it changes which trainer of an entry is the
-- closest, and the presenter picks that at read time. While a leveling goal is active these
-- events redraw the display (no re-plan): the pass renders once after the debounce.
local ZONE_EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }
local zoneEventSet = {}
for _, ev in ipairs(ZONE_EVENTS) do zoneEventSet[ev] = true end
local zoneRedraw = false  -- a zone event arrived since the last pass, with a leveling goal active

-- ---- diagnostics (/tiw engine) ---------------------------------------------
-- The engine only ever works because an event marked something stale, so a
-- background drumbeat — passes firing forever while nothing on screen moves —
-- is always attributable to a specific event. These counters name it:
--   events[ev].fires    how often the event arrived
--   events[ev].marked   refs it marked dirty (the work it costs per fire)
--   events[ev].changed  passes it contributed to that actually changed a result
-- A high `marked` with `changed` at 0 is pure noise: that event is re-evaluating
-- steps whose answers never move. Cost is a lookup and two adds per event; this
-- is a diagnostic, not part of any contract.
local stats
local pendingEvents = {}   -- events that dirtied something since the last pass

local function resetStats()
	stats = { since = (GetTime and GetTime()) or 0, passes = 0, renders = 0,
	          evaluated = 0, ms = 0, events = {}, evaluators = {} }
	pendingEvents = {}
end
resetStats()

local function noteEvent(event, marked)
	local e = stats.events[event]
	if not e then
		e = { fires = 0, marked = 0, changed = 0 }
		stats.events[event] = e
	end
	e.fires = e.fires + 1
	e.marked = e.marked + marked
	pendingEvents[event] = true
end

function Engine.stats() return stats end
Engine.resetStats = resetStats

-- display layer plugs in here (swappable: themes / richer displays later).
function Engine.SetRender(fn)
	Engine._render = fn
end

local function markAllDirty()
	for i = 1, #steps do dirty[steps[i]] = true end
	for i = 1, #doneRefs do dirty[doneRefs[i]] = true end
	for i = 1, #showRefs do dirty[showRefs[i]] = true end
	for i = 1, #levelers do dirty[levelers[i]] = true end
end

-- Two evaluator results are "the same" when nothing the display cares about
-- moved. nil/non-nil transitions count as a change (first pass always renders).
local function sameResult(a, b)
	if a == nil or b == nil then return a == b end
	return a.done == b.done and a.progress == b.progress
		and a.max == b.max and a.stale == b.stale
end

-- The view-model handed to the render seam. Engine never touches frames; the
-- display layer never evaluates. `visible = false` marks a §3a showif-hidden
-- step: the showif result must be confidently done (stale counts as not-done;
-- an unevaluated condition hides too — the pre-first-pass state), `negate`
-- flips it. Steps without showif are always visible (field omitted = true).
local function buildViewModel(goalId)
	local vm = {}
	for i = 1, #steps do
		local ref = steps[i]
		if not goalId or ref.id == goalId then
			local visible = true
			if ref.showRef then
				local sr = results[ref.showRef]
				local shown = sr ~= nil and sr.done == true
				if ref.step.showif.negate then shown = not shown end
				visible = shown
			end
			vm[#vm + 1] = {
				id      = ref.id,
				index   = ref.index,
				label   = ref.step.label,
				result  = results[ref],
				visible = visible,
			}
		end
	end
	return vm
end

-- The current flat view-model, read without evaluating anything. Empty until
-- Start() has built the step refs. With a goal id it holds that goal's rows only.
function Engine.viewModel(goalId)
	return buildViewModel(goalId)
end

-- Re-render the current view-model WITHOUT re-evaluating — for when something
-- outside the evaluators changed what the display shows (a seasonal `date` gate
-- flipping pinned-list membership), so the step results are identical.
function Engine.rerender()
	if Engine._render then Engine._render(buildViewModel()) end
end

-- The leveling view model of one goal (see Engine.levelingView), or nil before the
-- first pass has planned it.
function Engine.levelingView(goalId)
	return levelingViews[goalId]
end

-- Equality of two plain tables of scalars and tables, for change detection.
local function sameValue(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not sameValue(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- A view model that reports why the goal cannot be planned. The rest of the shape is
-- there so a display can read it without checks.
local function unreadableView(goal, message, char, complete)
	return {
		goalId = goal.id, profession = goal.profession,
		skill = char and char.skill, max = char and char.max,
		target = goal.target, complete = complete == true, current = nil,
		entries = {}, materials = {}, error = message,
	}
end

-- route index -> the recipe spells of the later craft entries, not done, that use that
-- entry's output. The plan counts their use in the entry's crafts: a reagent comes from
-- the nearest earlier craft entry that makes it. So a craft entry past its own `to` that
-- still has crafts is making output for these entries.
local function feedsOf(goal, plan)
	local recipes = ns.Goals.LevelingPlan.normalizeRecipes(goal.recipes or {})
	local feeds, crafted = {}, {}   -- crafted: the visible craft entries so far, in route order
	for _, planned in ipairs(plan.entries) do
		local e = goal.route[planned.index]
		if e.type == "craft" then
			local spell = tonumber(e.spell)
			if planned.state ~= "done" then
				for _, reagent in ipairs(recipes[spell].reagents) do
					for k = #crafted, 1, -1 do
						local p = crafted[k]
						if recipes[tonumber(goal.route[p].spell)].out == reagent[1] then
							local list = feeds[p] or {}
							feeds[p] = list
							if list[#list] ~= spell then list[#list + 1] = spell end
							break
						end
					end
				end
			end
			crafted[#crafted + 1] = planned.index
		end
	end
	return feeds
end

-- The plan joined with the route entries it is about. `missing` sits on the current
-- entry only; `vendor` is true for an item the goal lists as sold by a vendor.
local function planView(goal, plan, char, complete)
	local vendor = {}
	for _, item in ipairs(goal.vendor or {}) do vendor[tonumber(item)] = true end
	local feeds = feedsOf(goal, plan)
	local entries = {}
	for _, planned in ipairs(plan.entries) do
		local routeEntry = goal.route[planned.index]
		local entry = {
			index = planned.index, type = routeEntry.type, spell = routeEntry.spell,
			state = planned.state, crafts = planned.crafts, needsLevel = planned.needsLevel,
			note = routeEntry.note, label = routeEntry.label, item = routeEntry.item,
			to = routeEntry.to, cap = routeEntry.cap,   -- craft: skill it runs to; rank: skill cap it trains
			at = routeEntry.at,                         -- the spot Directions guides to while the entry is current
			feeds = feeds[planned.index],               -- craft: later entries that use its output (feedsOf)
		}
		if planned.index == plan.current then entry.missing = plan.missing end
		entries[#entries + 1] = entry
	end
	local materials = {}
	for _, m in ipairs(plan.materials) do
		materials[#materials + 1] = { item = m.item, need = m.need, have = m.have, vendor = vendor[m.item] == true }
	end
	return {
		goalId = goal.id, profession = goal.profession, skill = char.skill, max = char.max,
		target = goal.target, complete = complete, current = plan.current,
		entries = entries, materials = materials,
	}
end

-- The view of one leveling goal. May raise: planLeveling guards it.
local function buildView(ref)
	local goal = ref.goal
	local doneResult = ref.doneRef and results[ref.doneRef]
	local complete = doneResult ~= nil and doneResult.done == true
	local char, bags, bank = ns.Goals.LevelingReader.read(goal)
	if not char then return unreadableView(goal, bags, nil, complete) end
	-- normalizeRecipes raises on a malformed recipe; the codec checks the shape at
	-- install, so this guards a goal that reached the store another way.
	local ok, plan, message = pcall(ns.Goals.LevelingPlan.plan, goal.route, goal.recipes or {}, char, bags, bank)
	if not ok then return unreadableView(goal, tostring(plan), char, complete) end
	if not plan then return unreadableView(goal, message, char, complete) end
	return planView(goal, plan, char, complete)
end

-- Plan one leveling goal from the live character. Never raises: a goal that cannot be
-- planned (a craft with no recipe, malformed recipes, a skill the client will not
-- tell, a reader or a stored route that raises) gets a view with `error` set, and the
-- other goals go on. Returns true when the view differs from the last one.
local function planLeveling(ref)
	local ok, view = pcall(buildView, ref)
	if not ok then
		local doneResult = ref.doneRef and results[ref.doneRef]
		view = unreadableView(ref.goal, tostring(view), nil, doneResult ~= nil and doneResult.done == true)
	end
	local moved = not sameValue(levelingViews[ref.id], view)
	levelingViews[ref.id] = view
	return moved
end

-- The debounced pass: evaluate DIRTY steps only, render iff a result changed.
local function runPass()
	local t0 = debugprofilestop and debugprofilestop()
	local changed, n = false, 0
	local planRefs   -- made when the pass has a leveling goal to plan
	for ref in pairs(dirty) do
		if ref.isLeveling then
			-- Planned after the loop: its view reads the goal's `done` result, which
			-- this same pass may be about to refresh.
			planRefs = planRefs or {}
			planRefs[#planRefs + 1] = ref
		else
			-- Done and show refs carry params directly; step refs read them off
			-- ref.step. A changed result (a step, a goal-level `done`, or a showif
			-- condition) forces a render so the presenter sees the flip.
			local params = ref.params or ref.step.params
			-- Only a step ref hands its step table on (a waypoint reads step.at);
			-- done and showif refs have no step of their own to give.
			local step = (not ref.isDone and not ref.isShow) and ref.step or nil
			local res = ref.def.evaluate(params, nil, step)
			if not sameResult(results[ref], res) then changed = true end
			results[ref] = res
			n = n + 1
			if ref.ev then stats.evaluators[ref.ev] = (stats.evaluators[ref.ev] or 0) + 1 end
		end
	end
	dirty = {}
	if planRefs then
		for _, ref in ipairs(planRefs) do
			if planLeveling(ref) then changed = true end
			n = n + 1
			stats.evaluators[ref.ev] = (stats.evaluators[ref.ev] or 0) + 1
		end
	end

	local ms = t0 and (debugprofilestop() - t0) or 0
	stats.passes = stats.passes + 1
	stats.evaluated = stats.evaluated + n
	stats.ms = stats.ms + ms
	if changed then
		stats.renders = stats.renders + 1
		-- Credit every event that dirtied something since the last pass: the pass
		-- is the only place we learn whether their work mattered.
		for ev in pairs(pendingEvents) do
			local e = stats.events[ev]
			if e then e.changed = e.changed + 1 end
		end
	end
	pendingEvents = {}

	if ns.dbg and t0 then ns.dbg(string.format("engine eval %.1fms (%d steps)", ms, n)) end
	local redraw = changed or zoneRedraw
	zoneRedraw = false
	if redraw and Engine._render then
		Engine._render(buildViewModel())
	end
end

local function schedulePass()
	if timerScheduled then return end
	timerScheduled = true
	C_Timer.After(Engine.DEBOUNCE, function()
		timerScheduled = false
		runPass()
	end)
end

-- Events NEVER evaluate — they only mark steps dirty and arm the debounce.
-- PLAYER_ENTERING_WORLD is just "everything dirty" (one path for login).
local function onEvent(_, event)
	if #levelers > 0 and zoneEventSet[event] then zoneRedraw = true end
	if event == "PLAYER_ENTERING_WORLD" then
		markAllDirty()
		noteEvent(event, #steps + #doneRefs + #showRefs + #levelers)
	else
		local refs = eventMap[event]
		if refs then
			for i = 1, #refs do dirty[refs[i]] = true end
		end
		noteEvent(event, refs and #refs or 0)
	end
	schedulePass()
end

-- Mark every step of one evaluator dirty and arm the normal debounced pass — for
-- a change no game event announces (the player moved, a route target changed).
-- Does nothing when no step uses the evaluator, which includes an engine that
-- has not started.
function Engine.markDirtyFor(evaluatorName)
	local marked = 0
	for i = 1, #steps do
		if steps[i].step.evaluator == evaluatorName then
			dirty[steps[i]] = true
			marked = marked + 1
		end
	end
	if marked == 0 then return end
	noteEvent("(Engine.markDirtyFor)", marked)
	schedulePass()
end

-- Mark every active leveling goal's plan dirty and arm the debounced pass: for a plan
-- input no game event announces (the character's record of known recipes changed).
-- Does nothing without an active leveling goal.
function Engine.markLevelingDirty()
	if #levelers == 0 then return end
	for i = 1, #levelers do dirty[levelers[i]] = true end
	noteEvent("(Engine.markLevelingDirty)", #levelers)
	schedulePass()
end

-- Build the dirty-flag router from the Store's active goals and begin
-- listening. Safe to call again after activation changes (re-derives the
-- event union).
function Engine.Start()
	local Store = ns.Goals.Store
	local Registry = ns.Goals.Registry

	frame = frame or CreateFrame("Frame")
	frame:UnregisterAllEvents()
	frame:SetScript("OnEvent", onEvent)

	steps = {}
	doneRefs = {}
	showRefs = {}
	levelers = {}
	levelingViews = {}
	eventMap = {}
	dirty = {}
	results = {}

	local function listenTo(ref, events)
		for _, ev in ipairs(events) do
			eventMap[ev] = eventMap[ev] or {}
			local list = eventMap[ev]
			list[#list + 1] = ref
			frame:RegisterEvent(ev)
		end
	end
	local function listen(ref, source)
		listenTo(ref, Registry.eventsFor(source))  -- group → union of leaves
	end

	for _, rec in ipairs(Store.list()) do
		if rec.state.active then
			local goal = rec.goal
			-- §4: a step the addon cannot interpret (unknown evaluator, params or showif
			-- that fail validate) gets no ref and is never evaluated. Read from the
			-- registry, not state.unsupported: that list is written at install and can
			-- lag an addon upgrade.
			local unsupported = {}
			for _, i in ipairs(Registry.unsupportedSteps(goal)) do unsupported[i] = true end
			for i = 1, #goal.steps do
				local step = goal.steps[i]
				local def = Registry.get(step.evaluator)
				if def and not unsupported[i] then
					local ref = { id = rec.id, index = i, step = step, def = def,
					              ev = step.evaluator }   -- diagnostics only
					steps[#steps + 1] = ref
					listen(ref, step)
					-- §3a showif: a second ref on the CONDITION's evaluator + events,
					-- so a visibility flip re-renders like any result change. A showif that
					-- fails validate never reaches here: it makes the whole step unsupported.
					if step.showif then
						local sdef = Registry.get(step.showif.evaluator)
						if sdef then
							local sref = { id = rec.id, index = i, step = step,
							               params = step.showif.params, def = sdef, isShow = true,
							               ev = step.showif.evaluator .. " (showif)" }
							ref.showRef = sref
							showRefs[#showRefs + 1] = sref
							listen(sref, step.showif)
						end
					end
				end
			end
			-- Goal-level `done` may use an evaluator no step uses (e.g. a mount
			-- collected check); register ITS events too so completion refreshes
			-- live, not just on relog.
			local dref
			if goal.done then
				local ddef = Registry.get(goal.done.evaluator)
				if ddef then
					dref = { id = rec.id, isDone = true, params = goal.done.params, def = ddef,
					         ev = goal.done.evaluator .. " (done)" }
					doneRefs[#doneRefs + 1] = dref
					listen(dref, goal.done)
				end
			end
			-- A leveling goal also gets a plan ref (see the leveling block at the top).
			if goal.kind == "leveling" then
				local lref = { id = rec.id, goal = goal, isLeveling = true, doneRef = dref, ev = "leveling" }
				levelers[#levelers + 1] = lref
				listenTo(lref, LEVELING_EVENTS)
			end
		end
	end

	-- Login = everything dirty; same pass path as steady state. Booked against a
	-- synthetic name so /tiw engine's per-event marks still add up (Start also runs
	-- on every activation change, not just login).
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	if #levelers > 0 then
		for _, ev in ipairs(ZONE_EVENTS) do frame:RegisterEvent(ev) end
	end
	zoneRedraw = false
	markAllDirty()
	noteEvent("(Engine.Start)", #steps + #doneRefs + #showRefs + #levelers)
	schedulePass()
end

function Engine.Stop()
	if frame then
		frame:UnregisterAllEvents()
		frame:SetScript("OnEvent", nil)
	end
end

return ns
