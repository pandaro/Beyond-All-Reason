--the openings of a team, as data: what the commander, the first three builders of the labs and the first lab do in the
--first minutes. TacticTM plays them on events and says what they want; BuildersTM and LabsTM do it. The opening is over
--when a nano turret and a light laser tower in the base are finished: from then on the utility decides alone.
--A step: from its event on, the executor (who) does the first of its JOBS that is wanted and that it can do; without
--any, the utility. The last step of an executor whose event happened is its own. The jobs (TacticTM:wantsJob says
--when each is wanted, BuildersTM:tryOpening how it is done):
--  startMex: the extractors of the start, a short walk away; startEnergy: the first energy buildings; lab: the lab
--  energyUntilUp: energy until the energy grows again after the lab; energyShort: energy when it is short
--  converter: an energy converter when the energy overflows; mstorage: a metal storage when the metal is high
--  nano: the nano turret; assistNano: help it; assistLab: help the lab; llt: the light laser tower of the base
--  baseRadar: the radar of the base. It and the tower of the base are out of the share of the defence (TacticTM)
--  expand: extractors anywhere; eco: the intents of TacticTM to build but the extractors
--  frontMex, frontTower, frontRadar: extractors, light laser towers and a radar near the front (TacticTM:FrontPoint),
--  by a builder: never the commander (TEMPORARY, the user: if it dies the game is over). After the opening the commander
--  takes the spots of our half of the map (BuildersTM:commanderJob)
--The lab (who = "lab") has wait: never, poor (it waits while the nano is built, if the metal is under LAB_OFF_METAL),
--always (it waits while the nano is built)
Openings = {
	--TEMPORARY, all the numbers: a first tuning, to be measured
	ROAD_WEIGHTS = { 1, 1, 1 }, --the chance of every road, drawn at the start
	FORCE_ROAD = {}, --team ID -> road, only for the tests: empty in a game
	START_MEX = 3, --@tune 2 6 extractors of the start at most
	START_MEX_LEAST = 2, --@tune 1 4 extractors of the start that are taken a longer walk away
	MEX_WALK = 12, --@tune 6 24 seconds of walk of the commander to the next extractor of the start
	MEX_WALK_LEAST = 25, --@tune 13 50 and to the first START_MEX_LEAST
	START_ENERGY = 2, --@tune 1 4 energy buildings before the lab
	--the energy grows again after the lab: its income over what is asked, with what the labs that build nothing now ask
	--when they build, at least ENERGY_UP, and its storage at least ENERGY_UP_LEVEL full
	ENERGY_UP = 1, --@tune 0.5 2
	ENERGY_UP_LEVEL = 0.2, --@tune 0.1 0.4
	CONVERTERS = 1, --@tune 1 2 energy converters of the opening at most
	OVERFLOW = 0.9, --@tune 0.45 1 part of the energy storage over which the energy overflows: a converter
	MSTORAGE_LEVEL = 0.75, --@tune 0.375 1 part of the metal storage over which a metal storage is due
	LAB_OFF_METAL = 0.2, --@tune 0.1 0.4 part of the metal storage under which the lab waits (wait poor)
	FRONT_MEX = 2, --@tune 1 4 extractors near the front
	FRONT_TOWERS = 2, --@tune 1 4 light laser towers near the front
	FRONT_RADARS = 1, --@tune 1 2
	FRONT_REACH = 700, --@tune 350 1400 elmos from the front point where its extractors are
	FRONT_POSITION = 0.7, --@tune 0.35 1 ControlAM:Position from which a point is on the frontier
	--the level 2 (TacticTM, tactic_t2.lua; the user): the advanced lab makes one builder, that upgrades T2_FIRST_MEX of our
	--extractors, the closest and safest, before anything else; then the lab makes another one (after: when that builder
	--started them, or is dead), then the utility (STAI taskshst.lua, startLabsParams: techs of level 2, min 1 to 3)
	T2_FIRST_MEX = 3, --@tune 2 6
	T2_LAB_QUEUE = {
		{ type = "builder", size = 1 },
		{ type = "builder", size = 1, after = "mex" },
	},
	--the batches of the first lab, in order; then the utility
	LAB_QUEUE = {
		{ type = "builder", size = 1 },
		{ type = "scout", size = 2 }, --T79: who is there and where, early
		{ type = "army", size = 3 },
		{ type = "builder", size = 1 },
		{ type = "army", size = 5 },
		{ type = "builder", size = 1 },
	},
	--the start, the same for every road
	--the light laser tower of the base right after the lab and the first energy (the user, 10 December 2026), and the
	--radar of the base (T79: more radars, early; it was at the event nano)
	START = {
		{
			on = "start",
			who = "commander",
			JOBS = { "startMex", "startEnergy", "lab", "llt", "baseRadar", "energyUntilUp", "assistLab" },
		},
		{ on = "start", who = "lab", wait = "never" },
	},
	ROADS = {
		{ --1: the builder expands, the commander helps the lab; the second builder makes the nano
			{ on = "builder1", who = "commander", JOBS = { "energyShort", "converter", "assistLab" } },
			{ on = "builder1", who = "builder1", JOBS = { "expand" } },
			{ on = "builder2", who = "builder2", JOBS = { "nano", "assistNano" } },
			{ on = "builder2", who = "commander", JOBS = { "energyShort", "assistNano", "assistLab" } },
			{ on = "builder2", who = "lab", wait = "poor" },
			{ on = "nano", who = "commander", JOBS = { "baseRadar", "llt", "energyShort", "assistLab" } },
			{ on = "nano", who = "builder2" },
			{ on = "nano", who = "lab", wait = "never" },
		},
		{ --2: the third builder goes to the front; the commander and the builders do the base, the builders the nano
			{ on = "builder1", who = "commander", JOBS = { "energyShort", "converter", "assistLab" } },
			{ on = "builder1", who = "builder1", JOBS = { "energyShort", "assistLab" } },
			{ on = "builder2", who = "builder2", JOBS = { "energyShort", "converter", "mstorage", "assistLab" } },
			{ on = "builder3", who = "builder1", JOBS = { "nano", "assistNano" } },
			{ on = "builder3", who = "builder2", JOBS = { "nano", "assistNano" } },
			{ on = "builder3", who = "builder3", JOBS = { "frontMex", "frontTower", "frontRadar", "expand" } },
			{ on = "builder3", who = "lab", wait = "poor" },
			{ on = "nano", who = "commander", JOBS = { "energyShort", "assistLab" } },
			{ on = "nano", who = "builder1", JOBS = { "baseRadar", "llt", "eco" } },
			{ on = "nano", who = "builder2", JOBS = { "expand" } },
			{ on = "nano", who = "lab", wait = "never" },
		},
		{ --3: the first builder makes the nano at once, with the lab waiting; then the second builder goes to the front
			{ on = "builder1", who = "builder1", JOBS = { "nano", "assistNano" } },
			{ on = "builder1", who = "commander", JOBS = { "energyShort", "assistNano" } },
			{ on = "builder1", who = "lab", wait = "always" },
			{ on = "builder2", who = "builder2", JOBS = { "frontMex", "frontTower", "frontRadar", "expand" } },
			{ on = "nano", who = "commander", JOBS = { "energyShort", "assistLab" } },
			{ on = "nano", who = "builder1", JOBS = { "baseRadar", "llt", "eco" } },
			{ on = "nano", who = "lab", wait = "never" },
		},
	},
}
