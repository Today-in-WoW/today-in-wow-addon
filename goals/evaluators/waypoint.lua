local _, ns = ...

-- goals/evaluators/waypoint.lua  ·  `waypoint` (goal-directions D2, B1, B5)
-- A step that is a place to go. It takes no params and reads the step's own `at`.
-- Done while the arrival rule of that `at` is met, so it flips back when the
-- player leaves. It never counts toward the goal (countsTowardGoal = false).
-- The position is live only: an offline character is not done. Without the
-- directions adapter (a client with no map marker API) the answer is unknown.

ns.Goals.Registry.register("waypoint", {
	events = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" },
	countsTowardGoal = false,
	validate = function(params)
		return ns.Goals.Registry.checkParams(params, {})
	end,
	evaluate = function(_, charKey, step)
		if charKey then return { done = false } end
		if not (step and step.at) then return { done = false } end
		local adapter = ns.Goals.DirectionsAdapter
		if not adapter then return { done = false, stale = true } end
		return { done = adapter.arrivedNow(step.at) }
	end,
})
