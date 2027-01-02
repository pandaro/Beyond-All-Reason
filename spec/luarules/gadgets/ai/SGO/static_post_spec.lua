---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- orders 154 and 155 (pandaro): the vote of the towers of a static (static_post.lua): medium, popup and heavy
describe("SGO StaticTM, the vote of a static", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local statictm, builderstm, builder ---@type table, table, table
	local BREACH, CHOKES ---@type table, table what is open
	local ADVANCE, FOES ---@type table<integer, number>, table<integer, number> by cell: half way and none if not given
	local placed ---@type integer[] the cells asked for a place
	local income ---@type number

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function centre(i)
		return world.grid.CELLS[i].POS
	end

	local function breachAt(i)
		BREACH.X[1], BREACH.Z[1], BREACH.count = centre(i).x, centre(i).z, 1
	end

	local function chokeAt(i, width, lane) -- one choke open, of so many of the lane
		CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1] = centre(i).x, centre(i).z, width
		CHOKES.count, CHOKES.inLane = 1, lane
	end

	local function everywhere(LIST, value)
		for i in ipairs(world.grid.CELLS) do
			LIST[i] = value
		end
	end

	local function lines(kind) -- the lines of the kind since the last call
		local FOUND = {}
		for _, line in ipairs(world.echoes or {}) do
			FOUND[#FOUND + 1] = line:match("^%[SGO bb%] %d+ 1 (" .. kind .. " .*)$")
		end
		world.echoes = {}
		return FOUND
	end

	local function field(line, key) -- of a line, a number if it is one
		local value = line:match(" " .. key .. "=(%S+)")
		return tonumber(value) or value
	end

	before_each(function()
		world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
		ids = world.ids
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		statictm, builderstm = world.ai.statictm, world.ai.builderstm
		SgoTeam.place(world, 20, "armck", cell(3, 3))
		builder = SgoTeam.behaviour(world, 20)
		builder.ready, builder.post = true, "static"
		BREACH, CHOKES = { X = {}, Z = {}, count = 0 }, { X = {}, Z = {}, W = {}, count = 0, inLane = 0 }
		ADVANCE, FOES, placed, income = {}, {}, {}, 8.8 -- half of what an armhlt asks: 440 / 25
		local staticam, controlam = world.ai.staticam, world.ai.controlam
		staticam.OpenBreach = function()
			return BREACH
		end
		staticam.OpenChokes = function()
			return CHOKES
		end
		controlam.Advance = function(_, i)
			return ADVANCE[i] or 0.5
		end
		controlam.MetalAt = function(_, x, z)
			return FOES[world.grid:RawPosToIndex(x, z)] or 0, 100
		end
		controlam.SafeTo = function()
			return true
		end
		world.ai.tactictm.LineCells = function()
			return { cell(2, 2), cell(3, 2), cell(3, 3) }, 3
		end
		builderstm.mayDefend = function()
			return true
		end
		world.ai.placementtm.PlaceInCell = function(_, _, _, _, _, i)
			placed[#placed + 1] = i
			return 5, centre(i).x, centre(i).z
		end
		world.ai.economytm.Now = function()
			return income
		end
	end)

	local function tower(urgent) -- what a static gets: the tower and its cell
		placed = {}
		local key, defID = statictm:LineTower(builder, urgent or false)
		return key and { defID, placed[#placed] } or {}
	end

	local function pairOf(defID, i)
		for n = 1, statictm.voteCount do
			local V = statictm.VOTES[n]
			if V.defID == defID and V.i == i then
				return V
			end
		end
	end

	it("is how much it is needed times the place times how safe it is, of every tower but the light", function()
		chokeAt(cell(3, 3), 600, 4)
		world.treads[cell(2, 2)], world.treads[cell(3, 3)] = 100, 300
		local Covered = world.ai.alliesam.Covered
		world.ai.alliesam.Covered = function(self, team, layer, x, z, allied)
			local here = x == centre(cell(2, 2)).x and z == centre(cell(2, 2)).z
			return here or Covered(self, team, layer, x, z, allied)
		end
		ADVANCE[cell(3, 3)], FOES[cell(3, 3)] = 0.3, 20
		assert.is_true(statictm:StaticVote(builder) > 0)
		local V = pairOf(ids.armbeamer, cell(3, 3))
		assert.near(1 - (1 - 0.25 * V.choke) * (1 - 0.75), V.need, 1e-9) -- one choke of four, 300 of 400 of the traffic
		assert.near(V.need * (0.6 + 1) / 2 * 0.8, V.vote, 1e-9)
		for n = 1, statictm.voteCount do
			assert.are_not.equal(ids.armllt, statictm.VOTES[n].defID)
			assert.is_true(statictm.VOTES[n].vote > 0)
		end
	end)

	it("of a heavy one the mean of four times the part of the income it asks; none with another under way", function()
		breachAt(cell(3, 3))
		statictm:StaticVote(builder)
		local V = pairOf(ids.armhlt, cell(3, 3))
		assert.same({ 0.5, 0, 0 }, { V.economy, V.fort, V.nano }) -- voted, though the income does not hold it
		assert.near((1 + 1 + 0 + 0) / 4 * 0.5, V.vote, 1e-9)
		SgoTeam.place(world, 901, "armllt", 1, centre(cell(3, 2)).x, centre(cell(3, 2)).z)
		statictm:StaticVote(builder)
		V = pairOf(ids.armhlt, cell(3, 3))
		assert.is_true(V.fort > 0)
		assert.near((1 + 1 + V.fort) / 4 * 0.5, V.vote, 1e-9)
		statictm.HEAVY = { id = 700, defID = ids.armhlt }
		for n = 1, statictm:StaticVote(builder) do
			assert.are_not.equal(ids.armhlt, statictm.VOTES[n].defID)
		end
		assert.is_true(statictm.voteCount > 0)
	end)

	it("the static has the best pair, in a cell that it may make and safe", function()
		breachAt(cell(3, 3))
		everywhere(ADVANCE, 0.2)
		ADVANCE[cell(2, 3)], ADVANCE[cell(3, 2)], ADVANCE[cell(3, 3)] = 1, 0.9, 0.4
		assert.same({ ids.armbeamer, cell(2, 3) }, tower())
		world.ai.controlam.SafeTo = function(_, _, _, x, z)
			return world.grid:RawPosToIndex(x, z) ~= cell(2, 3)
		end
		assert.same({ ids.armbeamer, cell(3, 2) }, tower())
		assert.same({ cell(3, 2) }, placed) -- no place is asked for the other
		assert.same({ ids.armbeamer, cell(3, 2) }, tower(true)) -- it covers the breach: urgent too
	end)

	it("with no need none is made, and the static takes another job", function()
		assert.same({}, tower())
		assert.equal(0, statictm.voteCount)
		builderstm.AntiairJob, builderstm.frontNano, builderstm.staticRadar = nil, nil, nil
		local helped = false
		builderstm.tryHelp = function(_, unit)
			helped = true
			unit.job = "assist"
			return true
		end
		local function none()
			return false
		end
		builderstm.AntiairJob, builderstm.frontNano, builderstm.staticRadar = none, none, none
		world.ai.managementtm.RoleEnergy, world.ai.managementtm.OPENING.over = none, true
		world.ai.labstm.T1Again = function() end
		builderstm:assign(builder)
		assert.same({ true, "assist" }, { helped, builder.job })
	end)

	it("with as much metal of the enemy as ours or more none is made there", function()
		breachAt(cell(3, 3))
		everywhere(FOES, 100)
		assert.same({}, tower())
		FOES[cell(2, 3)] = 60 -- the balance that kept the big ones off does not
		assert.same({ ids.armbeamer, cell(2, 3) }, tower())
	end)

	it("counts nothing that it does not need: with a heavy one under way neither the towers nor the nanos", function()
		breachAt(cell(3, 3))
		statictm.HEAVY = { id = 700, defID = ids.armhlt }
		for _, name in ipairs({ "Vote", "LightVote", "fortMetal", "nanoItem", "enemyAway", "held" }) do
			statictm[name] = function()
				error(name)
			end
		end
		world.env.DebugGM.BLACKBOX = true
		assert.same({ ids.armbeamer, cell(3, 3) }, tower())
	end)

	it("off, the tower is the one of Vote, as before", function()
		breachAt(cell(3, 3))
		statictm.STATIC_VOTE = false
		statictm.StaticVote = function()
			error("the new vote")
		end
		assert.same({ ids.armbeamer, cell(3, 3) }, tower())
		assert.is_false(statictm.voteStatic)
	end)

	it("in the black box the tower chosen with all its items, and the best heavy one beside it", function()
		breachAt(cell(3, 3))
		chokeAt(cell(3, 3), 600, 4)
		local OFF = tower()
		world.env.DebugGM.BLACKBOX = true
		assert.same(OFF, tower())
		local LINE = lines("staticvote")
		assert.equal(1, #LINE)
		local text =
			"def=armbeamer class=medium cell=%d vote=1.000 need=1.00 place=1.00 safe=1.00 economy=1.00 breach=1"
		assert.truthy(LINE[1]:find(string.format(text, cell(3, 3)), 1, true), LINE[1])
		assert.same({ "static", "no", 1, 0.25, 0, 0 }, {
			field(LINE[1], "post"),
			field(LINE[1], "urgent"),
			field(LINE[1], "n"),
			field(LINE[1], "need_choke"),
			field(LINE[1], "need_tread"),
			field(LINE[1], "need_mex"),
		})
		assert.same({ "armhlt", "heavy", cell(3, 3), 0.25, 0.5, 0.5 }, {
			field(LINE[1], "heavy_def"),
			field(LINE[1], "heavy_class"),
			field(LINE[1], "heavy_cell"),
			field(LINE[1], "heavy_vote"),
			field(LINE[1], "heavy_place"),
			field(LINE[1], "heavy_economy"),
		})
		tower()
		assert.equal(1, #lines("towervote"))
		statictm.HEAVY = { id = 700, defID = ids.armhlt }
		tower()
		assert.truthy(lines("staticvote")[1]:find(" heavy_def=-", 1, true))
		assert.equal(3, statictm.TOWER_TRY.staticCalls)
	end)
end)
