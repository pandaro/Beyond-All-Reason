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
---@field aconverter string the advanced energy converter, that the advanced builders build
---@field special string the special tower of the ground, that the vote allows where the balance leaves the big ones
---@field t2tower string the tower of level 2 of the ground of the advanced builders, the pop-up laser (order 48): always
---big (BuildersTM:towerNeed); the other towers of level 2 stay out (CompositionTM:byCost)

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
		aconverter = "armmmkr",
		special = "armclaw",
		t2tower = "armpb",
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
		aconverter = "cormmkr",
		special = "cormaw",
		t2tower = "corvipe",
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
		aconverter = "legadveconv",
		special = "legdtr",
		t2tower = "legapopupdef",
	},
}
