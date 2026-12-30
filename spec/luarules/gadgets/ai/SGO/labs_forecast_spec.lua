---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- labs_forecast.lua (order 146, 7 and 8, pandaro): the lines of the labs before a choice, the black box alone
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local MINUTE = 1800

describe("SGO LabsTM, what a choice may give", function()
	local world, labstm, ids ---@type table, table, table<string, integer>

	local function lines(kind) -- the texts after the kind
		local OUT = {}
		for _, line in ipairs(world.echoes) do
			OUT[#OUT + 1] = line:match("^%[SGO bb%] %d+ %d+ " .. kind .. " (.*)$")
		end
		return OUT
	end

	before_each(function()
		world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
		ids = world.ids
		SgoTeam.load(world)
		labstm = SgoTeam.loadLabs(world)
		SgoTeam.place(world, 10, "armcom", world.grid:GridToIndex(2, 2))
		SgoTeam.behaviour(world, 10)
		world.env.DebugGM.BLACKBOX = true
		world.echoes = {}
	end)

	describe("the gap of the level 2", function()
		local ours, theirs, cover, asked ---@type number, number, number, integer

		local function builds() -- a builder of ours that can build the advanced lab
			SgoTeam.place(world, 20, "armck", world.grid:GridToIndex(3, 3))
			SgoTeam.behaviour(world, 20):OwnerBuilt()
		end

		before_each(function()
			ours, theirs, cover, asked = 1000, 1000, 1, 0
			world.ai.controlam.ArmyShare = function()
				asked = asked + 1
				local dark = ours * (1 - cover)
				return ours / (ours + theirs + dark), ours / (ours + theirs), cover, 0, ours, theirs, dark
			end
			world.ai.economytm.Now = function(_, resource, field)
				return resource == "metal" and (field == "income" and 20 or field == "level" and 200) or 0
			end
		end)

		it("a line a minute once it can be built, with the share when it is paid, making it and not", function()
			labstm:gapTurn(0)
			assert.same({}, lines("t2gap")) -- no builder makes it
			builds()
			ours, theirs = 1100, 1300
			labstm:gapTurn(MINUTE)
			labstm:gapTurn(MINUTE + 60)
			-- 2400 lack, 20 a second: in 2 minutes theirs is 1900, ours 1100 or 1300
			local HEAD = "lab=armalab cost=2600 stored=200 income=20.0 secs=120.0 "
			local now = "ours=1100 theirs=1300 dark=0 share=0.458 oursmin=100.0 theirsmin=300.0 minutes=1.0 "
			assert.same({ "event=wait " .. HEAD .. now .. "sharemake=0.367 sharenot=0.406" }, lines("t2gap"))
			cover = 0.5 -- they have half of ours more
			labstm:gapStart(ids.armalab)
			assert.equal(1, #lines("t2gap")) -- it has not started
			world.frame = 2 * MINUTE
			labstm:t2Created(ids.armalab)
			now = "ours=1100 theirs=1300 dark=550 share=0.373 oursmin=50.0 theirsmin=150.0 minutes=2.0 "
			local start = "event=start " .. HEAD .. now .. "sharemake=0.338 sharenot=0.353"
			assert.equal(start, lines("t2gap")[2])
			labstm:gapTurn(3 * MINUTE)
			labstm:t2Created(ids.armalab)
			assert.equal(2, #lines("t2gap"))
		end)

		it("the growth is the one of the last five minutes; without an older count nothing is foretold", function()
			builds()
			labstm:gapTurn(0)
			assert.truthy(lines("t2gap")[1]:find("minutes=0.0 sharemake=%-1.000 sharenot=%-1.000$"))
			for minute = 1, 7 do
				ours = minute < 3 and 0 or 100 * minute
				labstm:gapTurn(minute * MINUTE)
			end
			assert.truthy(lines("t2gap")[8]:find(" ours=700 .* oursmin=140.0 theirsmin=0.0 minutes=5.0 ")) -- from the minute 2
		end)

		it("with no income it is never paid: -1; with the metal there at once", function()
			builds()
			labstm:gapTurn(0)
			world.ai.economytm.Now = function()
				return 0
			end
			labstm:gapTurn(MINUTE)
			assert.truthy(lines("t2gap")[2]:find(" secs=%-1.0 .* sharemake=%-1.000 sharenot=%-1.000$"))
			world.ai.economytm.Now = function(_, _, field)
				return field == "level" and 5000 or 0
			end
			labstm:gapTurn(2 * MINUTE)
			assert.truthy(lines("t2gap")[3]:find(" secs=0.0 .* sharemake=0.500 sharenot=0.500$"))
		end)

		it("with the black box off nothing is counted", function()
			builds()
			world.env.DebugGM.BLACKBOX, asked = false, 0
			labstm:gapTurn(MINUTE)
			labstm:t2Created(ids.armalab)
			assert.same({ 0, 0 }, { asked, #lines("t2gap") })
			assert.is_nil(next(labstm.ARMIES))
		end)
	end)

	-- in the table of the roles: armpw raider, armham battle, armwar its dearer one, armrock ranged, armjeth aa
	describe("the yield of a unit chosen by the roles", function()
		local LAB_ID, TRADES, asked, foes ---@type integer, table<integer, table>, integer, integer

		local function choose()
			local defId = labstm:Choose({ id = LAB_ID, UNIT = world.DEFS[ids.armlab] }, "army")
			return defId and world.DEFS[defId].name
		end

		before_each(function()
			LAB_ID, TRADES, asked = 600, {}, 0
			foes = ids.armlab
			world.env.math.random = function()
				return 0
			end
			world.ai.enemyam.STARTS[SgoTeam.ENEMY_TEAM] = world.starts[SgoTeam.ENEMY_TEAM]
			SgoTeam.place(world, LAB_ID, "armlab", world.grid:GridToIndex(2, 2))
			world.env.UnitRoles.ON = true
			world.ai.economytm.NOW.metal.income = 20
			world.ai.damageam = {
				TradeOf = function(_, defId)
					asked = asked + 1
					return TRADES[defId]
				end,
			}
			-- of the enemy three parts of four are armpw, one the lab
			world.ai.enemyam.MetalByType = function(_, OUT)
				asked = asked + 1
				OUT[ids.armpw], OUT[foes] = 300, 100
				return 400
			end
		end)

		it("a line for it and for each other that the roles may give, by what they gave and took so far", function()
			local ham, rock = ids.armham, ids.armrock
			-- armham: (300 x 3/4 + 100 x 1/4) / 500; nothing of armwar, that they have not now; taken 100 x 3/4 / 500
			TRADES[ham] = { spent = 500, dealt = { [ids.armpw] = 300, [foes] = 100, [ids.armwar] = 900 }, taken = {} }
			TRADES[ham].taken[ids.armpw] = 100
			TRADES[rock] = { spent = 0, dealt = { [ids.armpw] = 50 }, taken = { [ids.armwar] = 7 } } -- given ones
			assert.equal("armham", choose())
			local LINES = lines("yield")
			table.sort(LINES)
			local text =
				"lab=600 choice=armham unit=%s made=%s cost=%d spent=%d dealt=%s taken=%s ondealt=%d ontaken=%d"
			local function line(name, made, ...)
				return text:format(name, made, world.DEFS[ids[name]].metalCost, ...)
			end
			assert.same({
				line("armham", "yes", 500, "0.5000", "0.1500", 400, 100),
				line("armrock", "no", 0, "-1.0000", "-1.0000", 50, 0),
				line("armwar", "no", 0, "-1.0000", "-1.0000", 0, 0),
			}, LINES)
		end)

		it("with the black box off nothing is counted, with it on no chance more is drawn: the same choice", function()
			local draws = 0
			world.env.math.random = function()
				draws = draws + 1
				return 0
			end
			local chosen, before = choose(), draws
			assert.is_true(asked > 0)
			world.env.DebugGM.BLACKBOX, asked, draws = false, 0, 0
			assert.equal(chosen, choose())
			assert.same({ 0, before }, { asked, draws })
		end)
	end)
end)
