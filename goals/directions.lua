local _, ns = ...
ns = ns or {}

-- ===========================================================================
-- goals/directions.lua  ·  which location a goal guides to, and when guidance ends
--
-- Pure: no WoW API call. The adapter supplies the player's position and the
-- resolver, so specs drive this module with plain tables.
--   here    = { instance = <map id|nil>, point = <point|nil> }
--   point   = { inst = <number>, x = <yards>, y = <yards> }
--   resolve = function(at) -> point | nil   (nil: the client cannot place `at`)
--   canPlace = function(at) -> boolean      (optional: false when the client refuses a user
--             waypoint on the map of `at`. Target choice skips those locations; nil means
--             every location can be placed.)
--   target  = { index = <step index|nil>, at = <at> }   (index nil: goal-level at)
--   route   = { goalId, target, leg, reached }   (leg is the list Directions.plan returns)
--   reached = { [stepIndex] = true, at = true }   the locations this route has arrived at
--             (`at` is the goal-level location). Target choice skips them, even when
--             they are open again: a waypoint step goes not done once the player walks
--             off, and without this two open locations would loop. The adapter clears
--             the set on a zone change. A new route starts with the locations the player
--             stands at (Directions.arrivedLocations), so it never leads back to them, and
--             advance adds each open location the player passes through the same way.
-- ===========================================================================

ns.Goals = ns.Goals or {}
local Directions = {}
ns.Goals.Directions = Directions

Directions.ARRIVE_YARDS = 30

-- A resolve that asks the client once for each location it is given (an unplaceable
-- location is remembered too). A tick and a pick look at the same locations several
-- times: the adapter builds one of these for each tick.
function Directions.memoize(resolve)
	local seen = {}
	return function(at)
		local point = seen[at]
		if point == nil then
			point = resolve(at) or false
			seen[at] = point
		end
		return point or nil
	end
end

function Directions.arrived(at, here, resolve)
	if at.enter then return here.instance == at.enter end
	local target, mine = resolve(at), here.point
	if not (target and mine and target.inst == mine.inst) then return false end
	local dx, dy = target.x - mine.x, target.y - mine.y
	return math.sqrt(dx * dx + dy * dy) <= Directions.ARRIVE_YARDS
end

function Directions.openTargets(_, entry, unsupported)
	local skip = {}
	for _, index in ipairs(unsupported) do skip[index] = true end
	local targets = {}
	for _, step in ipairs(entry.steps) do
		-- A step with no result yet (the engine restarted, no pass has run) is not done.
		local done = step.result and step.result.done == true
		if step.at and not step.ignored and not done and not skip[step.index] then
			targets[#targets + 1] = { index = step.index, at = step.at }
		end
	end
	-- A leveling goal has no steps: its current route entry's spot (presenter routeAt) is
	-- its one step target, keyed by the route index. It changes when the plan moves on.
	if entry.routeAt then
		targets[#targets + 1] = { index = entry.routeAt.index, at = entry.routeAt.at }
	end
	return targets
end

-- Rank key: same-inst targets by straight-line distance, then every other
-- target (other inst, or a point that is missing) in step order.
local function rank(target, here, resolve)
	local point, mine = resolve(target.at), here.point
	if point and mine and point.inst == mine.inst then
		local dx, dy = point.x - mine.x, point.y - mine.y
		return 1, math.sqrt(dx * dx + dy * dy)
	end
	return 2, 0
end

local GOAL_KEY = "at"

local function reachedKey(target)
	return target.index or GOAL_KEY
end

local function placeable(at, canPlace)
	return canPlace == nil or canPlace(at)
end

-- The open targets whose location this route has not reached and the client can mark.
local function unreachedTargets(goal, entry, unsupported, reached, canPlace)
	local targets = {}
	for _, target in ipairs(Directions.openTargets(goal, entry, unsupported)) do
		if not (reached and reached[reachedKey(target)]) and placeable(target.at, canPlace) then
			targets[#targets + 1] = target
		end
	end
	return targets
end

-- `reached` and `canPlace` are optional: the locations to skip and the locations the
-- client cannot mark (see the header).
function Directions.pickTarget(goal, entry, unsupported, here, resolve, stepIndex, reached, canPlace)
	resolve = Directions.memoize(resolve)
	local open = unreachedTargets(goal, entry, unsupported, reached, canPlace)
	if stepIndex then
		for _, target in ipairs(open) do
			if target.index == stepIndex then
				if Directions.arrived(target.at, here, resolve) then return nil end
				return target
			end
		end
		return nil
	end
	if #open == 0 then
		if entry.at and not (reached and reached[GOAL_KEY]) and placeable(entry.at, canPlace)
			and not Directions.arrived(entry.at, here, resolve) then
			return { at = entry.at }
		end
		return nil
	end
	local best, bestGroup, bestDistance
	for _, target in ipairs(open) do
		if not Directions.arrived(target.at, here, resolve) then
			local group, distance = rank(target, here, resolve)
			if not best or group < bestGroup or (group == bestGroup and distance < bestDistance) then
				best, bestGroup, bestDistance = target, group, distance
			end
		end
	end
	return best
end

function Directions.plan(target, label)
	return { { text = label, at = target.at } }
end

function Directions.labelFor(goal, entry, target)
	if target.index == nil then return goal.name end
	for _, step in ipairs(entry.steps) do
		if step.index == target.index then return step.label end
	end
	if entry.routeAt and entry.routeAt.index == target.index then return entry.routeAt.label end
end

-- A step target stays while the step is open. The goal-level target stays only while
-- no open step has a location it has not reached and the player is not standing at
-- (D3 uses the goal-level at last). A location under the player is not a place to
-- guide to: picking again would skip it and end the route.
local function stillOpen(target, goal, entry, unsupported, here, resolve, reached, canPlace)
	if target.index == nil then
		for _, open in ipairs(unreachedTargets(goal, entry, unsupported, reached, canPlace)) do
			if not Directions.arrived(open.at, here, resolve) then return false end
		end
		return true
	end
	for _, open in ipairs(Directions.openTargets(goal, entry, unsupported)) do
		if open.index == target.index then return true end
	end
	return false
end

-- The engine restarts on an activation change and clears every result until its next
-- pass. A located step with no result yet may be done, so a route waits for the pass.
local function resultsPending(entry, unsupported)
	local skip = {}
	for _, index in ipairs(unsupported) do skip[index] = true end
	for _, step in ipairs(entry.steps) do
		if step.at and not step.ignored and not skip[step.index] and step.result == nil then
			return true
		end
	end
	return false
end

-- A copy of `reached` with the keys of `extra` added, and whether any key is new.
local function merged(reached, extra)
	local out, grew = {}, false
	for key in pairs(reached) do out[key] = true end
	for key in pairs(extra) do
		if not out[key] then
			out[key], grew = true, true
		end
	end
	return out, grew
end

-- The open locations whose arrival rule is met where the player stands, as a reached
-- set. A route that starts here must not guide back to the spot it started from.
function Directions.arrivedLocations(goal, entry, unsupported, here, resolve)
	resolve = Directions.memoize(resolve)
	local reached = {}
	for _, target in ipairs(Directions.openTargets(goal, entry, unsupported)) do
		if Directions.arrived(target.at, here, resolve) then reached[reachedKey(target)] = true end
	end
	if entry.at and Directions.arrived(entry.at, here, resolve) then reached[GOAL_KEY] = true end
	return reached
end

-- What the goal-level controls show. route is the active route or nil, tomtom says
-- whether TomTom is loaded, unsupported lists the goal's unsupported step indexes.
--   goal    = "stop" while the active route is this goal's, else "start" when the goal
--             or any step has a location, else nil
--   showAll = TomTom is loaded and an open step has a location (D7)
function Directions.controls(entry, route, tomtom, unsupported)
	unsupported = unsupported or {}
	local located = entry.at ~= nil or entry.routeAt ~= nil
	for _, step in ipairs(entry.steps) do
		if step.at and not Directions.isUnsupported(step.index, unsupported) then located = true end
	end
	local goal
	if route and route.goalId == entry.id then
		goal = "stop"
	elseif located then
		goal = "start"
	end
	local showAll = tomtom == true and #Directions.openTargets(nil, entry, unsupported) > 0
	return { goal = goal, showAll = showAll }
end

function Directions.isUnsupported(index, unsupported)
	for _, bad in ipairs(unsupported) do
		if bad == index then return true end
	end
	return false
end

-- A step shows its Directions control when it has a location, is open and its
-- evaluator is supported (an unsupported step is never a target).
function Directions.stepControl(step, unsupported)
	return step.at ~= nil and not step.ignored and not (step.result and step.result.done == true)
		and not Directions.isUnsupported(step.index, unsupported or {})
end

-- Every open location whose arrival rule is met joins the route's reached set, not only
-- the target (B10): a location the player passes through is not guided back to. A route
-- that stays on its target but reached a new location comes back as a copy that shares
-- the target and the leg, so a caller sees "same target" by comparing `target`.
function Directions.advance(route, goal, entry, unsupported, here, resolve, canPlace)
	resolve = Directions.memoize(resolve)
	local target = route.target
	if resultsPending(entry, unsupported) then return route end
	local arrived = Directions.arrived(target.at, here, resolve)
	local passed = Directions.arrivedLocations(goal, entry, unsupported, here, resolve)
	if arrived then passed[reachedKey(target)] = true end
	local reached, grew = merged(route.reached or {}, passed)
	if stillOpen(target, goal, entry, unsupported, here, resolve, reached, canPlace) and not arrived then
		if not grew then return route end
		return { goalId = route.goalId, target = target, leg = route.leg, reached = reached }
	end
	local nextTarget = Directions.pickTarget(goal, entry, unsupported, here, resolve, nil, reached, canPlace)
	if not nextTarget then return nil end
	return {
		goalId = route.goalId,
		target = nextTarget,
		leg = Directions.plan(nextTarget, Directions.labelFor(goal, entry, nextTarget)),
		reached = reached,
	}
end

return ns
