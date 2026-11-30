Toolbox = {} --helpers for every scope: no state, no ai, no game

--elmos of water where an amphibious unit counts as submerged: BAR's land units go no deeper (MAX_SHALLOW of gamedata/movedefs.lua)
local DEEP = 20

Toolbox.LAYERS = { "G", "A", "S" } ---@type string[] surface, air, submerged

function Toolbox.LayerAt(UNIT, depth) --the layer that a unit of type UNIT counts in, where the water is this deep
	if UNIT.LAYER ~= "X" then
		return UNIT.LAYER
	end
	return depth > DEEP and "S" or "G"
end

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
