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
		assert.equal(route, D.advance(route, goal, entry, {}, here(1, 100, 100), resolve))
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
end)

describe("Directions.plan", function()
	it("returns the destination as the only leg", function()
		local D = loadDirections()
		local at = loc(10, 1000, 1000)
		assert.same({ { text = "Go here", at = at } }, D.plan({ index = 2, at = at }, "Go here"))
	end)
end)
