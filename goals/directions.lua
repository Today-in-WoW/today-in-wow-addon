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
--   at      = a location { map, x, y, enter?, label? }, or a list of locations
--   target  = { index = <step index|nil>, at = <location> }   (index nil: goal-level at).
--             A target that pickTarget returns or a route holds has one location: the
--             nearest of its `at` (Directions.nearest). openTargets keeps the raw `at`.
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

-- The locations of an `at`: a list as it is, a single location as a list of one.
-- A location has string keys; a list has only the integer keys 1..n.
function Directions.locations(at)
	if at[1] == nil then return { at } end
	return at
end

-- Straight-line yards from the player to a location, or nil when it is not on the
-- player's inst (or either point is unknown).
local function yardsTo(location, here, resolve)
	local point, mine = resolve(location), here.point
	if not (point and mine and point.inst == mine.inst) then return nil end
	local dx, dy = point.x - mine.x, point.y - mine.y
	return math.sqrt(dx * dx + dy * dy)
end

-- The one location of `at` to guide to. Drop the locations canPlace refuses (when it is
-- given); of the rest, the closest on the player's inst, else the first in list order
-- (authors list their preference first). nil when every location was dropped.
function Directions.nearest(at, here, resolve, canPlace)
	local first, best, bestYards
	for _, location in ipairs(Directions.locations(at)) do
		if canPlace == nil or canPlace(location) then
			first = first or location
			local yards = yardsTo(location, here, resolve)
			if yards and (not best or yards < bestYards) then
				best, bestYards = location, yards
			end
		end
	end
	return best or first
end

local function arrivedAt(location, here, resolve)
	if location.enter then return here.instance == location.enter end
	local yards = yardsTo(location, here, resolve)
	return yards ~= nil and yards <= Directions.ARRIVE_YARDS
end

-- True when the player has arrived at any location of `at`.
function Directions.arrived(at, here, resolve)
	for _, location in ipairs(Directions.locations(at)) do
		if arrivedAt(location, here, resolve) then return true end
	end
	return false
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

-- Rank key: same-inst locations by straight-line distance, then every other
-- location (other inst, or a point that is missing) in step order.
local function rank(location, here, resolve)
	local yards = yardsTo(location, here, resolve)
	if yards then return 1, yards end
	return 2, 0
end

local GOAL_KEY = "at"

local function reachedKey(target)
	return target.index or GOAL_KEY
end

-- The open targets whose location this route has not reached and the client can mark,
-- each as { target = <open target, raw at>, at = <its nearest location> }.
local function unreachedTargets(goal, entry, unsupported, here, resolve, reached, canPlace)
	local targets = {}
	for _, target in ipairs(Directions.openTargets(goal, entry, unsupported)) do
		if not (reached and reached[reachedKey(target)]) then
			local location = Directions.nearest(target.at, here, resolve, canPlace)
			if location then targets[#targets + 1] = { target = target, at = location } end
		end
	end
	return targets
end

-- `reached` and `canPlace` are optional: the locations to skip and the locations the
-- client cannot mark (see the header). Arrival reads the whole `at`: a step is reached
-- at any of its locations.
function Directions.pickTarget(goal, entry, unsupported, here, resolve, stepIndex, reached, canPlace)
	resolve = Directions.memoize(resolve)
	local open = unreachedTargets(goal, entry, unsupported, here, resolve, reached, canPlace)
	if stepIndex then
		for _, item in ipairs(open) do
			if item.target.index == stepIndex then
				if Directions.arrived(item.target.at, here, resolve) then return nil end
				return { index = stepIndex, at = item.at }
			end
		end
		return nil
	end
	if #open == 0 then
		if entry.at and not (reached and reached[GOAL_KEY]) and not Directions.arrived(entry.at, here, resolve) then
			local location = Directions.nearest(entry.at, here, resolve, canPlace)
			if location then return { at = location } end
		end
		return nil
	end
	local best, bestGroup, bestDistance
	for _, item in ipairs(open) do
		if not Directions.arrived(item.target.at, here, resolve) then
			local group, distance = rank(item.at, here, resolve)
			if not best or group < bestGroup or (group == bestGroup and distance < bestDistance) then
				best, bestGroup, bestDistance = item, group, distance
			end
		end
	end
	return best and { index = best.target.index, at = best.at }
end

function Directions.plan(target, label)
	return { { text = label, at = target.at } }
end

-- The chosen location's label when it has one, else the step, route entry or goal name.
function Directions.labelFor(goal, entry, target)
	if target.at and target.at.label then return target.at.label end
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
		for _, item in ipairs(unreachedTargets(goal, entry, unsupported, here, resolve, reached, canPlace)) do
			if not Directions.arrived(item.target.at, here, resolve) then return false end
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

-- The raw `at` of the route's target while it is open: the open step or route entry with
-- the target's index, or the goal-level at. nil when the target is no longer open.
local function sourceAt(target, goal, entry, unsupported)
	if target.index == nil then return entry.at end
	for _, open in ipairs(Directions.openTargets(goal, entry, unsupported)) do
		if open.index == target.index then return open.at end
	end
end

-- Every open location whose arrival rule is met joins the route's reached set, not only
-- the target (B10): a location the player passes through is not guided back to. A route
-- that stays on its target but reached a new location comes back as a copy that shares
-- the target and the leg, so a caller sees "same target" by comparing `target`.
-- The nearest location of an open target's `at` is taken again first: when it changed
-- (the player crossed to another inst), the route goes on with it and a fresh leg.
-- The target counts as arrived at any location of its `at`, so a step reached at one
-- location never sends the player to a second one.
function Directions.advance(route, goal, entry, unsupported, here, resolve, canPlace)
	resolve = Directions.memoize(resolve)
	if resultsPending(entry, unsupported) then return route end
	local target, leg = route.target, route.leg
	local source = sourceAt(target, goal, entry, unsupported)
	local location = source and Directions.nearest(source, here, resolve, canPlace)
	local moved = location ~= nil and location ~= target.at
	if moved then
		target = { index = target.index, at = location }
		leg = Directions.plan(target, Directions.labelFor(goal, entry, target))
	end
	local passed = Directions.arrivedLocations(goal, entry, unsupported, here, resolve)
	local arrived = passed[reachedKey(target)] == true or Directions.arrived(target.at, here, resolve)
	if arrived then passed[reachedKey(target)] = true end
	local reached, grew = merged(route.reached or {}, passed)
	if stillOpen(target, goal, entry, unsupported, here, resolve, reached, canPlace) and not arrived then
		if not (grew or moved) then return route end
		return { goalId = route.goalId, target = target, leg = leg, reached = reached }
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
