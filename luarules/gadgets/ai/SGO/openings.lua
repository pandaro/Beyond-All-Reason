--the opening of a team, as data: what the commander and the builders of the labs do in the first minutes. The first lab has
--no queue of its own (order 120: LabsTM:ScoutBatch, its scouts if it makes any; order 89: LabsTM:BuilderBatch, a builder,
--then a soldier before each of the others of the first FIRST_BUILDERS). Order 95 (pandaro): the opening is over by its factors, not by events (ManagementTM:LookOpening): a lab
--and a tower that fires at the ground finished, the energy income at ENERGY, and the first FIRST_BUILDERS builders out
--together once (pandaro, 27 December); from then on the utility decides alone, until there
--is no lab at all and no builder can make it (S8: it is open again until a lab is finished). A factor without a place
--does not keep it open (ManagementTM:OpeningRefused), but the lab does. Within it there are no steps: a free builder
--does the job of OPTIONS with the highest score that it can do (weights and curves of Utility), whoever and however many they are; with none, the first intent. ManagementTM:OpeningJobs gives the scores,
--BuildersTM:tryOpening says how each is done. An option has a job, its weight by who does it (none: it does not), its
--considerations (their inputs in ManagementTM) and home: made in the base. The jobs:
--  startMex: the extractors of the start, a short walk away; startEnergy: the first energy buildings; lab: the lab
--  thirdEnergy: the last of LAB_ENERGY energy buildings, once the first lab is finished (order 153, pandaro), not while
--  the metal stalls
--  energyStall: energy while its storage is emptier than the one of the metal; order 83: not while the metal stalls
--  assistEnergy: help the energy building under way; energyShort: energy up to the income ENERGY
--  assistLab: help the lab
--  llt: a light laser tower near the lab the builder came out of (BuildersTM:homeArea)
--  expand: extractors anywhere
--Who (order 114, second trial, pandaro): the commander makes the third energy building, then helps the lab, and makes
--energy, till the first builder is out;
--then it makes the tower and goes to the extractors. The builders do the same job together: the energy that is missing,
--all on one building, that they finish, else they help the lab. With FIRST_BUILDERS of them out the opening ends, and
--the posts part them: one eco, the others expand (builders_posts.lua)
--After the opening the commander takes the spots of our half of the map (CommanderTM:Job)

--TEMPORARY, all the numbers: a first tuning, to be measured
local START_MEX = 3 --@tune 2 6 extractors of the start at most
local START_ENERGY = 2 --@tune 1 4 energy buildings before the lab
local LAB_ENERGY = START_ENERGY + 1 --and with the lab finished (order 153, pandaro: one more)
local NO_LAB = { input = "labs", curve = "inverse", from = 0, to = 1 } --with a lab, promised too, a veto
local WITH_LAB = { input = "labs", curve = "linear", from = 0, to = 1 }

Openings = {
	START_MEX_LEAST = 2, --@tune 1 4 extractors of the start that are taken a longer walk away
	MEX_WALK = 12, --@tune 6 24 seconds of walk of the commander to the next extractor of the start
	MEX_WALK_LEAST = 25, --@tune 13 50 and to the first START_MEX_LEAST
	ENERGY = 40, --@tune 20 80 the energy income of a team out of its opening (STAI: energy over 40)
	FIRST_BUILDERS = 3, --@tune 2 4 the builders of level 1 out together that end the opening (pandaro)
	--the scouts that the first lab of a team makes before anything else, drawn between the two (pandaro; order 147), and not
	--over the metal of SCOUTS_TICKS armflea (order 151, pandaro), one at least
	SCOUTS_LEAST = 2,
	SCOUTS_MOST = 4,
	SCOUTS_TICKS = 5, --@tune 2 10
	FAR = 0.1, --@tune 0.05 0.3 the part of the weight of a job of the base for who is far, with another builder there
	--the level 2 (LabsTM, labs_t2.lua; the user): the advanced lab makes one builder, that upgrades T2_FIRST_MEX of our
	--extractors, the closest and safest, before anything else; then the lab makes the gifts for the allies, another one at
	--once by the cadence (LabsTM:BuildersDue), the utility (STAI taskshst.lua, startLabsParams: techs of level 2, min 1 to 3)
	T2_FIRST_MEX = 3, --@tune 2 6
	--the weights of the commander before the lab keep its order: the extractors, the energy, the lab; after it the third
	--energy building and the energy that is missing, then the help to the lab; with a builder out the tower, then the extractors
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
		{ --before energyStall: one building at a time, whoever began it
			job = "assistEnergy",
			home = true,
			WEIGHT = { builder = 0.92 }, --@tune 0.7 1.2
			CONSIDERATIONS = { WITH_LAB, { input = "energyUnderWay", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "energyStall",
			home = true,
			WEIGHT = { builder = 0.9 }, --@tune 0.7 1.2
			CONSIDERATIONS = { WITH_LAB, { input = "energyMissing", curve = "linear", from = 0, to = 1 } },
		},
		{ --before the help to the lab and the tower, a builder out or not
			job = "thirdEnergy",
			home = true,
			WEIGHT = { commander = 1.2 }, --@tune 0.9 1.6
			CONSIDERATIONS = {
				{ input = "labMade", curve = "linear", from = 0, to = 1 },
				{ input = "generators", curve = "inverse", from = START_ENERGY, to = LAB_ENERGY },
				{ input = "metalStalls", curve = "inverse", from = 0, to = 1 },
			},
		},
		{
			job = "energyStall",
			home = true,
			WEIGHT = { commander = 1.1 }, --@tune 0.8 1.5
			CONSIDERATIONS = {
				WITH_LAB,
				{ input = "mayLeave", curve = "inverse", from = 0, to = 1 },
				{ input = "energyMissing", curve = "linear", from = 0, to = 1 },
			},
		},
		{
			job = "llt",
			home = true,
			WEIGHT = { commander = 0.9 }, --@tune 0.8 1.2 before expand
			CONSIDERATIONS = {
				WITH_LAB,
				{ input = "mayLeave", curve = "linear", from = 0, to = 1 },
				{ input = "towers", curve = "inverse", from = 0, to = 1 },
			},
		},
		{
			job = "expand",
			WEIGHT = { commander = 0.8 }, --@tune 0.4 1
			CONSIDERATIONS = { WITH_LAB, { input = "mayLeave", curve = "linear", from = 0, to = 1 } },
		},
		{ --the tower that the commander did not make
			job = "llt",
			home = true,
			WEIGHT = { builder = 0.7 }, --@tune 0.4 0.9
			CONSIDERATIONS = {
				WITH_LAB,
				{ input = "crewOut", curve = "linear", from = 0, to = 1 },
				{ input = "towers", curve = "inverse", from = 0, to = 1 },
			},
		},
		{
			job = "energyShort",
			home = true,
			WEIGHT = { builder = 0.5 }, --@tune 0.2 0.8
			CONSIDERATIONS = { WITH_LAB, { input = "energyLacks", curve = "linear", from = 0, to = 1 } },
		},
		{
			job = "assistLab",
			home = true,
			WEIGHT = { commander = 0.1, builder = 0.1 }, --@tune 0.05 0.3
			CONSIDERATIONS = { WITH_LAB },
		},
	},
}
