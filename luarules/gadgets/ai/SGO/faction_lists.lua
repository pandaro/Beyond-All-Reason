--the units that the builders of a team use, by side (the start of the names, ArmyGM:sideOf). BuildersTM checks them
--against ArmyGM in Init: a name that is not there, or that its builder cannot build, is a warning
---@class FactionList
---@field commander string
---@field builder string the T1 bot builder that the lab makes
---@field mex string
---@field solar string
---@field lab string the T1 bot lab
---@field llt string the light laser tower, that the commander builds in the base
---@field wind string the wind generator, instead of the solar on a windy map
---@field storage string the energy storage
---@field nano string the nano turret, that the builders build

---@type table<string, FactionList>
FactionLists = {
	arm = {
		commander = "armcom",
		builder = "armck",
		mex = "armmex",
		solar = "armsolar",
		lab = "armlab",
		llt = "armllt",
		wind = "armwin",
		storage = "armestor",
		nano = "armnanotc",
	},
	cor = {
		commander = "corcom",
		builder = "corck",
		mex = "cormex",
		solar = "corsolar",
		lab = "corlab",
		llt = "corllt",
		wind = "corwin",
		storage = "corestor",
		nano = "cornanotc",
	},
	leg = {
		commander = "legcom",
		builder = "legck",
		mex = "legmex",
		solar = "legsolar",
		lab = "leglab",
		llt = "leglht",
		wind = "legwin",
		storage = "legestor",
		nano = "legnanotc",
	},
}
