--the layouts of the economy, in cells: a string for every Z, a letter for every X. EcoAM turns and mirrors them
--L the lab and only nanos, N nanos, E economy, A advanced fusions, C T2 converters: all to build on. X is left out, anything
--score: a layout is taken before the ones of its kind with less
---@class EcoScheme
---@field kind string
---@field score integer
---@field ROWS string[]

---@type EcoScheme[]
EcoLists = {
	-------T1: 6 to 8 cells around the lab, that keeps a side free to go out. 10 less for a corner, 15 for a side--------

	{ kind = "T1", score = 100, ROWS = { "EXE", "ELE", "EEE" } },

	{ kind = "T1", score = 90, ROWS = { "XXE", "ELE", "EEE" } },
	{ kind = "T1", score = 90, ROWS = { "EXE", "ELE", "XEE" } },
	{ kind = "T1", score = 85, ROWS = { "EXE", "XLE", "EEE" } },
	{ kind = "T1", score = 85, ROWS = { "EXE", "ELE", "EXE" } },

	{ kind = "T1", score = 80, ROWS = { "XXX", "ELE", "EEE" } },
	{ kind = "T1", score = 80, ROWS = { "XXE", "ELE", "XEE" } },
	{ kind = "T1", score = 80, ROWS = { "XXE", "ELE", "EEX" } },
	{ kind = "T1", score = 80, ROWS = { "EXE", "ELE", "XEX" } },
	{ kind = "T1", score = 75, ROWS = { "XXE", "XLE", "EEE" } },
	{ kind = "T1", score = 75, ROWS = { "XXE", "ELX", "EEE" } },
	{ kind = "T1", score = 75, ROWS = { "XXE", "ELE", "EXE" } },
	{ kind = "T1", score = 75, ROWS = { "EXE", "ELX", "XEE" } },
	{ kind = "T1", score = 70, ROWS = { "EXE", "XLX", "EEE" } },

	-------T2: the first one, its nanos work with the ones of the lab: 3 or 4 fusions--------

	{ kind = "T2", score = 50, ROWS = { "LNE" } },
	{ kind = "T2", score = 50, ROWS = { "LN", "NE" } },

	-------ADVANCED: as many as there is room for. The row is the last choice, one blast takes it all--------

	{ kind = "ADVANCED", score = 40, ROWS = { "CCC", "ANA", "CCC" } },
	{ kind = "ADVANCED", score = 10, ROWS = { "ANC" } },
}
