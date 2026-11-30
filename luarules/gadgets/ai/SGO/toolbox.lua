Toolbox = {} --helpers for every scope: no state, no ai, no game

--the only colours of the debug drawings, red, green, blue and alpha: a new one goes here
---@type table<string, number[]>
Toolbox.COLOURS = {
	red = { 1, 0, 0, 1 },
	green = { 0, 1, 0, 1 },
	blue = { 0, 0, 1, 1 },
	aqua = { 0, 1, 1, 1 },
	yellow = { 1, 1, 0, 1 },
	purple = { 1, 0, 1, 1 },
	white = { 1, 1, 1, 1 },
	black = { 0, 0, 0, 1 },

	--transparent, to fill the cells
	redGlass = { 1, 0, 0, 0.3 },
	greenGlass = { 0, 1, 0, 0.3 },
	blueGlass = { 0, 0, 1, 0.3 },
	aquaGlass = { 0, 1, 1, 0.3 },
	yellowGlass = { 1, 1, 0, 0.3 },
	purpleGlass = { 1, 0, 1, 0.3 },
	whiteGlass = { 1, 1, 1, 0.3 },
	blackGlass = { 0, 0, 0, 0.3 },
}
