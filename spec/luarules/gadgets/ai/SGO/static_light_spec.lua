---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 154 (pandaro): the vote of the light tower of who expands and of the commander with the army, and of the popup of
-- who expands of level 2 (static_light.lua), and what it would take for a static, in the black box alone (static_shadow.lua)
describe("SGO StaticTM, the vote of order 154", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local statictm, builderstm, builder ---@type table, table, table
	local BREACH, CHOKES ---@type table, table what is open
	local ADVANCE, FOES ---@type table<integer, number>, table<integer, number> by cell: half way and none if not given
	local placed ---@type integer[] the cells asked for a place

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function centre(i)
		return world.grid.CELLS[i].POS
	end

	local function breachAt(...) -- the breach open on these cells
		BREACH.count = 0
		for n, i in ipairs({ ... }) do
			BREACH.X[n], BREACH.Z[n], BREACH.count = centre(i).x, centre(i).z, n
		end
	end

	local function chokeAt(i, width, lane) -- one choke open, of so many of the lane
		CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1] = centre(i).x, centre(i).z, width
		CHOKES.count, CHOKES.inLane = 1, lane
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
		builder.ready, builder.post = true, "expansion"
		BREACH, CHOKES = { X = {}, Z = {}, count = 0 }, { X = {}, Z = {}, W = {}, count = 0, inLane = 0 }
		ADVANCE, FOES, placed = {}, {}, {}
		local staticam, controlam, tactictm = world.ai.staticam, world.ai.controlam, world.ai.tactictm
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
		tactictm.LineCells = function()
			return { cell(2, 2), cell(3, 2), cell(3, 3) }, 3
		end
		builderstm.mayDefend = function()
			return true
		end
		world.ai.commandertm.MayWork = builderstm.mayDefend
		world.ai.placementtm.PlaceInCell = function(_, _, _, _, _, i)
			placed[#placed + 1] = i
			return 5, centre(i).x, centre(i).z
		end
		builderstm.BuilderRole = function(_, unit)
			return unit.post == "expansion" and "expansion" or "static"
		end
	end)

	local function pairOf(i) -- the pair voted in the cell
		for n = 1, statictm.voteCount do
			if statictm.VOTES[n].i == i then
				return statictm.VOTES[n]
			end
		end
	end

	local function asked() -- what the three who ask answer: the cell, or why none of the pair
		placed = {}
		local line = statictm:LineTower(builder, false) and placed[1]
		placed = {}
		local key, _, _, _, why = statictm:PairTower(builder, centre(cell(3, 3)).x, centre(cell(3, 3)).z)
		local extractor = key and placed[1] or why
		placed = {}
		local area = statictm:AreaTower(builder, centre(cell(3, 3)).x, centre(cell(3, 3)).z, 2000) and placed[1]
		return { line or false, extractor, area or false }
	end

	describe("of the light tower", function()
		it("with no breach nor open choke none is made, whatever else is there to cover", function()
			CHOKES.inLane = 3
			world.treads[cell(3, 3)] = 500
			statictm.covers = function()
				return true
			end
			assert.same({ false, "none", false }, asked())
			assert.same({}, placed)
			assert.equal(0, statictm.voteCount)
		end)

		it("is how much it is needed times the place times how safe it is", function()
			breachAt(cell(3, 3))
			chokeAt(cell(3, 3), 600, 4)
			ADVANCE[cell(3, 3)], FOES[cell(3, 3)] = 0.3, 25
			ADVANCE[cell(2, 3)] = 0.8
			SgoTeam.place(world, 901, "armllt", 1, centre(cell(2, 3)).x - 200, centre(cell(2, 3)).z)
			assert.is_true(statictm:LightVote(builder, ids.armllt, "line") > 0)
			local range = 430
			local near = pairOf(cell(3, 3)) -- where the builder is
			assert.same({ 1, 1, 0.6, 1, 0.75 }, { near.breach, near.need, near.ahead, near.near, near.safe })
			assert.near((0.6 + 1 + near.apart) / 3 * 0.75, near.vote, 1e-9)
			local other = pairOf(cell(2, 3))
			assert.near(200 / range, other.apart, 1e-9)
			assert.near(1 - 256 / statictm.nearFar, other.near, 1e-9)
			assert.near((1.6 + other.near + 200 / range) / 3, other.vote, 1e-9) -- it covers the breach too
			BREACH.count = 0
			statictm:LightVote(builder, ids.armllt, "line")
			near = pairOf(cell(3, 3)) -- the choke alone: all of its width, one open of four
			assert.near(near.choke / 4, near.need, 1e-9)
			assert.equal(1, near.choke)
		end)

		it("as good in all the rest the cell farthest ahead wins", function()
			breachAt(cell(3, 3))
			world.units[20].x, world.units[20].z = centre(cell(2, 2)).x, centre(cell(2, 2)).z
			ADVANCE[cell(3, 2)], ADVANCE[cell(2, 3)] = 0.55, 0.5 -- both a cell from the builder
			statictm:LightVote(builder, ids.armllt, "line")
			local ahead, behind = pairOf(cell(3, 2)), pairOf(cell(2, 3))
			assert.same({ ahead.need, ahead.near, ahead.apart }, { behind.need, behind.near, behind.apart })
			assert.near(0.1 / 3, ahead.vote - behind.vote, 1e-9)
			for i in ipairs(world.grid.CELLS) do
				ADVANCE[i] = 0.1
			end
			for _, best in ipairs({ cell(3, 2), cell(2, 3) }) do
				ADVANCE[best] = 1
				assert.same({ best, best, best }, asked())
				ADVANCE[best] = 0.1
			end
		end)

		it("is 0 with as much metal of the enemy as ours or more, and then none is made", function()
			breachAt(cell(3, 3))
			for _, metal in ipairs({ 100, 900 }) do
				for i in ipairs(world.grid.CELLS) do
					FOES[i] = metal
				end
				assert.same({ false, "low", false }, asked())
				assert.equal(0, statictm.VOTES[1].vote)
				assert.equal(statictm.voteCount, statictm.voteStrong)
			end
			FOES[cell(2, 3)] = 20
			assert.same({ cell(2, 3), cell(2, 3), cell(2, 3) }, asked())
		end)

		it("under the least none is made, at it one is; the builder takes no job of it and holds no place", function()
			breachAt(cell(3, 3))
			assert.equal(0.2, statictm.LIGHT_LEAST)
			statictm:LightVote(builder, ids.armllt, "line")
			local best = statictm.VOTES[1].vote
			statictm.LIGHT_LEAST = best
			assert.same({ cell(3, 3), cell(3, 3), cell(3, 3) }, asked())
			statictm.LIGHT_LEAST = best + 1e-6
			assert.same({ false, "low", false }, asked())
			assert.same({}, placed)
			assert.is_false(builderstm:frontTower(builder, false))
			assert.is_nil(builder.job)
		end)

		it("goes on to the next cell only while it is not under the least", function()
			breachAt(cell(3, 3))
			world.ai.placementtm.PlaceInCell = function(_, _, _, _, _, i)
				placed[#placed + 1] = i
			end
			assert.is_nil(statictm:LineTower(builder, false))
			assert.is_true(#placed > 1)
			statictm.LIGHT_LEAST, placed = statictm.VOTES[1].vote, {}
			assert.is_nil(statictm:LineTower(builder, false))
			assert.same({ cell(3, 3) }, placed)
		end)

		it("counts nothing that it does not need", function()
			breachAt(cell(3, 3))
			for _, name in ipairs({
				"Vote",
				"fortMetal",
				"nanoItem",
				"enemyAway",
				"treadCells",
				"treadItem",
				"redExtractors",
				"mexItem",
				"shadowVote",
			}) do
				statictm[name] = function()
					error(name)
				end
			end
			world.env.DebugGM.BLACKBOX = true
			assert.same({ cell(3, 3), cell(3, 3), cell(3, 3) }, asked())
		end)

		it("is of the popup of who expands of level 2 too", function()
			breachAt(cell(3, 3))
			SgoTeam.place(world, 40, "armack", cell(3, 3))
			local advanced = SgoTeam.behaviour(world, 40)
			advanced.ready, advanced.post = true, "mex"
			local _, defID = statictm:LineTower(advanced, false)
			assert.same({ ids.armpb, true }, { defID, statictm.voteLight })
		end)

		it("off, the three ask Vote as before; the tower of a place won always does", function()
			breachAt(cell(3, 3))
			local votes = 0
			local Vote = statictm.Vote
			statictm.Vote = function(...)
				votes = votes + 1
				return Vote(...)
			end
			statictm.LightVote = function()
				error("the new vote")
			end
			assert.is_truthy(statictm:PushTower(builder, centre(cell(3, 3)).x, centre(cell(3, 3)).z))
			assert.equal(1, votes)
			statictm.LIGHT_VOTE = false
			assert.same({ cell(3, 3), cell(3, 3), cell(3, 3) }, asked())
			assert.equal(4, votes)
			assert.is_false(statictm.voteLight)
		end)

		it("in the black box a line when one is made and when the best vote is under the least", function()
			world.env.DebugGM.BLACKBOX = true
			asked()
			local LINES = lines("lightvote")
			assert.equal(3, #LINES)
			for n, ask in ipairs({ "line", "pair", "area" }) do
				local text = "lightvote event=low ask=%s unit=20 post=expansion def=armllt cell=0 vote=0.000 need=0.00"
				assert.equal(1, LINES[n]:find(string.format(text, ask), 1, true), LINES[n])
			end
			breachAt(cell(3, 3))
			chokeAt(cell(3, 3), 600, 4)
			for i in ipairs(world.grid.CELLS) do
				FOES[i] = 25
			end
			statictm:LineTower(builder, true)
			assert.same({
				string.format(
					"lightvote event=made ask=hole unit=20 post=expansion def=armllt cell=%d vote=0.750 need=1.00 place=1.00"
						.. " safe=0.75 breach=1 choke=1.00 choke_need=0.25 ahead=1.00 near=1.00 apart=1.00 open=1 lane=4"
						.. " breach_cells=1 near_far=%d voted=%d",
					cell(3, 3),
					statictm.nearFar,
					statictm.voteCount
				),
			}, lines("lightvote"))
			statictm:LineTower(builder, false)
			local TOWERS = lines("towervote")
			assert.equal(1, #TOWERS)
			local text = "towervote def=armllt class=light cell=%d breach=1 choke=1.00 near=1.00 balance=0.25 apart=1.00"
				.. " post=expansion vote=0.75 urgent=false second=armllt:"
			assert.equal(1, TOWERS[1]:find(string.format(text, cell(3, 3)), 1, true), TOWERS[1])
			statictm.LIGHT_LEAST = 1
			statictm:LineTower(builder, false)
			local LOW = lines("lightvote")
			assert.same({ 1, "low", cell(3, 3) }, { #LOW, field(LOW[1], "event"), field(LOW[1], "cell") })
			assert.near(0.75, field(LOW[1], "vote"), 1e-9)
			assert.same({}, lines("towervote"))
		end)
	end)

	describe("of a static, in the black box alone", function()
		before_each(function()
			builder.post = "static"
			breachAt(cell(3, 3))
			world.ai.economytm.Now = function()
				return 8.8 -- half of what an armhlt asks: 440 / 25
			end
		end)

		local function told() -- the tower of LineTower and its line staticvote
			placed = {}
			local _, defID = statictm:LineTower(builder, false)
			return { defID, unpack(placed) }, lines("staticvote")
		end

		it("the tower is the one of Vote with the black box on and off, and one line a tower", function()
			local OFF, NONE = told()
			assert.same({ ids.armbeamer, cell(3, 3) }, OFF)
			assert.equal(0, #NONE)
			world.env.DebugGM.BLACKBOX = true
			local ON, LINES = told()
			assert.same(OFF, ON) -- and no other place asked
			assert.equal(1, #LINES)
			BREACH.count = 0
			assert.same({ {}, {} }, { told() }) -- no tower, no line
		end)

		it("says the two towers, their new votes, the items, the needs and the parts of the one of now", function()
			world.env.DebugGM.BLACKBOX = true
			chokeAt(cell(3, 3), 600, 4)
			world.treads[cell(2, 2)], world.treads[cell(3, 3)] = 100, 300
			local Covered = world.ai.alliesam.Covered
			world.ai.alliesam.Covered = function(self, team, layer, x, z, allied)
				return x == centre(cell(2, 2)).x and z == centre(cell(2, 2)).z
					or Covered(self, team, layer, x, z, allied)
			end
			for i in ipairs(world.grid.CELLS) do
				ADVANCE[i] = 0.2
			end
			ADVANCE[cell(3, 3)], FOES[cell(3, 3)] = 0.3, 20
			ADVANCE[cell(2, 3)] = 0.9
			local _, LINES = told()
			local line = LINES[1]
			local now = (0.6 + 1) / 2 * 0.8
			assert.same({ "static", "armbeamer", "medium", cell(3, 3) }, {
				field(line, "post"),
				field(line, "now"),
				field(line, "class"),
				field(line, "cell"),
			})
			assert.near(now, field(line, "vote"), 1e-3)
			assert.same({ "armbeamer", "medium", cell(2, 3) }, {
				field(line, "new"),
				field(line, "new_class"),
				field(line, "new_cell"),
			})
			assert.near((1.8 + 1) / 2, field(line, "new_vote"), 1e-3)
			assert.same({ 1, 0.25, 0.75, 0, 0.3, 0.8, 1, 1 }, {
				field(line, "need_breach"),
				field(line, "need_choke"),
				field(line, "need_tread"),
				field(line, "need_mex"),
				field(line, "p"),
				field(line, "safe"),
				field(line, "economy"),
				field(line, "new_economy"),
			})
			for _, key in ipairs({
				"line",
				"breach",
				"choke",
				"middle",
				"fort",
				"near",
				"nano",
				"tread",
				"mex",
				"apart",
				"away",
			}) do
				assert.is_number(field(line, key), key)
			end
		end)

		it(
			"the needs: with neither a breach nor a choke, the part of the ways and of the extractors not covered",
			function()
				statictm.BREACH, statictm.CHOKES = BREACH, CHOKES
				BREACH.count = 0
				world.treads[cell(3, 3)] = 300
				world.env.DebugGM.BLACKBOX = true
				local _, LINES = told()
				local line = LINES[1]
				assert.same({ 0, 0, 1, 1 }, {
					field(line, "breach"),
					field(line, "need_choke"),
					field(line, "need_tread"),
					field(line, "tread"),
				})
				assert.near((1 + 1) / 2, field(line, "vote"), 1e-3) -- all of the traffic is open and it covers it
			end
		)

		it("a heavy one is worth the part of the income it asks, and the mean of four", function()
			world.env.DebugGM.BLACKBOX = true
			statictm:Vote(builder)
			local NOW = statictm.VOTES[1]
			local count = statictm:shadowPairs(builder, NOW)
			local seen = false
			for n = 1, count do
				local V = statictm.SHADOW[n]
				if V.defID == ids.armhlt and V.i == cell(3, 3) then
					seen = true
					assert.near(0.5, V.economy, 1e-9)
					assert.near((1 + 1 + 0 + 0) / 4 * 0.5, V.score, 1e-9) -- no tower of ours, no nano
				end
				assert.are_not.equal(ids.armllt, V.defID)
			end
			assert.is_true(seen) -- though Vote leaves it: the income does not hold it
			statictm.HEAVY = { id = 700, defID = ids.armhlt }
			for n = 1, (statictm:shadowPairs(builder, NOW)) do
				assert.are_not.equal(ids.armhlt, statictm.SHADOW[n].defID)
			end
		end)

		it("the new one is the best in a cell that it may make and safe; its place is not promised", function()
			world.env.DebugGM.BLACKBOX = true
			for i in ipairs(world.grid.CELLS) do
				ADVANCE[i] = 0.2
			end
			ADVANCE[cell(2, 3)], ADVANCE[cell(3, 2)], ADVANCE[cell(3, 3)] = 1, 0.9, 0.4
			world.ai.controlam.SafeTo = function(_, _, _, x, z)
				return world.grid:RawPosToIndex(x, z) ~= cell(2, 3)
			end
			local GOT, LINES = told()
			assert.same({ 2, cell(3, 2) }, { #GOT, field(LINES[1], "new_cell") })
		end)
	end)
end)
