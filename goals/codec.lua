local _, ns = ...
ns = ns or {}

-- ===========================================================================
-- goals/codec.lua  ·  goal import/export string (goal-format-v1 §1/§2/§3)
--
-- Same WA-style pipeline as core/export.lua but a DISTINCT envelope:
--   "!TIWG:1!" .. EncodeForPrint(CompressDeflate(AceSerialize(goalTable)))
-- Data exports are "!TIW:1!" — a user pasting one into the goal import box gets
-- a clean "not a goal string" rejection, never a confusing decode error.
--
-- decode enforces, in order:
--   1. guardrails — input length cap BEFORE inflate, decoded size cap right
--      AFTER inflate (the real anti-bomb line: deflate expands ~1000:1), step
--      count cap (UX sanity). Caps police bombs, not thorough authors (§8).
--   2. shape — required fields and types per §2/§3 (v, id, rev, name, scope,
--      steps[].label/evaluator/params). Schema v must be 1, 2 or 3; `showif`
--      (§3a conditional step visibility) requires v >= 2 — a v1 string carrying
--      it is malformed by definition, so old addons never half-interpret one.
--      A goal with a `kind` (v = 3, kind "leveling") takes the leveling rules
--      below instead of the step rules; v = 3 without a kind is refused. The
--      pack bundle wrapper stays v 1 or 2.
-- Capability (which evaluators exist) is NOT codec's job — that's
-- Registry.unsupportedSteps at install time, so unknown evaluators degrade
-- per-step instead of failing the decode.
--
-- encode runs the same shape check (we never emit a string we would reject).
-- All failures: nil, err — friendly message, never a Lua error into chat.
-- ===========================================================================

ns.Goals = ns.Goals or {}
local Codec = {}
ns.Goals.Codec = Codec

Codec.FORMAT       = 1                          -- transport version (prefix)
Codec.SCHEMAS      = { [1] = true, [2] = true, [3] = true } -- accepted goal schema versions (goal.v); 3 = leveling
Codec.BUNDLE_SCHEMAS = { [1] = true, [2] = true }   -- accepted pack wrapper versions (a bundle is never v3)
Codec.PREFIX       = "!TIWG:" .. Codec.FORMAT .. "!"
Codec.PREFIX_PACK  = "!TIWGP:" .. Codec.FORMAT .. "!"   -- pack bundle (multi-goal)
Codec.MAX_INPUT    = 64 * 1024                  -- pasted chars, checked pre-inflate
Codec.MAX_DECODED  = 1024 * 1024                -- serialized bytes, checked post-inflate
Codec.MAX_STEPS    = 1000                       -- steps per goal
Codec.MAX_PACK_GOALS = 50                       -- goals per pack bundle

-- Resolve the embedded libs via LibStub (same pipeline as core/export.lua).
local function libs()
	local LibStub = _G.LibStub
	if not LibStub then return nil end
	return LibStub("AceSerializer-3.0", true), LibStub("LibDeflate", true)
end

local VALID_SCOPE = { account = true, perchar = true }

-- §3a conditional step visibility (v2). Strict keys; evaluator existence is
-- Registry.unsupportedSteps' job (same split as step evaluators).
local function checkShowif(s, i)
	if type(s) ~= "table" then return nil, "step " .. i .. " showif must be a table" end
	for k in pairs(s) do
		if k ~= "evaluator" and k ~= "params" and k ~= "negate" then
			return nil, "step " .. i .. " showif has an unknown key '" .. tostring(k) .. "'"
		end
	end
	if type(s.evaluator) ~= "string" or s.evaluator == "" then
		return nil, "step " .. i .. " showif is missing an evaluator"
	end
	if type(s.params) ~= "table" then return nil, "step " .. i .. " showif params must be a table" end
	if s.negate ~= nil and type(s.negate) ~= "boolean" then
		return nil, "step " .. i .. " showif negate must be a boolean"
	end
	return true
end

-- "MM-DD" -> "annual", m, d ; "YYYY-MM-DD" -> "absolute", m, d ; else nil.
local function ymdKind(s)
	if type(s) ~= "string" then return nil end
	local m, d = s:match("^(%d%d)%-(%d%d)$")
	if m then return "annual", tonumber(m), tonumber(d) end
	local _, m2, d2 = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
	if m2 then return "absolute", tonumber(m2), tonumber(d2) end
	return nil
end

-- §2 optional seasonal gate. Exactly one mode: { event = N } OR a { from, to }
-- window. Window strings are "MM-DD" (annual, recurs) or "YYYY-MM-DD" (absolute);
-- from and to must share a format. Strict keys (§4). Gates pinned-list
-- visibility only — never import/eligibility.
local function checkDate(d)
	if type(d) ~= "table" then return nil, "goal date must be a table" end
	for k in pairs(d) do
		if k ~= "event" and k ~= "from" and k ~= "to" then
			return nil, "goal date has an unknown key '" .. tostring(k) .. "'"
		end
	end
	local hasEvent, hasWindow = d.event ~= nil, (d.from ~= nil or d.to ~= nil)
	if hasEvent and hasWindow then
		return nil, "goal date is an event or a from/to window, not both"
	end
	if hasEvent then
		if type(d.event) ~= "number" then return nil, "goal date event must be a number" end
		return true
	end
	if not (d.from and d.to) then
		return nil, "goal date needs an event, or both from and to"
	end
	local kf, mf, df = ymdKind(d.from)
	local kt, mt, dt = ymdKind(d.to)
	if not kf or not kt then
		return nil, "goal date from/to must be 'MM-DD' or 'YYYY-MM-DD'"
	end
	if kf ~= kt then
		return nil, "goal date from/to must share a format (both with or both without a year)"
	end
	if mf < 1 or mf > 12 or df < 1 or df > 31 or mt < 1 or mt > 12 or dt < 1 or dt > 31 then
		return nil, "goal date from/to has an invalid month or day"
	end
	return true
end

local AT_KEYS = { map = true, x = true, y = true, enter = true, label = true }
Codec.MAX_AT_LOCATIONS = 16                     -- locations in one `at` list
local AT_MAX_COORD = 10000

local function isInt(v)
	return type(v) == "number" and v == math.floor(v) and v < math.huge and v > -math.huge
end

-- ---------------------------------------------------------------------------
-- v3 leveling goal (kind = "leveling"). Mirrors tiw-backend/app/core/leveling_route.py:
-- same rules, same caps, same messages, same order, so the first failure matches the
-- site's. Structure only: `to` against a recipe's grey threshold is the site's alone.
-- ---------------------------------------------------------------------------
local MAX_ROUTE_ENTRIES = 200
local MAX_NOTE          = 300
local MAX_LABEL         = 120
local MAX_SKILL         = 1000   -- no profession skill goes higher; the plan loops once per point
local RANK_CAPS = { [75] = true, [150] = true, [225] = true, [300] = true }
local COMMON_KEYS = { type = true, note = true, faction = true, level = true, at = true, label = true }
local TYPE_KEYS = {
	rank  = { spell = true, cap = true },
	craft = { spell = true, to = true },
	learn = { spell = true, item = true },
}

local function positiveInt(v)
	return isInt(v) and v > 0
end

-- Characters, not bytes: a UTF-8 note is capped like the site's Python len().
local function charCount(s)
	return select(2, s:gsub("[^\128-\191]", ""))
end

-- A table that is a list: keys are exactly 1..n.
local function isList(t)
	if type(t) ~= "table" then return false end
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n == #t
end

local function isEmptyTable(t)
	return type(t) == "table" and next(t) == nil
end

-- One location: { map, x, y, enter?, label? }. `prefix` is "<where> at" or "<where> at[<k>]".
-- x and y are map coordinates in hundredths of a percent (0..10000). Strict keys.
-- Same messages as the backend's _validate_location (shared vectors).
local function checkLocation(at, prefix)
	if type(at) ~= "table" then return nil, prefix .. " must be a table" end
	for k in pairs(at) do
		if not AT_KEYS[k] then
			return nil, prefix .. " has an unknown key '" .. tostring(k) .. "'"
		end
	end
	for _, k in ipairs({ "map", "x", "y" }) do
		if at[k] == nil then return nil, prefix .. " is missing '" .. k .. "'" end
	end
	if not isInt(at.map) or at.map <= 0 then
		return nil, prefix .. " map must be a positive integer"
	end
	for _, k in ipairs({ "x", "y" }) do
		if not isInt(at[k]) or at[k] < 0 or at[k] > AT_MAX_COORD then
			return nil, prefix .. " " .. k .. " must be an integer from 0 to " .. AT_MAX_COORD
		end
	end
	if at.enter ~= nil and (not isInt(at.enter) or at.enter <= 0) then
		return nil, prefix .. " enter must be a positive integer"
	end
	if at.label ~= nil and (type(at.label) ~= "string" or at.label == "" or charCount(at.label) > MAX_LABEL) then
		return nil, prefix .. " label must be a non-empty string of at most " .. MAX_LABEL .. " characters"
	end
	return true
end

-- Optional place of a goal, step or route entry: one location, or a list of 1 to
-- MAX_AT_LOCATIONS locations. A table with any string key is a location (an empty table too, so it
-- reports the missing 'map'); one with only other keys is a list. `where` is "goal", "step <i>"
-- or "route[<i>]".
local function checkAt(at, where)
	if type(at) ~= "table" then return nil, where .. " at must be a table" end
	local isLocation = next(at) == nil
	for k in pairs(at) do
		if type(k) == "string" then isLocation = true; break end
	end
	if isLocation then return checkLocation(at, where .. " at") end
	-- A list holds exactly the keys 1..n. Any other key is stray (a gap shows up as one past n).
	local n = 0
	for _ in pairs(at) do n = n + 1 end
	local stray = {}
	for k in pairs(at) do
		if not (isInt(k) and k >= 1 and k <= n) then stray[#stray + 1] = tostring(k) end
	end
	if #stray > 0 then
		table.sort(stray)
		return nil, where .. " at has an unknown key '" .. stray[1] .. "'"
	end
	if #at < 1 or #at > Codec.MAX_AT_LOCATIONS then
		return nil, where .. " at must hold 1 to " .. Codec.MAX_AT_LOCATIONS .. " locations"
	end
	for k = 1, #at do
		local ok, err = checkLocation(at[k], where .. " at[" .. k .. "]")
		if not ok then return nil, err end
	end
	return true
end

local function checkLevelingEntry(i, entry)
	local where = "route[" .. i .. "]"
	if type(entry) ~= "table" then return nil, where .. " must be a table" end
	local kind = entry.type
	if not (type(kind) == "string" and TYPE_KEYS[kind]) then
		return nil, where .. " has an unknown type" .. (type(kind) == "string" and (" '" .. kind .. "'") or "")
	end
	local unknown = {}
	for key in pairs(entry) do
		if not (COMMON_KEYS[key] or TYPE_KEYS[kind][key]) then unknown[#unknown + 1] = tostring(key) end
	end
	if #unknown > 0 then
		table.sort(unknown)
		return nil, where .. " has an unknown key '" .. unknown[1] .. "'"
	end
	if not positiveInt(entry.spell) then return nil, where .. " spell must be a positive integer" end
	if kind == "rank" and not (isInt(entry.cap) and RANK_CAPS[entry.cap]) then
		return nil, where .. " cap must be 75, 150, 225 or 300"
	end
	if kind == "craft" and not positiveInt(entry.to) then return nil, where .. " to must be a positive integer" end
	if kind == "craft" and entry.to > MAX_SKILL then return nil, where .. " to must be at most " .. MAX_SKILL end
	if entry.item ~= nil and not positiveInt(entry.item) then return nil, where .. " item must be a positive integer" end
	if entry.faction ~= nil and entry.faction ~= "A" and entry.faction ~= "H" then
		return nil, where .. " faction must be 'A' or 'H'"
	end
	if entry.level ~= nil and not positiveInt(entry.level) then return nil, where .. " level must be a positive integer" end
	for _, field in ipairs({ { "note", MAX_NOTE }, { "label", MAX_LABEL } }) do
		local text = entry[field[1]]
		if text ~= nil then
			if type(text) ~= "string" then return nil, where .. " " .. field[1] .. " must be a string" end
			if charCount(text) > field[2] then
				return nil, where .. " " .. field[1] .. " is too long (at most " .. field[2] .. " characters)"
			end
		end
	end
	if entry.at ~= nil then
		local aok, aerr = checkAt(entry.at, where)
		if not aok then return nil, aerr end
	end
	return true
end

local function checkLevelingRoute(route, target)
	if not isList(route) then return nil, "leveling goal route must be a list" end
	if #route == 0 then return nil, "leveling goal route needs at least one entry" end
	if #route > MAX_ROUTE_ENTRIES then return nil, "route has too many entries" end
	for i = 1, #route do
		local ok, err = checkLevelingEntry(i, route[i])
		if not ok then return nil, err end
	end
	-- `to` rises along the route as each faction sees it: an entry without a faction is in both
	-- views, so an Alliance and a Horde recipe may cover the same range side by side.
	local previousTo = {}
	for i = 1, #route do
		local entry = route[i]
		if entry.type == "craft" then
			local views = (entry.faction == "A" or entry.faction == "H") and { entry.faction } or { "A", "H" }
			local before
			for _, v in ipairs(views) do
				if previousTo[v] and (not before or previousTo[v] > before) then before = previousTo[v] end
			end
			if before and entry.to <= before then
				return nil, "route[" .. i .. "] to must be above the previous craft entry's to (" .. before .. ")"
			end
			if entry.to > target then
				return nil, "route[" .. i .. "] to must be at most the goal target (" .. target .. ")"
			end
			for _, v in ipairs(views) do previousTo[v] = entry.to end
		end
	end
	return true
end

-- A longer digit string is refused on both sides: tonumber rounds it here and turns a huge
-- one into inf, while the site's Python keeps it exact or raises.
local MAX_DIGITS = 15

-- A number, or a string of digits (JSON keys and ids arrive as strings).
local function numeric(v)
	if type(v) == "string" then
		local digits = v:match("^%-?(%d+)$")
		return digits ~= nil and #digits <= MAX_DIGITS
	end
	return isInt(v)
end

-- Every field LevelingPlan.normalizeRecipes reads is present and numeric, so it cannot raise;
-- `n` is at least 1 and yellow and grey lie in 0..MAX_SKILL.
local function recipesWellFormed(recipes)
	for spell, r in pairs(recipes) do
		if not numeric(spell) or type(r) ~= "table" then return false end
		if not (numeric(r.out) and numeric(r.n) and numeric(r.yellow) and numeric(r.grey)) then return false end
		if tonumber(r.n) < 1 then return false end
		for _, v in ipairs({ r.yellow, r.grey }) do
			local n = tonumber(v)
			if n < 0 or n > MAX_SKILL then return false end
		end
		if not isList(r.reagents) then return false end
		for k = 1, #r.reagents do
			local pair = r.reagents[k]
			if not (isList(pair) and #pair == 2 and numeric(pair[1]) and numeric(pair[2])) then return false end
		end
	end
	return true
end

-- true, normalizedRecipes-or-nil  |  nil, err. Does not change the goal.
local function checkLeveling(goal)
	if goal.kind ~= "leveling" then return nil, "goal kind must be 'leveling'" end
	if goal.v ~= 3 then return nil, "goal kind requires schema version 3" end
	if goal.scope ~= "perchar" then return nil, "leveling goal scope must be 'perchar'" end
	if not isEmptyTable(goal.steps) then return nil, "leveling goal steps must be empty" end
	local profession, target = goal.profession, goal.target
	if not positiveInt(profession) then return nil, "leveling goal profession must be a positive integer" end
	if not positiveInt(target) then return nil, "leveling goal target must be a positive integer" end
	if target > MAX_SKILL then return nil, "leveling goal target must be at most " .. MAX_SKILL end
	local done = goal.done
	local params = type(done) == "table" and done.params
	local doneOk = type(done) == "table" and done.evaluator == "skill" and type(params) == "table"
		and params.profession == profession and params.amount == target
	if doneOk then
		for k in pairs(params) do
			if k ~= "profession" and k ~= "amount" then doneOk = false end
		end
	end
	if not doneOk then return nil, "leveling goal done must be the skill evaluator for the profession and target" end
	if goal.vendor ~= nil then
		local vendorOk = isList(goal.vendor)
		if vendorOk then
			for _, item in ipairs(goal.vendor) do
				if not positiveInt(item) then vendorOk = false end
			end
		end
		if not vendorOk then return nil, "leveling goal vendor must be a list of item ids" end
	end
	local rok, rerr = checkLevelingRoute(goal.route, target)
	if not rok then return nil, rerr end
	if goal.recipes == nil then return true end
	if type(goal.recipes) ~= "table" then return nil, "leveling goal recipes must be a table" end
	if not recipesWellFormed(goal.recipes) then return nil, "leveling goal recipes are malformed" end
	local bySpell = ns.Goals.LevelingPlan.normalizeRecipes(goal.recipes)
	for i, entry in ipairs(goal.route) do
		if entry.type == "craft" and bySpell[entry.spell] == nil then
			return nil, "route[" .. i .. "] craft spell " .. entry.spell .. " has no recipe"
		end
	end
	return true, bySpell
end

-- The shape gate shared by encode and decode: we never emit a string we would
-- reject. Required fields + types per §2/§3; capability (which evaluators
-- exist) is NOT checked here — that's Registry.unsupportedSteps at install.
-- Returns true (plus, for a leveling goal with recipes, their numeric-key form —
-- the caller decides whether to install it), or nil, err. Never changes the goal.
local function checkShape(goal)
	if type(goal) ~= "table" then return nil, "not a goal table" end
	if not Codec.SCHEMAS[goal.v] then return nil, "unsupported goal schema version" end
	if type(goal.id) ~= "string" or goal.id == "" then return nil, "goal id required" end
	if type(goal.rev) ~= "number" then return nil, "goal rev required" end
	if type(goal.name) ~= "string" or goal.name == "" then return nil, "goal name required" end
	if not VALID_SCOPE[goal.scope] then return nil, "goal scope must be 'account' or 'perchar'" end
	-- Optional display fields (§2): icon = fileDataID or icon name, tooltip/desc/category = text.
	if goal.icon ~= nil and type(goal.icon) ~= "number" and type(goal.icon) ~= "string" then return nil, "goal icon must be a fileDataID or icon name" end
	if goal.tooltip ~= nil and type(goal.tooltip) ~= "string" then return nil, "goal tooltip must be a string" end
	if goal.desc ~= nil and type(goal.desc) ~= "string" then return nil, "goal desc must be a string" end
	if goal.category ~= nil and type(goal.category) ~= "string" then return nil, "goal category must be a string" end
	if goal.date ~= nil then
		local dok, derr = checkDate(goal.date)
		if not dok then return nil, derr end
	end
	if goal.at ~= nil then
		local aok, aerr = checkAt(goal.at, "goal")
		if not aok then return nil, aerr end
	end
	if goal.kind ~= nil then return checkLeveling(goal) end
	if goal.v == 3 then return nil, "unsupported goal schema version" end   -- v3 is the leveling format only
	if type(goal.steps) ~= "table" then return nil, "goal steps required" end
	if #goal.steps == 0 then return nil, "goal needs at least one step" end
	for i = 1, #goal.steps do
		local step = goal.steps[i]
		if type(step) ~= "table" then return nil, "step " .. i .. " is malformed" end
		if type(step.label) ~= "string" or step.label == "" then
			return nil, "step " .. i .. " is missing a label"
		end
		if type(step.evaluator) ~= "string" or step.evaluator == "" then
			return nil, "step " .. i .. " is missing an evaluator"
		end
		if type(step.params) ~= "table" then return nil, "step " .. i .. " params must be a table" end
		if step.resets ~= nil and step.resets ~= "daily" and step.resets ~= "weekly" then
			return nil, "step " .. i .. " resets must be 'daily' or 'weekly'"
		end
		if step.icon ~= nil and type(step.icon) ~= "number" and type(step.icon) ~= "string" then return nil, "step " .. i .. " icon must be a fileDataID or icon name" end
		if step.tooltip ~= nil and type(step.tooltip) ~= "string" then return nil, "step " .. i .. " tooltip must be a string" end
		if step.showif ~= nil then
			if goal.v < 2 then return nil, "step " .. i .. " showif requires goal format v2" end
			local sok, serr = checkShowif(step.showif, i)
			if not sok then return nil, serr end
		end
		if step.at ~= nil then
			local aok, aerr = checkAt(step.at, "step " .. i)
			if not aok then return nil, aerr end
		end
	end
	return true
end

-- A pack bundle { v, id, rev, name?, goals[] } (goal-format-v1 §5 / bundle
-- envelope). Mirrors the backend's validate_bundle: wrapper fields + every member
-- goal must pass checkShape. Never emit/accept a bundle a per-goal install rejects.
-- true, recipesByMember (the numeric-key recipes checkShape made, by member index; nil
-- for a member without any)  |  nil, err. Does not change the bundle.
local function checkBundleShape(b)
	if type(b) ~= "table" then return nil, "not a pack table" end
	if not Codec.BUNDLE_SCHEMAS[b.v] then return nil, "unsupported pack schema version" end
	if type(b.id) ~= "string" or b.id == "" then return nil, "pack id required" end
	if type(b.rev) ~= "number" then return nil, "pack rev required" end
	if b.name ~= nil and type(b.name) ~= "string" then return nil, "pack name must be a string" end
	if type(b.goals) ~= "table" then return nil, "pack goals required" end
	if #b.goals == 0 then return nil, "pack needs at least one goal" end
	if #b.goals > Codec.MAX_PACK_GOALS then return nil, "pack has too many goals" end
	local recipesByMember = {}
	for i = 1, #b.goals do
		local gok, gerr = checkShape(b.goals[i])
		if not gok then return nil, "pack goal " .. i .. ": " .. gerr end
		recipesByMember[i] = gerr or false   -- checkShape's second value is the recipes on success
		if #b.goals[i].steps > Codec.MAX_STEPS then return nil, "pack goal " .. i .. " has too many steps" end
	end
	return true, recipesByMember
end

-- goal table -> "!TIWG:1!…" string, or nil, err (shape failure / libs missing).
function Codec.encode(goal)
	local ok, err = checkShape(goal)
	if not ok then return nil, err end
	local Ace, LD = libs()
	if not (Ace and LD) then return nil, "goal libs unavailable" end
	local serialized = Ace:Serialize(goal)
	local compressed = LD:CompressDeflate(serialized)
	return Codec.PREFIX .. LD:EncodeForPrint(compressed)
end

-- string -> goal table, or nil, err (guardrail, framing, or shape failure).
function Codec.decode(str)
	if type(str) ~= "string" then return nil, "not a goal string" end
	if #str > Codec.MAX_INPUT then return nil, "goal string too large to import" end

	local ver, body = str:match("^!TIWG:(%d+)!(.*)$")
	if not ver then return nil, "not a goal string" end
	if tonumber(ver) ~= Codec.FORMAT then return nil, "unsupported goal transport version " .. ver end

	local Ace, LD = libs()
	if not (Ace and LD) then return nil, "goal libs unavailable" end

	local compressed = LD:DecodeForPrint(body)
	if not compressed then return nil, "goal string decode failed" end
	local serialized = LD:DecompressDeflate(compressed)
	if not serialized then return nil, "goal string decompress failed" end
	if #serialized > Codec.MAX_DECODED then return nil, "goal too large to import" end

	local ok, goal = Ace:Deserialize(serialized)
	if not ok then return nil, "goal deserialize failed" end

	local sok, serr = Codec.validateGoal(goal)
	if not sok then return nil, serr end

	return goal
end

-- The full shape contract for a goal table, independent of transport: shape +
-- the step cap. Exported because the site→addon payload (goals/sync.lua) carries
-- goal tables as literal Lua rather than encoded strings, and must enforce the
-- SAME rules the import box does — one contract, not two.
-- A valid leveling goal comes out with `recipes` in numeric-key form (JSON keys and
-- ids arrive as strings).
-- true, or nil, err.
function Codec.validateGoal(goal)
	local ok, recipes = checkShape(goal)
	if not ok then return nil, recipes end
	if #goal.steps > Codec.MAX_STEPS then return nil, "goal has too many steps" end
	if recipes then goal.recipes = recipes end
	return true
end

-- pack bundle -> "!TIWGP:1!…" string, or nil, err. (Symmetry with the backend;
-- the addon usually only decodes, but this keeps round-trip parity testable.)
function Codec.encodeBundle(bundle)
	local ok, err = checkBundleShape(bundle)
	if not ok then return nil, err end
	local Ace, LD = libs()
	if not (Ace and LD) then return nil, "goal libs unavailable" end
	return Codec.PREFIX_PACK .. LD:EncodeForPrint(LD:CompressDeflate(Ace:Serialize(bundle)))
end

-- "!TIWGP:1!…" string -> pack bundle table, or nil, err. Same guardrails as the
-- single-goal path; install is per-member (caller loops Store.install), so the
-- single-goal idempotency/dedup/capability rules all apply unchanged.
function Codec.decodeBundle(str)
	if type(str) ~= "string" then return nil, "not a pack string" end
	if #str > Codec.MAX_INPUT then return nil, "pack string too large to import" end

	local ver, body = str:match("^!TIWGP:(%d+)!(.*)$")
	if not ver then return nil, "not a pack string" end
	if tonumber(ver) ~= Codec.FORMAT then return nil, "unsupported pack transport version " .. ver end

	local Ace, LD = libs()
	if not (Ace and LD) then return nil, "goal libs unavailable" end

	local compressed = LD:DecodeForPrint(body)
	if not compressed then return nil, "pack string decode failed" end
	local serialized = LD:DecompressDeflate(compressed)
	if not serialized then return nil, "pack string decompress failed" end
	if #serialized > Codec.MAX_DECODED then return nil, "pack too large to import" end

	local ok, bundle = Ace:Deserialize(serialized)
	if not ok then return nil, "pack deserialize failed" end

	local sok, recipesByMember = checkBundleShape(bundle)
	if not sok then return nil, recipesByMember end
	for i, member in ipairs(bundle.goals) do
		if recipesByMember[i] then member.recipes = recipesByMember[i] end
	end

	return bundle
end

return ns
