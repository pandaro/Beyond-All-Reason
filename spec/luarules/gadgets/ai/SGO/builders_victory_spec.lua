---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- the builder of the victory (orders 104, 5, and 111, 2, pandaro: builders_victory.lua): the place won 1000, 700, with the spot 3
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO builders_victory", function()
	local world, buildingstm, builderstm, tactictm ---@type table, table, table, table
	local ids, WON ---@type table<string, integer>, table
	local held ---@type boolean a tower finished covers the place
	local SPOTS = { { x = 300, y = 10, z = 300 }, { x = 1000, y = 10, z = 700 } }

	local function builderAt(id, name, x, z, post)
		SgoTeam.place(world, id, name, 1, x, z)
		local builder = SgoTeam.behaviour(world, id)
		builder.ready, builder.post = true, post
		return builder
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		world.energy = 500
		ids = world.ids
		buildingstm, builderstm = SgoTeam.load(world)
		tactictm = world.ai.tactictm
		world.ai.labstm.T1Again = function()
			return nil
		end
		held = false
		world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
		world.ai.alliesam.TeamCovers = function(_, _, _, x, _, finished)
			return held and finished and x == 1000
		end
		builderstm.mexTower = function(_, builder, x, z)
			builder:Build("defence", 2, ids.armllt, x, z - 100)
			return true
		end
		world.ai.controlam.SafeTo = function()
			return true
		end
		WON = { i = 1, x = 1000, z = 700, SPOTS = { 2 }, GEOS = {}, waits = true, held = true, frame = 0 }
	end)

	it("the closest of level 1 but the eco, not fled; the commander only with none", function()
		local function who()
			local builder, any = builderstm:VictoryBuilder(1000, 700)
			return { builder and builder.id, any }
		end
		assert.same({ nil, false }, who())
		builderAt(30, "armck", 990, 700, "eco")
		assert.same({ nil, false }, who())
		builderAt(10, "armcom", 900, 700)
		assert.same({ 10, true }, who())
		builderAt(41, "armack", 1000, 700, "mex")
		assert.same({ 10, true }, who())
		builderAt(21, "armck", 500, 700, "static")
		builderAt(20, "armck", 700, 700, "expansion")
		assert.same({ 20, true }, who())
		world.ai.alliesam:SetFled(SgoTeam.TEAM, 20, ids.armck, 700, 700, 1)
		assert.same({ 21, true }, who())
		world.ai.alliesam:SetFled(SgoTeam.TEAM, 21, ids.armck, 500, 700, 1)
		assert.same({ nil, true }, who()) -- they come back: not the commander
	end)

	it("not the commander that helps the T2; one sent that begins to help it is let go (order 111)", function()
		local commander = builderAt(10, "armcom", 900, 700)
		local CARD = world.ai.commandertm.CARDS[10]
		for _, step in ipairs({ 3, 5 }) do -- the T2 of the extractors, the advanced lab
			CARD.step = step
			assert.same({ nil, false, 0 }, { builderstm:VictoryBuilder(1000, 700) })
		end
		CARD.step = 1
		tactictm.WON = WON
		builderstm:victoryTurn(100)
		assert.same({ commander, "victory" }, { builderstm.wonBuilder, commander.need })
		CARD.step = 5
		assert.is_false(builderstm:victoryJob(commander))
		builderstm:victoryTurn(200)
		assert.is_nil(builderstm.wonBuilder)
	end)

	it("taken from its job: the tower, then the extractor, then its own jobs again", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		builder:Build("mex", -1, ids.armmex, 300, 300)
		tactictm.WON = WON
		builderstm:victoryTurn(100)
		assert.same({ "defence", "victory" }, { builder.job, builder.need })
		held = true
		WON.waits, WON.held = false, false -- finished: the push is over
		builderstm:Ready(builder)
		assert.same({ "mex", "victory", 1000 }, { builder.job, builder.need, builder.x })
		buildingstm.SPOT_STATE[2] = 900
		world.ai.alliesam.RadarDistance = function() -- a radar reaches it
			return 0
		end
		builderstm:Ready(builder)
		assert.is_nil(builderstm.wonBuilder)
		assert.not_equal("victory", builder.need)
		builderstm:victoryTurn(200) -- nobody else is sent
		assert.is_nil(builderstm.wonBuilder)
	end)

	-- order 135, 132 item 1 (pandaro): who is called for the light tower makes the light tower
	it("a heavy tower under way that covers the place is not helped: it makes the light one; a light one is", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		local function underWay(unitID, name, x) -- ours, whose builder is dead
			SgoTeam.place(world, unitID, name, 1, x, 700).beingBuilt = true
			SgoTeam.created(world, unitID, 99)
		end
		tactictm.WON = WON
		underWay(901, "armanni", 900)
		builderstm:victoryTurn(100)
		assert.same({ "defence", "victory", ids.armllt }, { builder.job, builder.need, builder.defID })
		underWay(902, "armllt", 1100)
		builderstm:release(builder)
		builderstm:assign(builder)
		assert.same({ "assist", "victory", 902 }, { builder.job, builder.need, builder.buildingID })
	end)

	-- orders 131 item 3 and 132 item 1 together (order 135): a plasma has the place in range from far away
	it("a plasma under way that covers the place is not helped: it makes the light tower", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		SgoTeam.place(world, 901, "armguard", 1, 600, 700).beingBuilt = true
		SgoTeam.created(world, 901, 99)
		tactictm.WON = WON
		builderstm:victoryTurn(100)
		assert.same({ "defence", "victory", ids.armllt }, { builder.job, builder.need, builder.defID })
	end)

	it("an extractor that failed there is not asked again", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		held, tactictm.WON = true, WON
		world.ai.alliesam.RadarDistance = function()
			return 0
		end
		buildingstm:Failed(-2, 21)
		builderstm:victoryTurn(100)
		assert.is_nil(builderstm.wonBuilder)
		assert.not_equal("victory", builder.need)
	end)

	-- order 125: the engine holds the spot busy in the frame of the death, EcoAM says it is ours till its next round
	describe("its extractor dies under way", function()
		local builder ---@type table

		before_each(function()
			builder = builderAt(20, "armck", 700, 700, "static")
			held, tactictm.WON = true, WON
			world.ai.alliesam.RadarDistance = function() -- a radar reaches it
				return 0
			end
			builderstm:victoryTurn(100)
			assert.same({ "mex", "victory" }, { builder.job, builder.need })
			world.frame = 157
			SgoTeam.place(world, 900, "armmex", 1, 1000, 700).beingBuilt = true
			SgoTeam.created(world, 900, 20)
			world.spotStates[buildingstm.SPOTS[2]] = "ours"
			world.blocked = function(_, x)
				return x == 1000
			end
			SgoTeam.dead(world, 900)
			assert.same({ true, builder }, { builder.waiting, builderstm.wonBuilder })
			builderstm:assign(builder) -- asked again in the same frame
			assert.same({ true, builder }, { builder.waiting, builderstm.wonBuilder })
			world.frame = 214
		end)

		it("it makes it again at the next turn", function()
			world.blocked = function()
				return false
			end
			builderstm:Update()
			assert.same({ "mex", "victory", 1000 }, { builder.job, builder.need, builder.x })
		end)

		it("refused at the next turn too, it is done there", function()
			builderstm:Update()
			assert.same({ true }, { builderstm.wonDone, builderstm.wonBuilder })
			assert.not_equal("victory", builder.need)
		end)
	end)

	it("all done and the tower lost while the army waits: a builder again", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		held, WON.SPOTS, tactictm.WON = true, {}, WON
		world.ai.alliesam.RadarDistance = function()
			return 0
		end
		builderstm:victoryTurn(100)
		assert.is_nil(builderstm.wonBuilder)
		held = false
		builderstm:victoryTurn(200)
		assert.same({ builder, "defence" }, { builderstm.wonBuilder, builder.job })
	end)

	it("the radar last, only if none reaches the place", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		held, WON.SPOTS = true, {}
		local far, asked = 0, 0
		world.ai.alliesam.RadarDistance = function()
			return far
		end
		builderstm.tryOutpost = function(self, who, kind, x, z)
			asked = asked + 1
			who:Build(kind, 3, self.DEFS.radar, x, z)
			return true
		end
		far, tactictm.WON = math.huge, WON
		builderstm:victoryTurn(100)
		assert.same({ 1, "radar", "victory" }, { asked, builder.job, builder.need })
	end)

	it("with no place for the tower it waits there and asks again", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		WON.SPOTS, tactictm.WON = {}, WON
		builderstm.mexTower = function()
			return false
		end
		builderstm:victoryTurn(100)
		assert.same({ true, builder }, { builder.waiting, builderstm.wonBuilder })
	end)

	it("fled or dead: the closest after it, while the army waits", function()
		local first = builderAt(20, "armck", 700, 700, "expansion")
		local second = builderAt(21, "armck", 500, 700, "static")
		tactictm.WON = WON
		builderstm:victoryTurn(100)
		assert.equal(first, builderstm.wonBuilder)
		world.ai.alliesam:SetFled(SgoTeam.TEAM, 20, ids.armck, 700, 700, 1)
		WON.waits = false -- a fight
		builderstm:victoryTurn(200)
		assert.is_nil(builderstm.wonBuilder)
		WON.waits = true
		builderstm:victoryTurn(300)
		assert.equal(second, builderstm.wonBuilder)
	end)

	it("the place left: it leaves the job not begun there", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		tactictm.WON = WON
		builderstm:victoryTurn(100)
		assert.equal("victory", builder.need)
		tactictm.WON = nil
		builderstm:victoryTurn(200)
		assert.is_nil(builderstm.wonBuilder)
		assert.not_equal("victory", builder.need)
	end)

	-- order 140, 1 (pandaro)
	describe("the army gone on without the tower", function()
		local builder ---@type table

		local function lines(pattern)
			local found = {}
			for _, line in ipairs(world.echoes) do
				found[#found + 1] = line:find(pattern) and line or nil
			end
			return found
		end

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			builder = builderAt(20, "armck", 700, 700, "expansion")
			tactictm.WON = WON
			builderstm:victoryTurn(100)
			WON.waits, WON.onward = false, true
			builderstm:victoryTurn(200)
		end)

		it("its builder makes the tower, then the rest", function()
			assert.same({ builder, "defence", "victory" }, { builderstm.wonBuilder, builder.job, builder.need })
			held = true
			builderstm:Ready(builder)
			assert.same({ "mex", "victory", 1000 }, { builder.job, builder.need, builder.x })
			assert.equal(1, #lines("victory event=tower cell=1 unit=20 .* onward=yes$"))
		end)

		-- order 141, 1 (pandaro)
		it("the push over: its builder makes the tower all the same, then the rest", function()
			WON.held = false
			assert.is_true(builderstm:victoryJob(builder))
			assert.same({ builder, "defence", "victory" }, { builderstm.wonBuilder, builder.job, builder.need })
			held = true
			builderstm:Ready(builder)
			assert.same({ "mex", "victory", 1000 }, { builder.job, builder.need, builder.x })
			assert.equal(1, #lines("victory event=tower cell=1 unit=20 .* push=over onward=yes$"))
		end)

		it("the push over: on its way it does not leave the tower for the count there", function()
			WON.held = false
			world.ai.controlam.RatioAt = function()
				return 0.4, 100, 250
			end
			builderstm:dropLost(builder, 700, 700, 300)
			assert.same({ builder, "defence" }, { builderstm.wonBuilder, builder.job })
		end)

		it("the push over and no place for the tower: it does the rest and is done, it does not wait", function()
			WON.held, WON.SPOTS = false, {}
			builderstm.mexTower = function()
				return false
			end
			world.ai.alliesam.RadarDistance = function() -- a radar reaches it
				return 0
			end
			assert.is_false(builderstm:victoryJob(builder))
			assert.is_nil(builderstm.wonBuilder)
			builderAt(21, "armck", 500, 700, "static")
			builderstm:victoryTurn(300)
			assert.is_nil(builderstm.wonBuilder) -- nor another is called
		end)

		it("fled: no other is called", function()
			builderAt(21, "armck", 500, 700, "static")
			world.ai.alliesam:SetFled(SgoTeam.TEAM, 20, ids.armck, 700, 700, 1)
			builderstm:victoryTurn(300)
			builderstm:victoryTurn(400)
			assert.is_nil(builderstm.wonBuilder)
		end)

		it("another place won: it goes there, but with the tower begun it finishes it", function()
			local NEXT = { i = 2, x = 300, z = 300, SPOTS = {}, GEOS = {}, waits = true, held = true, frame = 300 }
			tactictm.WON = NEXT
			builderstm:victoryTurn(300)
			assert.same({ builder, "defence", 300 }, { builderstm.wonBuilder, builder.job, builder.x })
			builder.buildingID = 900
			tactictm.WON = WON
			builderstm:victoryTurn(400)
			assert.is_nil(builderstm.wonBuilder)
			assert.same({ "defence", 300 }, { builder.job, builder.x })
			assert.equal(1, #lines("victory event=lost cell=1 .* why=left "))
			assert.equal(1, #lines("victory event=lost cell=2 .* why=begun "))
		end)
	end)

	it("on its way it does not leave the job for the count there while the push is not over", function()
		local builder = builderAt(20, "armck", 700, 700, "static")
		tactictm.WON = WON
		builderstm:victoryTurn(100)
		world.ai.controlam.RatioAt = function()
			return 0.5
		end
		builderstm:dropLost(builder, 700, 700, 100)
		assert.equal("victory", builder.need)
		WON.held = false
		builderstm:dropLost(builder, 700, 700, 100)
		assert.not_equal("defence", builder.job)
	end)

	-- order 116, 2 (pandaro): who has begun a building is not called
	describe("a building begun", function()
		local LINES ---@type string[] the lines victory of the black box

		local function begins(builder) -- its extractor at the spot 1, under way
			builder:Build("mex", -1, ids.armmex, 300, 300)
			local unit = {
				ID = function()
					return 900 + builder.id
				end,
			}
			SgoTeam.place(world, 900 + builder.id, "armmex", 1, 300, 300)
			builderstm:UnitCreated(unit, ids.armmex, SgoTeam.TEAM, builder.id)
			assert.equal(900 + builder.id, builder.buildingID)
		end

		before_each(function()
			LINES = {}
			world.env.DebugGM.BLACKBOX = true
			world.env.DebugGM.BB = function(_, _, kind, text)
				LINES[#LINES + 1] = kind == "victory" and text or nil
			end
			tactictm.WON = WON
		end)

		it("the closest has one: the second goes", function()
			local first = builderAt(20, "armck", 700, 700, "expansion")
			local second = builderAt(21, "armck", 500, 700, "static")
			begins(first)
			builderstm:victoryTurn(100)
			assert.equal(second, builderstm.wonBuilder)
			assert.same({ "mex", 920 }, { first.job, first.buildingID })
		end)

		it("one on the road, nothing begun, is called; the line go counts the busy ones", function()
			local first = builderAt(20, "armck", 700, 700, "expansion")
			local second = builderAt(21, "armck", 500, 700, "static")
			begins(first)
			second:Build("mex", -1, ids.armmex, 300, 300)
			builderstm:victoryTurn(100)
			assert.same({ second, "victory" }, { builderstm.wonBuilder, second.need })
			assert.is_truthy(LINES[1]:find("event=go .* unit=21 .* busy=1$"))
		end)

		it("all busy: nobody goes and the push does not end, then the first that finishes", function()
			local first = builderAt(20, "armck", 700, 700, "expansion")
			local second = builderAt(21, "armck", 500, 700, "static")
			local LINE, ends = { PHASE = { hurt = 0, dealt = 0 } }, {}
			tactictm.PUSH = { i = 1, x = 1000, z = 700 }
			tactictm.readHome = function()
				return nil
			end
			tactictm.onwardLook = function()
				return false
			end
			tactictm.pushEnd = function(_, _, why)
				ends[#ends + 1] = why
			end
			begins(first)
			begins(second)
			for frame = 100, 300, 100 do
				tactictm:victoryTurn(LINE, frame)
				builderstm:victoryTurn(frame)
			end
			assert.same({ {}, { "event=busy cell=1 busy=2" } }, { ends, LINES })
			assert.is_nil(builderstm.wonBuilder)
			builderstm:Ready(second)
			tactictm:victoryTurn(LINE, 400)
			builderstm:victoryTurn(400)
			assert.same({ {}, second, 920 }, { ends, builderstm.wonBuilder, first.buildingID })
		end)

		it("the commander alone, busy: it may come later", function()
			local commander = builderAt(10, "armcom", 900, 700)
			begins(commander)
			assert.same({ nil, true, 1 }, { builderstm:VictoryBuilder(1000, 700) })
			commander:Assist(910, false) -- it only helps
			assert.same({ commander, true, 0 }, { builderstm:VictoryBuilder(1000, 700) })
		end)

		it("the place lost while it waits: nobody is called", function()
			local builder = builderAt(20, "armck", 700, 700, "expansion")
			begins(builder)
			builderstm:victoryTurn(100)
			tactictm.WON = nil
			builderstm:Ready(builder)
			builderstm:victoryTurn(200)
			assert.is_nil(builderstm.wonBuilder)
			assert.not_equal("victory", builder.need)
			assert.same({ "event=busy cell=1 busy=1" }, LINES)
		end)
	end)
end)
