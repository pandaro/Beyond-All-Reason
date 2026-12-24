--the opening of a team, as data: what the commander and the builders of the labs do in the first minutes. The first lab has
--no queue of its own (order 89: LabsTM:BuilderBatch, a soldier before each of the first two builders). Order 95
--(pandaro): the opening is over by its factors, not by events (ManagementTM:LookOpening): a lab, a tower that fires at the
--ground and a nano turret finished, and the energy income at ENERGY; from then on the utility decides alone, until there
--is no lab at all and no builder can make it (S8: it is open again until a lab is finished). A factor without a place
--does not keep it open (ManagementTM:OpeningRefused), but the lab does. Within it there are no steps: a free builder
--does the job of OPTIONS with the highest score that it can do (weights and curves of Utility), whoever and however many they are; with none, the first intent. ManagementTM:OpeningJobs gives the scores,
--BuildersTM:tryOpening says how each is done. An option has a job, its weight by who does it (none: it does not), its
--considerations (their inputs in ManagementTM) and home: made in the base. The jobs:
--  startMex: the extractors of the start, a short walk away; startEnergy: the first energy buildings; lab: the lab
--  energyStall: energy while the energy stalls (order 75, ManagementTM:OpeningPause; the lab waits meanwhile) or its
--  income is under ENERGY; order 83: not while the metal stalls
--  energyShort: energy by the rule of the energy (order 52, the input energyWanted of ManagementTM)
--  nano: the nano turret; assistNano: help it, before the other jobs if nobody works on it; assistLab: help the lab
--  baseRadar: the radar of the base; llt: the light laser tower of the base; expand: extractors anywhere
--After the opening the commander takes the spots of our half of the map (CommanderTM:Job)

--TEMPORARY, all the numbers: a first tuning, to be measured
local START_MEX = 3 --@tune 2 6 extractors of the start at most
local START_ENERGY = 2 --@tune 1 4 energy buildings before the lab
--the nano turret by the metal income: from two extractors on (6.6) before new extractors, under it after them; the floor
--keeps it alive on a poor map
local NANO_FROM = 4 --@tune 2 6
local NANO_TO = 8 --@tune 6 12
local NANO_FLOOR = 0.3 --@tune 0.1 0.6
local TOWER_FLOOR = 0.1 --@tune 0.05 0.3 the tower without a nano turret: last, but made if the nano turret has no place
local NO_LAB = { input = "labs", curve = "inverse", from = 0, to = 1 } --with a lab, promised too, a veto
local WITH_LAB = { input = "labs", curve = "linear", from = 0, to = 1 }

Openings = {
	START_MEX_LEAST = 2, --@tune 1 4 extractors of the start that are taken a longer walk away
	MEX_WALK = 12, --@tune 6 24 seconds of walk of the commander to the next extractor of the start
	MEX_WALK_LEAST = 25, --@tune 13 50 and to the first START_MEX_LEAST; of any builder to a tower owed too (StaticTM:OwedTower)
	ENERGY = 40, --@tune 20 80 the energy income of a team out of its opening (STAI: energy over 40)
	FAR = 0.1, --@tune 0.05 0.3 the part of the weight of a job of the base for who is far, with another builder there
	--the level 2 (LabsTM, labs_t2.lua; the user): the advanced lab makes one builder, that upgrades T2_FIRST_MEX of our
	--extractors, the closest and safest, before anything else; then the lab makes another one (after: when that builder
	--started them, or is dead), then the utility (STAI taskshst.lua, startLabsParams: techs of level 2, min 1 to 3)
	T2_FIRST_MEX = 3, --@tune 2 6
	T2_LAB_QUEUE = {
		{ type = "builder", size = 1 },
		{ type = "builder", size = 1, after = "mex" },
	},
	--the weights of the commander before the lab keep its order: the extractors, the energy, the lab; after it the
	--radar of the base comes first, to see the raids before it goes out, then the extractors, then the tower and the
	--energy (order 95); the energy that is missing comes before them all
	OPTIONS = {
		{
			job = "startMex",
			WEIGHT = { commander = 1 }, --@tune 0.7 1.4
			CONSIDERATIONS = { NO_LAB, { input = "mexes", curve = "inverse", from = 0, to = START_MEX } },
		},
		{
			job = "startEnergy",
			home = true,
			WEIGHT = { commander = 0.3 }, --@tune 0.2 0.6
			CONSIDERATIONS = { NO_LAB, { input = "generators", curve = "inverse", from = 0, to = START_ENERGY } },
		},
		{ --S8 (pandaro): of the commander only if no builder can make it (labMaker), or of the builders
			job = "lab",
			home = true,
			WEIGHT = { commander = 0.1 }, --@tune 0.05 0.2
			CONSIDERATIONS = { NO_LAB, { input = "labMaker", curve = "inverse", from = 0, to = 1 } },
		},
		{
			job = "lab",
			home = true,
			WEIGHT = { builder = 1 }, --@tune 0.7 1.4
			CONSIDERATIONS = { NO_LAB, { input = "labMaker", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "energyStall",
			home = true,
			WEIGHT = { commander = 1.1, builder = 1.1 }, --@tune 0.8 1.5
			CONSIDERATIONS = { WITH_LAB, { input = "energyMissing", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "nano",
			home = true,
			WEIGHT = { builder = 1 }, --@tune 0.7 1.4
			CONSIDERATIONS = {
				WITH_LAB,
				{ input = "openingNanos", curve = "inverse", from = 0, to = 1 },
				{ input = "metalIncome", curve = "linear", from = NANO_FROM, to = NANO_TO, floor = NANO_FLOOR },
			},
		},
		{ --the nano turret left by who made it: it would decay
			job = "assistNano",
			home = true,
			WEIGHT = { builder = 0.9 }, --@tune 0.7 1.2
			CONSIDERATIONS = { { input = "nanoLeft", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "baseRadar",
			home = true,
			--of the commander over the one of expand and under the one of energyStall
			WEIGHT = { commander = 0.85, builder = 0.75 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB, { input = "radars", curve = "inverse", from = 0, to = 1 } },
		},
		{
			job = "llt",
			home = true,
			WEIGHT = { commander = 0.7, builder = 0.7 }, --@tune 0.4 1
			CONSIDERATIONS = {
				WITH_LAB,
				{ input = "nanoThere", curve = "linear", from = 0, to = 1, floor = TOWER_FLOOR },
				{ input = "towers", curve = "inverse", from = 0, to = 1 },
			},
		},
		{
			job = "energyShort",
			home = true,
			WEIGHT = { commander = 0.65, builder = 0.65 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB, { input = "energyWanted", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "expand",
			WEIGHT = { commander = 0.8, builder = 0.6 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB },
		},
		{
			job = "assistNano",
			home = true,
			WEIGHT = { commander = 0.5, builder = 0.5 }, --@tune 0.3 0.8
			CONSIDERATIONS = {
				WITH_LAB, --S8: with the lab lost, the lab first
				{ input = "openingNanos", curve = "linear", from = 0, to = 1 },
				{ input = "nanoThere", curve = "inverse", from = 0, to = 1 },
			},
		},
		{
			job = "assistLab",
			home = true,
			WEIGHT = { commander = 0.1 }, --@tune 0.05 0.3
			CONSIDERATIONS = { WITH_LAB },
		},
	},
}
