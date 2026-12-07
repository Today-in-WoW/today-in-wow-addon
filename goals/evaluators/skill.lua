local _, ns = ...

-- goals/evaluators/skill.lua  ·  `skill` (profession leveling D7)
-- A profession's skill. params: profession (skill-line id), amount. Done when the
-- character's skill is at least amount; progress = the skill, max = amount (the
-- n / m on the panel and in the matrix). A profession the character does not have
-- reads 0. Stale when the answer is unknown: no profession API on the live client,
-- no substrate for an offline character, or a snapshot older than the skill record.
-- Reading is Substrate.skillFor: live for charKey nil, meta.skills otherwise.

ns.Goals.Registry.register("skill", {
	events = { "SKILL_LINES_CHANGED" },
	validate = function(params)
		return ns.Goals.Registry.checkParams(params, {
			required = { profession = "number", amount = "number" },
		})
	end,
	evaluate = function(params, charKey)
		local rank = ns.Goals.Substrate.skillFor(charKey, params.profession)
		if rank == nil then return { done = false, stale = true } end
		return { done = rank >= params.amount, progress = rank, max = params.amount }
	end,
})
