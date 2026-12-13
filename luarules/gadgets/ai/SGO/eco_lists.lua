--the layouts of the economy, in cells: a string for every Z, a letter for every X. EcoAM turns and mirrors them
--N nanos, A advanced fusions, C T2 converters: all to build on. X is left out, anything
--score: a layout is taken before the ones of its kind with less
---@class EcoScheme
---@field kind string
---@field score integer
---@field ROWS string[]

---@type EcoScheme[]
EcoLists = {
	-------ADVANCED: as many as there is room for. The row is the last choice, one blast takes it all--------

	{ kind = "ADVANCED", score = 40, ROWS = { "CCC", "ANA", "CCC" } },
	{ kind = "ADVANCED", score = 10, ROWS = { "ANC" } },
}
