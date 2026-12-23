--the opening of a team, as data: what the commander and the first two builders of the labs do in the first minutes (the
--user, 12 December 2026: one opening, to the first nano turret; the commander is the tower of the base while it is
--there); the first lab has no queue of its own (order 89: LabsTM:BuilderBatch, a soldier before each of the first two
--builders). ManagementTM plays them on events and says what they want; BuildersTM does it. The opening is over by its
--factors, not by the events (order 95, pandaro; ManagementTM:LookOpening): a lab, a tower that fires at the ground and a
--nano turret finished, and the energy income at ENERGY; from then on the utility decides alone.
--A step: from its event on, the executor (who) does the first of its JOBS that is wanted and that it can do; without
--any, the utility. The last step of an executor whose event happened is its own. The jobs (ManagementTM:wantsJob says
--when each is wanted, BuildersTM:tryOpening how it is done):
--  startMex: the extractors of the start, a short walk away; startEnergy: the first energy buildings; lab: the lab
--  energyUntilUp: energy until the energy grows again after the lab; energyShort: energy; both by the rule of the
--  energy (order 52, ManagementTM:EnergyWanted)
--  converter: an energy converter when the storage is over ManagementTM.ENERGY_FULL; mstorage: a metal storage when it
--  is due (mstorageDue)
--  nano: the nano turret; assistNano: help it; assistLab: help the lab; llt: the light laser tower of the base
--  baseRadar: the radar of the base; assistRadar, assistLlt: help them (order 75: who comes first builds, the other helps)
--  energyStall: energy while the energy stalls (order 75, ManagementTM:OpeningPause; the lab waits meanwhile) or its
--  income is under ENERGY (order 95); order 83: not while the metal stalls
--  expand: extractors anywhere; eco: the intents to build (BuildersTM:toBuild) but the extractors
--  After the opening the commander takes the spots of our half of the map (CommanderTM:Job)
Openings = {
	--TEMPORARY, all the numbers: a first tuning, to be measured
	START_MEX = 3, --@tune 2 6 extractors of the start at most
	START_MEX_LEAST = 2, --@tune 1 4 extractors of the start that are taken a longer walk away
	MEX_WALK = 12, --@tune 6 24 seconds of walk of the commander to the next extractor of the start
	MEX_WALK_LEAST = 25, --@tune 13 50 and to the first START_MEX_LEAST
	START_ENERGY = 2, --@tune 1 4 energy buildings before the lab
	ENERGY = 40, --@tune 20 80 the energy income of a team out of its opening (STAI: energy over 40)
	--the energy grows again after the lab: its income over what is asked, with what the labs that build nothing now ask
	--when they build, at least ENERGY_UP, and its storage at least ENERGY_UP_LEVEL full
	ENERGY_UP = 1, --@tune 0.5 2
	ENERGY_UP_LEVEL = 0.2, --@tune 0.1 0.4
	CONVERTERS = 1, --@tune 1 2 energy converters of the opening at most
	--the level 2 (LabsTM, labs_t2.lua; the user): the advanced lab makes one builder, that upgrades T2_FIRST_MEX of our
	--extractors, the closest and safest, before anything else; then the lab makes another one (after: when that builder
	--started them, or is dead), then the utility (STAI taskshst.lua, startLabsParams: techs of level 2, min 1 to 3)
	T2_FIRST_MEX = 3, --@tune 2 6
	T2_LAB_QUEUE = {
		{ type = "builder", size = 1 },
		{ type = "builder", size = 1, after = "mex" },
	},
	--the steps: the commander makes the start and helps the lab; the first builder the nano, helped by the commander;
	--then (order 75, pandaro) the commander and the first builder together the radar of the base, then together the
	--tower of the base; the second builder expands (order 40: no more extractors near the front point, they were far
	--from the base). The commander makes energy first while the energy stalls (energyStall, orders 75, 83).
	--Every step makes first the lab, the last one of the first builder the nano too: lost, they are made again (order 95)
	STEPS = {
		{
			on = "start",
			who = "commander",
			JOBS = { "startMex", "startEnergy", "lab", "energyStall", "energyUntilUp", "assistLab" },
		},
		{ on = "builder1", who = "builder1", JOBS = { "lab", "nano", "assistNano" } },
		{ on = "builder1", who = "commander", JOBS = { "lab", "energyStall", "energyShort", "assistNano" } },
		{
			on = "nano",
			who = "commander",
			JOBS = { "lab", "energyStall", "baseRadar", "assistRadar", "llt", "assistLlt" },
		},
		{
			on = "nano",
			who = "builder1",
			JOBS = { "lab", "nano", "baseRadar", "assistRadar", "llt", "assistLlt", "eco" },
		},
		{ on = "builder2", who = "builder2", JOBS = { "lab", "expand" } },
	},
}
