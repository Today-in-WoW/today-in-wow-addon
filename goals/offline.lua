local _, ns = ...

-- ===========================================================================
-- goals/offline.lua  ·  goal evaluation for OFFLINE characters
--                       (goal-format-v1 §5 charKey / §3 resets / §6a display)
--
-- The display-side orchestrator for alts: walks a goal's steps, calls each
-- evaluator with (params, charKey, step) — evaluators own the substrate branch —
-- and applies the two pieces of goal-level knowledge evaluators don't have:
--   1. `require` eligibility (v1: level + profession) against substrate meta, and
--   2. author-declared `resets` invalidation (§3): a substrate snapshot older
--      than the last daily/weekly reset boundary renders the step confidently
--      NOT done (the Tuesday-morning truth), never last week's checkmark.
--
-- The live character never comes through here — the Engine evaluates it live
-- with charKey = nil.
-- ===========================================================================

ns.Goals = ns.Goals or {}
local Offline = {}
ns.Goals.Offline = Offline

-- Does the substrate meta satisfy a `require` block? v1: level + profession.
-- (§3 intrinsic eligibility, evaluated against the alt's last-known meta.)
local function hasProfession(meta, id)
	local list = meta and meta.professions
	if type(list) ~= "table" then return false end
	for _, p in ipairs(list) do if p == id then return true end end
	return false
end

local function meetsRequire(req, meta)
	if not req then return true end
	if req.level and ((meta and meta.level) or 0) < req.level then return false end
	if req.profession and not hasProfession(meta, req.profession) then return false end
	return true
end

-- Does an offline character meet a goal's `require`? Used by account-scope
-- matrix columns: a known character that can't meet `require` is locked out of
-- the goal regardless of the account-wide answer. Unknown (no substrate) → true:
-- we never claim ineligible without evidence, so the broadcast still applies.
function Offline.eligible(charKey, goal)
	if not goal.require then return true end
	local rec = ns.Goals.Store.getSubstrate(charKey)
	if not rec then return true end
	return meetsRequire(goal.require, rec.meta)
end

-- Epoch of the most recent weekly reset, computed from the live client:
-- now + C_DateAndTime.GetSecondsUntilWeeklyReset() - 7*86400.
-- nil when the API is unavailable (callers degrade to stale).
function Offline.lastWeekly(now)
	if not C_DateAndTime or not C_DateAndTime.GetSecondsUntilWeeklyReset then return nil end
	return now + C_DateAndTime.GetSecondsUntilWeeklyReset() - 7 * 86400
end

-- Same for the daily boundary (GetSecondsUntilDailyReset, - 86400).
function Offline.lastDaily(now)
	if not C_DateAndTime or not C_DateAndTime.GetSecondsUntilDailyReset then return nil end
	return now + C_DateAndTime.GetSecondsUntilDailyReset() - 86400
end

-- §3a showif: is this step visible for this character? The condition evaluates
-- with charKey like any check (per-char leaves read the substrate; world-state
-- leaves like taskquest answer once for everyone). Same rules as the engine's
-- live branch: done == true shows, stale counts as not-done, `negate` flips.
-- goalFor never asks for an unsupported step's showif (see there).
local function stepVisible(step, charKey)
	local si = step.showif
	if not si then return true end
	local def = ns.Goals.Registry.get(si.evaluator)
	if not def then return true end
	local r = def.evaluate(si.params, charKey)
	local shown = r ~= nil and r.done == true
	if si.negate then shown = not shown end
	return shown
end

-- Evaluate one installed goal for one offline character.
-- Returns:
--   { noData = true, steps = {} }                  -- no substrate: "log this
--                                                  -- character once"
--   { eligible = bool, seen = ts, steps = {        -- substrate exists
--       { index, label, result },                  -- result per §5 conventions
--       { index, label, ineligible = true },       -- step `require` not met
--       { index, label, visible = false },         -- §3a showif-hidden (no result)
--       ... },
--       done = result }                            -- leveling goals only: goal-level
--                                                  -- `done` for this character
-- eligible = goal-level `require` (level + profession) vs meta (no require ->
-- true; missing meta.level counts as 0, missing meta.professions as none).
-- §4 unsupported steps (unknown evaluator, or params / showif that fail
-- validate) are never evaluated: they get a stale result, which the matrix and
-- /tiw goal alts draw as unknown. The engine drops the same steps live.
function Offline.goalFor(charKey, goal)
	local rec = ns.Goals.Store.getSubstrate(charKey)
	if not rec then return { noData = true, steps = {} } end

	local unsupported = {}
	for _, i in ipairs(ns.Goals.Registry.unsupportedSteps(goal)) do unsupported[i] = true end

	local eligible = meetsRequire(goal.require, rec.meta)

	local now = GetServerTime()
	local steps = {}
	for i = 1, #goal.steps do
		local step = goal.steps[i]
		local row = { index = i, label = step.label }
		if unsupported[i] then
			row.result = { done = false, stale = true }
		elseif not stepVisible(step, charKey) then
			row.visible = false            -- hidden: no evaluation, no result
		elseif step.require and not meetsRequire(step.require, rec.meta) then
			row.ineligible = true
		else
			local result = ns.Goals.Registry.get(step.evaluator).evaluate(step.params, charKey, step)
			-- §3 resets: a snapshot older than the last reset boundary renders
			-- the step as confidently NOT done (the Tuesday-morning truth); the
			-- boundary being unreadable degrades to stale, never last week's mark.
			if step.resets then
				local boundary
				if step.resets == "weekly" then boundary = Offline.lastWeekly(now)
				elseif step.resets == "daily" then boundary = Offline.lastDaily(now) end
				if boundary == nil then
					result = { done = false, stale = true }
				elseif rec.seen < boundary then
					result = { done = false }
				end
			end
			row.result = result
		end
		steps[#steps + 1] = row
	end

	-- The goal-level `done` for this character, for a leveling goal only: it has no
	-- steps, so its skill progress lives here. Any other goal takes the live `done`
	-- (the presenter). nil without a `done` or with an unknown one.
	local done
	local doneDef = goal.kind == "leveling" and goal.done and ns.Goals.Registry.get(goal.done.evaluator)
	if doneDef then done = doneDef.evaluate(goal.done.params, charKey) end

	return { eligible = eligible, seen = rec.seen, steps = steps, done = done }
end

return ns
