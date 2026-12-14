-- tests/spec/goal_directions_spec.lua  ·  goals/directions.lua target choice,
-- arrival and route advance. The module is pure: every test drives it with plain
-- tables and a fake resolve. Run from the repo root: busted

local function loadDirections()
	local ns = {}
	assert(loadfile("goals/directions.lua"))("TiW", ns)
	return ns.Goals.Directions
end

-- Fake resolve: the map picks the inst, x and y scale down by 10 (at 10000 = 1000 yards).
-- Maps 10 and 11 share inst 1, map 20 is inst 2, map 99 is one the client cannot place.
local INST_OF_MAP = { [10] = 1, [11] = 1, [20] = 2 }
local function resolve(at)
	local inst = INST_OF_MAP[at.map]
	if not inst then return nil end
	return { inst = inst, x = at.x / 10, y = at.y / 10 }
end

local function loc(map, x, y, enter)
	return { map = map, x = x, y = y, enter = enter }
end

-- A location with a label, as one entry of a list `at`.
local function named(label, map, x, y)
	return { map = map, x = x, y = y, label = label }
end

-- A presenter-shaped entry; each step is { index, label?, done?, ignored?, at? }.
local function entryOf(steps, at)
	local out = { id = "g1", at = at, steps = {} }
	for _, s in ipairs(steps) do
		out.steps[#out.steps + 1] = {
			index = s.index,
			label = s.label or ("Step " .. s.index),
			ignored = s.ignored,
			result = { done = s.done == true },
			at = s.at,
		}
	end
	return out
end

local function here(inst, x, y)
	return { instance = nil, point = inst and { inst = inst, x = x, y = y } or nil }
end

local goal = { id = "g1", name = "Goal One" }

describe("Directions.pickTarget", function()
	local D
	before_each(function() D = loadDirections() end)

	it("chooses the requested step directly", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 100, 100) },
			{ index = 2, at = loc(10, 5000, 5000) },
		})
		local t = D.pickTarget(goal, entry, {}, here(1, 10, 10), resolve, 2)
		assert.equal(2, t.index)
		assert.same(loc(10, 5000, 5000), t.at)
	end)

	it("returns nil for a requested step that is not open or has arrived", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 100, 100), done = true },
			{ index = 2, at = loc(10, 5000, 5000) },
			{ index = 3 },
		})
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 10, 10), resolve, 1))
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 10, 10), resolve, 3))
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 500, 500), resolve, 2))
	end)

	it("chooses the closest open step", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 9000, 9000) },
			{ index = 2, at = loc(10, 2000, 2000) },
			{ index = 3, at = loc(11, 5000, 5000) },
		})
		local t = D.pickTarget(goal, entry, {}, here(1, 100, 100), resolve, nil)
		assert.equal(2, t.index)
	end)

	it("breaks a distance tie by step index", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 3000, 1000) },
			{ index = 2, at = loc(10, 1000, 3000) },
		})
		-- Both are 200 yards from (100, 100) in x or y: 300 - 100.
		local t = D.pickTarget(goal, entry, {}, here(1, 100, 100), resolve, nil)
		assert.equal(1, t.index)
	end)

	it("skips done, hidden and unsupported steps", function()
		-- Step 2 is showif-hidden, so it is absent from entry.steps.
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000), done = true },
			{ index = 3, at = loc(10, 1100, 1100) },
			{ index = 4, at = loc(10, 9000, 9000) },
		})
		local t = D.pickTarget(goal, entry, { 3 }, here(1, 100, 100), resolve, nil)
		assert.equal(4, t.index)
	end)

	it("skips ignored steps", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000), ignored = true },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		local t = D.pickTarget(goal, entry, {}, here(1, 100, 100), resolve, nil)
		assert.equal(2, t.index)
	end)

	it("falls back to the goal-level at", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000), done = true },
			{ index = 2 },
		}, at)
		local t = D.pickTarget(goal, entry, {}, here(1, 100, 100), resolve, nil)
		assert.is_nil(t.index)
		assert.same(at, t.at)
	end)

	it("skips a location whose arrival rule is met", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000, 631) },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		local inside = { instance = 631, point = nil }
		local t = D.pickTarget(goal, entry, {}, inside, resolve, nil)
		assert.equal(2, t.index)
	end)

	it("returns nil with no candidate", function()
		assert.is_nil(D.pickTarget(goal, entryOf({}), {}, here(1, 0, 0), resolve, nil))
		local entry = entryOf({ { index = 1, at = loc(10, 1000, 1000), done = true } })
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil))
		-- Every open step has arrived, and the goal-level at is not used while a step is open.
		local arrived = entryOf({ { index = 1, at = loc(10, 1000, 1000) } }, loc(20, 1, 1))
		assert.is_nil(D.pickTarget(goal, arrived, {}, here(1, 100, 100), resolve, nil))
		-- A goal-level at that has arrived.
		local atEntry = entryOf({}, loc(10, 1000, 1000))
		assert.is_nil(D.pickTarget(goal, atEntry, {}, here(1, 100, 100), resolve, nil))
	end)

	it("ranks unplaceable and other-map locations after same-map ones", function()
		local entry = entryOf({
			{ index = 1, at = loc(99, 100, 100) },
			{ index = 2, at = loc(20, 100, 100) },
			{ index = 3, at = loc(10, 9000, 9000) },
		})
		-- Same-inst step 3 is far away but still wins.
		local t = D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil)
		assert.equal(3, t.index)
		-- Without a same-inst step, the others go in step order.
		local others = entryOf({
			{ index = 1, at = loc(20, 100, 100) },
			{ index = 2, at = loc(99, 100, 100) },
		})
		assert.equal(1, D.pickTarget(goal, others, {}, here(1, 0, 0), resolve, nil).index)
		local unplaceableFirst = entryOf({
			{ index = 1, at = loc(99, 100, 100) },
			{ index = 2, at = loc(20, 100, 100) },
		})
		assert.equal(1, D.pickTarget(goal, unplaceableFirst, {}, here(1, 0, 0), resolve, nil).index)
		-- With no player position every placeable location counts as "other": step order.
		local noPos = D.pickTarget(goal, entry, {}, here(nil), resolve, nil)
		assert.equal(1, noPos.index)
	end)

	it("can target an unplaceable location and never arrives at it by distance", function()
		local entry = entryOf({ { index = 1, at = loc(99, 100, 100) } })
		local t = D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil)
		assert.equal(1, t.index)
	end)

	-- canPlace(at): the client can put a user waypoint on the map of `at`. Map 11 refuses.
	local function canPlace(at) return at.map ~= 11 end

	it("canPlace: skips a target on a map that refuses a waypoint, even the closest one", function()
		local entry = entryOf({
			{ index = 1, at = loc(11, 2000, 2000) },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		assert.equal(1, D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil, nil).index)
		assert.equal(2, D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil, nil, canPlace).index)
	end)

	it("canPlace: returns nil when every open target is on a map that refuses a waypoint", function()
		local entry = entryOf({
			{ index = 1, at = loc(11, 100, 100) },
			{ index = 2, at = loc(11, 9000, 9000) },
		})
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil, nil, canPlace))
	end)

	it("canPlace: a requested step on a map that refuses a waypoint is not a target", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 2000, 2000) },
			{ index = 2, at = loc(11, 9000, 9000) },
		})
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, 2, nil, canPlace))
		assert.equal(1, D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, 1, nil, canPlace).index)
	end)

	it("canPlace: the goal-level at takes over when every open step is refused, if it can be placed", function()
		local steps = { { index = 1, at = loc(11, 2000, 2000) } }
		local placeable = entryOf(steps, loc(10, 4000, 4000))
		local t = D.pickTarget(goal, placeable, {}, here(1, 0, 0), resolve, nil, nil, canPlace)
		assert.is_nil(t.index)
		assert.same(loc(10, 4000, 4000), t.at)
		local refused = entryOf(steps, loc(11, 4000, 4000))
		assert.is_nil(D.pickTarget(goal, refused, {}, here(1, 0, 0), resolve, nil, nil, canPlace))
	end)

	it("canPlace: a step whose list at is on refused maps only is not a target (all refused)", function()
		local entry = entryOf({ { index = 1, at = { loc(11, 100, 100), loc(11, 9000, 9000) } } })
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil, nil, canPlace))
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, 1, nil, canPlace))
	end)

	it("targets the nearest location of a step's list at, labelled with that location's label", function()
		local list = { named("Far trainer", 10, 9000, 9000), named("Near trainer", 10, 1000, 1000) }
		local entry = entryOf({ { index = 1, at = list, label = "Learn" } })
		local t = D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil)
		assert.equal(1, t.index)
		assert.equal(list[2], t.at)
		assert.equal("Near trainer", D.labelFor(goal, entry, t))
		assert.equal(list[2], D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, 1).at)
		-- A location with no label: the step label, as today.
		local plain = entryOf({ { index = 1, at = { loc(10, 9000, 9000), loc(10, 1000, 1000) }, label = "Learn" } })
		assert.equal("Learn", D.labelFor(goal, plain, D.pickTarget(goal, plain, {}, here(1, 0, 0), resolve, nil)))
	end)

	it("falls back to the nearest location of a goal-level list at", function()
		local list = { named("Away", 20, 100, 100), named("Here", 10, 4000, 4000) }
		local entry = entryOf({}, list)
		local t = D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil)
		assert.is_nil(t.index)
		assert.equal(list[2], t.at)
		assert.equal("Here", D.labelFor(goal, entry, t))
	end)
end)

describe("Directions.arrived", function()
	local D
	before_each(function() D = loadDirections() end)

	it("arrives inside the enter instance", function()
		assert.is_true(D.arrived(loc(10, 1000, 1000, 631), { instance = 631 }, resolve))
		assert.is_false(D.arrived(loc(10, 1000, 1000, 631), { instance = 1 }, resolve))
		assert.is_false(D.arrived(loc(10, 1000, 1000, 631), {}, resolve))
	end)

	it("does not arrive by distance when enter is set", function()
		-- Standing on the spot, outside the instance.
		assert.is_false(D.arrived(loc(10, 1000, 1000, 631), here(1, 100, 100), resolve))
	end)

	it("arrives within 30 yards", function()
		assert.equal(30, D.ARRIVE_YARDS)
		assert.is_true(D.arrived(loc(10, 1000, 1000), here(1, 130, 100), resolve))
		assert.is_true(D.arrived(loc(10, 1000, 1000), here(1, 100, 100), resolve))
	end)

	it("does not arrive at 31 yards or on another inst", function()
		assert.is_false(D.arrived(loc(10, 1000, 1000), here(1, 131, 100), resolve))
		assert.is_false(D.arrived(loc(20, 1000, 1000), here(1, 100, 100), resolve))
	end)

	it("does not arrive when either point is missing", function()
		assert.is_false(D.arrived(loc(10, 1000, 1000), here(nil), resolve))
		assert.is_false(D.arrived(loc(99, 1000, 1000), here(1, 100, 100), resolve))
	end)

	it("arrives at a list at when the player is at any of its locations", function()
		local list = { named("First", 10, 9000, 9000), named("Second", 20, 1000, 1000) }
		assert.is_true(D.arrived(list, here(2, 100, 100), resolve))
		assert.is_true(D.arrived(list, here(1, 900, 900), resolve))
		assert.is_false(D.arrived(list, here(1, 100, 100), resolve))
		assert.is_false(D.arrived(list, here(nil), resolve))
	end)
end)

-- The closest location of an `at`: the rule in the multi-location design.
describe("Directions.nearest", function()
	local D
	before_each(function() D = loadDirections() end)

	-- canPlace(at): map 11 refuses a user waypoint.
	local function canPlace(at) return at.map ~= 11 end

	it("locations gives the list of an at", function()
		local one = loc(10, 1000, 1000)
		assert.same({ one }, D.locations(one))
		assert.equal(one, D.locations(one)[1])
		local list = { loc(10, 1, 1), loc(20, 2, 2) }
		assert.equal(list[1], D.locations(list)[1])
		assert.equal(list[2], D.locations(list)[2])
		assert.equal(2, #D.locations(list))
	end)

	it("picks the closest location on the player's inst over one earlier in the list", function()
		local list = {
			named("Far", 10, 9000, 9000),
			named("Other inst", 20, 10, 10),
			named("Near", 11, 2000, 2000),
		}
		assert.equal(list[3], D.nearest(list, here(1, 0, 0), resolve))
	end)

	it("keeps list order on a distance tie", function()
		local list = { named("A", 10, 3000, 1000), named("B", 10, 1000, 3000) }
		assert.equal(list[1], D.nearest(list, here(1, 100, 100), resolve))
	end)

	it("returns the first location when none is on the player's inst", function()
		local list = { named("Unplaceable", 99, 100, 100), named("Inst 2", 20, 100, 100) }
		assert.equal(list[1], D.nearest(list, here(1, 0, 0), resolve))
	end)

	it("returns the first location when the player has no point", function()
		local list = { named("Far", 10, 9000, 9000), named("Near", 10, 100, 100) }
		assert.equal(list[1], D.nearest(list, here(nil), resolve))
	end)

	it("drops the locations canPlace refuses", function()
		local list = { named("Refused", 11, 100, 100), named("Placeable", 10, 9000, 9000) }
		assert.equal(list[2], D.nearest(list, here(1, 0, 0), resolve, canPlace))
		assert.equal(list[2], D.nearest(list, here(nil), resolve, canPlace))
		assert.equal(list[1], D.nearest(list, here(1, 0, 0), resolve))
	end)

	it("returns nil when canPlace refuses every location", function()
		local list = { named("A", 11, 100, 100), named("B", 11, 9000, 9000) }
		assert.is_nil(D.nearest(list, here(1, 0, 0), resolve, canPlace))
		assert.is_nil(D.nearest(loc(11, 100, 100), here(1, 0, 0), resolve, canPlace))
	end)

	it("a single location returns itself", function()
		local one = loc(20, 1000, 1000)
		assert.equal(one, D.nearest(one, here(1, 0, 0), resolve))
		assert.equal(one, D.nearest(one, here(nil), resolve))
		assert.equal(one, D.nearest(one, here(2, 0, 0), resolve, canPlace))
		local lost = loc(99, 1, 1)
		assert.equal(lost, D.nearest(lost, here(1, 0, 0), resolve))
	end)
end)

describe("Directions.advance", function()
	local D
	before_each(function() D = loadDirections() end)

	local function routeTo(step)
		return {
			goalId = "g1",
			target = { index = step.index, at = step.at },
			leg = { { text = step.label or ("Step " .. step.index), at = step.at } },
		}
	end

	it("returns the same route while the target is open and not reached", function()
		local entry = entryOf({ { index = 1, at = loc(10, 5000, 5000) } })
		local route = routeTo(entry.steps[1])
		assert.equal(route, D.advance(route, goal, entry, {}, here(1, 100, 100), resolve))
	end)

	it("advances when the guided step becomes done", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 5000, 5000), done = true },
			{ index = 2, at = loc(10, 9000, 9000), label = "Second" },
		})
		local route = routeTo({ index = 1, at = loc(10, 5000, 5000) })
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)
		assert.equal("g1", nextRoute.goalId)
		assert.equal(2, nextRoute.target.index)
		assert.same({ { text = "Second", at = loc(10, 9000, 9000) } }, nextRoute.leg)
	end)

	it("advances when the guided step is no longer open", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 5000, 5000), ignored = true },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		local route = routeTo({ index = 1, at = loc(10, 5000, 5000) })
		assert.equal(2, D.advance(route, goal, entry, {}, here(1, 100, 100), resolve).target.index)
		-- Hidden: the step is absent from the entry.
		local hidden = entryOf({ { index = 2, at = loc(10, 9000, 9000) } })
		assert.equal(2, D.advance(route, goal, hidden, {}, here(1, 100, 100), resolve).target.index)
		-- Unsupported.
		local both = entryOf({
			{ index = 1, at = loc(10, 5000, 5000) },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		assert.equal(2, D.advance(route, goal, both, { 1 }, here(1, 100, 100), resolve).target.index)
	end)

	it("advances to the next closest location on arrival", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000) },
			{ index = 2, at = loc(10, 9000, 9000), label = "Far" },
			{ index = 3, at = loc(10, 3000, 3000), label = "Near" },
		})
		local route = routeTo(entry.steps[1])
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)
		assert.equal(3, nextRoute.target.index)
		assert.equal("Near", nextRoute.leg[1].text)
	end)

	it("keeps a guided step while it is open, even when the player stands at another step", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000) },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		local route = routeTo(entry.steps[2])
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)
		assert.equal(route.target, nextRoute.target)
		assert.equal(route.leg, nextRoute.leg)
	end)

	it("ends when no location is left", function()
		local entry = entryOf({ { index = 1, at = loc(10, 1000, 1000) } })
		local route = routeTo(entry.steps[1])
		assert.is_nil(D.advance(route, goal, entry, {}, here(1, 100, 100), resolve))
		local done = entryOf({ { index = 1, at = loc(10, 5000, 5000), done = true } })
		assert.is_nil(D.advance(route, goal, done, {}, here(1, 0, 0), resolve))
	end)

	it("labels a replanned step leg with the step label", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000), done = true },
			{ index = 2, at = loc(10, 9000, 9000), label = "Kill the boss" },
		})
		local route = routeTo({ index = 1, at = loc(10, 1000, 1000) })
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 0, 0), resolve)
		assert.equal("Kill the boss", nextRoute.leg[1].text)
	end)

	it("labels a replanned goal-level leg with the goal name", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({ { index = 1, at = loc(10, 1000, 1000), done = true } }, at)
		local route = routeTo({ index = 1, at = loc(10, 1000, 1000) })
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 0, 0), resolve)
		assert.is_nil(nextRoute.target.index)
		assert.equal("Goal One", nextRoute.leg[1].text)
		assert.same(at, nextRoute.leg[1].at)
	end)

	it("keeps a goal-level route until it is reached", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({}, at)
		local route = { goalId = "g1", target = { at = at }, leg = D.plan({ at = at }, "Goal One") }
		assert.equal(route, D.advance(route, goal, entry, {}, here(2, 0, 0), resolve))
		assert.is_nil(D.advance(route, goal, entry, {}, here(2, 400, 400), resolve))
	end)

	-- canPlace(at): map 11 refuses a user waypoint.
	local function canPlace(at) return at.map ~= 11 end

	it("canPlace: skips a later target on a map that refuses a waypoint", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000), done = true },
			{ index = 2, at = loc(11, 2000, 2000), label = "Refused" },
			{ index = 3, at = loc(10, 9000, 9000), label = "Placeable" },
		})
		local route = routeTo({ index = 1, at = loc(10, 1000, 1000) })
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 0, 0), resolve, canPlace)
		assert.equal(3, nextRoute.target.index)
		assert.equal("Placeable", nextRoute.leg[1].text)
	end)

	it("canPlace: ends the route when every remaining open target is on a map that refuses a waypoint", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000), done = true },
			{ index = 2, at = loc(11, 2000, 2000) },
		})
		local route = routeTo({ index = 1, at = loc(10, 1000, 1000) })
		assert.is_nil(D.advance(route, goal, entry, {}, here(1, 0, 0), resolve, canPlace))
	end)

	it("canPlace: a goal-level route stays while the open steps are all on refused maps", function()
		local at = loc(10, 4000, 4000)
		local entry = entryOf({ { index = 1, at = loc(11, 5000, 5000) } }, at)
		local route = { goalId = "g1", target = { at = at }, leg = D.plan({ at = at }, "Goal One"), reached = {} }
		assert.equal(route, D.advance(route, goal, entry, {}, here(1, 0, 0), resolve, canPlace))
		-- Without the predicate it gives way to the step, as before.
		assert.equal(1, D.advance(route, goal, entry, {}, here(1, 0, 0), resolve).target.index)
	end)

	it("re-picks the nearest location of a list at when the player changes inst", function()
		local list = { named("East", 10, 5000, 5000), named("West", 20, 5000, 5000) }
		local entry = entryOf({ { index = 1, at = list, label = "Train" } })
		local route = { goalId = "g1", target = { index = 1, at = list[1] },
			leg = D.plan({ index = 1, at = list[1] }, "East"), reached = {} }
		-- Still on inst 1: the same route.
		assert.equal(route, D.advance(route, goal, entry, {}, here(1, 100, 100), resolve))
		-- On inst 2: the West location, with a fresh leg.
		local nextRoute = D.advance(route, goal, entry, {}, here(2, 100, 100), resolve)
		assert.equal(1, nextRoute.target.index)
		assert.equal(list[2], nextRoute.target.at)
		assert.equal("West", nextRoute.leg[1].text)
		assert.equal(list[2], nextRoute.leg[1].at)
		assert.same({}, nextRoute.reached)
		-- The next tick on inst 2 keeps the re-picked route.
		assert.equal(nextRoute, D.advance(nextRoute, goal, entry, {}, here(2, 100, 100), resolve))
	end)

	it("arrived at another location of the list: never guides to a second location of that step", function()
		local list = { named("A", 10, 5000, 5000), named("B", 20, 1000, 1000) }
		local route = { goalId = "g1", target = { index = 1, at = list[1] },
			leg = D.plan({ index = 1, at = list[1] }, "A"), reached = {} }
		-- With another step open, the route moves to it.
		local entry = entryOf({
			{ index = 1, at = list },
			{ index = 2, at = loc(20, 9000, 9000), label = "Next" },
		})
		local moved = D.advance(route, goal, entry, {}, here(2, 100, 100), resolve)
		assert.equal(2, moved.target.index)
		assert.equal("Next", moved.leg[1].text)
		-- With no other step, the route ends.
		local alone = entryOf({ { index = 1, at = list } })
		assert.is_nil(D.advance(route, goal, alone, {}, here(2, 100, 100), resolve))
		-- The location the player stands at is on a refused map, so it is never the nearest.
		local refusedHere = { named("A", 10, 9000, 9000), named("B", 11, 1000, 1000) }
		local guided = { goalId = "g1", target = { index = 1, at = refusedHere[1] },
			leg = D.plan({ index = 1, at = refusedHere[1] }, "A"), reached = {} }
		local refusedEntry = entryOf({ { index = 1, at = refusedHere } })
		assert.is_nil(D.advance(guided, goal, refusedEntry, {}, here(1, 100, 100), resolve, canPlace))
	end)
end)

describe("Directions reached memory", function()
	local D
	before_each(function() D = loadDirections() end)

	local function twoSteps()
		return entryOf({
			{ index = 1, at = loc(10, 1000, 1000), label = "A" },
			{ index = 2, at = loc(10, 9000, 9000), label = "B" },
		})
	end

	local function routeTo(step, reached)
		return {
			goalId = "g1",
			target = { index = step.index, at = step.at },
			leg = { { text = step.label, at = step.at } },
			reached = reached,
		}
	end

	it("a reached location is not chosen again while the route lasts", function()
		local entry = twoSteps()
		-- Neither step is ever done: a waypoint step is open again as soon as the player walks off.
		local route = routeTo(entry.steps[1], {})
		local atA = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)
		assert.equal(2, atA.target.index)
		assert.same({ [1] = true }, atA.reached)
		-- At B, step A is open and the player is elsewhere, but A was reached: the route ends.
		assert.is_nil(D.advance(atA, goal, entry, {}, here(1, 900, 900), resolve))
	end)

	it("advance does not change the reached set of the route it was given", function()
		local entry = twoSteps()
		local reached = {}
		D.advance(routeTo(entry.steps[1], reached), goal, entry, {}, here(1, 100, 100), resolve)
		assert.same({}, reached)
	end)

	it("a route without a reached set starts with an empty one", function()
		local entry = twoSteps()
		local nextRoute = D.advance(routeTo(entry.steps[1], nil), goal, entry, {}, here(1, 100, 100), resolve)
		assert.same({ [1] = true }, nextRoute.reached)
	end)

	it("pickTarget skips a reached step and a reached goal-level at", function()
		local entry = twoSteps()
		assert.equal(2, D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil, { [1] = true }).index)
		assert.is_nil(D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil, { [1] = true, [2] = true }))
		local atEntry = entryOf({}, loc(20, 4000, 4000))
		assert.is_nil(D.pickTarget(goal, atEntry, {}, here(1, 0, 0), resolve, nil, { at = true }))
		assert.is_not_nil(D.pickTarget(goal, atEntry, {}, here(1, 0, 0), resolve, nil, {}))
	end)

	it("a goal-level route gives way to an open step location", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({ { index = 1, at = loc(10, 5000, 5000), label = "Step" } }, at)
		local route = { goalId = "g1", target = { at = at }, leg = D.plan({ at = at }, "Goal One"), reached = {} }
		local nextRoute = D.advance(route, goal, entry, {}, here(2, 0, 0), resolve)
		assert.equal(1, nextRoute.target.index)
		assert.equal("Step", nextRoute.leg[1].text)
	end)

	it("a goal-level route stays when the open step locations were all reached", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({ { index = 1, at = loc(10, 5000, 5000) } }, at)
		local route = { goalId = "g1", target = { at = at }, leg = D.plan({ at = at }, "Goal One"), reached = { [1] = true } }
		assert.equal(route, D.advance(route, goal, entry, {}, here(2, 0, 0), resolve))
	end)

	it("a reached goal-level at ends the route", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({}, at)
		local route = { goalId = "g1", target = { at = at }, leg = D.plan({ at = at }, "Goal One"), reached = {} }
		assert.is_nil(D.advance(route, goal, entry, {}, here(2, 400, 400), resolve))
	end)

	it("a goal-level route stays while an open step location is under the player", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({ { index = 1, at = loc(10, 1000, 1000) } }, at)
		local route = { goalId = "g1", target = { at = at }, leg = D.plan({ at = at }, "Goal One"), reached = {} }
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)
		assert.equal(route.target, nextRoute.target)
		assert.same({ [1] = true }, nextRoute.reached)
	end)

	it("arrivedLocations lists the open locations whose arrival rule is met", function()
		local at = loc(10, 1000, 1000)
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000) },
			{ index = 2, at = loc(10, 9000, 9000) },
			{ index = 3, at = loc(10, 1000, 1000), done = true },
			{ index = 4, at = loc(10, 1000, 1000, 631) },
		}, at)
		assert.same({ [1] = true, at = true }, D.arrivedLocations(goal, entry, {}, here(1, 100, 100), resolve))
		assert.same({}, D.arrivedLocations(goal, entry, {}, here(1, 500, 500), resolve))
		assert.same({ [4] = true }, D.arrivedLocations(goal, entryOf({ entry.steps[4] }), {},
			{ instance = 631 }, resolve))
	end)

	it("advance records an open location the player passes through while guided elsewhere", function()
		local entry = twoSteps()
		local route = routeTo(entry.steps[2], {})
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)   -- at A, guided to B
		assert.equal(route.target, nextRoute.target)
		assert.equal(route.leg, nextRoute.leg)
		assert.same({ [1] = true }, nextRoute.reached)
		assert.same({}, route.reached)
	end)

	it("a route does not send the player back to a location it passed through", function()
		local entry = twoSteps()
		local route = routeTo(entry.steps[2], {})
		-- The player walks through A on the way to B, then on to B. Neither step is ever done.
		route = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)
		route = D.advance(route, goal, entry, {}, here(1, 500, 500), resolve)
		assert.equal(2, route.target.index)
		-- At B, step A is open again, but the route passed it: the route ends.
		assert.is_nil(D.advance(route, goal, entry, {}, here(1, 900, 900), resolve))
	end)

	it("advance returns the same route when it reaches no new location", function()
		local entry = twoSteps()
		local route = routeTo(entry.steps[2], { [1] = true })
		assert.equal(route, D.advance(route, goal, entry, {}, here(1, 100, 100), resolve))
		assert.equal(route, D.advance(route, goal, entry, {}, here(1, 500, 500), resolve))
	end)

	it("advance records a goal-level at the player passes through", function()
		local entry = entryOf({ { index = 1, at = loc(10, 9000, 9000) } }, loc(10, 1000, 1000))
		local route = routeTo(entry.steps[1], {})
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 100, 100), resolve)
		assert.equal(route.target, nextRoute.target)
		assert.same({ at = true }, nextRoute.reached)
	end)

	it("advance does not record a done, ignored or unsupported step the player stands at", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000), done = true },
			{ index = 2, at = loc(10, 1000, 1000), ignored = true },
			{ index = 3, at = loc(10, 1000, 1000) },
			{ index = 4, at = loc(10, 9000, 9000) },
		})
		local route = routeTo(entry.steps[4], {})
		assert.equal(route, D.advance(route, goal, entry, { 3 }, here(1, 100, 100), resolve))
	end)
end)

describe("Directions resolve cost", function()
	local D
	before_each(function() D = loadDirections() end)

	local function counting()
		local calls = {}
		return calls, function(at)
			calls[at] = (calls[at] or 0) + 1
			return resolve(at)
		end
	end

	it("pickTarget resolves each target once", function()
		local calls, counted = counting()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000) },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		D.pickTarget(goal, entry, {}, here(1, 0, 0), counted, nil)
		assert.equal(1, calls[entry.steps[1].at])
		assert.equal(1, calls[entry.steps[2].at])
	end)

	it("advance resolves each target once", function()
		local calls, counted = counting()
		local entry = entryOf({
			{ index = 1, at = loc(10, 1000, 1000) },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		local route = { goalId = "g1", target = { index = 1, at = entry.steps[1].at },
			leg = {}, reached = {} }
		local nextRoute = D.advance(route, goal, entry, {}, here(1, 100, 100), counted)
		assert.equal(2, nextRoute.target.index)
		assert.equal(1, calls[entry.steps[1].at])
		assert.equal(1, calls[entry.steps[2].at])
	end)

	it("memoize resolves a location once and remembers an unplaceable one", function()
		local calls, counted = counting()
		local memo = D.memoize(counted)
		local at, lost = loc(10, 1000, 1000), loc(99, 1, 1)
		assert.same(resolve(at), memo(at))
		memo(at)
		assert.is_nil(memo(lost))
		assert.is_nil(memo(lost))
		assert.equal(1, calls[at])
		assert.equal(1, calls[lost])
	end)
end)

describe("Directions.advance with a step that has no result yet", function()
	local D
	before_each(function() D = loadDirections() end)

	it("keeps a goal-level route instead of choosing a step that may be done", function()
		local at = loc(20, 4000, 4000)
		local entry = entryOf({ { index = 1, at = loc(10, 5000, 5000), done = true } }, at)
		entry.steps[1].result = nil          -- the engine restarted: no pass has run yet
		local route = { goalId = "g1", target = { at = at }, leg = D.plan({ at = at }, "Goal One"), reached = {} }
		assert.equal(route, D.advance(route, goal, entry, {}, here(2, 0, 0), resolve))
	end)

	it("keeps a step route while another step has no result yet", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 5000, 5000), done = true },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		entry.steps[2].result = nil
		local route = { goalId = "g1", target = { index = 1, at = entry.steps[1].at }, leg = {}, reached = {} }
		assert.equal(route, D.advance(route, goal, entry, {}, here(1, 0, 0), resolve))
	end)

	it("advances again once every result is back", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 5000, 5000), done = true },
			{ index = 2, at = loc(10, 9000, 9000) },
		})
		local route = { goalId = "g1", target = { index = 1, at = entry.steps[1].at }, leg = {}, reached = {} }
		assert.equal(2, D.advance(route, goal, entry, {}, here(1, 0, 0), resolve).target.index)
	end)

	it("ignores an ignored or unsupported step that has no result", function()
		local entry = entryOf({
			{ index = 1, at = loc(10, 5000, 5000), done = true },
			{ index = 2, at = loc(10, 9000, 9000), ignored = true },
			{ index = 3, at = loc(10, 9500, 9500) },
		})
		entry.steps[2].result = nil
		entry.steps[3].result = nil
		local route = { goalId = "g1", target = { index = 1, at = entry.steps[1].at }, leg = {}, reached = {} }
		assert.is_nil(D.advance(route, goal, entry, { 3 }, here(1, 0, 0), resolve))
	end)
end)

describe("Directions.plan", function()
	it("returns the destination as the only leg", function()
		local D = loadDirections()
		local at = loc(10, 1000, 1000)
		assert.same({ { text = "Go here", at = at } }, D.plan({ index = 2, at = at }, "Go here"))
	end)
end)

-- ===========================================================================
-- ns.Goals.DirectionsAdapter: the game calls, the marker, TomTom and the ticker.
-- The WoW APIs are stubbed on _G after mock.install(); Engine is a recorder.
-- World model: map 10 and 11 are inst 1, map 20 is inst 2, map 99 cannot be
-- placed. A map is 1000 yards wide, so a coordinate of 1000 is 100 yards.
-- ===========================================================================

local ADAPTER_FILES = {
	"core/util.lua", "goals/registry.lua", "goals/store.lua", "goals/substrate.lua",
	"goals/offline.lua", "goals/season.lua", "goals/presenter.lua", "goals/links.lua", "goals/directions.lua",
	"goals/directions_adapter.lua", "goals/evaluators/flag.lua", "goals/evaluators/waypoint.lua",
}

local GAME_GLOBALS = {
	"UnitPosition", "GetInstanceInfo", "UiMapPoint", "CreateVector2D", "C_SuperTrack", "TomTom",
	"UnitName", "GetRealmName", "UnitLevel", "UnitClass", "TiWDB",
}

-- opts.noMarkerApi: leave C_Map.SetUserWaypoint out. opts.noSuperTrack: leave C_SuperTrack out.
-- opts.noCanSet: leave C_Map.CanSetUserWaypointOnMap out.
local function adapterHarness(opts)
	opts = opts or {}
	local mock = dofile("tests/wow_mock.lua")
	mock.install()
	_G.TiWDB = nil
	_G.UnitName = function() return "Main" end
	_G.GetRealmName = function() return "Realm" end
	_G.UnitLevel = function() return 80 end
	_G.UnitClass = function() return "Mage", "MAGE" end

	local game = {
		player = nil,                       -- { x, y, inst } in yards, or nil (no position)
		instanceType = "none", instanceID = 2601,
		waypoint = nil, superTracked = false, setCalls = 0, clearCalls = 0,
		mapPos = nil,                       -- { x, y } fractions for GetPlayerMapPosition
		unsettable = {},                    -- { [map] = true }: maps C_Map.CanSetUserWaypointOnMap refuses
		tomtom = { added = {}, removed = {} },
	}
	if not opts.noMarkerApi then
		_G.C_Map.SetUserWaypoint = function(point)
			game.setCalls = game.setCalls + 1
			game.waypoint = point
			return true
		end
	end
	_G.C_Map.CanSetUserWaypointOnMap = nil
	if not opts.noCanSet then
		_G.C_Map.CanSetUserWaypointOnMap = function(map) return not game.unsettable[map] end
	end
	_G.C_Map.ClearUserWaypoint = function() game.clearCalls = game.clearCalls + 1; game.waypoint = nil end
	_G.C_Map.GetWorldPosFromMapPos = function(map, v)
		local inst = INST_OF_MAP[map]
		if not inst then return nil end
		return inst, { x = v.x * 1000, y = v.y * 1000 }
	end
	_G.C_Map.GetPlayerMapPosition = function() return game.mapPos end
	-- Map ancestry: 10 continent, 100 and 101 zones, 500 a micro map inside zone 100.
	game.maps = {
		[10] = { mapType = 2, parentMapID = 0 },
		[100] = { mapType = 3, parentMapID = 10 },
		[101] = { mapType = 3, parentMapID = 10 },
		[500] = { mapType = 5, parentMapID = 100 },
	}
	_G.C_Map.GetMapInfo = function(id) return game.maps[id] end
	_G.Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }
	mock.mapID = 100
	_G.C_SuperTrack = nil
	if not opts.noSuperTrack then
		_G.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) game.superTracked = on end }
	end
	_G.UiMapPoint = { CreateFromCoordinates = function(map, x, y)
		return { uiMapID = map, position = { x = x, y = y } }
	end }
	_G.CreateVector2D = function(x, y) return { x = x, y = y } end
	_G.UnitPosition = function()
		if not game.player then return nil end
		return game.player.x, game.player.y, 0, game.player.inst
	end
	_G.GetInstanceInfo = function()
		return "Name", game.instanceType, 0, "", 0, 0, false, game.instanceID
	end
	_G.TomTom = nil

	local ns = {}
	ns.charKey = function() return "Main-Realm" end
	for _, f in ipairs(ADAPTER_FILES) do assert(loadfile(f))("TiW", ns) end
	mock.fireEvent("ADDON_LOADED", "TiW")
	mock.baseFrames = #mock.frames

	-- Engine recorder. viewModel builds the flat rows for every active goal from the
	-- Store; env.done["<id>:<index>"] marks a step done.
	local env = { done = {}, rerenders = 0, dirtied = {}, vmGoals = {} }
	ns.Goals.Engine = {
		viewModel = function(goalId)
			env.vmGoals[#env.vmGoals + 1] = goalId or "all"
			local rows = {}
			for _, rec in ipairs(ns.Goals.Store.list()) do
				if rec.state.active and (goalId == nil or rec.id == goalId) then
					for i, step in ipairs(rec.goal.steps) do
						rows[#rows + 1] = { id = rec.id, index = i, label = step.label,
							result = { done = env.done[rec.id .. ":" .. i] == true } }
					end
				end
			end
			return rows
		end,
		rerender = function() env.rerenders = env.rerenders + 1 end,
		markDirtyFor = function(name) env.dirtied[#env.dirtied + 1] = name end,
	}
	return ns, mock, game, env
end

-- A fake TomTom with the two calls the adapter uses.
local function installTomTom(game)
	local tt = {}
	-- Like TomTom: the same map, x, y and title give back the waypoint that exists.
	local byKey = {}
	function tt:AddWaypoint(map, x, y, o)
		local key = table.concat({ map, x, y, o and o.title or "" }, "|")
		if byKey[key] then return byKey[key] end
		local uid = { map, x, y, title = o and o.title, opts = o }
		byKey[key] = uid
		game.tomtom.added[#game.tomtom.added + 1] = uid
		return uid
	end
	function tt:RemoveWaypoint(uid) game.tomtom.removed[#game.tomtom.removed + 1] = uid end
	_G.TomTom = tt
	return tt
end

-- steps: array of { at, label?, real? }. A real step is a flag step, the others are waypoints.
local function installGoal(ns, id, steps, at)
	local g = { v = 1, id = id, rev = 1, name = "Goal " .. id, scope = "perchar", at = at, steps = {} }
	for i, s in ipairs(steps) do
		g.steps[i] = {
			label = s.label or ("Step " .. i),
			evaluator = s.real and "flag" or "waypoint",
			params = s.real and { quest = 1 } or {},
			at = s.at,
		}
	end
	assert.equal("installed", ns.Goals.Store.install(g))
	return g
end

local function liveTimers(mock)
	local n = 0
	for _, t in ipairs(mock.timers) do
		if not t.cancelled then n = n + 1 end
	end
	return n
end

local function onUpdateScripts(mock)
	local n = 0
	for _, f in ipairs(mock.frames) do
		if f._scripts.OnUpdate then n = n + 1 end
	end
	return n
end

-- Events on frames created after the harness loaded: the adapter's own frame.
local function registeredEvents(mock)
	local seen = {}
	for i = mock.baseFrames + 1, #mock.frames do
		for ev in pairs(mock.frames[i]._events) do seen[ev] = true end
	end
	return seen
end

describe("DirectionsAdapter", function()
	after_each(function()
		for _, name in ipairs(GAME_GLOBALS) do _G[name] = nil end
	end)

	it("the adapter is absent without the marker API", function()
		local ns, mock = adapterHarness({ noMarkerApi = true })
		assert.is_nil(ns.Goals.DirectionsAdapter)
		-- Nothing of the module runs: no timer, and no frame beyond the Store's own.
		assert.equal(0, liveTimers(mock))
		assert.equal(0, onUpdateScripts(mock))
		local ns2, mock2 = adapterHarness({ noSuperTrack = true })
		assert.is_nil(ns2.Goals.DirectionsAdapter)
		assert.equal(0, liveTimers(mock2))
		assert.equal(0, onUpdateScripts(mock2))
		assert.equal(mock2.baseFrames, #mock2.frames)
		local ns3 = adapterHarness({ noCanSet = true })
		assert.is_nil(ns3.Goals.DirectionsAdapter)
	end)

	it("the adapter is present with the marker API", function()
		local ns = adapterHarness()
		assert.is_table(ns.Goals.DirectionsAdapter)
	end)

	describe("position", function()
		it("here reads the player position and no instance in the open world", function()
			local ns, _, game = adapterHarness()
			game.player = { x = 12.5, y = 40, inst = 1 }
			local h = ns.Goals.DirectionsAdapter.here()
			assert.same({ inst = 1, x = 12.5, y = 40 }, h.point)
			assert.is_nil(h.instance)
		end)

		it("here has no point and the instance id inside an instance", function()
			local ns, _, game = adapterHarness()
			game.player = nil
			game.instanceType, game.instanceID = "raid", 631
			local h = ns.Goals.DirectionsAdapter.here()
			assert.is_nil(h.point)
			assert.equal(631, h.instance)
		end)

		it("resolve maps a location to a point in yards, and nil for a map it cannot place", function()
			local ns = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			local p = A.resolve(loc(10, 5380, 8710))
			assert.equal(1, p.inst)
			assert.near(538, p.x, 1e-6)
			assert.near(871, p.y, 1e-6)
			assert.equal(2, A.resolve(loc(20, 1000, 2000)).inst)
			assert.is_nil(A.resolve(loc(99, 100, 100)))
		end)

		it("arrivedNow follows the 30 yard rule and the enter rule", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 100, y = 100, inst = 1 }
			assert.is_true(A.arrivedNow(loc(10, 1000, 1000)))
			game.player = { x = 131, y = 100, inst = 1 }
			assert.is_false(A.arrivedNow(loc(10, 1000, 1000)))
			game.player = nil
			game.instanceType, game.instanceID = "raid", 631
			assert.is_true(A.arrivedNow(loc(10, 1000, 1000, 631)))
			assert.is_false(A.arrivedNow(loc(10, 1000, 1000, 632)))
		end)

		it("hereText prints map, x, y and enter", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			mock.mapID = 118
			game.mapPos = { x = 0.538, y = 0.871 }
			assert.equal("at = { map = 118, x = 5380, y = 8710 }", A.hereText())
		end)

		it("hereText inside an instance prints only enter and says where to take the rest", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			mock.mapID = 118
			game.mapPos = { x = 0.538, y = 0.871 }
			game.instanceType, game.instanceID = "raid", 631
			local text = A.hereText()
			assert.equal("enter = 631", text:match("^enter = %d+"))
			assert.is_nil(text:find("map =", 1, true))
			assert.is_nil(text:find("x =", 1, true))
			assert.truthy(text:find("outside", 1, true))
		end)

		it("hereText inside an instance needs no map position", function()
			local ns, mock, game = adapterHarness()
			mock.mapID = nil
			game.mapPos = nil
			game.instanceType, game.instanceID = "party", 2601
			assert.equal("enter = 2601", ns.Goals.DirectionsAdapter.hereText():match("^enter = %d+"))
		end)

		it("hereText says so when the map position is unreadable", function()
			local ns, mock, game = adapterHarness()
			mock.mapID = 118
			game.mapPos = nil
			assert.equal("no map position here", ns.Goals.DirectionsAdapter.hereText())
			mock.mapID = nil
			assert.equal("no map position here", ns.Goals.DirectionsAdapter.hereText())
		end)
	end)

	describe("route lifecycle", function()
		it("no timer and no OnUpdate before start", function()
			local ns, mock = adapterHarness()
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			assert.equal(0, liveTimers(mock))
			assert.equal(0, onUpdateScripts(mock))
			assert.is_nil(ns.Goals.DirectionsAdapter.active())
		end)

		it("no timer and no OnUpdate after stop", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			assert.is_true(A.start("g1"))
			assert.equal(1, liveTimers(mock))      -- the 0.5 s arrival ticker, and nothing else
			assert.equal(0, onUpdateScripts(mock)) -- never an OnUpdate
			assert.is_true(registeredEvents(mock).ZONE_CHANGED_NEW_AREA)
			assert.is_true(registeredEvents(mock).PLAYER_ENTERING_WORLD)
			A.stop()
			assert.equal(0, liveTimers(mock))
			assert.equal(0, onUpdateScripts(mock))
			assert.same({}, registeredEvents(mock))
			assert.is_nil(A.active())
		end)

		it("start sets the marker and super-tracks it", function()
			local ns, _, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 2500), label = "Boss" } })
			assert.is_true(A.start("g1"))
			assert.equal(10, game.waypoint.uiMapID)
			assert.equal(0.5, game.waypoint.position.x)
			assert.equal(0.25, game.waypoint.position.y)
			assert.is_true(game.superTracked)
			local route = A.active()
			assert.equal("g1", route.goalId)
			assert.equal(1, route.target.index)
			assert.equal("Boss", route.leg[1].text)
			assert.equal(1, env.rerenders)
		end)

		it("start marks the nearest location of a list at and moves the marker when it changes", function()
			local ns, _, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", {
				{ at = { named("Far", 10, 9000, 9000), named("Near", 11, 2000, 2000), named("Away", 20, 5000, 5000) },
					label = "Learn" },
			})
			assert.equal(11, A.nearest(ns.Goals.Store.get("g1").goal.steps[1].at).map)
			assert.is_true(A.start("g1"))
			assert.equal(11, game.waypoint.uiMapID)
			assert.equal("Near", A.active().leg[1].text)
			assert.equal("Go: Near", game.tomtom.added[1].title)
			game.player = { x = 0, y = 0, inst = 2 }
			A.tick()
			assert.equal(20, game.waypoint.uiMapID)
			assert.equal("Away", A.active().leg[1].text)
			assert.equal(1, A.active().target.index)
			assert.equal(2, env.rerenders)
		end)

		it("nearest names the closest location even on a map that refuses a waypoint", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			game.unsettable[11] = true
			local at = { named("Far", 10, 9000, 9000), named("Near", 11, 2000, 2000) }
			assert.equal("Near", A.nearest(at).label)
			game.unsettable[10] = true
			assert.equal("Near", A.nearest(at).label)
		end)

		it("start guides to the requested step", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000) }, { at = loc(10, 9000, 9000) } })
			assert.is_true(A.start("g1", 2))
			assert.equal(2, A.active().target.index)
			assert.equal(0.9, game.waypoint.position.x)
		end)

		it("start returns false with no target and sets nothing", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) }, { real = true } })
			env.done["g1:1"] = true
			assert.is_false(A.start("g1"))
			assert.is_false(A.start("g1", 2))           -- step 2 has no location
			assert.is_false(A.start("missing"))
			assert.is_nil(game.waypoint)
			assert.is_false(game.superTracked)
			assert.equal(0, liveTimers(mock))
			assert.is_nil(A.active())
		end)

		it("start returns false for a goal that is not active", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			ns.Goals.Store.setActive("g1", false)
			assert.is_false(A.start("g1"))
		end)

		it("start adds a TomTom waypoint only when TomTom is loaded, checked at call time", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 2500), label = "Boss" } })
			-- TomTom is absent when the adapter loads and at the first start.
			assert.is_false(A.hasTomTom())
			assert.is_true(A.start("g1"))
			assert.is_not_nil(game.waypoint)
			assert.equal(0, #game.tomtom.added)
			A.stop()
			-- TomTom loads later: the next start sees it.
			installTomTom(game)
			assert.is_true(A.hasTomTom())
			assert.is_true(A.start("g1"))
			assert.equal(1, #game.tomtom.added)
			local uid = game.tomtom.added[1]
			assert.equal(10, uid[1])
			assert.equal(0.5, uid[2])
			assert.equal(0.25, uid[3])
			assert.equal("Go: Boss", uid.title)
			assert.is_false(uid.opts.persistent)
			assert.is_true(uid.opts.silent)
			assert.is_true(uid.opts.crazy)
			-- TomTom goes away: checked per call again.
			_G.TomTom = nil
			assert.is_false(A.hasTomTom())
		end)

		it("a TomTom with only AddWaypoint is not used", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			_G.TomTom = { AddWaypoint = function() return {} end }
			assert.is_false(A.hasTomTom())
			assert.is_true(A.start("g1"))
			assert.is_not_nil(game.waypoint)
		end)

		it("stop clears marker and TomTom", function()
			local ns, _, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			assert.is_true(A.start("g1"))
			local uid = game.tomtom.added[1]
			env.rerenders = 0
			A.stop()
			assert.is_nil(game.waypoint)
			assert.is_false(game.superTracked)
			assert.same({ uid }, game.tomtom.removed)
			assert.is_nil(A.active())
			assert.equal(1, env.rerenders)
		end)

		it("start reports why it found nothing to guide to", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { real = true } })
			local ok, why = A.start("g1")
			assert.is_false(ok)
			assert.equal("none", why)
		end)

		it("start refuses a map that cannot hold a waypoint and changes nothing", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			installGoal(ns, "g2", { { at = loc(20, 4000, 4000) } })
			game.unsettable[20] = true
			local own = { uiMapID = 99, position = { x = 0.1, y = 0.1 } }
			game.waypoint = own
			local ok, why = A.start("g2")
			assert.is_false(ok)
			assert.equal("map", why)
			-- The player's own waypoint stays, nothing is set or cleared, no route begins.
			assert.equal(own, game.waypoint)
			assert.equal(0, game.setCalls)
			assert.equal(0, game.clearCalls)
			assert.equal(0, #game.tomtom.added)
			assert.is_nil(A.active())
			assert.equal(0, liveTimers(mock))
			assert.equal(0, env.rerenders)
			-- A route that is running keeps running.
			game.unsettable[20] = nil
			assert.is_true(A.start("g1"))
			game.unsettable[20] = true
			local sets = game.setCalls
			ok, why = A.start("g2")
			assert.is_false(ok)
			assert.equal("map", why)
			assert.equal("g1", A.active().goalId)
			assert.equal(sets, game.setCalls)
			assert.equal(1, liveTimers(mock))
		end)

		it("a requested step on a map that cannot hold a waypoint is refused too", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000) }, { at = loc(20, 4000, 4000) } })
			game.unsettable[20] = true
			local ok, why = A.start("g1", 2)
			assert.is_false(ok)
			assert.equal("map", why)
			assert.is_true(A.start("g1", 1))
		end)

		it("the route waypoint has its own title, so stop leaves a Show all pin alone", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", { { at = loc(10, 5000, 2500), label = "Boss" } })
			assert.equal(1, A.showAll("g1"))
			local pin = game.tomtom.added[1]
			assert.is_true(A.start("g1"))
			assert.equal(2, #game.tomtom.added)
			local routeUid = game.tomtom.added[2]
			assert.not_equal(pin, routeUid)
			A.stop()
			assert.same({ routeUid }, game.tomtom.removed)
		end)

		it("the TomTom title is plain text with a token shown as its name", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			ns.Goals.Links.resolvers.item = function(id)
				return "|T134:0|t |cffa335ee|Hitem:" .. id .. "|h[Sprocket]|h|r", true
			end
			installGoal(ns, "g1", { { at = loc(10, 5000, 2500), label = "Bring [item=12844] to the vendor" } })
			assert.is_true(A.start("g1"))
			assert.equal("Go: Bring Sprocket to the vendor", game.tomtom.added[1].title)
			-- The leg keeps the text as written: the HUD renders it.
			assert.equal("Bring [item=12844] to the vendor", A.active().leg[1].text)
		end)

		it("stop with no route leaves the player's own marker alone", function()
			local ns, _, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.waypoint = { uiMapID = 10, position = { x = 0.1, y = 0.1 } }
			A.stop()
			assert.is_not_nil(game.waypoint)
			assert.equal(0, game.clearCalls)
			assert.equal(0, env.rerenders)
		end)

		it("a second start replaces the first", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000) }, { at = loc(10, 9000, 9000) } })
			installGoal(ns, "g2", { { at = loc(20, 4000, 4000) } })
			assert.is_true(A.start("g1", 1))
			local first = game.tomtom.added[1]
			assert.is_true(A.start("g2"))
			assert.equal("g2", A.active().goalId)
			assert.equal(20, game.waypoint.uiMapID)
			assert.is_true(game.superTracked)
			assert.same({ first }, game.tomtom.removed)
			assert.equal(2, #game.tomtom.added)
			-- One ticker, one set of events.
			assert.equal(1, liveTimers(mock))
			A.stop()
			assert.same({ game.tomtom.added[2] }, { game.tomtom.removed[2] })
			assert.equal(0, liveTimers(mock))
		end)

		it("start skips a nearer target on a map that refuses a waypoint", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(11, 1000, 1000) }, { at = loc(10, 9000, 9000) } })
			game.unsettable[11] = true
			assert.is_true(A.start("g1"))
			assert.equal(2, A.active().target.index)
			assert.equal(10, game.waypoint.uiMapID)
		end)

		it("start says map only when open targets exist and every one is on a refusing map", function()
			local ns, _, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(11, 1000, 1000) }, { at = loc(11, 9000, 9000) }, { real = true } })
			game.unsettable[11] = true
			local ok, why = A.start("g1")
			assert.is_false(ok)
			assert.equal("map", why)
			-- A refusing map whose step is done leaves nothing to guide to: none, not map.
			env.done["g1:1"], env.done["g1:2"] = true, true
			ok, why = A.start("g1")
			assert.is_false(ok)
			assert.equal("none", why)
		end)
	end)

	describe("tick", function()
		it("tick moves to the next location on arrival", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", {
				{ at = loc(10, 1000, 1000), label = "First" },
				{ at = loc(10, 9000, 9000), label = "Second" },
			})
			assert.is_true(A.start("g1"))
			assert.equal(1, A.active().target.index)
			local firstUid = game.tomtom.added[1]
			env.rerenders = 0

			game.player = { x = 100, y = 100, inst = 1 }   -- at the first location
			mock.advance(0.5)
			local route = A.active()
			assert.equal(2, route.target.index)
			assert.equal("Second", route.leg[1].text)
			assert.equal(0.9, game.waypoint.position.x)
			assert.is_true(game.superTracked)
			assert.same({ firstUid }, game.tomtom.removed)
			assert.equal(2, #game.tomtom.added)
			assert.equal("Go: Second", game.tomtom.added[2].title)
			assert.equal(1, env.rerenders)
			assert.same({ "waypoint" }, env.dirtied)
		end)

		it("each tick reads the view model of the route's goal only", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 9000, 9000) } })
			installGoal(ns, "g2", { { at = loc(10, 1000, 1000) } })
			assert.is_true(A.start("g1"))
			mock.advance(1.5)
			assert.is_true(#env.vmGoals >= 4)
			for _, goalId in ipairs(env.vmGoals) do assert.equal("g1", goalId) end
		end)

		it("tick leaves the marker alone while the route is unchanged", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 9000, 9000) } })
			assert.is_true(A.start("g1"))
			local sets, rerenders = game.setCalls, env.rerenders
			mock.advance(1.5)
			game.player = { x = 10, y = 10, inst = 1 }
			mock.advance(1.5)
			assert.equal(sets, game.setCalls)
			assert.equal(rerenders, env.rerenders)
			assert.same({}, env.dirtied)
		end)

		it("tick marks waypoint dirty when an arrival result changes, in both directions", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 9000, 9000) }, { at = loc(10, 1000, 1000) } })
			env.done["g1:2"] = true      -- the second step is not a target, but still a waypoint step
			assert.is_true(A.start("g1"))
			mock.advance(0.5)
			assert.same({}, env.dirtied)
			game.player = { x = 100, y = 100, inst = 1 }
			mock.advance(0.5)
			assert.same({ "waypoint" }, env.dirtied)
			game.player = { x = 0, y = 0, inst = 1 }
			mock.advance(0.5)
			assert.same({ "waypoint", "waypoint" }, env.dirtied)
		end)

		it("a map-change event runs a tick", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000) }, { at = loc(10, 9000, 9000) } })
			assert.is_true(A.start("g1"))
			game.player = { x = 100, y = 100, inst = 1 }
			mock.fireEvent("ZONE_CHANGED_NEW_AREA")
			assert.equal(2, A.active().target.index)
			game.player = { x = 900, y = 900, inst = 1 }
			env.done["g1:1"] = true
			mock.fireEvent("PLAYER_ENTERING_WORLD")
			assert.is_nil(A.active())
		end)

		it("tick stops when guidance ends", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000) } })
			assert.is_true(A.start("g1"))
			game.player = { x = 100, y = 100, inst = 1 }
			mock.advance(0.5)
			assert.is_nil(A.active())
			assert.is_nil(game.waypoint)
			assert.is_false(game.superTracked)
			assert.equal(1, #game.tomtom.removed)
			assert.equal(0, liveTimers(mock))
			assert.same({}, registeredEvents(mock))
		end)

		it("tick stops when the goal is gone", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			assert.is_true(A.start("g1"))
			assert.is_true(ns.Goals.Store.remove("g1"))
			assert.has_no.errors(function() mock.advance(0.5) end)
			assert.is_nil(A.active())
			assert.is_nil(game.waypoint)
			assert.is_false(game.superTracked)
			assert.equal(1, #game.tomtom.removed)
			assert.equal(0, liveTimers(mock))
		end)

		it("tick stops when the goal is deactivated", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			assert.is_true(A.start("g1"))
			ns.Goals.Store.setActive("g1", false)
			assert.has_no.errors(function() mock.advance(0.5) end)
			assert.is_nil(A.active())
			assert.is_nil(game.waypoint)
			assert.equal(0, liveTimers(mock))
		end)

		it("tick copes with a step that has no result yet", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) } })
			assert.is_true(A.start("g1"))
			-- The engine restarted and has not evaluated yet: rows carry no result.
			local engine = ns.Goals.Engine
			engine.viewModel = function()
				return { { id = "g1", index = 1, label = "Step 1" } }
			end
			assert.has_no.errors(function() mock.advance(0.5) end)
			assert.equal(1, A.active().target.index)
		end)

		it("no position inside an instance keeps the target", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 5000, 5000) }, { at = loc(10, 9000, 9000) } })
			assert.is_true(A.start("g1"))
			local target = A.active().target
			local sets = game.setCalls
			game.player = nil                                 -- UnitPosition is nil inside an instance
			game.instanceType, game.instanceID = "party", 999 -- not an `enter` of any step
			assert.has_no.errors(function() mock.advance(2) end)
			assert.equal(target, A.active().target)
			assert.equal(sets, game.setCalls)
			assert.is_not_nil(game.waypoint)
			assert.equal(1, liveTimers(mock))
		end)

		it("arrival through enter works without a position", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", {
				{ at = loc(10, 1000, 1000, 631), label = "Enter" },
				{ at = loc(10, 9000, 9000), label = "Beyond" },
			})
			assert.is_true(A.start("g1"))
			assert.equal(1, A.active().target.index)
			game.player = nil
			game.instanceType, game.instanceID = "raid", 631
			mock.advance(0.5)
			assert.equal(2, A.active().target.index)
		end)

		it("tick skips a later target on a map that refuses a waypoint and keeps the marker", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", {
				{ at = loc(10, 1000, 1000), label = "First" },
				{ at = loc(11, 2000, 2000), label = "Refused" },
				{ at = loc(10, 9000, 9000), label = "Placeable" },
			})
			game.unsettable[11] = true
			assert.is_true(A.start("g1"))
			game.player = { x = 100, y = 100, inst = 1 }   -- at the first location
			mock.advance(0.5)
			assert.equal(3, A.active().target.index)
			assert.equal("Placeable", A.active().leg[1].text)
			assert.equal(10, game.waypoint.uiMapID)
			assert.equal(0.9, game.waypoint.position.x)
			assert.is_true(game.superTracked)
			assert.equal(0, game.clearCalls)
		end)

		it("tick ends the route and clears the marker when every open target is on a refusing map", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installTomTom(game)
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000) }, { at = loc(11, 9000, 9000) } })
			game.unsettable[11] = true
			assert.is_true(A.start("g1"))
			assert.equal(1, A.active().target.index)
			game.player = { x = 100, y = 100, inst = 1 }   -- at the first location
			mock.advance(0.5)
			assert.is_nil(A.active())
			assert.is_nil(game.waypoint)
			assert.is_false(game.superTracked)
			assert.equal(1, #game.tomtom.removed)
			assert.equal(0, liveTimers(mock))
			assert.same({}, registeredEvents(mock))
		end)
	end)

	describe("reached memory", function()
		-- Two waypoint steps that never read done: each is open again once the player walks off.
		local function twoWaypoints(ns)
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000), label = "A" }, { at = loc(10, 9000, 9000), label = "B" } })
		end

		it("two waypoint steps do not loop", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			twoWaypoints(ns)
			assert.is_true(A.start("g1"))
			assert.equal(1, A.active().target.index)
			game.player = { x = 100, y = 100, inst = 1 }
			mock.advance(0.5)
			assert.equal(2, A.active().target.index)
			game.player = { x = 900, y = 900, inst = 1 }
			mock.advance(0.5)
			assert.is_nil(A.active())
			assert.is_nil(game.waypoint)
			assert.equal(0, liveTimers(mock))
		end)

		it("a route does not send the player back to the spot it started from", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 100, y = 100, inst = 1 }       -- standing at A
			twoWaypoints(ns)
			assert.is_true(A.start("g1"))
			assert.equal(2, A.active().target.index)
			assert.same({ [1] = true }, A.active().reached)
			game.player = { x = 0, y = 0, inst = 1 }           -- leaves A: it is open again
			mock.advance(0.5)
			assert.equal(2, A.active().target.index)
			game.player = { x = 900, y = 900, inst = 1 }       -- arrives at B
			mock.advance(0.5)
			assert.is_nil(A.active())
		end)

		it("a route started at the goal-level location does not return to it", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 400, y = 400, inst = 1 }
			installGoal(ns, "g1", { { at = loc(10, 9000, 9000), label = "B" } }, loc(10, 4000, 4000))
			assert.is_true(A.start("g1"))
			assert.equal(1, A.active().target.index)
			assert.same({ at = true }, A.active().reached)
			game.player = { x = 900, y = 900, inst = 1 }
			mock.advance(0.5)
			assert.is_nil(A.active())
		end)

		it("the reached memory clears on a zone change", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			twoWaypoints(ns)
			assert.is_true(A.start("g1"))
			game.player = { x = 100, y = 100, inst = 1 }
			mock.advance(0.5)
			assert.same({ [1] = true }, A.active().reached)
			game.player = { x = 0, y = 0, inst = 1 }
			mock.mapID = 101                              -- a new zone map
			mock.fireEvent("ZONE_CHANGED_NEW_AREA")
			assert.same({}, A.active().reached)
			assert.equal(2, A.active().target.index)
			-- At B, step A may be chosen again: the memory is gone.
			game.player = { x = 900, y = 900, inst = 1 }
			mock.advance(0.5)
			assert.equal(1, A.active().target.index)
		end)

		it("the reached memory clears on a new route", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			twoWaypoints(ns)
			assert.is_true(A.start("g1"))
			game.player = { x = 100, y = 100, inst = 1 }
			mock.advance(0.5)
			assert.same({ [1] = true }, A.active().reached)
			game.player = { x = 0, y = 0, inst = 1 }
			assert.is_true(A.start("g1"))
			assert.same({}, A.active().reached)
			assert.equal(1, A.active().target.index)      -- A is the closest open step again
		end)

		it("a sub-zone change keeps the reached memory", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			twoWaypoints(ns)
			assert.is_true(A.start("g1"))
			game.player = { x = 100, y = 100, inst = 1 }
			mock.advance(0.5)
			game.player = { x = 0, y = 0, inst = 1 }
			-- A micro map inside the same zone is the same zone map.
			mock.mapID = 500
			mock.fireEvent("ZONE_CHANGED_NEW_AREA")
			assert.same({ [1] = true }, A.active().reached)
			mock.fireEvent("PLAYER_ENTERING_WORLD")
			assert.same({ [1] = true }, A.active().reached)
		end)

		it("a goal-level route gives way to an open step location", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			installGoal(ns, "g1", { { real = true }, { at = loc(10, 5000, 5000), label = "Later" } }, loc(20, 4000, 4000))
			env.done["g1:2"] = true                         -- no open step has a location: the goal-level at
			assert.is_true(A.start("g1"))
			assert.is_nil(A.active().target.index)
			env.done["g1:2"] = nil                          -- step 2 opens
			mock.advance(0.5)
			assert.equal(2, A.active().target.index)
			assert.equal(0.5, game.waypoint.position.x)
		end)

		it("a tick remembers a location the player passes through and leaves the marker alone", function()
			local ns, mock, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			twoWaypoints(ns)
			assert.is_true(A.start("g1", 2))                   -- guided to B, A lies on the way
			local sets, rerenders = game.setCalls, env.rerenders
			game.player = { x = 100, y = 100, inst = 1 }       -- passes through A
			mock.advance(0.5)
			assert.equal(2, A.active().target.index)
			assert.same({ [1] = true }, A.active().reached)
			assert.equal(sets, game.setCalls)
			assert.equal(rerenders, env.rerenders)
			assert.equal(0, game.clearCalls)
		end)

		it("a route does not send the player back to a location it passed through", function()
			local ns, mock, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			game.player = { x = 0, y = 0, inst = 1 }
			twoWaypoints(ns)
			assert.is_true(A.start("g1", 2))
			game.player = { x = 100, y = 100, inst = 1 }       -- passes through A
			mock.advance(0.5)
			game.player = { x = 500, y = 500, inst = 1 }       -- A is open again behind the player
			mock.advance(0.5)
			assert.equal(2, A.active().target.index)
			game.player = { x = 900, y = 900, inst = 1 }       -- arrives at B
			mock.advance(0.5)
			assert.is_nil(A.active())
			assert.is_nil(game.waypoint)
			assert.equal(0, liveTimers(mock))
		end)
	end)

	describe("showAll", function()
		it("showAll adds one TomTom waypoint per open step with at", function()
			local ns, _, game, env = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			installTomTom(game)
			installGoal(ns, "g1", {
				{ at = loc(10, 1000, 1000), label = "Open one" },
				{ at = loc(10, 2000, 2000), label = "Done one" },
				{ real = true, label = "No location" },
				{ at = loc(20, 3000, 4000), label = "Open two" },
			}, loc(10, 500, 500))
			env.done["g1:2"] = true
			assert.equal(2, A.showAll("g1"))
			assert.equal(2, #game.tomtom.added)
			assert.equal("Open one", game.tomtom.added[1].title)
			assert.equal(0.1, game.tomtom.added[1][2])
			assert.equal(20, game.tomtom.added[2][1])
			assert.equal(0.3, game.tomtom.added[2][2])
			assert.equal(0.4, game.tomtom.added[2][3])
			-- They are extra waypoints: not the arrow, not saved, and no native marker.
			assert.is_false(game.tomtom.added[1].opts.crazy)
			assert.is_false(game.tomtom.added[1].opts.persistent)
			assert.is_nil(game.waypoint)
			assert.is_nil(A.active())
		end)

		it("showAll adds one TomTom waypoint per location of a list at", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			installTomTom(game)
			installGoal(ns, "g1", {
				{ at = { named("North trainer", 10, 1000, 1000), loc(20, 3000, 4000) }, label = "Learn" },
			})
			assert.equal(2, A.showAll("g1"))
			assert.equal(2, #game.tomtom.added)
			assert.equal("North trainer", game.tomtom.added[1].title)
			assert.equal(10, game.tomtom.added[1][1])
			assert.equal("Learn", game.tomtom.added[2].title)
			assert.equal(20, game.tomtom.added[2][1])
			assert.equal(0.4, game.tomtom.added[2][3])
		end)

		it("showAll adds nothing without TomTom", function()
			local ns, _, game = adapterHarness()
			local A = ns.Goals.DirectionsAdapter
			installGoal(ns, "g1", { { at = loc(10, 1000, 1000) } })
			assert.equal(0, A.showAll("g1"))
			assert.equal(0, #game.tomtom.added)
		end)

		it("showAll returns 0 for a goal that is gone", function()
			local ns, _, game = adapterHarness()
			installTomTom(game)
			assert.equal(0, ns.Goals.DirectionsAdapter.showAll("missing"))
		end)
	end)
end)

describe("Directions.openTargets with an unevaluated step", function()
	it("treats a step with no result as open", function()
		local D = loadDirections()
		local entry = { id = "g1", steps = { { index = 1, label = "Step 1", at = loc(10, 1000, 1000) } } }
		local open = D.openTargets(goal, entry, {})
		assert.equal(1, #open)
		assert.equal(1, open[1].index)
	end)
end)

-- A leveling goal has no steps. The presenter puts the spot of its current route entry on
-- the entry as routeAt = { index, at, label }, and Directions guides to it like a step.
describe("Directions with a leveling goal's current route entry", function()
	local D
	before_each(function() D = loadDirections() end)
	local AT = loc(10, 5000, 5000)
	local function levelingEntry(routeAt)
		return { id = "g1", steps = {}, routeAt = routeAt }
	end

	it("is an open target, labelled with the entry's label", function()
		local entry = levelingEntry({ index = 14, at = AT, label = "Georgio Bolero (Stormwind)" })
		local open = D.openTargets(goal, entry, {})
		assert.equal(1, #open)
		assert.equal(14, open[1].index)
		assert.same(AT, open[1].at)
		local t = D.pickTarget(goal, entry, {}, here(1, 10, 10), resolve, nil)
		assert.equal(14, t.index)
		assert.equal("Georgio Bolero (Stormwind)", D.labelFor(goal, entry, t))
	end)

	it("offers Directions and Show all", function()
		local c = D.controls(levelingEntry({ index = 14, at = AT, label = "x" }), nil, true)
		assert.equal("start", c.goal)
		assert.is_true(c.showAll)
		assert.is_nil(D.controls(levelingEntry(nil), nil, true).goal)
	end)

	it("moves to the next entry's spot when the plan moves on, and ends when it has none", function()
		local first = levelingEntry({ index = 14, at = AT, label = "Trainer" })
		local route = D.advance({ goalId = "g1", target = { index = 14, at = AT }, leg = {}, reached = {} },
			goal, first, {}, here(1, 10, 10), resolve)
		assert.equal(14, route.target.index)
		local NEXT = loc(10, 9000, 9000)
		local moved = D.advance(route, goal, levelingEntry({ index = 16, at = NEXT, label = "Vendor" }),
			{}, here(1, 10, 10), resolve)
		assert.equal(16, moved.target.index)
		assert.equal("Vendor", moved.leg[1].text)
		assert.is_nil(D.advance(moved, goal, levelingEntry(nil), {}, here(1, 10, 10), resolve))
	end)

	it("a route entry with a list at is picked by its nearest location", function()
		local list = {
			named("Thrallmar trainer", 20, 100, 100),
			named("Far trainer", 10, 9000, 9000),
			named("Near trainer", 11, 2000, 2000),
		}
		local entry = levelingEntry({ index = 14, at = list, label = "Entry label" })
		local t = D.pickTarget(goal, entry, {}, here(1, 0, 0), resolve, nil)
		assert.equal(14, t.index)
		assert.equal(list[3], t.at)
		assert.equal("Near trainer", D.labelFor(goal, entry, t))
		-- A nearest location with no label: the entry's label.
		local plain = levelingEntry({ index = 14, at = { loc(20, 100, 100), loc(11, 2000, 2000) }, label = "Entry label" })
		assert.equal("Entry label", D.labelFor(goal, plain, D.pickTarget(goal, plain, {}, here(1, 0, 0), resolve, nil)))
	end)
end)

describe("Directions.controls", function()
	local D = loadDirections()
	local AT = loc(10, 1000, 1000)

	it("offers Directions when the goal has a location", function()
		local c = D.controls(entryOf({ { index = 1 } }, AT), nil, false)
		assert.equal("start", c.goal)
	end)

	it("offers Directions when only a step has a location", function()
		local c = D.controls(entryOf({ { index = 1 }, { index = 2, at = AT } }), nil, false)
		assert.equal("start", c.goal)
	end)

	it("offers nothing when no location exists", function()
		local c = D.controls(entryOf({ { index = 1 } }), nil, true)
		assert.is_nil(c.goal)
		assert.is_false(c.showAll)
	end)

	it("offers Stop instead of Directions while this goal's route is active", function()
		local entry = entryOf({ { index = 1, at = AT } })
		assert.equal("stop", D.controls(entry, { goalId = "g1" }, false).goal)
	end)

	it("offers Directions while another goal's route is active", function()
		local entry = entryOf({ { index = 1, at = AT } })
		assert.equal("start", D.controls(entry, { goalId = "other" }, false).goal)
	end)

	it("offers Show all only with TomTom and an open step with a location", function()
		local entry = entryOf({ { index = 1, at = AT } })
		assert.is_true(D.controls(entry, nil, true).showAll)
		assert.is_false(D.controls(entry, nil, false).showAll)
	end)

	it("offers no Show all when the located steps are done, ignored or unsupported", function()
		local entry = entryOf({
			{ index = 1, at = AT, done = true },
			{ index = 2, at = AT, ignored = true },
			{ index = 3, at = AT },
		})
		assert.is_false(D.controls(entry, nil, true, { 3 }).showAll)
	end)

	it("offers no Show all for a goal-level location alone", function()
		assert.is_false(D.controls(entryOf({ { index = 1 } }, AT), nil, true).showAll)
	end)

	it("offers no Directions when the only located steps are unsupported", function()
		local entry = entryOf({ { index = 1 }, { index = 2, at = AT } })
		assert.is_nil(D.controls(entry, nil, false, { 2 }).goal)
		assert.equal("start", D.controls(entry, nil, false, { 1 }).goal)
		assert.equal("start", D.controls(entryOf({ { index = 2, at = AT } }, AT), nil, false, { 2 }).goal)
	end)
end)

describe("Directions.stepControl", function()
	local D = loadDirections()
	local AT = loc(10, 1000, 1000)

	it("shows on an open step with a location", function()
		assert.is_true(D.stepControl({ at = AT, result = { done = false } }))
	end)

	it("shows on a step with no result yet", function()
		assert.is_true(D.stepControl({ at = AT }))
	end)

	it("hides on a step with no location", function()
		assert.is_false(D.stepControl({ result = { done = false } }))
	end)

	it("hides on a done step", function()
		assert.is_false(D.stepControl({ at = AT, result = { done = true } }))
	end)

	it("hides on an ignored step", function()
		assert.is_false(D.stepControl({ at = AT, ignored = true, result = { done = false } }))
	end)

	it("hides on an unsupported step", function()
		local step = { index = 3, at = AT, result = { done = false } }
		assert.is_false(D.stepControl(step, { 3 }))
		assert.is_true(D.stepControl(step, { 2 }))
	end)
end)

-- ===========================================================================
-- UIPanel.PressDirections: what the Directions, Go and Stop controls do.
-- The adapter is a recorder, so the spec checks the press and the message.
-- ===========================================================================

describe("UIPanel.PressDirections", function()
	local Panel, adapter, printed, realPrint

	before_each(function()
		local mock = dofile("tests/wow_mock.lua")
		mock.install()
		local ns = {}
		ns.charKey = function() return "Main-Realm" end
		for _, f in ipairs({ "core/util.lua", "goals/registry.lua", "goals/store.lua", "goals/presenter.lua",
			"goals/links.lua", "goals/directions.lua", "goals/ui_panel.lua" }) do
			assert(loadfile(f))("TiW", ns)
		end
		Panel = ns.Goals.UIPanel
		adapter = { starts = {}, stops = 0, result = { true } }
		function adapter.start(goalId, stepIndex)
			adapter.starts[#adapter.starts + 1] = { goalId, stepIndex }
			return adapter.result[1], adapter.result[2]
		end
		function adapter.stop() adapter.stops = adapter.stops + 1 end
		ns.Goals.DirectionsAdapter = adapter
		printed = {}
		realPrint = _G.print
		_G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
	end)

	after_each(function() _G.print = realPrint end)

	it("a Stop control stops the route", function()
		Panel.PressDirections({ action = "stop", goalId = "g1" })
		assert.equal(1, adapter.stops)
		assert.equal(0, #adapter.starts)
		assert.same({}, printed)
	end)

	it("a Directions or Go control starts a route for its goal and step", function()
		Panel.PressDirections({ action = "start", goalId = "g1" })
		Panel.PressDirections({ action = "start", goalId = "g1", stepIndex = 3 })
		assert.same({ { "g1", nil }, { "g1", 3 } }, adapter.starts)
		assert.equal(0, adapter.stops)
		assert.same({}, printed)
	end)

	it("says so when there is no open location to guide to", function()
		adapter.result = { false, "none" }
		Panel.PressDirections({ action = "start", goalId = "g1" })
		assert.equal(1, #printed)
		assert.truthy(printed[1]:find("No open location", 1, true))
	end)

	it("says so when the game cannot place a waypoint on the map", function()
		adapter.result = { false, "map" }
		Panel.PressDirections({ action = "start", goalId = "g1" })
		assert.equal(1, #printed)
		assert.truthy(printed[1]:find("waypoint", 1, true))
		assert.is_nil(printed[1]:find("No open location", 1, true))
	end)

	it("does nothing on a client without the adapter", function()
		local ns = {}
		assert(loadfile("goals/ui_panel.lua"))("TiW", ns)
		assert.has_no.errors(function() ns.Goals.UIPanel.PressDirections({ action = "stop" }) end)
		assert.same({}, printed)
	end)
end)
