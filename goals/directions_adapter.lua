local _, ns = ...
ns = ns or {}

-- ===========================================================================
-- goals/directions_adapter.lua  ·  the game calls behind goal directions
--
-- The only module that talks to the client for directions: the player's position,
-- the native marker, TomTom, the arrival ticker and the map-change events. The
-- rules (target choice, arrival, advance) live in goals/directions.lua.
--
-- Sets ns.Goals.DirectionsAdapter only when C_Map.SetUserWaypoint, C_Map.CanSetUserWaypointOnMap
-- and C_SuperTrack exist at load (B7). Without them nothing here runs and no frame is created.
-- No route means no ticker and no OnUpdate (P6): a route owns one 0.5 s ticker
-- and the map-change events, and stop releases both.
--
-- API shapes. Blizzard: wow.tools.local, Blizzard_APIDocumentationGenerated (build
-- 12.1.x), UiMapPoint.lua and WaypointLocationDataProvider.lua. TomTom: its own
-- source, core/waypoints.lua and README.md (v4.5.0).
--   C_Map.SetUserWaypoint(point: UiMapPoint) -> wasSet: bool            (MapDocumentation, fdid 4637132)
--   C_Map.CanSetUserWaypointOnMap(uiMapID) -> canSet: bool              (MapDocumentation)
--   C_Map.ClearUserWaypoint()                                           (MapDocumentation)
--   C_Map.GetWorldPosFromMapPos(uiMapID, mapPosition: vector2)
--       -> continentID, worldPosition: vector2 | nothing                (MapDocumentation)
--   C_Map.GetPlayerMapPosition(uiMapID, unitToken) -> position: vector2 | nil   (MapDocumentation)
--   C_Map.GetBestMapForUnit(unitToken) -> uiMapID | nil                 (MapDocumentation)
--   UiMapPoint.CreateFromCoordinates(mapID, x, y, z?) -> UiMapPoint     (UiMapPoint.lua, fdid 5613978)
--       x and y are fractions 0 to 1, not 0 to 100.
--   C_SuperTrack.SetSuperTrackedUserWaypoint(superTracked: bool)        (SuperTrackManagerDocumentation, fdid 4637248)
--   CreateVector2D(x, y) -> vector2 with fields x and y                 (Blizzard global, Vector2D)
--   UnitPosition("player") -> positionX, positionY, positionZ, mapID    (UnitDocumentation, fdid 4637296)
--       nil inside an instance. mapID is the instance (continent) id. HereBeDragons
--       (TomTom libs) shows positionX pairs with the .x of GetWorldPosFromMapPos's
--       vector and positionY with its .y, so the two compare without a swap.
--   C_Map.GetMapInfo(uiMapID) -> { mapID, name, mapType, parentMapID, flags } | nothing   (MapDocumentation)
--   Enum.UIMapType: Cosmic 0, World 1, Continent 2, Zone 3, Dungeon 4, Micro 5, Orphan 6   (MapConstantsDocumentation, fdid 5143629)
--   GetInstanceInfo() -> name, instanceType, difficultyID, difficultyName, maxPlayers,
--       dynamicDifficulty, isDynamic, instanceID, ...                   (InstanceDocumentation, fdid 5559340)
--       instanceType is "none" in the open world; instanceID is the 8th value.
--   TomTom:AddWaypoint(map, x, y, opts) -> uid                          (TomTom core/waypoints.lua, README)
--       x and y are 0 to 1. opts: title, from, persistent, silent, crazy (make it the arrow).
--       A waypoint with the same map, x, y and title returns the old uid.
--   TomTom:RemoveWaypoint(uid)                                          (TomTom core/waypoints.lua)
--       uid must be a table. A uid that is already gone is harmless.
--
--   here    = { instance = <instance id|nil>, point = { inst, x, y } | nil }   (yards)
-- ===========================================================================

ns.Goals = ns.Goals or {}

if not (C_Map and C_Map.SetUserWaypoint and C_Map.CanSetUserWaypointOnMap and C_SuperTrack) then
	return ns
end

local Adapter = {}
ns.Goals.DirectionsAdapter = Adapter

local Directions = ns.Goals.Directions

local COORD_SCALE = 10000   -- `at` stores hundredths of a percent; the APIs take 0 to 1
local TICK_SECONDS = 0.5
local MAP_EVENTS = { "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }
local TOMTOM_SOURCE = "Today in WoW"
local ROUTE_TITLE = "Go: "

local route        -- the active route, or nil
local ticker       -- the arrival ticker, only while a route is active
local frame        -- the map-change event frame, created on the first start
local tomtomUid    -- the TomTom waypoint of the route, or nil
local arrivals     -- { [stepIndex] = boolean }: the last arrival of each waypoint step
local routeZone    -- the zone map id the route last saw the player in

-- TomTom is checked at every call: it may load after this addon, or never.
local function tomtom()
	if type(TomTom) == "table" and type(TomTom.AddWaypoint) == "function"
		and type(TomTom.RemoveWaypoint) == "function" then
		return TomTom
	end
end

function Adapter.hasTomTom()
	return tomtom() ~= nil
end

-- The player's place. Inside an instance UnitPosition gives nothing: the point is nil.
function Adapter.here()
	local _, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
	local px, py, _, inst = UnitPosition("player")
	return {
		instance = (kind and kind ~= "none") and instanceID or nil,
		point = (px and py) and { inst = inst, x = px, y = py } or nil,
	}
end

-- The world point of a location, or nil when the client cannot place its map.
function Adapter.resolve(at)
	local inst, pos = C_Map.GetWorldPosFromMapPos(at.map, CreateVector2D(at.x / COORD_SCALE, at.y / COORD_SCALE))
	if not (inst and pos) then return nil end
	return { inst = inst, x = pos.x, y = pos.y }
end

-- Whether the client takes a user waypoint on the map of a location (D6).
function Adapter.canPlace(at)
	return C_Map.CanSetUserWaypointOnMap(at.map) == true
end

function Adapter.arrivedNow(at)
	return Directions.arrived(at, Adapter.here(), Adapter.resolve)
end

-- The closest location of `at` where the player stands now, for the step line. It does not
-- ask canPlace: the line names a trainer even on a map without waypoints (the route that
-- guides there filters by canPlace itself).
function Adapter.nearest(at)
	return Directions.nearest(at, Adapter.here(), Directions.memoize(Adapter.resolve))
end

-- The `at` text for the spot the player stands on, ready to paste into a goal. Inside
-- an instance map, x and y would name a spot of the instance map, and an entrance
-- location needs the spot outside: there it prints only `enter`.
function Adapter.hereText()
	local instance = Adapter.here().instance
	if instance then
		return "enter = " .. instance .. "  (take map, x and y with /tiw here at the entrance, outside)"
	end
	local map = C_Map.GetBestMapForUnit("player")
	local pos = map and C_Map.GetPlayerMapPosition(map, "player")
	if not pos then return "no map position here" end
	return string.format("at = { map = %d, x = %d, y = %d }",
		map, ns.Util.scaleCoord(pos.x), ns.Util.scaleCoord(pos.y))
end

-- The zone map of the player: the best map or its closest ancestor of type Zone. A
-- micro map inside a zone gives that zone, so a sub-zone change is not a zone change.
-- With no Zone ancestor (a dungeon map with no parent) the best map itself stands in.
-- nil while the client has no map for the player (a loading screen).
local function playerZone()
	local best = C_Map.GetBestMapForUnit("player")
	local id = best
	while id do
		local info = C_Map.GetMapInfo(id)
		if not info then return best end
		if info.mapType == Enum.UIMapType.Zone then return id end
		if not info.parentMapID or info.parentMapID == 0 then return best end
		id = info.parentMapID
	end
	return best
end

-- B10: the reached memory lasts as long as the zone does. The zone is recorded
-- when a route starts and compared on each map-change event.
local function noteZone()
	local zone = playerZone()
	if not zone then return end
	if route and routeZone and zone ~= routeZone then route.reached = {} end
	routeZone = zone
end

local function clearMarker()
	C_Map.ClearUserWaypoint()
	C_SuperTrack.SetSuperTrackedUserWaypoint(false)
end

-- Replaces the player's own user waypoint (D6).
local function setMarker(at)
	local point = UiMapPoint.CreateFromCoordinates(at.map, at.x / COORD_SCALE, at.y / COORD_SCALE)
	if C_Map.SetUserWaypoint(point) then
		C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	else
		clearMarker()
	end
end

local function removeTomTom()
	local tt = tomtom()
	if tomtomUid and tt then tt:RemoveWaypoint(tomtomUid) end
	tomtomUid = nil
end

-- TomTom shows the title as plain text, so a token shows as its name. TomTom hands
-- back the same waypoint for the same map, x, y and title: the route's title differs
-- from a Show all pin's, so stop never removes a pin.
local function setTomTom(at, label)
	removeTomTom()
	local tt = tomtom()
	if not tt then return end
	tomtomUid = tt:AddWaypoint(at.map, at.x / COORD_SCALE, at.y / COORD_SCALE, {
		title = ROUTE_TITLE .. ns.Goals.Links.plain(label), from = TOMTOM_SOURCE,
		persistent = false, silent = true, crazy = true,
	})
end

local function place(current)
	setMarker(current.target.at)
	setTomTom(current.target.at, current.leg[1].text)
end

-- The goal, its presenter entry and its unsupported steps; nil when the goal is
-- not installed, not active, or has no row in the engine's view model.
local function context(goalId)
	local rec = ns.Goals.Store.get(goalId)
	if not (rec and rec.state.active) then return nil end
	local entry = ns.Goals.Presenter.goalEntryFor(ns.Goals.Engine.viewModel(goalId), goalId)
	if not entry then return nil end
	return rec.goal, entry, rec.state.unsupported
end

-- The arrival of each visible waypoint step. A change means the engine must read
-- those steps again: no game event announces that the player walked up to a spot.
local function arrivalSnapshot(goal, entry, here, resolve)
	local snap = {}
	for _, step in ipairs(entry.steps) do
		local def = goal.steps[step.index]
		if step.at and def and def.evaluator == "waypoint" then
			snap[step.index] = Directions.arrived(step.at, here, resolve)
		end
	end
	return snap
end

local function sameSnapshot(a, b)
	for index, value in pairs(a) do
		if b[index] ~= value then return false end
	end
	for index, value in pairs(b) do
		if a[index] ~= value then return false end
	end
	return true
end

local function run()
	if not frame then
		frame = CreateFrame("Frame")
		frame:SetScript("OnEvent", function()
			noteZone()
			Adapter.tick()
		end)
	end
	for _, event in ipairs(MAP_EVENTS) do frame:RegisterEvent(event) end
	if not ticker then
		ticker = C_Timer.NewTicker(TICK_SECONDS, function() Adapter.tick() end)
	end
end

local function halt()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
	if frame then
		for _, event in ipairs(MAP_EVENTS) do frame:UnregisterEvent(event) end
	end
end

function Adapter.active()
	return route
end

-- Guide to the open location of a goal, or to one step. false and a reason when there
-- is none: "none" (no open location) or "map" (the game cannot put a waypoint on the
-- map of any open location). A location on a map that refuses a waypoint is skipped,
-- so "map" means open locations exist and none can be placed. A route that is active
-- is replaced only when this finds a target (D4). The locations the player stands at are marked reached: the route does
-- not lead back to the spot it started from (B10).
function Adapter.start(goalId, stepIndex)
	local goal, entry, unsupported = context(goalId)
	if not goal then return false, "none" end
	local here = Adapter.here()
	local resolve = Directions.memoize(Adapter.resolve)
	local reached = Directions.arrivedLocations(goal, entry, unsupported, here, resolve)
	local target = Directions.pickTarget(goal, entry, unsupported, here, resolve, stepIndex, reached, Adapter.canPlace)
	if not target then
		-- Nothing placeable. If a target exists once the map rule is ignored, the map is the reason.
		local any = Directions.pickTarget(goal, entry, unsupported, here, resolve, stepIndex, reached)
		return false, any and "map" or "none"
	end
	route = {
		goalId = goalId,
		target = target,
		leg = Directions.plan(target, Directions.labelFor(goal, entry, target)),
		reached = reached,
	}
	routeZone = playerZone()
	arrivals = arrivalSnapshot(goal, entry, here, resolve)
	place(route)
	run()
	ns.Goals.Engine.rerender()
	return true
end

function Adapter.stop()
	if not route then return end
	route, arrivals, routeZone = nil, nil, nil
	halt()
	clearMarker()
	removeTomTom()
	ns.Goals.Engine.rerender()
end

-- One arrival check, run by the ticker and by each map-change event.
function Adapter.tick()
	if not route then return end
	local goal, entry, unsupported = context(route.goalId)
	if not goal then return Adapter.stop() end
	local here = Adapter.here()
	local resolve = Directions.memoize(Adapter.resolve)
	local nextRoute = Directions.advance(route, goal, entry, unsupported, here, resolve, Adapter.canPlace)
	local snap = arrivalSnapshot(goal, entry, here, resolve)
	local moved = not sameSnapshot(snap, arrivals)
	arrivals = snap
	if moved then ns.Goals.Engine.markDirtyFor("waypoint") end
	if not nextRoute then return Adapter.stop() end
	-- advance hands back a copy with a longer reached set while the target stays: the
	-- marker, the arrow and the HUD change only with the target.
	local retarget = nextRoute.target ~= route.target
	route = nextRoute
	if retarget then
		place(route)
		ns.Goals.Engine.rerender()
	end
end

-- One TomTom waypoint for each location of each open step: Show all is for seeing every
-- spot. A location's title is its own label, else the step's. 0 without TomTom.
-- They are plain extra waypoints: not the arrow, and nothing tracks them for stop.
function Adapter.showAll(goalId)
	local tt = tomtom()
	if not tt then return 0 end
	local goal, entry, unsupported = context(goalId)
	if not goal then return 0 end
	local count = 0
	for _, target in ipairs(Directions.openTargets(goal, entry, unsupported)) do
		local title = Directions.labelFor(goal, entry, target)
		for _, location in ipairs(Directions.locations(target.at)) do
			tt:AddWaypoint(location.map, location.x / COORD_SCALE, location.y / COORD_SCALE, {
				title = ns.Goals.Links.plain(location.label or title), from = TOMTOM_SOURCE,
				persistent = false, silent = true, crazy = false,
			})
			count = count + 1
		end
	end
	return count
end

return ns
