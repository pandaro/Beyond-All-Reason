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
---@field tide string the tidal generator, in the water: the commander and the builders of the water build it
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

--the sea as the land (order 147, pandaro: "let us make it the same as on land"): a building of the land -> its twin, the
--same one in the water. Where a rule makes the one of the land, in the water it makes the twin (BuildersTM:DefOf,
--BuildersTM:DefAt), that counts as it everywhere: the twin has its kind (BuildingKinds) and its class (TowerClasses), and
--nobody else knows of the water. The light tower is always the torpedo launcher (pandaro: "or you do not defend
--yourself"). A building that is not here has no twin: the solars, the wind, the advanced fusion, the towers medium,
--special and of level 2, the guns; nothing is made in its place. Legion has no heavy antiair in the water
---@type table<string, string>
WaterTwins = {
	armllt = "armtl",
	armhlt = "armfhlt",
	armrl = "armfrt",
	armcir = "armfrock",
	armflak = "armfflak",
	armnanotc = "armnanotcplat",
	armrad = "armfrad",
	armmakr = "armfmkr",
	armmmkr = "armuwmmm",
	armestor = "armuwes",
	armmstor = "armuwms",
	armmoho = "armuwmme",
	armfus = "armuwfus",
	armgeo = "armuwgeo",
	armageo = "armuwageo",
	corllt = "cortl",
	corhlt = "corfhlt",
	corrl = "corfrt",
	corerad = "corfrock",
	corflak = "corenaa",
	cornanotc = "cornanotcplat",
	corrad = "corfrad",
	cormakr = "corfmkr",
	cormmkr = "coruwmmm",
	corestor = "coruwes",
	cormstor = "coruwms",
	cormoho = "coruwmme",
	corfus = "coruwfus",
	corgeo = "coruwgeo",
	corageo = "coruwageo",
	leglht = "legtl",
	legmg = "legfmg",
	legrl = "legfrl",
	legflak = "leganavalaaturret",
	legnanotc = "legnanotcplat",
	legrad = "legfrad",
	legeconv = "legfeconv",
	legadveconv = "leganavaleconv",
	legestor = "leguwestore",
	legmstor = "leguwmstore",
	legmoho = "leganavalmex",
	legfus = "leganavalfusion",
	leggeo = "leguwgeo",
	legageo = "leganavaladvgeo",
}

--name -> its kind in FactionLists, of every side, a twin (WaterTwins) the kind of the one of the land: a team may have builders and buildings of other sides (given), so what
--a builder makes is asked by the kind (BuildersTM:DefOf) and what the team has is counted by it (BuildingsTM:countIn)
---@type table<string, string>
BuildingKinds = {}
for _, FACTION in pairs(FactionLists) do
	for kind, name in pairs(FACTION) do
		BuildingKinds[name] = kind
	end
end
for name, twin in pairs(WaterTwins) do
	BuildingKinds[twin] = BuildingKinds[name]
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
--StaticTM:Vote, static_air.lua. The twins (WaterTwins) are added below, with the class of the one of the land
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
for name, twin in pairs(WaterTwins) do
	TowerClasses[twin] = TowerClasses[name]
end
