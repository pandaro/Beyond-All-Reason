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
--  energyStall: energy with less than ENERGY_OUT of the storage left; order 83: not while the metal stalls
--  energyShort: energy by the rule of the energy (order 52, the input energyWanted of ManagementTM); of the eco, up to
--  the income ENERGY
--  nano: the nano turret; assistNano: help it, before the other jobs if nobody works on it; assistLab: help the lab
--  llt, baseRadar: a light laser tower and a radar near the lab the builder came out of (BuildersTM:homeArea)
--  expand: extractors anywhere
--Who (order 114, pandaro): the commander; the eco, the first builder out (its post, builders_posts.lua), that makes the
--nano turret first, then the tower and the radar, and never expands; the other builders, that expand. The lab waits
--while the nano turret is made (ManagementTM:watchPause). The commander helps, and goes out once the nano turret is
--finished or the metal is out (METAL_OUT)
--After the opening the commander takes the spots of our half of the map (CommanderTM:Job)

--TEMPORARY, all the numbers: a first tuning, to be measured
local START_MEX = 3 --@tune 2 6 extractors of the start at most
local START_ENERGY = 2 --@tune 1 4 energy buildings before the lab
local NO_LAB = { input = "labs", curve = "inverse", from = 0, to = 1 } --with a lab, promised too, a veto
local WITH_LAB = { input = "labs", curve = "linear", from = 0, to = 1 }

Openings = {
	START_MEX_LEAST = 2, --@tune 1 4 extractors of the start that are taken a longer walk away
	MEX_WALK = 12, --@tune 6 24 seconds of walk of the commander to the next extractor of the start
	MEX_WALK_LEAST = 25, --@tune 13 50 and to the first START_MEX_LEAST
	ENERGY = 40, --@tune 20 80 the energy income of a team out of its opening (STAI: energy over 40)
	ENERGY_OUT = 0.1, --@tune 0.05 0.25 the part of the storage under which the energy is missing (pandaro)
	METAL_OUT = 0.01, --@tune 0.005 0.05 the part of the storage under which the metal is out (pandaro)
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
	--energy that is missing, then the extractors once it may go out, else the help to the nano turret, else to the lab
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
			WEIGHT = { eco = 1, builder = 1 }, --@tune 0.7 1.4
			CONSIDERATIONS = { NO_LAB, { input = "labMaker", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "energyStall",
			home = true,
			WEIGHT = { commander = 1.1, eco = 0.9, builder = 1.1 }, --@tune 0.8 1.5 the eco: after the nano turret
			CONSIDERATIONS = { WITH_LAB, { input = "energyMissing", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "nano",
			home = true,
			WEIGHT = { eco = 1 }, --@tune 0.7 1.4
			CONSIDERATIONS = { WITH_LAB, { input = "openingNanos", curve = "inverse", from = 0, to = 1 } },
		},
		{ --the nano turret left by who made it: it would decay
			job = "assistNano",
			home = true,
			WEIGHT = { eco = 0.95, builder = 0.9 }, --@tune 0.7 1.2
			CONSIDERATIONS = { { input = "nanoLeft", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "baseRadar",
			home = true,
			WEIGHT = { eco = 0.75 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB, { input = "radars", curve = "inverse", from = 0, to = 1 } },
		},
		{
			job = "llt",
			home = true,
			WEIGHT = { eco = 0.8 }, --@tune 0.4 1 before the radar
			CONSIDERATIONS = { WITH_LAB, { input = "towers", curve = "inverse", from = 0, to = 1 } },
		},
		{
			job = "energyShort",
			home = true,
			WEIGHT = { eco = 0.65 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB, { input = "energyLacks", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "energyShort",
			home = true,
			WEIGHT = { builder = 0.55 }, --@tune 0.4 1 under expand
			CONSIDERATIONS = { WITH_LAB, { input = "energyWanted", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "expand",
			WEIGHT = { commander = 0.8 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB, { input = "mayLeave", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "expand",
			WEIGHT = { builder = 0.6 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB },
		},
		{
			job = "assistNano",
			home = true,
			WEIGHT = { commander = 0.5, eco = 0.5, builder = 0.5 }, --@tune 0.3 0.8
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
