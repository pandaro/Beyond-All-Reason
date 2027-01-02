local SgoGame = VFS.Include("spec/support/sgo_game.lua")

local ENEMY = 0
local CELL = 256
local FRAMES = 9000
local PERIOD = 750 -- frames between two waves of the enemy
local FLEEING_DEAD = 3
local EVERYTHING = { BLACKBOX = true, LINES = "all", DRAW = { { "all", "on" } } }

local THEIRS = { -- name, cell
	{ "armcom", 11, 4 },
	{ "armlab", 11, 5 },
	{ "armmex", 9, 2 },
	{ "armmex", 11, 3 },
	{ "armmex", 12, 4 },
	{ "armllt", 9, 3 },
	{ "armllt", 9, 5 },
	{ "armhlt", 10, 4 },
}
local WAVES = {
	{ "armflea", "armpw", "armpw" },
	{ "armwar", "armpw", "armrock" },
	{ "armthund", "armthund", "armfig" },
	{ "armwar", "armwar", "armham", "armham" },
	{ "armthund" },
}

local function wave(game)
	local frame = game.world.frame
	local target = game.OURS[(frame * 7) % math.max(#game.OURS, 1) + 1] or { x = 384, z = 1152 }
	for k, name in ipairs(WAVES[(math.floor(frame / PERIOD)) % #WAVES + 1]) do
		local unit = SgoGame.add(game, ENEMY, name, 2300, 900 + 40 * k, 1)
		unit.QUEUE = { { cmd = SgoGame.CMD.FIGHT, PARAMS = { target.x, 0, target.z } } }
	end
end

-- the first builder of ours in flight dies; FLEEING_DEAD of them at most
local function killFleeing(game)
	if #game.FLED_DEAD == FLEEING_DEAD then
		return
	end
	for _, unit in ipairs(game.OURS) do
		local alive = game.world.units[unit.id] == unit -- the list is of the last step
		if alive and unit.UNIT.category == "con" and game.world.ai.alliesam:Fled(unit.id) then
			SgoGame.kill(game, unit)
			game.FLED_DEAD[#game.FLED_DEAD + 1] = unit.id
			return
		end
	end
end

-- what a choice reads and somebody else may have worked out before it: kept for a time, for a turn or for the frame
local CHOICES = {
	air = function(ai)
		local airtm = ai.airtm
		return airtm.aaWant, airtm.aaWantFrame, airtm.airStopGo, airtm.airStopFrame
	end,
	scouts = function(ai)
		return ai.scouttm.scoutWant, ai.scouttm.scoutWantFrame
	end,
	labs = function(ai)
		local labstm = ai.labstm
		return labstm.newLabId, labstm.newLabKnown, labstm.T2.due, labstm.VALUES.unscouted, labstm.VALUES.baseThreat
	end,
	line = function(ai)
		local tactictm = ai.tactictm
		return table.concat(tactictm.FRONT_CELLS, ","), tactictm.lineRound, tactictm.lineDirty, tactictm.lineChanges
	end,
	target = function(ai)
		local tactictm = ai.tactictm
		return tactictm.phase, tactictm.behind, (tactictm.PUSH or {}).i, (tactictm.GATHER or {}).i
	end,
	speeds = function(ai)
		local IDS = {}
		for id, speed in pairs(ai.tactictm.BLOB_SPEED) do
			IDS[#IDS + 1] = id .. "=" .. speed
		end
		table.sort(IDS)
		return table.concat(IDS, ",")
	end,
	management = function(ai)
		local FRAMES_OF = ai.managementtm.INPUT_FRAME
		return FRAMES_OF.metalLevel, FRAMES_OF.energyLevel, FRAMES_OF.energyAsk, ai.managementtm.valuesFrame
	end,
	flights = function(ai, game)
		local FLED = {}
		for _, id in ipairs(game.FLED_DEAD) do
			FLED[#FLED + 1] = id .. "=" .. tostring(ai.alliesam:Fled(id))
		end
		return table.concat(FLED, ",")
	end,
}

local function text(...)
	local WORDS = {}
	for n = 1, select("#", ...) do
		WORDS[n] = tostring((select(n, ...)))
	end
	return table.concat(WORDS, " ")
end

local function play(DEBUG)
	local game = SgoGame.new(DEBUG)
	local world = game.world
	game.FLED_DEAD, game.CHOICES, game.ORDERED = {}, {}, {}
	for name in pairs(CHOICES) do
		game.CHOICES[name] = {}
	end
	SgoGame.add(game, SgoGame.TEAM, "armcom", 384, 1152, 1)
	for _, UNIT in ipairs(THEIRS) do
		SgoGame.add(game, ENEMY, UNIT[1], UNIT[2] * CELL - CELL / 2, UNIT[3] * CELL - CELL / 2, 1)
	end
	game.known = 0
	local ordered = 0
	for _ = 1, FRAMES do
		if world.frame % PERIOD == PERIOD - 10 then
			wave(game)
		end
		killFleeing(game)
		SgoGame.frame(game)
		game.known = math.max(game.known, #world.ai.enemyam.LIST)
		for n = ordered + 1, #world.orders do
			local unit = world.units[world.orders[n].unit]
			local kind = unit and unit.UNIT.name or "none"
			game.ORDERED[kind] = (game.ORDERED[kind] or 0) + 1
		end
		ordered = #world.orders
		for name, read in pairs(CHOICES) do
			game.CHOICES[name][world.frame] = text(read(world.ai, game))
		end
	end
	return game
end

local function orderText(ORDER)
	local WORDS = { "frame", ORDER.frame, "unit", ORDER.unit, "timeout", tostring(ORDER.timeout) }
	for n, command in ipairs(ORDER.commands) do
		WORDS[#WORDS + 1] = "cmd " .. command
		for _, value in ipairs(ORDER.params and ORDER.params[n] or {}) do
			WORDS[#WORDS + 1] = tostring(value)
		end
	end
	return table.concat(WORDS, " ")
end

local function sameOrders(EXPECTED, GIVEN)
	for n = 1, math.max(#EXPECTED, #GIVEN) do
		local expected, given = EXPECTED[n] and orderText(EXPECTED[n]), GIVEN[n] and orderText(GIVEN[n])
		assert.are.equal(expected, given, "order " .. n)
	end
end

local function sameChoices(name, expected, given)
	for frame = 1, FRAMES do
		local kept = name .. " at frame " .. frame
		assert.are.equal(kept .. ": " .. expected.CHOICES[name][frame], kept .. ": " .. given.CHOICES[name][frame])
	end
end

describe("SGO plays the same game with the debug on and off", function()
	local off, again, on ---@type table, table, table

	setup(function()
		off, again, on = play(nil), play(nil), play(EVERYTHING)
	end)

	it("a game played again, with the debug off, is the same", function()
		sameOrders(off.world.orders, again.world.orders)
		for name in pairs(CHOICES) do
			sameChoices(name, off, again)
		end
	end)

	it("the game has what the debug could touch", function()
		local LEAST = { armcom = 10, armlab = 10, armck = 10, armack = 10, armnanotc = 10, armflea = 50, armpw = 100 }
		for name, least in pairs(LEAST) do
			assert.is_true((off.ORDERED[name] or 0) >= least, name .. ": " .. tostring(off.ORDERED[name]))
		end
		assert.is_true(#off.world.orders > 1000)
		assert.is_true(off.deaths > 30)
		assert.are.equal(FLEEING_DEAD, #off.FLED_DEAD)
		assert.is_true(off.known > 3, off.known .. " mobile enemies known at once")
		local pushes = 0
		for frame = 2, FRAMES do
			local began = off.CHOICES.target[frame]:find("^advance")
				and not off.CHOICES.target[frame - 1]:find("^advance")
			pushes = pushes + (began and 1 or 0)
		end
		assert.is_true(pushes > 1)
		local KINDS, kinds = {}, 0 ---@type table<string, boolean>, integer
		for _, line in ipairs(on.world.echoes) do
			local kind = line:match("^%[SGO bb%] %d+ %-?%d+ (%S+)")
			if kind and not KINDS[kind] then
				KINDS[kind], kinds = true, kinds + 1
			end
		end
		assert.is_true(kinds > 60, kinds .. " kinds of lines of the black box")
		assert.is_true(#on.world.drawings > 1000)
	end)

	it("nothing is written nor drawn with the debug off", function()
		assert.are.same({}, off.world.echoes)
		assert.are.same({}, off.world.drawings)
	end)

	it("the same orders, at the same frame", function()
		sameOrders(off.world.orders, on.world.orders)
	end)

	local NAMES = {}
	for name in pairs(CHOICES) do
		NAMES[#NAMES + 1] = name
	end
	table.sort(NAMES)
	for _, name in ipairs(NAMES) do
		it("the same choices: " .. name, function()
			sameChoices(name, off, on)
		end)
	end
end)
