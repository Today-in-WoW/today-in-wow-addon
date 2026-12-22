local _, ns = ...
if ns.Game ~= "forever" then return end

-- ===========================================================================
-- goals/catalog_forever.lua  ·  GENERATED -- do not edit by hand.
--
-- Emitted from the Goal Repository DB by tools/build_catalog.py, which fetches
-- GET /api/goals/catalog-export?game=forever from production and serializes the fl_shipped
-- goals + activity buckets into the addon's Catalog contract. Curate goals on the
-- site, then regenerate -- .github/workflows/update-catalog.yml does this on a
-- schedule and opens a PR. See docs (goal-repository-plan.md §8) in the site repo.
-- The guard above keeps this file inert on the other game: one catalog per game.
-- ===========================================================================

ns.Goals = ns.Goals or {}
local Catalog = {}
ns.Goals.Catalog = Catalog

function Catalog.buckets()
	return {
		{
			desc = "Weekly quests and renown grinds across the worlds.",
			icon = "Interface\\Icons\\Achievement_Reputation_01",
			key = "reputation",
			label = "Reputation",
		},
		{
			desc = "World quests, assaults, and ritual sites out in the world.",
			icon = "Interface\\Icons\\Achievement_Zone_Ohnahranplains",
			key = "open-world",
			label = "Open World",
		},
		{
			desc = "Seasonal holidays and bonus weeks — shown while the event is live.",
			icon = "Interface\\Icons\\achievement_bg_masterofallbgs",
			key = "world-events",
			label = "World Events",
		},
		{
			desc = "Bountiful delve rewards and season-track progress.",
			icon = "Interface\\Icons\\ui_delves",
			key = "delves",
			label = "Delves",
		},
		{
			desc = "Fill your weekly vault slots from raid, Mythic+, and the world.",
			icon = "Interface\\Icons\\Achievement_RaidPrimalist_Raid",
			key = "vault",
			label = "Great Vault",
		},
		{
			desc = "Sparks, Voidcores, and weekly choice events.",
			icon = "Interface\\Icons\\Item_SparkofRagnoros",
			key = "endgame",
			label = "Endgame",
		},
		{
			desc = "Your weekly housing quest.",
			icon = "Interface\\Icons\\UI_HomeStone-64",
			key = "housing",
			label = "Housing",
		},
		{
			desc = "Weekly and one-time Knowledge Point sources for every profession.",
			icon = "Interface\\Icons\\INV_Misc_Book_11",
			key = "professions",
			label = "Professions",
		},
		{
			desc = "Daily rare-mount farms.",
			icon = "Interface\\Icons\\Ability_Mount_RidingHorse",
			key = "mounts",
			label = "Mounts",
		},
	}
end

function Catalog.entries()
	return {
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level Alchemy from 1 to 300. The route adapts the wow-professions.com Forever alchemy guide. The Working Overtime perk cuts the crafts you need in yellow and green, most of all after 225, so buy late materials in small batches. Herbalism saves most of the cost.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 171,
					},
				},
				icon = "trade_alchemy",
				id = "forever-alchemy-1-300",
				kind = "leveling",
				name = "Alchemy 1-300",
				profession = 171,
				recipes = {
					["11465"] = {
						grey = 290,
						n = 1,
						out = 9179,
						reagents = {
							{
								8839,
								1,
							},
							{
								3358,
								1,
							},
							{
								8925,
								1,
							},
						},
						yellow = 250,
					},
					["1245250"] = {
						grey = 15,
						n = 1,
						out = 247755,
						reagents = {
							{
								765,
								1,
							},
							{
								3371,
								1,
							},
						},
						yellow = 10,
					},
					["17551"] = {
						grey = 260,
						n = 2,
						out = 13423,
						reagents = {
							{
								13422,
								1,
							},
							{
								3372,
								1,
							},
						},
						yellow = 250,
					},
					["17554"] = {
						grey = 320,
						n = 1,
						out = 13445,
						reagents = {
							{
								13423,
								2,
							},
							{
								8838,
								1,
							},
							{
								8925,
								1,
							},
						},
						yellow = 280,
					},
					["2331"] = {
						grey = 105,
						n = 1,
						out = 2455,
						reagents = {
							{
								785,
								1,
							},
							{
								2447,
								1,
							},
							{
								3371,
								1,
							},
						},
						yellow = 65,
					},
					["2334"] = {
						grey = 120,
						n = 1,
						out = 2458,
						reagents = {
							{
								2449,
								2,
							},
							{
								2447,
								1,
							},
							{
								3371,
								1,
							},
						},
						yellow = 80,
					},
					["3171"] = {
						grey = 160,
						n = 1,
						out = 3383,
						reagents = {
							{
								785,
								1,
							},
							{
								2450,
								2,
							},
							{
								3371,
								1,
							},
						},
						yellow = 120,
					},
					["3173"] = {
						grey = 185,
						n = 1,
						out = 3385,
						reagents = {
							{
								785,
								1,
							},
							{
								3820,
								1,
							},
							{
								3371,
								1,
							},
						},
						yellow = 145,
					},
					["3452"] = {
						grey = 220,
						n = 1,
						out = 3827,
						reagents = {
							{
								3820,
								1,
							},
							{
								3356,
								1,
							},
							{
								3372,
								1,
							},
						},
						yellow = 180,
					},
					["7183"] = {
						grey = 95,
						n = 1,
						out = 5997,
						reagents = {
							{
								765,
								1,
							},
							{
								2447,
								1,
							},
							{
								3371,
								1,
							},
						},
						yellow = 55,
					},
					["7259"] = {
						grey = 250,
						n = 1,
						out = 6052,
						reagents = {
							{
								3357,
								1,
							},
							{
								3820,
								1,
							},
							{
								3372,
								1,
							},
						},
						yellow = 210,
					},
					["7837"] = {
						grey = 170,
						n = 2,
						out = 6371,
						reagents = {
							{
								6359,
								2,
							},
							{
								3371,
								1,
							},
						},
						yellow = 150,
					},
					["7845"] = {
						grey = 205,
						n = 1,
						out = 6373,
						reagents = {
							{
								6371,
								2,
							},
							{
								3356,
								1,
							},
							{
								3372,
								1,
							},
						},
						yellow = 165,
					},
				},
				rev = 2,
				route = {
					{
						at = {
							{
								label = "Tel'Athir (Stormwind)",
								map = 1453,
								x = 5560,
								y = 8560,
							},
							{
								label = "Vosur Brakthel (Ironforge)",
								map = 1455,
								x = 6650,
								y = 5540,
							},
							{
								label = "Milla Fairancora (Darnassus)",
								map = 1457,
								x = 5530,
								y = 2280,
							},
							{
								label = "Alchemist Mallory (Elwynn Forest)",
								map = 1429,
								x = 3990,
								y = 4830,
							},
							{
								label = "Cyndra Kindwhisper (Dolanaar)",
								map = 1438,
								x = 5760,
								y = 6070,
							},
							{
								label = "Valiena Swiftgale (Valanaar)",
								map = 2521,
								x = 5920,
								y = 7620,
							},
							{
								label = "Nyassa Swiftdraught (Shen'dar Village)",
								map = 2521,
								x = 4370,
								y = 4340,
							},
						},
						cap = 75,
						faction = "A",
						spell = 2259,
						type = "rank",
					},
					{
						at = {
							{
								label = "Whuut (Orgrimmar)",
								map = 1454,
								x = 5580,
								y = 3310,
							},
							{
								label = "Doctor Martin Felben (Undercity)",
								map = 1458,
								x = 4670,
								y = 7450,
							},
							{
								label = "Kray (Thunder Bluff)",
								map = 1456,
								x = 4680,
								y = 3440,
							},
							{
								label = "Miao'zan (Sen'jin Village)",
								map = 1411,
								x = 5540,
								y = 7400,
							},
							{
								label = "Carolai Anise (Brill)",
								map = 1420,
								x = 5950,
								y = 5220,
							},
							{
								label = "Valiena Swiftgale (Valanaar)",
								map = 2521,
								x = 5920,
								y = 7620,
							},
							{
								label = "Nyassa Swiftdraught (Shen'dar Village)",
								map = 2521,
								x = 4370,
								y = 4340,
							},
						},
						cap = 75,
						faction = "H",
						spell = 2259,
						type = "rank",
					},
					{
						spell = 1245250,
						to = 11,
						type = "craft",
					},
					{
						spell = 7183,
						to = 56,
						type = "craft",
					},
					{
						label = "Alchemy trainer",
						spell = 2331,
						type = "learn",
					},
					{
						spell = 2331,
						to = 70,
						type = "craft",
					},
					{
						label = "Alchemy trainer",
						spell = 2334,
						type = "learn",
					},
					{
						spell = 2334,
						to = 75,
						type = "craft",
					},
					{
						at = {
							{
								label = "Lilyssia Nightbreeze (Stormwind)",
								map = 1453,
								x = 5570,
								y = 8610,
							},
							{
								label = "Tally Berryfizz (Ironforge)",
								map = 1455,
								x = 6660,
								y = 5530,
							},
							{
								label = "Sylvanna Forestmoon (Darnassus)",
								map = 1457,
								x = 5610,
								y = 2410,
							},
						},
						cap = 150,
						faction = "A",
						level = 10,
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 3101,
						type = "rank",
					},
					{
						at = {
							{
								label = "Yelmak (Orgrimmar)",
								map = 1454,
								x = 5670,
								y = 3300,
							},
							{
								label = "Doctor Marsh (Undercity)",
								map = 1458,
								x = 5130,
								y = 7410,
							},
							{
								label = "Bena Winterhoof (Thunder Bluff)",
								map = 1456,
								x = 4660,
								y = 3320,
							},
						},
						cap = 150,
						faction = "H",
						level = 10,
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 3101,
						type = "rank",
					},
					{
						note = "Alternative: Rage Potion (recipe from Hagrus, Ranik or Xandar Goodbeard), orange to 90.",
						spell = 2334,
						to = 90,
						type = "craft",
					},
					{
						label = "Alchemy trainer",
						spell = 3171,
						type = "learn",
					},
					{
						spell = 3171,
						to = 120,
						type = "craft",
					},
					{
						label = "Alchemy trainer",
						spell = 3173,
						type = "learn",
					},
					{
						spell = 3173,
						to = 130,
						type = "craft",
					},
					{
						label = "Alchemy trainer",
						spell = 7837,
						type = "learn",
					},
					{
						note = "Make all the oil the next step needs here. The crafts shown include it.",
						spell = 7837,
						to = 150,
						type = "craft",
					},
					{
						at = {
							{
								label = "Ainethil (Darnassus)",
								map = 1457,
								x = 5490,
								y = 2400,
							},
							{
								label = "Master Mycologist Shurome (Felwood)",
								map = 1448,
								x = 5150,
								y = 8200,
							},
						},
						cap = 225,
						faction = "A",
						level = 20,
						note = "The Felwood trainer teaches Expert and Artisan to both factions.",
						spell = 3464,
						type = "rank",
					},
					{
						at = {
							{
								label = "Doctor Herbert Halsey (Undercity)",
								map = 1458,
								x = 4790,
								y = 7310,
							},
							{
								label = "Master Mycologist Shurome (Felwood)",
								map = 1448,
								x = 5150,
								y = 8200,
							},
						},
						cap = 225,
						faction = "H",
						level = 20,
						note = "The Felwood trainer teaches Expert and Artisan to both factions.",
						spell = 3464,
						type = "rank",
					},
					{
						label = "Expert Alchemy trainer",
						spell = 7845,
						type = "learn",
					},
					{
						spell = 7845,
						to = 166,
						type = "craft",
					},
					{
						label = "Expert Alchemy trainer",
						spell = 3452,
						type = "learn",
					},
					{
						spell = 3452,
						to = 195,
						type = "craft",
					},
					{
						faction = "A",
						item = 6057,
						label = "Logannas (Feathermoon Stronghold, Feralas)",
						note = "Binds on pickup: buy it on this character. Also sold by Alchemist Pestlezugg (Gadgetzan).",
						spell = 7259,
						type = "learn",
					},
					{
						faction = "H",
						item = 6057,
						label = "Bronk (Camp Mojache, Feralas)",
						note = "Binds on pickup: buy it on this character. Also sold by Alchemist Pestlezugg (Gadgetzan).",
						spell = 7259,
						type = "learn",
					},
					{
						item = 6057,
						label = "Glyx Brewright (Booty Bay)",
						note = "Binds on pickup: buy it on this character. Also sold by Alchemist Pestlezugg (Gadgetzan).",
						spell = 7259,
						type = "learn",
					},
					{
						spell = 7259,
						to = 225,
						type = "craft",
					},
					{
						at = {
							{
								label = "Kylanna Windwhisper (Feathermoon Stronghold, Feralas)",
								map = 1444,
								x = 3260,
								y = 4380,
							},
							{
								label = "Master Mycologist Shurome (Felwood)",
								map = 1448,
								x = 5150,
								y = 8200,
							},
						},
						cap = 300,
						faction = "A",
						level = 35,
						note = "The Felwood trainer also teaches it, even before Alchemy 200.",
						spell = 11611,
						type = "rank",
					},
					{
						at = {
							{
								label = "Rogvar (Stonard, Swamp of Sorrows)",
								map = 1435,
								x = 4850,
								y = 5580,
							},
							{
								label = "Master Mycologist Shurome (Felwood)",
								map = 1448,
								x = 5150,
								y = 8200,
							},
						},
						cap = 300,
						faction = "H",
						level = 35,
						note = "The Felwood trainer also teaches it, even before Alchemy 200.",
						spell = 11611,
						type = "rank",
					},
					{
						note = "Green for the last 5 points.",
						spell = 7259,
						to = 235,
						type = "craft",
					},
					{
						label = "Artisan Alchemy trainer",
						spell = 11465,
						type = "learn",
					},
					{
						spell = 11465,
						to = 250,
						type = "craft",
					},
					{
						label = "Artisan Alchemy trainer",
						spell = 17551,
						type = "learn",
					},
					{
						note = "Make all the oil the last step needs here. The crafts shown include it.",
						spell = 17551,
						to = 260,
						type = "craft",
					},
					{
						spell = 11465,
						to = 265,
						type = "craft",
					},
					{
						faction = "A",
						item = 13478,
						label = "Soolie Berryfizz (Ironforge)",
						spell = 17554,
						type = "learn",
					},
					{
						faction = "H",
						item = 13478,
						label = "Kor'geld (Orgrimmar)",
						spell = 17554,
						type = "learn",
					},
					{
						note = "Its recipe item is named Recipe: Elixir of Superior Defense. Yellow from 280: make a few extra.",
						spell = 17554,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
				vendor = {
					3371,
					3372,
					8925,
				},
			},
			popular = true,
		},
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level Blacksmithing from 1 to 300 with no world-drop plans. The route adapts the wow-professions.com Forever blacksmithing guide; its notes name the cheaper plan routes. The Working Overtime perk cuts the crafts you need in yellow and green, so buy late materials in small batches.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 164,
					},
				},
				icon = "trade_blacksmithing",
				id = "forever-blacksmithing-1-300",
				kind = "leveling",
				name = "Blacksmithing 1-300",
				profession = 164,
				recipes = {
					["10001"] = {
						grey = 255,
						n = 1,
						out = 7945,
						reagents = {
							{
								3860,
								16,
							},
							{
								7971,
								1,
							},
							{
								1210,
								4,
							},
							{
								7966,
								1,
							},
							{
								4304,
								2,
							},
						},
						yellow = 230,
					},
					["16641"] = {
						grey = 235,
						n = 1,
						out = 12404,
						reagents = {
							{
								12365,
								1,
							},
						},
						yellow = 230,
					},
					["16647"] = {
						grey = 280,
						n = 1,
						out = 12424,
						reagents = {
							{
								12359,
								22,
							},
							{
								8170,
								6,
							},
							{
								7909,
								1,
							},
						},
						yellow = 260,
					},
					["16649"] = {
						grey = 285,
						n = 1,
						out = 12425,
						reagents = {
							{
								12359,
								20,
							},
							{
								7910,
								1,
							},
						},
						yellow = 265,
					},
					["16657"] = {
						grey = 310,
						n = 1,
						out = 12426,
						reagents = {
							{
								12359,
								34,
							},
							{
								7910,
								1,
							},
							{
								7909,
								1,
							},
						},
						yellow = 290,
					},
					["16730"] = {
						grey = 320,
						n = 1,
						out = 12429,
						reagents = {
							{
								12359,
								44,
							},
							{
								7910,
								2,
							},
						},
						yellow = 300,
					},
					["2660"] = {
						grey = 55,
						n = 1,
						out = 2862,
						reagents = {
							{
								2835,
								1,
							},
						},
						yellow = 15,
					},
					["2668"] = {
						grey = 150,
						n = 1,
						out = 2865,
						reagents = {
							{
								2841,
								6,
							},
						},
						yellow = 120,
					},
					["2672"] = {
						grey = 155,
						n = 1,
						out = 2868,
						reagents = {
							{
								2841,
								5,
							},
							{
								3478,
								2,
							},
						},
						yellow = 125,
					},
					["3320"] = {
						grey = 85,
						n = 1,
						out = 3470,
						reagents = {
							{
								2835,
								2,
							},
						},
						yellow = 45,
					},
					["3326"] = {
						grey = 90,
						n = 1,
						out = 3478,
						reagents = {
							{
								2836,
								2,
							},
						},
						yellow = 50,
					},
					["3331"] = {
						grey = 165,
						n = 1,
						out = 3482,
						reagents = {
							{
								2841,
								6,
							},
							{
								2842,
								1,
							},
							{
								3478,
								2,
							},
						},
						yellow = 135,
					},
					["3333"] = {
						grey = 170,
						n = 1,
						out = 3483,
						reagents = {
							{
								2841,
								8,
							},
							{
								2842,
								1,
							},
							{
								3478,
								2,
							},
						},
						yellow = 140,
					},
					["3337"] = {
						grey = 125,
						n = 1,
						out = 3486,
						reagents = {
							{
								2838,
								3,
							},
						},
						yellow = 100,
					},
					["3501"] = {
						grey = 190,
						n = 1,
						out = 3835,
						reagents = {
							{
								3575,
								6,
							},
							{
								2605,
								1,
							},
						},
						yellow = 165,
					},
					["7223"] = {
						grey = 210,
						n = 1,
						out = 6040,
						reagents = {
							{
								3859,
								5,
							},
							{
								3486,
								2,
							},
						},
						yellow = 185,
					},
					["9918"] = {
						grey = 185,
						n = 1,
						out = 7964,
						reagents = {
							{
								7912,
								1,
							},
						},
						yellow = 175,
					},
					["9920"] = {
						grey = 185,
						n = 1,
						out = 7966,
						reagents = {
							{
								7912,
								4,
							},
						},
						yellow = 175,
					},
					["9931"] = {
						grey = 225,
						n = 1,
						out = 7920,
						reagents = {
							{
								3860,
								12,
							},
						},
						yellow = 205,
					},
					["9961"] = {
						grey = 245,
						n = 1,
						out = 7931,
						reagents = {
							{
								3860,
								10,
							},
							{
								4338,
								6,
							},
						},
						yellow = 225,
					},
					["9993"] = {
						grey = 235,
						n = 1,
						out = 7941,
						reagents = {
							{
								3860,
								12,
							},
							{
								3864,
								2,
							},
							{
								7966,
								1,
							},
							{
								4234,
								4,
							},
						},
						yellow = 210,
					},
				},
				rev = 2,
				route = {
					{
						at = {
							{
								label = "Dane Lindgren (Stormwind)",
								map = 1453,
								x = 6410,
								y = 3690,
							},
							{
								label = "Groum Stonebeard (Ironforge)",
								map = 1455,
								x = 5210,
								y = 4190,
							},
							{
								label = "Smith Argus (Goldshire)",
								map = 1429,
								x = 4170,
								y = 6560,
							},
							{
								label = "Tognus Flintfire (Kharanos)",
								map = 1426,
								x = 4530,
								y = 5200,
							},
							{
								label = "Delfrum Flintbeard (Auberdine)",
								map = 1439,
								x = 3820,
								y = 4100,
							},
							{
								label = "Daeann Steelwind (Valanaar)",
								map = 2521,
								x = 6540,
								y = 8010,
							},
							{
								label = "Aedi Thriceforged (Shen'dar Village)",
								map = 2521,
								x = 4490,
								y = 4420,
							},
						},
						cap = 75,
						faction = "A",
						note = "Buy a Blacksmith Hammer.",
						spell = 2018,
						type = "rank",
					},
					{
						at = {
							{
								label = "Ug'thok (Orgrimmar)",
								map = 1454,
								x = 8070,
								y = 2360,
							},
							{
								label = "Basil Frye (Undercity)",
								map = 1458,
								x = 6000,
								y = 2900,
							},
							{
								label = "Thrag Stonehoof (Thunder Bluff)",
								map = 1456,
								x = 3940,
								y = 5690,
							},
							{
								label = "Dwukk (Razor Hill)",
								map = 1411,
								x = 5210,
								y = 4070,
							},
							{
								label = "Angus Hammerhand (Bandarion Keep, Tirisfal)",
								map = 1420,
								x = 2110,
								y = 4580,
							},
							{
								label = "Daeann Steelwind (Valanaar)",
								map = 2521,
								x = 6540,
								y = 8010,
							},
							{
								label = "Aedi Thriceforged (Shen'dar Village)",
								map = 2521,
								x = 4490,
								y = 4420,
							},
						},
						cap = 75,
						faction = "H",
						note = "Buy a Blacksmith Hammer.",
						spell = 2018,
						type = "rank",
					},
					{
						spell = 2660,
						to = 25,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 3320,
						type = "learn",
					},
					{
						spell = 3320,
						to = 75,
						type = "craft",
					},
					{
						at = {
							{
								label = "Therum Deepforge (Stormwind)",
								map = 1453,
								x = 6360,
								y = 3680,
							},
							{
								label = "Rotgath Stonebeard (Ironforge)",
								map = 1455,
								x = 5190,
								y = 4240,
							},
							{
								label = "Daeann Steelwind (Valanaar, Zephras Isle)",
								map = 2521,
								x = 6540,
								y = 8010,
							},
						},
						cap = 150,
						faction = "A",
						level = 10,
						note = "Learn it before 75.",
						spell = 3100,
						type = "rank",
					},
					{
						at = {
							{
								label = "Snarl (Orgrimmar)",
								map = 1454,
								x = 7960,
								y = 2320,
							},
							{
								label = "James Van Brunt (Undercity)",
								map = 1458,
								x = 6120,
								y = 3030,
							},
							{
								label = "Karn Stonehoof (Thunder Bluff)",
								map = 1456,
								x = 3950,
								y = 5530,
							},
							{
								label = "Daeann Steelwind (Valanaar, Zephras Isle)",
								map = 2521,
								x = 6540,
								y = 8010,
							},
						},
						cap = 150,
						faction = "H",
						level = 10,
						note = "Learn it before 75.",
						spell = 3100,
						type = "rank",
					},
					{
						label = "Blacksmithing trainer",
						spell = 3326,
						type = "learn",
					},
					{
						note = "Make all the stones the later bracers, boots and gauntlets need here. The crafts shown include them.",
						spell = 3326,
						to = 84,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 2668,
						type = "learn",
					},
					{
						spell = 2668,
						to = 95,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 2672,
						type = "learn",
					},
					{
						spell = 2672,
						to = 100,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 3337,
						type = "learn",
					},
					{
						note = "Make all the stones Golden Scale Bracers need here. The crafts shown include them.",
						spell = 3337,
						to = 115,
						type = "craft",
					},
					{
						spell = 2672,
						to = 126,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 3331,
						type = "learn",
					},
					{
						spell = 3331,
						to = 136,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 3333,
						type = "learn",
					},
					{
						spell = 3333,
						to = 140,
						type = "craft",
					},
					{
						label = "Expert Blacksmithing trainer",
						spell = 3501,
						type = "learn",
					},
					{
						spell = 3501,
						to = 150,
						type = "craft",
					},
					{
						at = {
							map = 1455,
							x = 5240,
							y = 4120,
						},
						cap = 225,
						faction = "A",
						label = "Bengus Deepforge (Ironforge)",
						level = 20,
						spell = 3538,
						type = "rank",
					},
					{
						at = {
							map = 1454,
							x = 8230,
							y = 2300,
						},
						cap = 225,
						faction = "H",
						label = "Saru Steelfury (Orgrimmar)",
						level = 20,
						spell = 3538,
						type = "rank",
					},
					{
						spell = 3501,
						to = 175,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 9920,
						type = "learn",
					},
					{
						note = "Make all the stones the later axe and mace need here. The crafts shown include them.",
						spell = 9920,
						to = 180,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 9918,
						type = "learn",
					},
					{
						spell = 9918,
						to = 185,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 7223,
						type = "learn",
					},
					{
						spell = 7223,
						to = 195,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 9931,
						type = "learn",
					},
					{
						spell = 9931,
						to = 210,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 9993,
						type = "learn",
					},
					{
						note = "Cheaper with Plans: Mithril Spurs (world drop): Mithril Spurs 210-225 and 235-245.",
						spell = 9993,
						to = 215,
						type = "craft",
					},
					{
						label = "Brikk Keencraft (Booty Bay)",
						spell = 9961,
						type = "learn",
					},
					{
						spell = 9961,
						to = 225,
						type = "craft",
					},
					{
						at = {
							map = 1434,
							x = 2900,
							y = 7550,
						},
						cap = 300,
						label = "Brikk Keencraft (Booty Bay)",
						level = 35,
						spell = 9785,
						type = "rank",
					},
					{
						label = "Brikk Keencraft (Booty Bay)",
						spell = 16641,
						type = "learn",
					},
					{
						spell = 16641,
						to = 235,
						type = "craft",
					},
					{
						label = "Blacksmithing trainer",
						spell = 10001,
						type = "learn",
					},
					{
						note = "Alternative: Heavy Mithril Boots, 11 crafts.",
						spell = 10001,
						to = 240,
						type = "craft",
					},
					{
						label = "Quest from Derotain Mudsipper (Tanaris)",
						note = "Do A Blue Light Bargain first. The plate quests need level 50 and Thorium Bars.",
						spell = 16647,
						type = "learn",
					},
					{
						spell = 16647,
						to = 245,
						type = "craft",
					},
					{
						label = "Quest from Derotain Mudsipper (Tanaris)",
						spell = 16649,
						type = "learn",
					},
					{
						note = "245-255 is cheaper with a world-drop plan: Dazzling Mithril Rapier or Runed Mithril Hammer.",
						spell = 16649,
						to = 270,
						type = "craft",
					},
					{
						label = "Quest from Derotain Mudsipper (Tanaris)",
						spell = 16657,
						type = "learn",
					},
					{
						note = "With plans from the Auction House, Radiant Boots or Thorium Leggings are cheaper.",
						spell = 16657,
						to = 290,
						type = "craft",
					},
					{
						label = "Quest from Derotain Mudsipper (Tanaris)",
						spell = 16730,
						type = "learn",
					},
					{
						spell = 16730,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
				vendor = {
					2605,
				},
			},
			popular = true,
		},
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level Cooking from 1 to 300. The route adapts the wow-professions.com Forever cooking guide. Cooking takes no profession slot. Place a Basic Campfire Kit from your bags to cook. Fishing saves most of the cost.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 185,
					},
				},
				icon = "inv_misc_food_15",
				id = "forever-cooking-1-300",
				kind = "leveling",
				name = "Cooking 1-300",
				profession = 185,
				recipes = {
					["15855"] = {
						grey = 255,
						n = 1,
						out = 12210,
						reagents = {
							{
								12184,
								1,
							},
							{
								2692,
								1,
							},
						},
						yellow = 215,
					},
					["18238"] = {
						grey = 305,
						n = 1,
						out = 6887,
						reagents = {
							{
								4603,
								1,
							},
						},
						yellow = 265,
					},
					["18243"] = {
						grey = 330,
						n = 1,
						out = 13931,
						reagents = {
							{
								13759,
								1,
							},
							{
								159,
								1,
							},
						},
						yellow = 290,
					},
					["6500"] = {
						grey = 205,
						n = 1,
						out = 5527,
						reagents = {
							{
								5504,
								1,
							},
							{
								2692,
								1,
							},
						},
						yellow = 165,
					},
					["7751"] = {
						grey = 85,
						n = 1,
						out = 6290,
						reagents = {
							{
								6291,
								1,
							},
						},
						yellow = 45,
					},
					["7753"] = {
						grey = 130,
						n = 1,
						out = 4592,
						reagents = {
							{
								6289,
								1,
							},
						},
						yellow = 90,
					},
					["7755"] = {
						grey = 180,
						n = 1,
						out = 4593,
						reagents = {
							{
								6308,
								1,
							},
						},
						yellow = 140,
					},
					["7827"] = {
						grey = 130,
						n = 1,
						out = 5095,
						reagents = {
							{
								6361,
								1,
							},
						},
						yellow = 90,
					},
				},
				rev = 2,
				route = {
					{
						at = {
							{
								label = "Stephen Ryback (Stormwind)",
								map = 1453,
								x = 7820,
								y = 5320,
							},
							{
								label = "Daryl Riknussun (Ironforge)",
								map = 1455,
								x = 6000,
								y = 3670,
							},
							{
								label = "Alegorn (Darnassus)",
								map = 1457,
								x = 4890,
								y = 2120,
							},
							{
								label = "Tomas (Goldshire inn)",
								map = 1429,
								x = 4430,
								y = 6600,
							},
							{
								label = "Gremlock Pilsnor (Kharanos)",
								map = 1426,
								x = 4760,
								y = 5230,
							},
							{
								label = "Zarrin (Dolanaar)",
								map = 1438,
								x = 5710,
								y = 6120,
							},
							{
								label = "Nyalah Brightfire (Valanaar)",
								map = 2521,
								x = 6060,
								y = 7270,
							},
							{
								label = "Zerril Softbreeze (Shen'dar Village)",
								map = 2521,
								x = 4390,
								y = 4390,
							},
						},
						cap = 75,
						faction = "A",
						spell = 2550,
						type = "rank",
					},
					{
						at = {
							{
								label = "Zamja (Orgrimmar)",
								map = 1454,
								x = 5750,
								y = 5390,
							},
							{
								label = "Eunice Burch (Undercity)",
								map = 1458,
								x = 6220,
								y = 4460,
							},
							{
								label = "Aska Mistrunner (Thunder Bluff)",
								map = 1456,
								x = 5080,
								y = 5290,
							},
							{
								label = "Cook Torka (Razor Hill)",
								map = 1411,
								x = 5110,
								y = 4250,
							},
							{
								label = "Pyall Silentstride (Bloodhoof Village)",
								map = 1412,
								x = 4500,
								y = 6160,
							},
							{
								label = "William Pickman (Brill inn)",
								map = 1420,
								x = 6180,
								y = 5150,
							},
							{
								label = "Nyalah Brightfire (Valanaar)",
								map = 2521,
								x = 6060,
								y = 7270,
							},
							{
								label = "Zerril Softbreeze (Shen'dar Village)",
								map = 2521,
								x = 4390,
								y = 4390,
							},
						},
						cap = 75,
						faction = "H",
						spell = 2550,
						type = "rank",
					},
					{
						faction = "A",
						item = 6325,
						label = "Catherine Leland (Stormwind)",
						spell = 7751,
						type = "learn",
					},
					{
						faction = "H",
						item = 6325,
						label = "Lizbeth Cromwell (Undercity); Naal Mistrunner (Thunder Bluff)",
						spell = 7751,
						type = "learn",
					},
					{
						note = "Alternative: Slitherskin Mackerel.",
						spell = 7751,
						to = 50,
						type = "craft",
					},
					{
						at = {
							{
								label = "Stephen Ryback (Stormwind)",
								map = 1453,
								x = 7820,
								y = 5320,
							},
							{
								label = "Daryl Riknussun (Ironforge)",
								map = 1455,
								x = 6000,
								y = 3670,
							},
							{
								label = "Alegorn (Darnassus)",
								map = 1457,
								x = 4890,
								y = 2120,
							},
						},
						cap = 150,
						faction = "A",
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 3102,
						type = "rank",
					},
					{
						at = {
							{
								label = "Zamja (Orgrimmar)",
								map = 1454,
								x = 5750,
								y = 5390,
							},
							{
								label = "Eunice Burch (Undercity)",
								map = 1458,
								x = 6220,
								y = 4460,
							},
							{
								label = "Aska Mistrunner (Thunder Bluff)",
								map = 1456,
								x = 5080,
								y = 5290,
							},
						},
						cap = 150,
						faction = "H",
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 3102,
						type = "rank",
					},
					{
						faction = "A",
						item = 6368,
						label = "Cooking supply vendor",
						spell = 7827,
						type = "learn",
					},
					{
						faction = "A",
						spell = 7827,
						to = 100,
						type = "craft",
					},
					{
						faction = "H",
						item = 6328,
						label = "Cooking supply vendor",
						spell = 7753,
						type = "learn",
					},
					{
						faction = "H",
						spell = 7753,
						to = 100,
						type = "craft",
					},
					{
						faction = "A",
						item = 6330,
						label = "Catherine Leland (Stormwind); Lindea Rabonne (Hillsbrad Foothills)",
						spell = 7755,
						type = "learn",
					},
					{
						faction = "H",
						item = 6330,
						label = "Ronald Burch (Undercity); Naal Mistrunner (Thunder Bluff)",
						spell = 7755,
						type = "learn",
					},
					{
						spell = 7755,
						to = 150,
						type = "craft",
					},
					{
						cap = 225,
						faction = "A",
						label = "Expert Cookbook from Shandrina (Mystral Lake, Ashenvale)",
						note = "The book needs Cooking 125. Check the Auction House first.",
						spell = 3413,
						type = "rank",
					},
					{
						cap = 225,
						faction = "H",
						label = "Expert Cookbook from Wulan (Shadowprey Village, Desolace)",
						note = "The book needs Cooking 125. Check the Auction House first.",
						spell = 3413,
						type = "rank",
					},
					{
						label = "Cooking trainer",
						spell = 6500,
						type = "learn",
					},
					{
						spell = 6500,
						to = 175,
						type = "craft",
					},
					{
						faction = "A",
						item = 12228,
						label = "Hammon Karwn (Arathi Highlands); Helenia Olden (Dustwallow Marsh)",
						note = "Binds on pickup: buy it on this character.",
						spell = 15855,
						type = "learn",
					},
					{
						faction = "H",
						item = 12228,
						label = "Keena (Arathi Highlands); Ogg'marr (Dustwallow Marsh)",
						note = "Binds on pickup: buy it on this character.",
						spell = 15855,
						type = "learn",
					},
					{
						note = "Alternative: Mithril Headed Trout.",
						spell = 15855,
						to = 225,
						type = "craft",
					},
					{
						cap = 300,
						label = "Quest Clamlette Surprise, Dirge Quikcleave (Gadgetzan)",
						level = 35,
						note = "Needs Cooking 225. Bring 12 Giant Egg, 10 Zesty Clam Meat and 20 Alterac Swiss.",
						spell = 18260,
						type = "rank",
					},
					{
						item = 13939,
						label = "Gikkix (Steamwheedle Port, Tanaris)",
						spell = 18238,
						type = "learn",
					},
					{
						note = "Alternative: Filet of Redgill.",
						spell = 18238,
						to = 285,
						type = "craft",
					},
					{
						item = 13945,
						label = "Gikkix (Steamwheedle Port, Tanaris)",
						spell = 18243,
						type = "learn",
					},
					{
						spell = 18243,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
				vendor = {
					2692,
					159,
				},
			},
			popular = true,
		},
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level Enchanting from 1 to 300 on the Strange Dust path. The route adapts the wow-professions.com Forever enchanting guide. Enchants need a target item, so cast them from the Professions window. Disenchanting also gives skill points early on.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 333,
					},
				},
				icon = "trade_engraving",
				id = "forever-enchanting-1-300",
				kind = "leveling",
				name = "Enchanting 1-300",
				profession = 333,
				recipes = {
					["13628"] = {
						grey = 215,
						n = 1,
						out = 11130,
						reagents = {
							{
								11128,
								1,
							},
							{
								5500,
								1,
							},
							{
								11082,
								1,
							},
							{
								11083,
								1,
							},
						},
						yellow = 175,
					},
					["13637"] = {
						grey = 220,
						n = 1,
						out = 0,
						reagents = {
							{
								11083,
								1,
							},
						},
						yellow = 180,
					},
					["13702"] = {
						grey = 260,
						n = 1,
						out = 11145,
						reagents = {
							{
								11144,
								1,
							},
							{
								7971,
								1,
							},
							{
								11135,
								1,
							},
							{
								11137,
								1,
							},
						},
						yellow = 220,
					},
					["13746"] = {
						grey = 265,
						n = 1,
						out = 0,
						reagents = {
							{
								11137,
								1,
							},
						},
						yellow = 225,
					},
					["13815"] = {
						grey = 270,
						n = 1,
						out = 0,
						reagents = {
							{
								11137,
								1,
							},
						},
						yellow = 230,
					},
					["20017"] = {
						grey = 325,
						n = 1,
						out = 0,
						reagents = {
							{
								11176,
								6,
							},
						},
						yellow = 285,
					},
					["20051"] = {
						grey = 350,
						n = 1,
						out = 16207,
						reagents = {
							{
								16206,
								1,
							},
							{
								13926,
								1,
							},
							{
								16204,
								10,
							},
							{
								16203,
								4,
							},
							{
								14343,
								4,
							},
							{
								14344,
								2,
							},
						},
						yellow = 310,
					},
					["25125"] = {
						grey = 180,
						n = 1,
						out = 20745,
						reagents = {
							{
								11083,
								1,
							},
							{
								17034,
								2,
							},
							{
								3372,
								1,
							},
						},
						yellow = 160,
					},
					["25126"] = {
						grey = 230,
						n = 1,
						out = 20746,
						reagents = {
							{
								11137,
								1,
							},
							{
								17035,
								2,
							},
							{
								3372,
								1,
							},
						},
						yellow = 210,
					},
					["25127"] = {
						grey = 280,
						n = 1,
						out = 20747,
						reagents = {
							{
								11176,
								1,
							},
							{
								8831,
								1,
							},
							{
								8925,
								1,
							},
						},
						yellow = 260,
					},
					["25128"] = {
						grey = 305,
						n = 1,
						out = 20750,
						reagents = {
							{
								16204,
								3,
							},
							{
								4625,
								2,
							},
							{
								8925,
								1,
							},
						},
						yellow = 285,
					},
					["7418"] = {
						grey = 25,
						n = 1,
						out = 0,
						reagents = {
							{
								247786,
								1,
							},
						},
						yellow = 20,
					},
					["7420"] = {
						grey = 110,
						n = 1,
						out = 0,
						reagents = {
							{
								10940,
								1,
							},
						},
						yellow = 70,
					},
					["7421"] = {
						grey = 10,
						n = 1,
						out = 6218,
						reagents = {
							{
								6217,
								1,
							},
							{
								247786,
								1,
							},
						},
						yellow = 5,
					},
					["7457"] = {
						grey = 140,
						n = 1,
						out = 0,
						reagents = {
							{
								10940,
								2,
							},
						},
						yellow = 100,
					},
					["7771"] = {
						grey = 150,
						n = 1,
						out = 0,
						reagents = {
							{
								10940,
								2,
							},
						},
						yellow = 110,
					},
					["7795"] = {
						grey = 170,
						n = 1,
						out = 6339,
						reagents = {
							{
								6338,
								1,
							},
							{
								10940,
								3,
							},
							{
								10938,
								4,
							},
							{
								1210,
								1,
							},
						},
						yellow = 130,
					},
					["7863"] = {
						grey = 190,
						n = 1,
						out = 0,
						reagents = {
							{
								10940,
								4,
							},
						},
						yellow = 150,
					},
				},
				rev = 2,
				route = {
					{
						at = {
							{
								label = "Betty Quin (Stormwind)",
								map = 1453,
								x = 5310,
								y = 7380,
							},
							{
								label = "Thonys Pillarstone (Ironforge)",
								map = 1455,
								x = 6040,
								y = 4490,
							},
							{
								label = "Lalina Summermoon (Darnassus)",
								map = 1457,
								x = 5890,
								y = 1280,
							},
							{
								label = "Alanna Raveneye (Teldrassil)",
								map = 1438,
								x = 3680,
								y = 3420,
							},
							{
								label = "Eaysaa Brightgust (Valanaar)",
								map = 2521,
								x = 5920,
								y = 7630,
							},
							{
								label = "Nasalanna Windsinger (Shen'dar Village)",
								map = 2521,
								x = 4320,
								y = 4320,
							},
						},
						cap = 75,
						faction = "A",
						note = "Mote of Magic is sold next to the trainers.",
						spell = 7411,
						type = "rank",
					},
					{
						at = {
							{
								label = "Jhag (Orgrimmar)",
								map = 1454,
								x = 5350,
								y = 3840,
							},
							{
								label = "Malcomb Wynn (Undercity)",
								map = 1458,
								x = 6230,
								y = 6050,
							},
							{
								label = "Mot Dawnstrider (Thunder Bluff)",
								map = 1456,
								x = 4490,
								y = 3900,
							},
							{
								label = "Pa'zula (Sen'jin Village)",
								map = 1411,
								x = 5670,
								y = 7370,
							},
							{
								label = "Vance Undergloom (Brill inn)",
								map = 1420,
								x = 6180,
								y = 5160,
							},
							{
								label = "Eaysaa Brightgust (Valanaar)",
								map = 2521,
								x = 5920,
								y = 7630,
							},
							{
								label = "Nasalanna Windsinger (Shen'dar Village)",
								map = 2521,
								x = 4320,
								y = 4320,
							},
						},
						cap = 75,
						faction = "H",
						spell = 7411,
						type = "rank",
					},
					{
						spell = 7421,
						to = 2,
						type = "craft",
					},
					{
						spell = 7418,
						to = 21,
						type = "craft",
					},
					{
						label = "Enchanting trainer",
						spell = 7420,
						type = "learn",
					},
					{
						spell = 7420,
						to = 75,
						type = "craft",
					},
					{
						at = {
							{
								label = "Lucan Cordell (Stormwind)",
								map = 1453,
								x = 5310,
								y = 7430,
							},
							{
								label = "Gimble Thistlefuzz (Ironforge)",
								map = 1455,
								x = 5980,
								y = 4550,
							},
							{
								label = "Taladan (Darnassus)",
								map = 1457,
								x = 5860,
								y = 1320,
							},
						},
						cap = 150,
						faction = "A",
						level = 10,
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 7412,
						type = "rank",
					},
					{
						at = {
							{
								label = "Godan (Orgrimmar)",
								map = 1454,
								x = 5390,
								y = 3840,
							},
							{
								label = "Lavinia Crowe (Undercity)",
								map = 1458,
								x = 6240,
								y = 6160,
							},
							{
								label = "Teg Dawnstrider (Thunder Bluff)",
								map = 1456,
								x = 4490,
								y = 3770,
							},
						},
						cap = 150,
						faction = "H",
						level = 10,
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 7412,
						type = "rank",
					},
					{
						note = "Alternative from 21: Enchant Bracer - Minor Deflect with Lesser Magic Essence.",
						spell = 7420,
						to = 85,
						type = "craft",
					},
					{
						label = "Enchanting trainer",
						spell = 7457,
						type = "learn",
					},
					{
						spell = 7457,
						to = 100,
						type = "craft",
					},
					{
						label = "Enchanting trainer",
						spell = 7771,
						type = "learn",
					},
					{
						spell = 7771,
						to = 109,
						type = "craft",
					},
					{
						label = "Enchanting trainer",
						spell = 7795,
						type = "learn",
					},
					{
						spell = 7795,
						to = 110,
						type = "craft",
					},
					{
						note = "Yellow the whole way. If you stop short of 130, start the next step.",
						spell = 7771,
						to = 130,
						type = "craft",
					},
					{
						label = "Enchanting trainer",
						spell = 7863,
						type = "learn",
					},
					{
						spell = 7863,
						to = 150,
						type = "craft",
					},
					{
						at = {
							{
								label = "Kitta Firewind (Elwynn Forest)",
								map = 1429,
								x = 6490,
								y = 7060,
							},
							{
								label = "Vanessa Sellers (Dalaran)",
								map = 1416,
								x = 1680,
								y = 6230,
							},
							{
								label = "Melanie Sable (Riverglades)",
								map = 2548,
								x = 6620,
								y = 8320,
							},
						},
						cap = 225,
						faction = "A",
						level = 20,
						spell = 7413,
						type = "rank",
					},
					{
						at = {
							map = 1442,
							x = 4920,
							y = 5710,
						},
						cap = 225,
						faction = "H",
						label = "Hgarth (Stonetalon Mountains)",
						level = 20,
						spell = 7413,
						type = "rank",
					},
					{
						label = "Enchanting trainer",
						spell = 13628,
						type = "learn",
					},
					{
						spell = 13628,
						to = 151,
						type = "craft",
					},
					{
						faction = "A",
						item = 20752,
						label = "Jessara Cordell (Stormwind); Tilli Thistlefuzz (Ironforge); Vaean (Darnassus)",
						spell = 25125,
						type = "learn",
					},
					{
						faction = "H",
						item = 20752,
						label = "Kithas (Orgrimmar); Thaddeus Webb (Undercity); Nata Dawnstrider (Thunder Bluff)",
						spell = 25125,
						type = "learn",
					},
					{
						spell = 25125,
						to = 165,
						type = "craft",
					},
					{
						label = "Expert Enchanting trainer",
						spell = 13637,
						type = "learn",
					},
					{
						note = "Yellow from 180.",
						spell = 13637,
						to = 200,
						type = "craft",
					},
					{
						label = "Enchanting trainer",
						spell = 13702,
						type = "learn",
					},
					{
						spell = 13702,
						to = 201,
						type = "craft",
					},
					{
						faction = "A",
						item = 20753,
						label = "Jessara Cordell (Stormwind); Tilli Thistlefuzz (Ironforge); Vaean (Darnassus)",
						spell = 25126,
						type = "learn",
					},
					{
						faction = "H",
						item = 20753,
						label = "Kithas (Orgrimmar); Thaddeus Webb (Undercity); Nata Dawnstrider (Thunder Bluff)",
						spell = 25126,
						type = "learn",
					},
					{
						spell = 25126,
						to = 220,
						type = "craft",
					},
					{
						label = "Enchanting trainer",
						spell = 13746,
						type = "learn",
					},
					{
						spell = 13746,
						to = 225,
						type = "craft",
					},
					{
						cap = 300,
						label = "Annora (Uldaman)",
						level = 35,
						note = "Use the back entrance. She appears once the mobs around her are dead. Learn every recipe from 230 up while you are there, and bring materials to reach 250.",
						spell = 13920,
						type = "rank",
					},
					{
						label = "Enchanting trainer",
						spell = 13815,
						type = "learn",
					},
					{
						note = "Yellow from 230.",
						spell = 13815,
						to = 250,
						type = "craft",
					},
					{
						item = 20754,
						label = "Kania (Silithus)",
						spell = 25127,
						type = "learn",
					},
					{
						note = "Alternative without Purple Lotus: Enchant Bracer - Greater Strength.",
						spell = 25127,
						to = 270,
						type = "craft",
					},
					{
						faction = "A",
						item = 16217,
						label = "Mythrin'dir (Darnassus)",
						note = "Binds on pickup: buy it on this character.",
						spell = 20017,
						type = "learn",
					},
					{
						faction = "H",
						item = 16217,
						label = "Daniel Bartlett (Undercity)",
						note = "Binds on pickup: buy it on this character.",
						spell = 20017,
						type = "learn",
					},
					{
						spell = 20017,
						to = 275,
						type = "craft",
					},
					{
						item = 20755,
						label = "Kania (Silithus)",
						spell = 25128,
						type = "learn",
					},
					{
						note = "If Illusion Dust is expensive, make shields instead.",
						spell = 25128,
						to = 295,
						type = "craft",
					},
					{
						spell = 20017,
						to = 299,
						type = "craft",
					},
					{
						item = 16243,
						label = "Lorelae Wintersong (Moonglade)",
						note = "Binds on pickup: buy it on this character.",
						spell = 20051,
						type = "learn",
					},
					{
						spell = 20051,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
				vendor = {
					247786,
					6217,
					17034,
					17035,
					3372,
					8925,
				},
			},
			popular = true,
		},
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level Engineering from 1 to 300. The route adapts the wow-professions.com Forever engineering guide. Keep the powders, bolts and parts the steps make: later steps use them. Mining saves most of the cost.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 202,
					},
				},
				icon = "trade_engineering",
				id = "forever-engineering-1-300",
				kind = "leveling",
				name = "Engineering 1-300",
				profession = 202,
				recipes = {
					["12584"] = {
						grey = 190,
						n = 3,
						out = 10558,
						reagents = {
							{
								3577,
								1,
							},
						},
						yellow = 150,
					},
					["12585"] = {
						grey = 195,
						n = 1,
						out = 10505,
						reagents = {
							{
								7912,
								2,
							},
						},
						yellow = 175,
					},
					["12589"] = {
						grey = 235,
						n = 1,
						out = 10559,
						reagents = {
							{
								3860,
								3,
							},
						},
						yellow = 195,
					},
					["12591"] = {
						grey = 240,
						n = 1,
						out = 10560,
						reagents = {
							{
								3860,
								1,
							},
							{
								4338,
								1,
							},
							{
								10505,
								1,
							},
						},
						yellow = 200,
					},
					["12599"] = {
						grey = 255,
						n = 1,
						out = 10561,
						reagents = {
							{
								3860,
								3,
							},
						},
						yellow = 215,
					},
					["12619"] = {
						grey = 275,
						n = 4,
						out = 10562,
						reagents = {
							{
								10561,
								2,
							},
							{
								10560,
								1,
							},
							{
								10505,
								2,
							},
						},
						yellow = 235,
					},
					["19788"] = {
						grey = 260,
						n = 1,
						out = 15992,
						reagents = {
							{
								12365,
								2,
							},
						},
						yellow = 250,
					},
					["19791"] = {
						grey = 300,
						n = 1,
						out = 15994,
						reagents = {
							{
								12359,
								3,
							},
							{
								14047,
								1,
							},
						},
						yellow = 280,
					},
					["19800"] = {
						grey = 325,
						n = 200,
						out = 15997,
						reagents = {
							{
								12359,
								2,
							},
							{
								15992,
								1,
							},
						},
						yellow = 305,
					},
					["3918"] = {
						grey = 40,
						n = 1,
						out = 4357,
						reagents = {
							{
								2835,
								1,
							},
						},
						yellow = 20,
					},
					["3922"] = {
						grey = 60,
						n = 1,
						out = 4359,
						reagents = {
							{
								2840,
								1,
							},
						},
						yellow = 45,
					},
					["3923"] = {
						grey = 90,
						n = 2,
						out = 4360,
						reagents = {
							{
								2840,
								1,
							},
							{
								4359,
								1,
							},
							{
								4357,
								2,
							},
							{
								2589,
								1,
							},
						},
						yellow = 60,
					},
					["3929"] = {
						grey = 95,
						n = 1,
						out = 4364,
						reagents = {
							{
								2836,
								1,
							},
						},
						yellow = 85,
					},
					["3931"] = {
						grey = 105,
						n = 2,
						out = 4365,
						reagents = {
							{
								4364,
								3,
							},
							{
								2589,
								1,
							},
						},
						yellow = 90,
					},
					["3938"] = {
						grey = 155,
						n = 1,
						out = 4371,
						reagents = {
							{
								2841,
								2,
							},
							{
								2880,
								1,
							},
						},
						yellow = 105,
					},
					["3945"] = {
						grey = 145,
						n = 1,
						out = 4377,
						reagents = {
							{
								2838,
								1,
							},
						},
						yellow = 125,
					},
					["3950"] = {
						grey = 190,
						n = 3,
						out = 4380,
						reagents = {
							{
								4377,
								2,
							},
							{
								2841,
								3,
							},
							{
								4404,
								1,
							},
						},
						yellow = 140,
					},
					["3961"] = {
						grey = 210,
						n = 1,
						out = 4389,
						reagents = {
							{
								3575,
								1,
							},
							{
								10558,
								1,
							},
						},
						yellow = 170,
					},
					["3973"] = {
						grey = 140,
						n = 5,
						out = 4404,
						reagents = {
							{
								2842,
								1,
							},
						},
						yellow = 110,
					},
					["7430"] = {
						grey = 90,
						n = 1,
						out = 6219,
						reagents = {
							{
								2840,
								6,
							},
						},
						yellow = 70,
					},
				},
				rev = 2,
				route = {
					{
						at = {
							{
								label = "Sprite Jumpsprocket (Stormwind)",
								map = 1453,
								x = 6180,
								y = 3070,
							},
							{
								label = "Jemma Quikswitch (Ironforge)",
								map = 1455,
								x = 6780,
								y = 4420,
							},
							{
								label = "Bronk Guzzlegear (Steelgrill's Depot)",
								map = 1426,
								x = 5020,
								y = 5040,
							},
							{
								label = "Jenna Lemkenilli (Auberdine)",
								map = 1439,
								x = 3830,
								y = 4110,
							},
							{
								label = "Strange Hermit (Shadowgale Forest, Zephras Isle)",
								map = 2521,
								x = 5400,
								y = 3900,
							},
						},
						cap = 75,
						faction = "A",
						note = "Buy a Blacksmith Hammer.",
						spell = 4037,
						type = "rank",
					},
					{
						at = {
							{
								label = "Thund (Orgrimmar)",
								map = 1454,
								x = 7590,
								y = 2440,
							},
							{
								label = "Graham Van Talen (Undercity)",
								map = 1458,
								x = 7530,
								y = 7270,
							},
							{
								label = "Mukdrak (Razor Hill)",
								map = 1411,
								x = 5220,
								y = 4080,
							},
							{
								label = "Strange Hermit (Shadowgale Forest, Zephras Isle)",
								map = 2521,
								x = 5400,
								y = 3900,
							},
						},
						cap = 75,
						faction = "H",
						note = "Buy a Blacksmith Hammer.",
						spell = 4037,
						type = "rank",
					},
					{
						note = "Make all the powder the bombs need here. The crafts shown include it.",
						spell = 3918,
						to = 35,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3922,
						type = "learn",
					},
					{
						spell = 3922,
						to = 55,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 7430,
						type = "learn",
					},
					{
						note = "Keep it: most Engineering recipes need it.",
						spell = 7430,
						to = 56,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3923,
						type = "learn",
					},
					{
						spell = 3923,
						to = 75,
						type = "craft",
					},
					{
						at = {
							{
								label = "Lilliam Sparkspindle (Stormwind)",
								map = 1453,
								x = 6220,
								y = 3040,
							},
							{
								label = "Trixie Quikswitch (Ironforge)",
								map = 1455,
								x = 6760,
								y = 4310,
							},
							{
								label = "Finbus Geargrind (Duskwood)",
								map = 1431,
								x = 7740,
								y = 4850,
							},
						},
						cap = 150,
						faction = "A",
						level = 10,
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 4038,
						type = "rank",
					},
					{
						at = {
							{
								label = "Nogg (Orgrimmar)",
								map = 1454,
								x = 7580,
								y = 2540,
							},
							{
								label = "Franklin Lloyd (Undercity)",
								map = 1458,
								x = 7630,
								y = 7330,
							},
						},
						cap = 150,
						faction = "H",
						level = 10,
						note = "Learn it before 75: no skill point comes past 75 without it.",
						spell = 4038,
						type = "rank",
					},
					{
						label = "Engineering trainer",
						spell = 3929,
						type = "learn",
					},
					{
						spell = 3929,
						to = 93,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3931,
						type = "learn",
					},
					{
						spell = 3931,
						to = 97,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3973,
						type = "learn",
					},
					{
						spell = 3973,
						to = 105,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3938,
						type = "learn",
					},
					{
						spell = 3938,
						to = 125,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3945,
						type = "learn",
					},
					{
						spell = 3945,
						to = 145,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3950,
						type = "learn",
					},
					{
						spell = 3950,
						to = 150,
						type = "craft",
					},
					{
						at = {
							map = 1455,
							x = 6850,
							y = 4350,
						},
						cap = 225,
						faction = "A",
						label = "Springspindle Fizzlegear (Ironforge)",
						level = 20,
						spell = 12656,
						type = "rank",
					},
					{
						at = {
							map = 1454,
							x = 7600,
							y = 2510,
						},
						cap = 225,
						faction = "H",
						label = "Roxxik (Orgrimmar)",
						level = 20,
						spell = 12656,
						type = "rank",
					},
					{
						spell = 3950,
						to = 170,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 12584,
						type = "learn",
					},
					{
						spell = 12584,
						to = 173,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 3961,
						type = "learn",
					},
					{
						note = "Skip it if you are already at 175.",
						spell = 3961,
						to = 175,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 12585,
						type = "learn",
					},
					{
						note = "The guide makes a Gyromatic Micro-Adjustor and Gyrochronatoms at 193-195.",
						spell = 12585,
						to = 195,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 12589,
						type = "learn",
					},
					{
						note = "At 200 and level 30 you can choose Gnomish or Goblin Engineering.",
						spell = 12589,
						to = 200,
						type = "craft",
					},
					{
						label = "Artisan Engineering trainer",
						spell = 12591,
						type = "learn",
					},
					{
						spell = 12591,
						to = 215,
						type = "craft",
					},
					{
						label = "Artisan Engineering trainer",
						spell = 12599,
						type = "learn",
					},
					{
						spell = 12599,
						to = 225,
						type = "craft",
					},
					{
						at = {
							{
								label = "Buzzek Bracketswing (Gadgetzan)",
								map = 1446,
								x = 5230,
								y = 2770,
							},
							{
								label = "Kaylaena Springwhisper (Mount Hyjal)",
								map = 2482,
								x = 6020,
								y = 6140,
							},
						},
						cap = 300,
						level = 35,
						note = "They also teach the recipes from 200 up.",
						spell = 4036,
						type = "rank",
					},
					{
						spell = 12599,
						to = 238,
						type = "craft",
					},
					{
						label = "Artisan Engineering trainer",
						spell = 12619,
						type = "learn",
					},
					{
						spell = 12619,
						to = 250,
						type = "craft",
					},
					{
						label = "Engineering trainer",
						spell = 19788,
						type = "learn",
					},
					{
						spell = 19788,
						to = 260,
						type = "craft",
					},
					{
						faction = "A",
						item = 16042,
						label = "Gearcutter Cogspinner (Ironforge)",
						spell = 19791,
						type = "learn",
					},
					{
						faction = "H",
						item = 16042,
						label = "Sovik (Orgrimmar)",
						spell = 19791,
						type = "learn",
					},
					{
						spell = 19791,
						to = 285,
						type = "craft",
					},
					{
						item = 16051,
						label = "Auction House",
						note = "World drop. Without it: Thorium Tube (schematic from Xizzer Fizzbolt or Kor'gar).",
						spell = 19800,
						type = "learn",
					},
					{
						spell = 19800,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
				vendor = {
					2880,
				},
			},
			popular = true,
		},
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level First Aid from 1 to 300 with bandages. The route adapts the wow-professions.com Forever First Aid guide. First Aid takes no profession slot, so every character can learn it. The notes name the healing potion alternatives, which use herbs instead of cloth.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 129,
					},
				},
				icon = "spell_holy_sealofsacrifice",
				id = "forever-first-aid-1-300",
				kind = "leveling",
				name = "First Aid 1-300",
				profession = 129,
				recipes = {
					["10840"] = {
						grey = 270,
						n = 1,
						out = 8544,
						reagents = {
							{
								4338,
								1,
							},
						},
						yellow = 210,
					},
					["10841"] = {
						grey = 300,
						n = 1,
						out = 8545,
						reagents = {
							{
								4338,
								2,
							},
						},
						yellow = 240,
					},
					["18629"] = {
						grey = 320,
						n = 1,
						out = 14529,
						reagents = {
							{
								14047,
								1,
							},
						},
						yellow = 260,
					},
					["18630"] = {
						grey = 350,
						n = 1,
						out = 14530,
						reagents = {
							{
								14047,
								2,
							},
						},
						yellow = 290,
					},
					["3275"] = {
						grey = 60,
						n = 1,
						out = 1251,
						reagents = {
							{
								2589,
								1,
							},
						},
						yellow = 30,
					},
					["3276"] = {
						grey = 100,
						n = 1,
						out = 2581,
						reagents = {
							{
								2589,
								2,
							},
						},
						yellow = 50,
					},
					["3277"] = {
						grey = 150,
						n = 1,
						out = 3530,
						reagents = {
							{
								2592,
								1,
							},
						},
						yellow = 80,
					},
					["3278"] = {
						grey = 185,
						n = 1,
						out = 3531,
						reagents = {
							{
								2592,
								2,
							},
						},
						yellow = 115,
					},
					["7928"] = {
						grey = 210,
						n = 1,
						out = 6450,
						reagents = {
							{
								4306,
								1,
							},
						},
						yellow = 150,
					},
					["7929"] = {
						grey = 240,
						n = 1,
						out = 6451,
						reagents = {
							{
								4306,
								2,
							},
						},
						yellow = 180,
					},
				},
				rev = 5,
				route = {
					{
						at = {
							{
								label = "Shaina Fuller (Stormwind)",
								map = 1453,
								x = 5290,
								y = 4470,
							},
							{
								label = "Nissa Firestone (Ironforge)",
								map = 1455,
								x = 5490,
								y = 5850,
							},
							{
								label = "Dannelor (Darnassus)",
								map = 1457,
								x = 5170,
								y = 1250,
							},
							{
								label = "Michelle Belle (Goldshire inn, upstairs)",
								map = 1429,
								x = 4340,
								y = 6560,
							},
							{
								label = "Thamner Pol (Kharanos)",
								map = 1426,
								x = 4720,
								y = 5250,
							},
							{
								label = "Byancie (Dolanaar)",
								map = 1438,
								x = 5530,
								y = 5680,
							},
							{
								label = "Melasa Fairmend (Valanaar)",
								map = 2521,
								x = 6310,
								y = 7260,
							},
							{
								label = "Naleeia Tattermend (Shen'dar Village)",
								map = 2521,
								x = 4310,
								y = 4630,
							},
						},
						cap = 75,
						faction = "A",
						note = "Potion alternative for 1-75: Minor Healing Potion (Peacebloom, Mild Spices, Empty Vial).",
						spell = 3273,
						type = "rank",
					},
					{
						at = {
							{
								label = "Arnok (Orgrimmar)",
								map = 1454,
								x = 3410,
								y = 8440,
							},
							{
								label = "Mary Edras (Undercity)",
								map = 1458,
								x = 7350,
								y = 5550,
							},
							{
								label = "Pand Stonebinder (Thunder Bluff)",
								map = 1456,
								x = 2920,
								y = 2100,
							},
							{
								label = "Rawrk (Razor Hill barracks)",
								map = 1411,
								x = 5420,
								y = 4200,
							},
							{
								label = "Vira Younghoof (Bloodhoof Village inn)",
								map = 1412,
								x = 4610,
								y = 6390,
							},
							{
								label = "Nurse Neela (Brill inn)",
								map = 1420,
								x = 6180,
								y = 5280,
							},
							{
								label = "Melasa Fairmend (Valanaar)",
								map = 2521,
								x = 6310,
								y = 7260,
							},
							{
								label = "Naleeia Tattermend (Shen'dar Village)",
								map = 2521,
								x = 4310,
								y = 4630,
							},
						},
						cap = 75,
						faction = "H",
						note = "Potion alternative for 1-75: Minor Healing Potion (Peacebloom, Mild Spices, Empty Vial).",
						spell = 3273,
						type = "rank",
					},
					{
						spell = 3275,
						to = 40,
						type = "craft",
					},
					{
						label = "First Aid trainer",
						spell = 3276,
						type = "learn",
					},
					{
						spell = 3276,
						to = 75,
						type = "craft",
					},
					{
						at = {
							{
								label = "Shaina Fuller (Stormwind)",
								map = 1453,
								x = 5290,
								y = 4470,
							},
							{
								label = "Nissa Firestone (Ironforge)",
								map = 1455,
								x = 5490,
								y = 5850,
							},
							{
								label = "Dannelor (Darnassus)",
								map = 1457,
								x = 5170,
								y = 1250,
							},
						},
						cap = 150,
						faction = "A",
						spell = 3274,
						type = "rank",
					},
					{
						at = {
							{
								label = "Arnok (Orgrimmar)",
								map = 1454,
								x = 3410,
								y = 8440,
							},
							{
								label = "Mary Edras (Undercity)",
								map = 1458,
								x = 7350,
								y = 5550,
							},
							{
								label = "Pand Stonebinder (Thunder Bluff)",
								map = 1456,
								x = 2920,
								y = 2100,
							},
						},
						cap = 150,
						faction = "H",
						spell = 3274,
						type = "rank",
					},
					{
						spell = 3276,
						to = 80,
						type = "craft",
					},
					{
						label = "First Aid trainer",
						spell = 3277,
						type = "learn",
					},
					{
						note = "Potion alternative from 90: Simple Poultice to 125 (Spider Ichor, Mild Spices, Bottle of Dalaran Noir), then Healing Potion to 150 (Bruiseweed, Hot Spices, Leaded Vial).",
						spell = 3277,
						to = 115,
						type = "craft",
					},
					{
						label = "First Aid trainer",
						spell = 3278,
						type = "learn",
					},
					{
						spell = 3278,
						to = 150,
						type = "craft",
					},
					{
						at = {
							map = 1417,
							x = 2710,
							y = 5880,
						},
						cap = 225,
						faction = "A",
						label = "Book from Deneb Walker (Arathi Highlands)",
						note = "Expert First Aid - Under Wraps needs First Aid 125. The same vendor sells Manual: Heavy Silk Bandage and Manual: Mageweave Bandage. Buy all three now.",
						spell = 7924,
						type = "rank",
					},
					{
						at = {
							map = 1445,
							x = 3650,
							y = 3040,
						},
						cap = 225,
						faction = "H",
						label = "Book from Balai Lok'Wein (Dustwallow Marsh)",
						note = "Expert First Aid - Under Wraps needs First Aid 125. The same vendor sells Manual: Heavy Silk Bandage and Manual: Mageweave Bandage. Buy all three now.",
						spell = 7924,
						type = "rank",
					},
					{
						label = "First Aid trainer",
						spell = 7928,
						type = "learn",
					},
					{
						note = "Taught by your First Aid trainer. It is the last recipe the trainers teach.",
						spell = 7928,
						to = 180,
						type = "craft",
					},
					{
						at = {
							map = 1417,
							x = 2710,
							y = 5880,
						},
						faction = "A",
						item = 16112,
						label = "Deneb Walker (Arathi Highlands)",
						spell = 7929,
						type = "learn",
					},
					{
						at = {
							map = 1445,
							x = 3650,
							y = 3040,
						},
						faction = "H",
						item = 16112,
						label = "Balai Lok'Wein (Dustwallow Marsh)",
						spell = 7929,
						type = "learn",
					},
					{
						spell = 7929,
						to = 210,
						type = "craft",
					},
					{
						at = {
							map = 1417,
							x = 2710,
							y = 5880,
						},
						faction = "A",
						item = 16113,
						label = "Deneb Walker (Arathi Highlands)",
						spell = 10840,
						type = "learn",
					},
					{
						at = {
							map = 1445,
							x = 3650,
							y = 3040,
						},
						faction = "H",
						item = 16113,
						label = "Balai Lok'Wein (Dustwallow Marsh)",
						spell = 10840,
						type = "learn",
					},
					{
						spell = 10840,
						to = 225,
						type = "craft",
					},
					{
						at = {
							map = 1445,
							x = 6780,
							y = 4900,
						},
						cap = 300,
						faction = "A",
						label = "Quest Triage, Doctor Gustaf VanHowzen (Theramore, Dustwallow Marsh)",
						level = 35,
						note = "Heal 15 patients with the doctor's Triage Bandages, not your own, and turn in at once. Take about 10 minutes. If the quest does not show, another player is doing it: wait and talk to the doctor again.",
						spell = 10846,
						type = "rank",
					},
					{
						at = {
							map = 1417,
							x = 7340,
							y = 3680,
						},
						cap = 300,
						faction = "H",
						label = "Quest Triage, Doctor Gregory Victor (Hammerfall, Arathi Highlands)",
						level = 35,
						note = "Heal 15 patients with the doctor's Triage Bandages, not your own, and turn in at once. Take about 10 minutes. If the quest does not show, another player is doing it: wait and talk to the doctor again.",
						spell = 10846,
						type = "rank",
					},
					{
						spell = 10840,
						to = 240,
						type = "craft",
					},
					{
						at = {
							map = 1445,
							x = 6780,
							y = 4900,
						},
						faction = "A",
						label = "Doctor Gustaf VanHowzen (Theramore)",
						spell = 10841,
						type = "learn",
					},
					{
						at = {
							map = 1417,
							x = 7340,
							y = 3680,
						},
						faction = "H",
						label = "Doctor Gregory Victor (Hammerfall)",
						spell = 10841,
						type = "learn",
					},
					{
						spell = 10841,
						to = 260,
						type = "craft",
					},
					{
						at = {
							map = 1445,
							x = 6780,
							y = 4900,
						},
						faction = "A",
						label = "Doctor Gustaf VanHowzen (Theramore)",
						spell = 18629,
						type = "learn",
					},
					{
						at = {
							map = 1417,
							x = 7340,
							y = 3680,
						},
						faction = "H",
						label = "Doctor Gregory Victor (Hammerfall)",
						spell = 18629,
						type = "learn",
					},
					{
						note = "Potion alternative from 275: Major Healing Potion (Golden Sansam, Soothing Spices, Crystal Vial). Manual: Major Healing Potion is on the Auction House, or 8g from Pexmit in Mount Hyjal.",
						spell = 18629,
						to = 290,
						type = "craft",
					},
					{
						at = {
							map = 1445,
							x = 6780,
							y = 4900,
						},
						faction = "A",
						label = "Doctor Gustaf VanHowzen (Theramore)",
						spell = 18630,
						type = "learn",
					},
					{
						at = {
							map = 1417,
							x = 7340,
							y = 3680,
						},
						faction = "H",
						label = "Doctor Gregory Victor (Hammerfall)",
						spell = 18630,
						type = "learn",
					},
					{
						spell = 18630,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
			},
			popular = true,
		},
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level Leatherworking from 1 to 300. The route adapts the wow-professions.com Forever leatherworking guide. The Working Overtime perk cuts the crafts you need in yellow and green, so buy late materials in small batches. Skinning saves most of the cost.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 165,
					},
				},
				icon = "trade_leatherworking",
				id = "forever-leatherworking-1-300",
				kind = "leveling",
				name = "Leatherworking 1-300",
				profession = 165,
				recipes = {
					["10507"] = {
						grey = 220,
						n = 1,
						out = 8176,
						reagents = {
							{
								4304,
								5,
							},
							{
								4291,
								2,
							},
						},
						yellow = 200,
					},
					["10548"] = {
						grey = 245,
						n = 1,
						out = 8193,
						reagents = {
							{
								4304,
								14,
							},
							{
								4291,
								4,
							},
						},
						yellow = 225,
					},
					["1255048"] = {
						grey = 275,
						n = 1,
						out = 252467,
						reagents = {
							{
								8170,
								8,
							},
							{
								14341,
								1,
							},
							{
								6260,
								1,
							},
						},
						yellow = 255,
					},
					["19082"] = {
						grey = 305,
						n = 1,
						out = 15094,
						reagents = {
							{
								8170,
								14,
							},
							{
								14047,
								10,
							},
							{
								14341,
								1,
							},
						},
						yellow = 285,
					},
					["2152"] = {
						grey = 60,
						n = 1,
						out = 2304,
						reagents = {
							{
								2318,
								1,
							},
						},
						yellow = 30,
					},
					["3756"] = {
						grey = 100,
						n = 1,
						out = 4239,
						reagents = {
							{
								2318,
								3,
							},
							{
								2320,
								2,
							},
						},
						yellow = 70,
					},
					["3759"] = {
						grey = 110,
						n = 1,
						out = 4242,
						reagents = {
							{
								4231,
								1,
							},
							{
								2318,
								6,
							},
							{
								2320,
								2,
							},
						},
						yellow = 80,
					},
					["3763"] = {
						grey = 115,
						n = 1,
						out = 4246,
						reagents = {
							{
								2318,
								6,
							},
							{
								2320,
								2,
							},
						},
						yellow = 85,
					},
					["3764"] = {
						grey = 170,
						n = 1,
						out = 4247,
						reagents = {
							{
								2319,
								14,
							},
							{
								2321,
								4,
							},
						},
						yellow = 145,
					},
					["3766"] = {
						grey = 150,
						n = 1,
						out = 4249,
						reagents = {
							{
								4246,
								1,
							},
							{
								4233,
								1,
							},
							{
								2321,
								2,
							},
							{
								4340,
								1,
							},
						},
						yellow = 125,
					},
					["3816"] = {
						grey = 70,
						n = 1,
						out = 4231,
						reagents = {
							{
								783,
								1,
							},
							{
								4289,
								1,
							},
						},
						yellow = 50,
					},
					["3817"] = {
						grey = 105,
						n = 1,
						out = 4233,
						reagents = {
							{
								4232,
								1,
							},
							{
								4289,
								1,
							},
						},
						yellow = 90,
					},
					["3818"] = {
						grey = 145,
						n = 1,
						out = 4236,
						reagents = {
							{
								4235,
								1,
							},
							{
								4289,
								3,
							},
						},
						yellow = 135,
					},
					["6661"] = {
						grey = 205,
						n = 1,
						out = 5739,
						reagents = {
							{
								4234,
								14,
							},
							{
								2321,
								2,
							},
							{
								7071,
								1,
							},
						},
						yellow = 185,
					},
					["7151"] = {
						grey = 190,
						n = 1,
						out = 5964,
						reagents = {
							{
								4234,
								8,
							},
							{
								4236,
								1,
							},
							{
								2321,
								2,
							},
						},
						yellow = 170,
					},
					["7156"] = {
						grey = 205,
						n = 1,
						out = 5966,
						reagents = {
							{
								4234,
								4,
							},
							{
								4236,
								1,
							},
							{
								4291,
								1,
							},
						},
						yellow = 185,
					},
				},
				rev = 2,
				route = {
					{
						at = {
							{
								label = "Randal Worth (Stormwind)",
								map = 1453,
								x = 7220,
								y = 6280,
							},
							{
								label = "Gretta Finespindle (Ironforge)",
								map = 1455,
								x = 3900,
								y = 3270,
							},
							{
								label = "Darianna (Darnassus)",
								map = 1457,
								x = 6450,
								y = 2100,
							},
							{
								label = "Adele Fielder (Elwynn Forest)",
								map = 1429,
								x = 4640,
								y = 6210,
							},
							{
								label = "Nadyia Maneweaver (Teldrassil)",
								map = 1438,
								x = 4180,
								y = 4950,
							},
							{
								label = "Emerii Tallgust (Valanaar)",
								map = 2521,
								x = 6380,
								y = 8060,
							},
							{
								label = "Indari Sunseam (Shen'dar Village)",
								map = 2521,
								x = 4470,
								y = 4450,
							},
						},
						cap = 75,
						faction = "A",
						spell = 2108,
						type = "rank",
					},
					{
						at = {
							{
								label = "Kamari (Orgrimmar)",
								map = 1454,
								x = 6320,
								y = 4460,
							},
							{
								label = "Dan Golthas (Undercity)",
								map = 1458,
								x = 7080,
								y = 5860,
							},
							{
								label = "Mak (Thunder Bluff)",
								map = 1456,
								x = 4220,
								y = 4330,
							},
							{
								label = "Chaw Stronghide (Bloodhoof Village)",
								map = 1412,
								x = 4500,
								y = 6150,
							},
							{
								label = "Shelene Rhobart (Tirisfal Glades)",
								map = 1420,
								x = 6540,
								y = 6010,
							},
							{
								label = "Emerii Tallgust (Valanaar)",
								map = 2521,
								x = 6380,
								y = 8060,
							},
							{
								label = "Indari Sunseam (Shen'dar Village)",
								map = 2521,
								x = 4470,
								y = 4450,
							},
						},
						cap = 75,
						faction = "H",
						spell = 2108,
						type = "rank",
					},
					{
						note = "The guide makes Light Leather from scraps here. This route buys the leather, so the plan does not count every later Light Leather as a craft.",
						spell = 2152,
						to = 30,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3816,
						type = "learn",
					},
					{
						spell = 3816,
						to = 40,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3756,
						type = "learn",
					},
					{
						spell = 3756,
						to = 70,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3759,
						type = "learn",
					},
					{
						spell = 3759,
						to = 75,
						type = "craft",
					},
					{
						at = {
							{
								label = "Simon Tanner (Stormwind)",
								map = 1453,
								x = 7170,
								y = 6290,
							},
							{
								label = "Fimble Finespindle (Ironforge)",
								map = 1455,
								x = 4020,
								y = 3370,
							},
							{
								label = "Faldron (Darnassus)",
								map = 1457,
								x = 6490,
								y = 2160,
							},
							{
								label = "Emerii Tallgust (Valanaar, Zephras Isle)",
								map = 2521,
								x = 6380,
								y = 8060,
							},
						},
						cap = 150,
						faction = "A",
						level = 10,
						note = "Learn it before 75.",
						spell = 3104,
						type = "rank",
					},
					{
						at = {
							{
								label = "Karolek (Orgrimmar)",
								map = 1454,
								x = 6280,
								y = 4430,
							},
							{
								label = "Arthur Moore (Undercity)",
								map = 1458,
								x = 7020,
								y = 5760,
							},
							{
								label = "Tarn (Thunder Bluff)",
								map = 1456,
								x = 4210,
								y = 4300,
							},
							{
								label = "Emerii Tallgust (Valanaar, Zephras Isle)",
								map = 2521,
								x = 6380,
								y = 8060,
							},
						},
						cap = 150,
						faction = "H",
						level = 10,
						note = "Learn it before 75.",
						spell = 3104,
						type = "rank",
					},
					{
						spell = 3759,
						to = 80,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3817,
						type = "learn",
					},
					{
						note = "Make all the hides the belts need here. The crafts shown include them.",
						spell = 3817,
						to = 95,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3763,
						type = "learn",
					},
					{
						note = "Make all the belts the next step needs here. The crafts shown include them.",
						spell = 3763,
						to = 105,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3766,
						type = "learn",
					},
					{
						spell = 3766,
						to = 125,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3764,
						type = "learn",
					},
					{
						note = "The guide makes Heavy Leather here. This route buys it, so the plan does not count every later Heavy Leather as a craft.",
						spell = 3764,
						to = 130,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 3818,
						type = "learn",
					},
					{
						note = "Make all the hides the later steps need here. The crafts shown include them.",
						spell = 3818,
						to = 143,
						type = "craft",
					},
					{
						spell = 3764,
						to = 150,
						type = "craft",
					},
					{
						at = {
							map = 1457,
							x = 6440,
							y = 2150,
						},
						cap = 225,
						faction = "A",
						label = "Telonis (Darnassus)",
						level = 20,
						spell = 3811,
						type = "rank",
					},
					{
						at = {
							map = 1456,
							x = 4170,
							y = 4260,
						},
						cap = 225,
						faction = "H",
						label = "Una (Thunder Bluff)",
						level = 20,
						spell = 3811,
						type = "rank",
					},
					{
						label = "Expert Leatherworking trainer",
						spell = 7151,
						type = "learn",
					},
					{
						spell = 7151,
						to = 165,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 7156,
						type = "learn",
					},
					{
						spell = 7156,
						to = 175,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 6661,
						type = "learn",
					},
					{
						note = "Without Iron Buckles: Thick Armor Kit.",
						spell = 6661,
						to = 185,
						type = "craft",
					},
					{
						label = "Leatherworking trainer",
						spell = 10507,
						type = "learn",
					},
					{
						spell = 10507,
						to = 205,
						type = "craft",
					},
					{
						at = {
							map = 1425,
							x = 1340,
							y = 4330,
						},
						cap = 300,
						faction = "A",
						label = "Drakk Stonehand (Aerie Peak, The Hinterlands)",
						level = 35,
						note = "Learn it before 225. The Thunder Bluff and Darnassus trainers do not teach Nightscape Pants.",
						spell = 10662,
						type = "rank",
					},
					{
						at = {
							map = 1444,
							x = 7440,
							y = 4310,
						},
						cap = 300,
						faction = "H",
						label = "Hahrana Ironhide (Camp Mojache, Feralas)",
						level = 35,
						note = "Learn it before 225. The Thunder Bluff and Darnassus trainers do not teach Nightscape Pants.",
						spell = 10662,
						type = "rank",
					},
					{
						label = "Artisan Leatherworking trainer",
						spell = 10548,
						type = "learn",
					},
					{
						spell = 10548,
						to = 235,
						type = "craft",
					},
					{
						item = 252859,
						label = "Auction House",
						note = "The guide says buy it under 13 gold. Alternative: Wicked Leather Gauntlets.",
						spell = 1255048,
						type = "learn",
					},
					{
						spell = 1255048,
						to = 265,
						type = "craft",
					},
					{
						item = 15756,
						label = "Jase Farlane (Light's Hope Chapel)",
						spell = 19082,
						type = "learn",
					},
					{
						note = "Yellow from 285, green from 295.",
						spell = 19082,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
				vendor = {
					4289,
					2320,
					2321,
					4340,
					4291,
					6260,
					14341,
				},
			},
			popular = true,
		},
		{
			bucket = "professions",
			goal = {
				category = "Professions",
				desc = "Level Tailoring from 1 to 300. The route adapts the wow-professions.com Forever tailoring guide. The Working Overtime perk cuts the crafts you need in yellow and green, most of all after 225, so buy late materials in small batches.",
				done = {
					evaluator = "skill",
					params = {
						amount = 300,
						profession = 197,
					},
				},
				icon = "trade_tailoring",
				id = "forever-tailoring-1-300",
				kind = "leveling",
				name = "Tailoring 1-300",
				profession = 197,
				recipes = {
					["12049"] = {
						grey = 215,
						n = 1,
						out = 9999,
						reagents = {
							{
								4339,
								2,
							},
							{
								4291,
								3,
							},
						},
						yellow = 185,
					},
					["12074"] = {
						grey = 235,
						n = 1,
						out = 10027,
						reagents = {
							{
								4339,
								3,
							},
							{
								8343,
								2,
							},
						},
						yellow = 205,
					},
					["12079"] = {
						grey = 240,
						n = 1,
						out = 10051,
						reagents = {
							{
								4339,
								5,
							},
							{
								2604,
								2,
							},
							{
								8343,
								2,
							},
						},
						yellow = 210,
					},
					["1257487"] = {
						grey = 295,
						n = 1,
						out = 254123,
						reagents = {
							{
								14048,
								5,
							},
							{
								14227,
								1,
							},
							{
								14341,
								1,
							},
						},
						yellow = 265,
					},
					["18401"] = {
						grey = 215,
						n = 1,
						out = 14048,
						reagents = {
							{
								14047,
								5,
							},
						},
						yellow = 210,
					},
					["18402"] = {
						grey = 255,
						n = 1,
						out = 13856,
						reagents = {
							{
								14048,
								3,
							},
							{
								14341,
								1,
							},
						},
						yellow = 225,
					},
					["18417"] = {
						grey = 275,
						n = 1,
						out = 13863,
						reagents = {
							{
								14048,
								4,
							},
							{
								8170,
								4,
							},
							{
								14341,
								1,
							},
						},
						yellow = 245,
					},
					["18449"] = {
						grey = 305,
						n = 1,
						out = 13867,
						reagents = {
							{
								14048,
								7,
							},
							{
								14227,
								2,
							},
							{
								8170,
								4,
							},
							{
								14341,
								1,
							},
						},
						yellow = 275,
					},
					["2402"] = {
						grey = 115,
						n = 1,
						out = 2584,
						reagents = {
							{
								2997,
								1,
							},
							{
								2321,
								1,
							},
						},
						yellow = 80,
					},
					["2963"] = {
						grey = 50,
						n = 1,
						out = 2996,
						reagents = {
							{
								2589,
								2,
							},
						},
						yellow = 25,
					},
					["2964"] = {
						grey = 85,
						n = 1,
						out = 2997,
						reagents = {
							{
								2592,
								3,
							},
						},
						yellow = 70,
					},
					["3813"] = {
						grey = 175,
						n = 1,
						out = 4245,
						reagents = {
							{
								4305,
								3,
							},
							{
								4234,
								2,
							},
							{
								2321,
								3,
							},
						},
						yellow = 145,
					},
					["3839"] = {
						grey = 120,
						n = 1,
						out = 4305,
						reagents = {
							{
								4306,
								4,
							},
						},
						yellow = 110,
					},
					["3848"] = {
						grey = 145,
						n = 1,
						out = 4314,
						reagents = {
							{
								2997,
								3,
							},
							{
								2321,
								2,
							},
						},
						yellow = 110,
					},
					["3865"] = {
						grey = 150,
						n = 1,
						out = 4339,
						reagents = {
							{
								4338,
								5,
							},
						},
						yellow = 145,
					},
					["8760"] = {
						grey = 140,
						n = 1,
						out = 7048,
						reagents = {
							{
								4305,
								2,
							},
							{
								6260,
								2,
							},
							{
								2321,
								1,
							},
						},
						yellow = 130,
					},
					["8776"] = {
						grey = 85,
						n = 1,
						out = 7026,
						reagents = {
							{
								2996,
								1,
							},
							{
								2320,
								1,
							},
						},
						yellow = 50,
					},
					["8791"] = {
						grey = 190,
						n = 1,
						out = 7058,
						reagents = {
							{
								4305,
								4,
							},
							{
								2604,
								2,
							},
							{
								2321,
								2,
							},
						},
						yellow = 170,
					},
					["8799"] = {
						grey = 200,
						n = 1,
						out = 7062,
						reagents = {
							{
								4305,
								4,
							},
							{
								2604,
								2,
							},
							{
								4291,
								2,
							},
						},
						yellow = 180,
					},
				},
				rev = 5,
				route = {
					{
						at = {
							{
								label = "Lawrence Schneider (Stormwind)",
								map = 1453,
								x = 5340,
								y = 8150,
							},
							{
								label = "Uthrar Threx (Ironforge)",
								map = 1455,
								x = 4370,
								y = 2820,
							},
							{
								label = "Trianna (Darnassus)",
								map = 1457,
								x = 6360,
								y = 2130,
							},
							{
								label = "Eldrin (Eastvale Logging Camp, Elwynn)",
								map = 1429,
								x = 7930,
								y = 6900,
							},
						},
						cap = 75,
						faction = "A",
						spell = 3908,
						type = "rank",
					},
					{
						at = {
							{
								label = "Snang (Orgrimmar)",
								map = 1454,
								x = 6290,
								y = 4940,
							},
							{
								label = "Victor Ward (Undercity)",
								map = 1458,
								x = 7020,
								y = 2970,
							},
							{
								label = "Vhan (Thunder Bluff)",
								map = 1456,
								x = 4410,
								y = 4450,
							},
							{
								label = "Bowen Brisboise (Cold Hearth Manor, Tirisfal)",
								map = 1420,
								x = 5260,
								y = 5560,
							},
						},
						cap = 75,
						faction = "H",
						spell = 3908,
						type = "rank",
					},
					{
						spell = 2963,
						to = 30,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 8776,
						type = "learn",
					},
					{
						note = "Coarse Thread is sold in Brill by Abigail Shiel.",
						spell = 8776,
						to = 55,
						type = "craft",
					},
					{
						at = {
							{
								label = "Sellandus (Stormwind)",
								map = 1453,
								x = 5230,
								y = 8340,
							},
							{
								label = "Jormund Stonebrow (Ironforge)",
								map = 1455,
								x = 4330,
								y = 2890,
							},
							{
								label = "Me'lynn (Darnassus)",
								map = 1457,
								x = 6320,
								y = 2230,
							},
							{
								label = "Othesia Evengale (Valanaar)",
								map = 2521,
								x = 6430,
								y = 8110,
							},
							{
								label = "Taleen Shimmerthread (Shen'dar Village)",
								map = 2521,
								x = 4490,
								y = 4420,
							},
						},
						cap = 150,
						faction = "A",
						level = 10,
						spell = 3909,
						type = "rank",
					},
					{
						at = {
							{
								label = "Magar (Orgrimmar)",
								map = 1454,
								x = 6350,
								y = 5000,
							},
							{
								label = "Rhiannon Davis (Undercity)",
								map = 1458,
								x = 7010,
								y = 3010,
							},
							{
								label = "Tepa (Thunder Bluff)",
								map = 1456,
								x = 4450,
								y = 4540,
							},
							{
								label = "Othesia Evengale (Valanaar)",
								map = 2521,
								x = 6430,
								y = 8110,
							},
							{
								label = "Taleen Shimmerthread (Shen'dar Village)",
								map = 2521,
								x = 4490,
								y = 4420,
							},
						},
						cap = 150,
						faction = "H",
						level = 10,
						spell = 3909,
						type = "rank",
					},
					{
						label = "Tailoring trainer",
						spell = 2964,
						type = "learn",
					},
					{
						note = "Taught by the Journeyman trainers.",
						spell = 2964,
						to = 80,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 2402,
						type = "learn",
					},
					{
						spell = 2402,
						to = 95,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 3848,
						type = "learn",
					},
					{
						spell = 3848,
						to = 100,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 3839,
						type = "learn",
					},
					{
						note = "Make all the bolts the later steps need in this step. The crafts shown include them.",
						spell = 3839,
						to = 120,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 8760,
						type = "learn",
					},
					{
						spell = 8760,
						to = 125,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 3813,
						type = "learn",
					},
					{
						spell = 3813,
						to = 140,
						type = "craft",
					},
					{
						at = {
							map = 1453,
							x = 5330,
							y = 8150,
						},
						cap = 225,
						faction = "A",
						label = "Georgio Bolero (Stormwind)",
						level = 20,
						spell = 3910,
						type = "rank",
					},
					{
						at = {
							map = 1458,
							x = 7080,
							y = 3060,
						},
						cap = 225,
						faction = "H",
						label = "Josef Gregorian (Undercity)",
						level = 20,
						spell = 3910,
						type = "rank",
					},
					{
						label = "Tailoring trainer",
						spell = 3865,
						type = "learn",
					},
					{
						note = "Taught by the Expert trainers, not by the Journeyman trainers. Make all the bolts the later steps need in this step. The crafts shown include them.",
						spell = 3865,
						to = 150,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 8791,
						type = "learn",
					},
					{
						spell = 8791,
						to = 171,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 8799,
						type = "learn",
					},
					{
						spell = 8799,
						to = 185,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 12049,
						type = "learn",
					},
					{
						spell = 12049,
						to = 200,
						type = "craft",
					},
					{
						at = {
							map = 1445,
							x = 6620,
							y = 5180,
						},
						cap = 300,
						faction = "A",
						label = "Timothy Worthington (Theramore Isle, Dustwallow)",
						level = 35,
						note = "Alliance cannot buy Rune Thread in Theramore. Buy it before you leave.",
						spell = 12180,
						type = "rank",
					},
					{
						at = {
							map = 1424,
							x = 6370,
							y = 2080,
						},
						cap = 300,
						faction = "H",
						label = "Daryl Stack (Tarren Mill, Hillsbrad)",
						level = 35,
						spell = 12180,
						type = "rank",
					},
					{
						label = "Tailoring trainer",
						spell = 12074,
						type = "learn",
					},
					{
						note = "Taught by the Artisan trainers, not by the Expert trainers.",
						spell = 12074,
						to = 205,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 18401,
						type = "learn",
					},
					{
						note = "Make all the bolts the later steps need in this step. The crafts shown include them.",
						spell = 18401,
						to = 215,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 12079,
						type = "learn",
					},
					{
						note = "Alternative if you do not need bags: Runecloth Belt, about 10 crafts.",
						spell = 12079,
						to = 225,
						type = "craft",
					},
					{
						label = "Tailoring trainer",
						spell = 18402,
						type = "learn",
					},
					{
						spell = 18402,
						to = 240,
						type = "craft",
					},
					{
						at = {
							map = 1452,
							x = 6120,
							y = 3720,
						},
						item = 14481,
						label = "Qia, Winterspring",
						note = "Pattern: Runecloth Gloves is bind on pickup.",
						spell = 18417,
						type = "learn",
					},
					{
						note = "Alternative: Brightcloth Cloak (Pattern: Brightcloth Cloak, item 14484), which uses 2 Gold Bar per craft.",
						spell = 18417,
						to = 250,
						type = "craft",
					},
					{
						item = 254124,
						label = "Pexmit, Mount Hyjal",
						note = "Pattern: Runecloth Cuffs is bind on pickup. Horde alternative: the quest Threading a Solution (Kal'tinzan, Elderwild, Mount Hyjal, level 54).",
						spell = 1257487,
						type = "learn",
					},
					{
						note = "Alternative: make Runecloth Gloves up to 260, then Runecloth Shoulders up to 280.",
						spell = 1257487,
						to = 280,
						type = "craft",
					},
					{
						item = 14504,
						label = "Auction House",
						note = "Pattern: Runecloth Shoulders is a world drop (item 14504).",
						spell = 18449,
						type = "learn",
					},
					{
						note = "Alternatives: Wizardweave Turban (rare pattern, item 14505; needs Dream Dust and Star Ruby), or the Cenarion Circle loom recipes sold by Mishta in Silithus.",
						spell = 18449,
						to = 300,
						type = "craft",
					},
				},
				scope = "perchar",
				steps = {},
				target = 300,
				v = 3,
				vendor = {
					2320,
					2321,
					4291,
					8343,
					14341,
					6260,
					2604,
				},
			},
			popular = true,
		},
	}
end

-- The goal table for an id, or nil -- used at import time.
function Catalog.goal(id)
	for _, e in ipairs(Catalog.entries()) do
		if e.goal.id == id then return e.goal end
	end
	return nil
end

return ns
