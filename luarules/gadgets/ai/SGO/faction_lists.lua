--the units that the builders of a team use, by side (the start of the names, ArmyGM:sideOf). BuildersTM checks them
--against ArmyGM in Init: a name that is not there, or that its builder cannot build, is a warning
---@class FactionList
---@field commander string
---@field builder string the T1 bot builder that the lab makes
---@field mex string
---@field geo string the geothermal, that the builders in expansion take as an extractor (BuildersTM:tryGeo)
---@field solar string
---@field advsol string the advanced solar, that an eco builder makes instead of the solar (BuildersTM:advancedSolar)
---@field lab string the T1 bot lab
---@field llt string the light laser tower, that the commander builds in the base
---@field wind string the wind generator, instead of the solar on a windy map
---@field storage string the energy storage
---@field nano string the nano turret, that the builders build
---@field tide string the tidal generator, in the water: only the commander builds it
---@field mstorage string the metal storage
---@field converter string the energy converter, that turns energy into metal
---@field radar string the radar tower
---@field mex2 string the advanced extractor, that the advanced builders build on our extractors
---@field fusion string the fusion reactor, that the advanced builders build
---@field afusion string the advanced fusion reactor, that the advanced builders build when the energy is needed
---@field ageo string the advanced geothermal, that the eco of level 2 builds for the energy (order 72)
---@field aconverter string the advanced energy converter, that the advanced builders build
---@field special string the special tower of the ground, that the vote allows where the balance leaves the big ones
---@field plasma string the plasma of level 1, of a static with nothing to do (BuildersTM:gunJob, order 131)
---@field plasma2 string the small plasma of level 2, of an advanced builder with nothing to do
---@field lrpc string the plasma of long range (the Basilica), of the same one where the small one has no place

---@type table<string, FactionList>
FactionLists = {
	arm = {
		commander = "armcom",
		builder = "armck",
		mex = "armmex",
		geo = "armgeo",
		solar = "armsolar",
		advsol = "armadvsol",
		lab = "armlab",
		llt = "armllt",
		wind = "armwin",
		storage = "armestor",
		nano = "armnanotc",
		tide = "armtide",
		mstorage = "armmstor",
		converter = "armmakr",
		radar = "armrad",
		mex2 = "armmoho",
		fusion = "armfus",
		afusion = "armafus",
		ageo = "armageo",
		aconverter = "armmmkr",
		special = "armclaw",
		plasma = "armguard",
		plasma2 = "armamb",
		lrpc = "armbrtha",
	},
	cor = {
		commander = "corcom",
		builder = "corck",
		mex = "cormex",
		geo = "corgeo",
		solar = "corsolar",
		advsol = "coradvsol",
		lab = "corlab",
		llt = "corllt",
		wind = "corwin",
		storage = "corestor",
		nano = "cornanotc",
		tide = "cortide",
		mstorage = "cormstor",
		converter = "cormakr",
		radar = "corrad",
		mex2 = "cormoho",
		fusion = "corfus",
		afusion = "corafus",
		ageo = "corageo",
		aconverter = "cormmkr",
		special = "cormaw",
		plasma = "corpun",
		plasma2 = "cortoast",
		lrpc = "corint",
	},
	leg = {
		commander = "legcom",
		builder = "legck",
		mex = "legmex",
		geo = "leggeo",
		solar = "legsolar",
		advsol = "legadvsol",
		lab = "leglab",
		llt = "leglht",
		wind = "legwin",
		storage = "legestor",
		nano = "legnanotc",
		tide = "legtide",
		mstorage = "legmstor",
		converter = "legeconv",
		radar = "legrad",
		mex2 = "legmoho",
		fusion = "legfus",
		afusion = "legafus",
		ageo = "legageo",
		aconverter = "legadveconv",
		special = "legdtr",
		plasma = "legcluster",
		plasma2 = "legacluster",
		lrpc = "leglrpc",
	},
}

--name -> its kind in FactionLists, of every side: a team may have builders and buildings of other sides (given), so what
--a builder makes is asked by the kind (BuildersTM:DefOf) and what the team has is counted by it (BuildingsTM:countIn)
---@type table<string, string>
BuildingKinds = {}
for _, FACTION in pairs(FactionLists) do
	for kind, name in pairs(FACTION) do
		BuildingKinds[name] = kind
	end
end

--the guns that a builder with nothing to do makes far from what they fire at (order 131, pandaro, till the plasma has a
--rule of its own): they defend no place, so AlliesAM keeps them out of the cover and of the towers
---@type table<string, true?>
LongGuns = {}
for _, FACTION in pairs(FactionLists) do
	LongGuns[FACTION.plasma], LongGuns[FACTION.plasma2], LongGuns[FACTION.lrpc] = true, true, true
end

--the towers that the builders make, by class (order 96, pandaro). Of the ground: light, medium, heavy of level 1; popup,
--that hides, and heavy of level 2. Of the air: airlight, airheavy of level 1; flak of level 2.
--A tower that is not here is never voted: the plasma is a gun of LongGuns, the antiair of middle size (armferret,
--cormadsam, legrhapsis; pandaro) and the one of long range of level 2 are never made. Who makes which:
--StaticTM:Vote, static_air.lua
---@type table<string, string> name -> class
TowerClasses = {
	armllt = "light",
	corllt = "light",
	leglht = "light",
	armbeamer = "medium",
	armclaw = "medium",
	corhllt = "medium",
	cormaw = "medium",
	legdtr = "medium",
	armhlt = "heavy",
	corhlt = "heavy",
	legmg = "heavy",
	armpb = "popup",
	corvipe = "popup",
	legapopupdef = "popup",
	armanni = "heavy",
	cordoom = "heavy",
	legbastion = "heavy",
	armrl = "airlight",
	corrl = "airlight",
	legrl = "airlight",
	armcir = "airheavy",
	corerad = "airheavy",
	leglupara = "airheavy",
	armflak = "flak",
	corflak = "flak",
	legflak = "flak",
}

--order 53 (pandaro, a test): the army of the ground of the labs of bots from a fixed list instead of the vote
--(LabsTM:fromList); off with ON false, and every lab votes as before. A table of its own: FactionLists has only
--the sides. UNITS: name -> kind: base, of level 1 or 2; one, one for the team alive or in a lab; metal, with the metal
--stored over ManagementTM.ENERGY_FULL of the storage (not asked of an artillery under its share: LabsTM:artilleryUnit);
--energy, so with the energy, and at most one every SNIPE units of the army (pandaro)
ArmyList = {}
ArmyList.ON = true
ArmyList.SNIPE = 10
ArmyList.UNITS = {
	armpw = "base",
	armham = "base",
	armrock = "base",
	armwar = "base",
	armfido = "base",
	armfboy = "base",
	armzeus = "metal",
	armsnipe = "energy",
	corak = "base",
	corthud = "base",
	corstorm = "base",
	corcan = "base",
	cormort = "base",
	corsumo = "one",
	corhrk = "metal",
	leggob = "base",
	leglob = "base",
	legbal = "base",
	legkark = "base",
	legstr = "base",
	legsrail = "base",
	leginc = "one",
}
--order 74 (pandaro, by hand until there is a balance function): a unit with an entry may be made only when the units of
--short range (alive or in a lab, the metal of AlliesAM:ArmyMetal over the cost) are at least ratio times the units of
--long range that there would be after it (LabsTM:listAdmits). Keyed by the name of each long unit
ArmyList.RATIO = {}
for _, RULE in ipairs({
	{ short = { "corcan" }, long = { "cormort" }, ratio = 2 },
	{ short = { "armfido" }, long = { "armfboy" }, ratio = 4 },
	{ short = { "legstr" }, long = { "legsrail", "leginc" }, ratio = 2 },
}) do
	for _, name in ipairs(RULE.long) do
		ArmyList.RATIO[name] = RULE
	end
end
--order 62 (the reviewer: "for now as you like"): the army of a lab of level 3, two units a side, no giants
--(LabsTM:T3Unit)
ArmyList.T3 = { corshiva = true, corkarg = true, armvang = true, armraz = true, legkeres = true, legjav = true }
