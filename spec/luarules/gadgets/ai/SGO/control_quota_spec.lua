---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY = SgoAlly.ENEMY_TEAM
local OURS, ALLIED = 1, 2 -- the teams of the alliance; 1 of SGO
local SIDE_X, SIDE_Z = 8, 6

-- order 83 (pandaro): the territory by the closest building and the quotas of the alliance (control_quota.lua)
describe("SGO ControlAM, the territory and the quotas", function()
	local control ---@type table
	local enemyam ---@type table
	local world ---@type table

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function start(teamId, X, Z)
		world.starts[teamId] = world.grid.CELLS[cell(X, Z)].POS
	end

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", SIDE_X, SIDE_Z)
		local ally = world.ally
		local NETWORKS = world.grid:NewDense()
		for i = 1, world.grid.gridArea do
			NETWORKS:Set(i, 1)
		end
		ally.mapgm.NETWORKS = { bot = NETWORKS }
		ally.alliesam = SgoAlly.register(world, { OURS, ALLIED })
		ally.alliesam.STARTS, ally.alliesam.DEAD, ally.alliesam.ALL = {}, {}, {}
		ally.ecoam = {
			SPOTS = {}, -- 8 of metal: 4 due to the alliance, 2 to a team; and 4 geothermals
			isOurs = function(_, team)
				return team == OURS
			end,
		}
		for n = 1, 12 do
			ally.ecoam.SPOTS[n] = { spot = { metal = n <= 8 and 2295 or nil } }
		end
		enemyam.UNKNOWN_RANGE = 500
		world.env.VFS.Include("luarules/gadgets/ai/SGO/control_am.lua")
		local game = {
			Frame = function()
				return world.frame
			end,
		}
		control = setmetatable({ ai = ally, game = game }, { __index = world.env.ControlAM })
		control:initQuota()
		control:initSafe()
	end)

	-- the starts: ours on the west, the enemy on the east
	local function starts()
		local alliesam = world.ally.alliesam
		start(OURS, 1, 2)
		start(ALLIED, 1, 5)
		start(ENEMY, 8, 3)
		alliesam.STARTS[OURS], alliesam.STARTS[ALLIED] = world.starts[OURS], world.starts[ALLIED]
		enemyam.STARTS[ENEMY] = world.starts[ENEMY]
	end

	-- a turn later than the last territory: made again
	local function later()
		world.frame = world.frame + world.env.Schedule.STEP
	end

	-- what ControlAM looks at for the quotas in a turn of a step
	local function look()
		control:areaStep()
		control:lookMex()
	end

	-- the cells held and what they are worth, counted all at once
	local function heldNow()
		local AREA = { [OURS] = 0, [ALLIED] = 0 }
		for i = 1, world.grid.gridArea do
			if control:Held(i) then
				local POS = world.grid.CELLS[i].POS
				local foes, ours = control:MetalAt(POS.x, POS.z, "seen")
				AREA[control.LABEL[i]] = AREA[control.LABEL[i]] + (foes > 0 and ours / (ours + foes) or 1)
			end
		end
		return AREA
	end

	-- the team of the closest building of the alliance to the cell, once the territory is made
	local function teamOf(i)
		control:Held(i)
		return control.LABEL[i]
	end

	it("gives every cell to the team of the closest start or building, held if closer than the enemy", function()
		starts()
		assert.equal(1, control:LaneCode(OURS, cell(1, 1)))
		assert.equal(0, control:LaneCode(ALLIED, cell(1, 1)))
		assert.is_true(control:Held(cell(1, 1)))
		assert.is_false(control:Held(cell(8, 3)))
		assert.equal(OURS, teamOf(cell(8, 1))) -- of our lane, but not held
		assert.is_false(control:Held(cell(8, 1)))
	end)

	it("makes the border of two teams of both: 3 for its team, 2 for the other", function()
		starts()
		-- Z 3 is closer to our start (Z 2), Z 4 to the allied one (Z 5)
		assert.equal(3, control:LaneCode(OURS, cell(1, 3)))
		assert.equal(2, control:LaneCode(ALLIED, cell(1, 3)))
		assert.equal(2, control:LaneCode(OURS, cell(1, 4)))
		local cells, border = control:TerritoryCells(OURS)
		assert.is_true(cells > 0 and border > 0)
	end)

	it("stops at a building of an ally, under way too", function()
		starts()
		assert.equal(OURS, teamOf(cell(3, 2)))
		world:place(50, "mex", ALLIED, cell(3, 2)).nanoframe = true
		later()
		assert.equal(ALLIED, teamOf(cell(3, 2)))
		assert.equal(0, control:LaneCode(OURS, cell(4, 2)))
	end)

	it("loses the cells closer to an enemy building known", function()
		starts()
		assert.is_true(control:Held(cell(4, 2)))
		world:place(60, "mex", ENEMY, cell(5, 2))
		enemyam:addStatic(60, world.DEFS[world.ids.mex])
		later()
		assert.is_false(control:Held(cell(5, 2)))
		assert.is_false(control:Held(cell(4, 2))) -- closer to it than to our start
	end)

	it("has the enemy at the middle of its buildings known, not at its start (Players:Base)", function()
		starts()
		assert.is_true(control:Held(cell(4, 3)))
		enemyam.START_SEEN[ENEMY] = true
		for unitID, i in pairs({ [60] = cell(4, 1), [61] = cell(4, 5) }) do -- the middle: 4, 3
			world:place(unitID, "mex", ENEMY, i)
			enemyam:addStatic(unitID, world.DEFS[world.ids.mex], ENEMY)
		end
		later()
		local MIDDLE = world.grid.CELLS[cell(4, 3)].POS
		assert.is_false(control:Held(cell(4, 3)))
		assert.same({ 0, MIDDLE.x, MIDDLE.z }, {
			control.ENEMY_D[cell(4, 3)],
			control.ENEMY_X[cell(4, 3)],
			control.ENEMY_Z[cell(4, 3)],
		})
		enemyam.DEAD[ENEMY] = true
		later()
		control:Held(cell(4, 3))
		assert.is_true(control.ENEMY_D[cell(4, 3)] > 0) -- a dead team has no base
	end)

	it("holds the quotas: held over due, no cap, of the team and of the alliance", function()
		starts()
		world:place(70, "mex", OURS, cell(1, 1))
		world:place(71, "mex", OURS, cell(2, 1))
		world:place(72, "mex", OURS, cell(2, 2))
		world:place(73, "mex", ALLIED, cell(1, 6)).nanoframe = true -- under way: not counted
		look()
		local mex, area, allyMex, allyArea = control:Quotas(OURS)
		assert.is_near(3 / 2, mex, 1e-9) -- 8 spots of metal, 2 alliances, 2 teams: 2 due
		assert.is_near(3 / 4, allyMex, 1e-9)
		-- 48 cells, 24 due to the alliance, 12 to a team: no enemy known but its base, every cell held is 1
		assert.is_true(area > 1)
		local held = 0
		for i = 1, world.grid.gridArea do
			held = held + (control:Held(i) and 1 or 0)
		end
		assert.is_near(held / 24, allyArea, 1e-9)
	end)

	it("counts a cell with an enemy near as ours over ours and theirs, and writes the line once a minute", function()
		starts()
		world.env.DebugGM.BLACKBOX = true
		local POS = world.grid.CELLS[cell(2, 2)].POS
		enemyam.LIST[#enemyam.LIST + 1] = { x = POS.x, z = POS.z, UNIT = world.DEFS[world.ids.tank] }
		look()
		local contested, value = control:contested()
		assert.is_true(contested > 0)
		assert.is_true(value < contested) -- none of ours: 0 each
		local certainties = {}
		control.linesLines = function() end -- control_line_spec.lua
		control.certaintyLine = function(_, frame, team)
			certainties[#certainties + 1] = { frame, team }
		end
		control:quotaLines(world.frame)
		assert.same({ { world.frame, OURS } }, certainties)
		local line
		for _, text in ipairs(world.echoes) do
			line = text:find("[SGO bb] 0 1 quota ", 1, true) and text or line
		end
		assert.is_truthy(line)
		assert.is_truthy(line:find("contested=", 1, true))
		local count = #world.echoes
		control:quotaLines(world.frame + 1799)
		assert.equal(count, #world.echoes)
		control:quotaLines(world.frame + 1800)
		assert.equal(count + 1, #world.echoes)
	end)

	it("looks at the whole map at the first step, then at a part a step; a round is the whole count", function()
		starts()
		local ROUND = world.env.ControlAM.ROUND
		local seen = 0
		local lookHeld = control.lookHeld
		control.lookHeld = function(self, i)
			seen = seen + 1
			return lookHeld(self, i)
		end
		control:areaStep()
		assert.equal(world.grid.gridArea, seen)
		local before = control.allyArea
		-- a tank near us, an extractor of an ally in our lane, and one of the enemy: worth, team and held change
		local POS = world.grid.CELLS[cell(2, 2)].POS
		enemyam.LIST[#enemyam.LIST + 1] = { x = POS.x, z = POS.z, UNIT = world.DEFS[world.ids.tank] }
		world:place(50, "mex", ALLIED, cell(3, 2))
		world:place(60, "mex", ENEMY, cell(5, 5))
		enemyam:addStatic(60, world.DEFS[world.ids.mex])
		later()
		seen = 0
		control:areaStep()
		assert.equal(math.ceil(world.grid.gridArea / ROUND), seen)
		for _ = 2, ROUND do
			control:areaStep()
		end
		local AREA = heldNow()
		assert.is_true(math.abs(before - control.allyArea) > 0.5)
		assert.near(AREA[OURS], control.HOLD_AREA[OURS], 1e-9)
		assert.near(AREA[ALLIED], control.HOLD_AREA[ALLIED], 1e-9)
		assert.near(AREA[OURS] + AREA[ALLIED], control.allyArea, 1e-9)
	end)

	it("gives the cells of a dead team to the others in a round, and its extractors to nobody at once", function()
		starts()
		world:place(70, "mex", ALLIED, cell(1, 6))
		look()
		assert.is_true(control.HOLD_AREA[ALLIED] > 0)
		assert.equal(1, control.allyMex)
		world.ally.alliesam.DEAD[ALLIED] = true
		later()
		look()
		assert.same({ 0, 0 }, { control.HOLD_MEX[ALLIED], control.allyMex })
		for _ = 2, world.env.ControlAM.ROUND do
			control:areaStep()
		end
		assert.near(0, control.HOLD_AREA[ALLIED], 1e-9)
		assert.near(control.allyArea, control.HOLD_AREA[OURS], 1e-9)
	end)

	it("makes nothing again when the quotas are read, however late", function()
		starts()
		world:place(70, "mex", OURS, cell(1, 1))
		look()
		local before = { control:Quotas(OURS) }
		world:place(71, "mex", OURS, cell(2, 1))
		world:place(50, "mex", ALLIED, cell(3, 2))
		world.frame = world.frame + 3600
		for _ = 1, 10 do
			assert.same(before, { control:Quotas(OURS) })
			control:BoldNow(OURS)
		end
		control:lookMex()
		assert.is_near(2 * before[1], (control:Quotas(OURS)), 1e-9)
	end)

	-- order 157, item 9: made again only when the sources changed
	describe("the territory kept", function()
		local TEAMS = { OURS, ALLIED, 4, 5 }
		local fills ---@type integer

		-- the territory from nothing, on what is there now, in tables of its own
		local function fromNothing()
			local again = setmetatable({}, { __index = control })
			again:initQuota()
			again:teamArrays()
			again:lookTerritory()
			return again
		end

		local function same(event) -- the one kept is the one from nothing, after the event
			later()
			control:Held(1)
			local before = fills
			local again = fromNothing()
			fills = before
			for _, name in ipairs({ "OUR_D", "LABEL", "ENEMY_D", "HELD", "LANE_CODE", "TEAM_CELLS", "TEAM_BORDER" }) do
				assert.same(again[name], control[name], event .. ": " .. name)
			end
			for _, team in ipairs(TEAMS) do -- the cells counted from the codes
				local cells, border = 0, 0
				for i, code in ipairs(control.LANE_CODE[team]) do
					cells = cells + (control.HELD[i] and code % 2 == 1 and 1 or 0)
					border = border + (control.HELD[i] and code >= 2 and 1 or 0)
				end
				assert.same({ cells, border }, { control:TerritoryCells(team) }, event)
			end
		end

		before_each(function()
			local alliesam = SgoAlly.register(world, TEAMS)
			alliesam.STARTS, alliesam.DEAD = {}, {}
			world.ally.alliesam = alliesam
			for n, team in ipairs(TEAMS) do
				alliesam.STARTS[team] = world.grid.CELLS[cell(1 + n % 2, n + 1)].POS
			end
			for team, i in pairs({ [ENEMY] = cell(8, 2), [SgoAlly.ENEMY_TEAM2] = cell(7, 5) }) do
				enemyam.STARTS[team] = world.grid.CELLS[i].POS
			end
			fills = 0
			control.fill = function(...)
				fills = fills + 1
				return world.env.ControlAM.fill(...)
			end
		end)

		it("is the one made from nothing after every thing that changes it", function()
			local alliesam = world.ally.alliesam
			local function building(unitID, team, i, name) -- a building of the alliance, or of the enemy, seen
				world:place(unitID, name or "mex", team, i)
				if team == ENEMY or team == SgoAlly.ENEMY_TEAM2 then
					enemyam:toBase(team, unitID, world.DEFS[world.ids[name or "mex"]], world.units[unitID].x, 0)
					enemyam:addStatic(unitID, world.DEFS[world.ids[name or "mex"]], team)
				end
			end
			local EVENTS = {
				{ "the starts", function() end },
				{
					"a building of ours",
					function()
						building(50, 4, cell(5, 5))
					end,
				},
				{
					"one of an ally in the same cell",
					function()
						building(51, ALLIED, cell(5, 5))
					end,
				},
				{
					"a building dead",
					function()
						world.units[50] = nil
					end,
				},
				{
					"a building given",
					function()
						world.units[51].team = 5
					end,
				},
				{
					"a building of the enemy",
					function()
						building(60, ENEMY, cell(4, 3))
					end,
				},
				{
					"a tower of the other enemy",
					function()
						building(61, SgoAlly.ENEMY_TEAM2, cell(3, 6), "turret")
					end,
				},
				{
					"the start of an enemy seen: its base moves",
					function()
						enemyam.START_SEEN[ENEMY], enemyam.BASES[ENEMY] = true, nil
					end,
				},
				{
					"a building of the enemy dead",
					function()
						enemyam:offBase(ENEMY, 60)
						enemyam:removeStatic(60)
					end,
				},
				{
					"a team of ours dead",
					function()
						alliesam.DEAD[ALLIED] = true
					end,
				},
				{
					"it is back",
					function()
						alliesam.DEAD[ALLIED] = nil
					end,
				},
				{
					"an enemy team dead",
					function()
						enemyam.DEAD[ENEMY] = true
					end,
				},
				{
					"no enemy known",
					function()
						enemyam.DEAD[SgoAlly.ENEMY_TEAM2] = true
						enemyam:removeStatic(61)
					end,
				},
				{
					"none of ours",
					function()
						for _, team in ipairs(TEAMS) do
							alliesam.DEAD[team] = true
						end
					end,
				},
			}
			for _, EVENT in ipairs(EVENTS) do
				EVENT[2]()
				same(EVENT[1])
			end
		end)

		it("is the one made from nothing in a game drawn by chance", function()
			local seed = 7
			local function draw(n) -- 1 to n
				seed = (seed * 137 + 187) % 65536
				return math.floor(seed / 65536 * n) + 1
			end
			for step = 1, 200 do
				local unitID, i = 100 + draw(20), draw(world.grid.gridArea)
				if enemyam.STATICS[unitID] then
					enemyam:removeStatic(unitID)
				elseif world.units[unitID] then
					world.units[unitID] = nil
				elseif draw(3) == 1 then
					world:place(unitID, "turret", ENEMY, i)
					enemyam:addStatic(unitID, world.DEFS[world.ids.turret], ENEMY)
				else
					world:place(unitID, "mex", TEAMS[draw(#TEAMS)], i)
				end
				same("step " .. step)
			end
		end)

		it("makes nothing again while nothing changed, and only the side that did", function()
			same("the starts")
			assert.equal(2, fills)
			later()
			control:Held(1)
			assert.equal(2, fills)
			world:place(50, "mex", 4, cell(5, 5))
			later()
			control:Held(1)
			assert.equal(3, fills)
		end)
	end)

	it("knows team 0 as a team of the alliance (the 83-guarda: its lane was empty)", function()
		local alliesam = world.ally.alliesam
		alliesam.TEAMS = { 0, OURS }
		start(0, 1, 2)
		start(OURS, 1, 5)
		alliesam.STARTS[0], alliesam.STARTS[OURS] = world.starts[0], world.starts[OURS]
		enemyam.STARTS = { [3] = world.grid.CELLS[cell(8, 3)].POS }
		assert.equal(1, control:LaneCode(0, cell(1, 1)))
		assert.equal(0, teamOf(cell(1, 1)))
		assert.is_true(control:TerritoryCells(0) > 0)
	end)

	it("counts the armies: our metal over both, our level less the one of the enemy; 0 and 0 with none", function()
		assert.same({ 0, 0 }, { control:Armies() })
		local TANK, TANK2 = world.DEFS[world.ids.tank], world.DEFS[world.ids.tank2] -- 100 metal, 400 of level 2
		local alliesam = world.ally.alliesam
		alliesam.ALL[1] = { finished = true, UNIT = TANK }
		alliesam.ALL[2] = { finished = true, UNIT = TANK }
		alliesam.ALL[3] = { finished = false, UNIT = TANK2 } -- under way
		alliesam.ALL[4] = { finished = true, UNIT = world.DEFS[world.ids.turret] }
		alliesam.ALL[5] = { finished = true, UNIT = world.DEFS[world.ids.commander] }
		alliesam.ALL[6] = { finished = true, UNIT = world.DEFS[world.ids.con] }
		assert.same({ 1, 0 }, { control:Armies() }) -- no enemy known
		enemyam.LIST[1] = { id = 90, UNIT = TANK2 }
		enemyam.LIST[2] = { id = 91 } -- a dot
		enemyam.MEMORY[92] = { id = 92, UNIT = TANK }
		enemyam.armyMetal, enemyam.pileMetal, enemyam.pileCount = 400, 100, 1
		local advantage, tech = control:Armies()
		assert.near(2 / 7, advantage, 1e-9) -- 200 over 200 + 500
		assert.near(1 - 9 / 5, tech, 1e-9) -- 400 of level 2 and 100 of level 1
	end)

	it("ArmyRatio: the army of the team over the one of an enemy team, in metal, both with 300 more", function()
		local ARMY = { [OURS] = 0, [ALLIED] = 5000 }
		world.ally.alliesam.ArmyMetal = function(_, teamId, defId)
			assert.equal(0, defId) -- of no unit: only the whole army is asked
			return 0, ARMY[teamId]
		end
		enemyam.ENEMY_LIST, enemyam.armyMetal, enemyam.pileMetal = { ENEMY }, 0, 0
		assert.equal(1, control:ArmyRatio(OURS))
		ARMY[OURS], enemyam.armyMetal = 900, 300
		assert.equal(1200 / 600, control:ArmyRatio(OURS))
		enemyam.pileMetal = 300 -- the army of the enemy seen before
		assert.equal(1200 / 900, control:ArmyRatio(OURS))
		enemyam.ENEMY_LIST, enemyam.armyMetal, enemyam.pileMetal = { 4, 5, 6, 7 }, 1000, 200 -- 300 an enemy team
		assert.equal(1200 / 600, control:ArmyRatio(OURS))
		enemyam.DEAD = { [4] = true, [6] = true } -- over the ones alive (order 95): 600 each
		assert.equal(1200 / 900, control:ArmyRatio(OURS))
		enemyam.DEAD = { [4] = true, [5] = true, [6] = true, [7] = true } -- none: as of one
		assert.equal(1200 / 1500, control:ArmyRatio(OURS))
		enemyam.DEAD = {}
		ARMY[OURS], enemyam.armyMetal, enemyam.pileMetal = 0, 4800, 0
		assert.equal(300 / 1500, control:ArmyRatio(OURS))
	end)

	it("ArmyShare: the army of the team over it and the one of an enemy team, nothing added; none is par", function()
		local ours = 0
		world.ally.alliesam.ArmyMetal = function()
			return 0, ours
		end
		world.ally.scoutedam = {
			Covered = function() -- all in sight: what is known alone
				return 1
			end,
		}
		enemyam.ENEMY_LIST, enemyam.armyMetal, enemyam.pileMetal = { ENEMY }, 0, 0
		assert.equal(0.5, control:ArmyShare(OURS))
		ours = 100
		assert.equal(1, control:ArmyShare(OURS))
		ours, enemyam.armyMetal = 0, 100
		assert.equal(0, control:ArmyShare(OURS))
		for metal, share in pairs({ [300] = 1 / 3, [600] = 1 / 2, [1200] = 2 / 3 }) do
			ours, enemyam.armyMetal, enemyam.pileMetal = metal, 400, 200 -- the ones seen before too
			assert.near(share, control:ArmyShare(OURS), 1e-9)
		end
	end)

	describe("what we do not see (order 143)", function()
		local ours, known, cover, certainty ---@type number, number, number, number

		before_each(function()
			ours, known = 600, 300
			world.ally.alliesam.ArmyMetal = function()
				return 0, ours
			end
			enemyam.ArmyPerTeam = function(_, pile)
				return pile and known or 0
			end
			world.ally.scoutedam = {
				Covered = function()
					return cover
				end,
			}
			enemyam.Certainty = function()
				return certainty
			end
		end)

		it("ArmyShare adds to their army ours by the dark of the map and by what is not known of it", function()
			local cases = { -- cover, certainty, the dark
				{ 1, 0, 0 },
				{ 0, 1, 0 },
				{ 0, 0, 600 },
				{ 0.5, 0, 300 },
				{ 0.5, 0.5, 150 },
			}
			for _, case in ipairs(cases) do
				cover, certainty = case[1], case[2]
				local share, knownShare, _, _, army, theirs, dark = control:ArmyShare(OURS)
				assert.near(600 / (900 + case[3]), share, 1e-9)
				assert.near(2 / 3, knownShare, 1e-9)
				assert.same({ 600, 300, case[3] }, { army, theirs, dark })
			end
		end)

		it("ArmyShare: with no army on either side it is par; ours alone in the dark too", function()
			cover, certainty, ours, known = 0, 0, 0, 0
			assert.equal(0.5, (control:ArmyShare(OURS)))
			ours = 100
			assert.equal(0.5, (control:ArmyShare(OURS)))
		end)

		it("ArmyRatio reads neither", function()
			cover, certainty = 0, 0
			local ratio = control:ArmyRatio(OURS)
			cover, certainty = 1, 1
			assert.equal(ratio, control:ArmyRatio(OURS))
		end)

		it("the line certainty: the two sums, the counts, and the share with and without the dark", function()
			world.env.DebugGM.BLACKBOX = true
			cover, certainty = 0.5, 0.25
			enemyam.appeared, enemyam.reappeared, enemyam.appearedNew = 400, 100, 3
			enemyam.returns, enemyam.returnedUnits = 2, 1
			control:certaintyLine(1800, OURS)
			assert.equal(
				"[SGO bb] 1800 1 certainty certainty=0.25 reappeared=100 appeared=400 new=3 returns=2 returned=1"
					.. " cover=0.50 theirs=300 ours=600 dark=225 knownshare=0.67 share=0.53",
				world.echoes[#world.echoes]
			)
		end)
	end)

	describe("the metal due to a team", function()
		-- count spots of the map, each with the metal of the ground under an extractor
		local function spots(count, metal)
			local SPOTS = {}
			for n = 1, count do
				SPOTS[n] = { spot = { metal = metal } }
			end
			world.ally.ecoam.SPOTS = SPOTS
			world.ally.armygm.UNITS.armmex = { extractsMetal = 0.001 }
		end

		it("on Comet Catcher, 3 against 3: 30.6 a second, 45.9 with an ally dead; a geo gives none", function()
			local alliesam = world.ally.alliesam
			alliesam.TEAMS = { OURS, ALLIED, 4 }
			spots(80, 2295)
			table.insert(world.ally.ecoam.SPOTS, { spot = {} }) -- a geo
			assert.near(30.6, control:MetalDue(), 1e-9)
			alliesam.DEAD[ALLIED] = true
			assert.near(45.9, control:MetalDue(), 1e-9)
		end)

		it("on a metal map counts the places kept, however many; with no metal at all it is 0", function()
			spots(2000, 9 * 255) -- 2 alliances, 2 teams
			assert.near(500 * 2.295, control:MetalDue(), 1e-9)
			control:initQuota()
			spots(0)
			assert.equal(0, control:MetalDue())
		end)
	end)

	describe("the boldness", function()
		local QUOTAS ---@type table<integer, number[]> team -> mex, area, of the team and of the alliance
		local covered ---@type number the part of the map in sight
		local looks ---@type integer how many times the cover was asked

		before_each(function()
			QUOTAS, covered, looks = {}, 0, 0
			control.Quotas = function(_, team)
				return unpack(QUOTAS[team] or { 0, 0, 0, 0 })
			end
			world.ally.scoutedam = {
				Covered = function()
					looks = looks + 1
					return covered
				end,
			}
		end)

		it("the sum over 5: all at 0.5 and tech 0, 0.4; tech -2, 0; 0 at least, no cap (order 69; order 83)", function()
			local Boldness = world.env.ControlAM.Boldness
			assert.near(0.4, Boldness(0.5, 0.5, 0.5, 0.5, 0), 1e-9)
			assert.equal(0, Boldness(0.5, 0.5, 0.5, 0.5, -2))
			assert.near(1.2, Boldness(1, 1, 1, 1, 2), 1e-9) -- over 1: no cap
			assert.near(1, Boldness(2, 1, 2, 0, 0), 1e-9) -- the alliance with the whole map
		end)

		it("the signals: mex, area of the quotas, advantage, tech, cover, all at every look", function()
			local TANK, TANK2 = world.DEFS[world.ids.tank], world.DEFS[world.ids.tank2] -- 100 metal, 400 of level 2
			world.ally.alliesam.ALL = { { finished = true, UNIT = TANK }, { finished = true, UNIT = TANK } }
			enemyam.LIST[1] = { id = 90, UNIT = TANK2 }
			enemyam.armyMetal = 200
			QUOTAS[OURS] = { 1.2, 1, 0.7, 1 }
			covered = 3 / 12
			control:lookBold()
			local BOLD = control:BoldOf(OURS)
			assert.near(1.2 * 0.7 / 2, BOLD.mex, 1e-9) -- 0.84 over the 2 alliances
			assert.same({ 0.5, 0.5 }, { BOLD.area, BOLD.advantage }) -- our half, at par: 0.5
			assert.same({ 1.2, 1, 0.7, 1 }, { BOLD.mexQ, BOLD.areaQ, BOLD.allyMexQ, BOLD.allyAreaQ })
			assert.equal(-1, BOLD.tech) -- 1 against 2
			assert.equal(3 / 12, BOLD.cover)
			QUOTAS[OURS] = { 2, 2, 2, 2 } -- the whole map: 2, no cap
			covered = 0
			control:lookBold()
			assert.same({ 2, 2, 0 }, { BOLD.mex, BOLD.area, BOLD.cover })
		end)

		it("is of each team of SGO, 0 before it is made; the armies and the cover are counted once for all", function()
			local OTHER = 4 -- of the alliance, not of SGO
			world.ally.alliesam.TEAMS = { OURS, ALLIED, OTHER }
			world.ally.ecoam.isOurs = function(_, team)
				return team ~= OTHER
			end
			local armies, Armies = 0, control.Armies
			control.Armies = function(self)
				armies = armies + 1
				return Armies(self)
			end
			assert.equal(0, control:BoldNow(OURS))
			QUOTAS[OURS], QUOTAS[ALLIED], QUOTAS[OTHER] = { 1, 1, 1, 1 }, { 2, 2, 1, 1 }, { 2, 2, 1, 1 }
			control:lookBold()
			assert.near(0.2, control:BoldNow(OURS), 1e-9) -- 0.5 + 0.5 over 5
			assert.near(0.4, control:BoldNow(ALLIED), 1e-9)
			assert.equal(0, control:BoldNow(OTHER))
			assert.same({ 1, 1 }, { armies, looks })
		end)

		it("is made again by every turn of ControlAM", function()
			QUOTAS[OURS] = { 1, 1, 1, 1 }
			control:lookBold()
			QUOTAS[OURS] = { 2, 2, 2, 2 }
			assert.near(0.2, control:BoldNow(OURS), 1e-9) -- read, not made
			control.ready, control.turn = true, 1 -- a step in the middle of the round
			control.GROUNDS = {} -- none: no lengths on foot
			later()
			control:Update()
			assert.near(0.8, control:BoldNow(OURS), 1e-9)
		end)
	end)

	-- order 95: one answer for every builder, on the balance of the alliance
	describe("a safe place (control_safe.lua)", function()
		local UNIT = { mtype = "bot", buildDistance = 100 } -- the builder
		local ours ---@type table[]
		local tower ---@type table<integer, number> cell -> the threat of the enemy towers that cover it

		before_each(function()
			ours, tower = {}, {}
			world.ally.alliesam.ALL = ours
			enemyam.ThreatParts = function(_, _, i)
				return tower[i] or 0, 0
			end
		end)

		local function safe() -- at 1000, 100, a frame later: the balance is read once a frame
			world.frame = world.frame + 1
			return { control:SafeAt(UNIT, 1000, 100) }
		end

		local function enemy(x, metal, range)
			table.insert(enemyam.LIST, { x = x, z = 100, UNIT = { metalCost = metal, RANGE = { G = range } } })
		end

		local function army(unitID, team, x, metal, SET)
			local ARMY = { metalCost = metal, RANGE = { G = 300 }, mtype = "bot" }
			for key, value in pairs(SET or {}) do
				ARMY[key] = value
			end
			world:place(unitID, "tank", team, 1)
			world.units[unitID].x, world.units[unitID].z = x, 100
			table.insert(ours, { id = unitID, team = team, UNIT = ARMY, finished = true })
		end

		it("with no enemy that may fire there; never out of the map", function()
			assert.same({ true }, safe())
			enemy(1000, 200, 0)
			enemy(1481, 200, 300) -- 300 and the 100 of the builder, 1.2 times: 480
			assert.same({ true }, safe())
			assert.same({ false, "road" }, { control:SafeAt(UNIT, -500, 100) })
		end)

		it("the enemies counted from where the builder may stand: their range and its build distance", function()
			enemy(1399, 200, 300)
			assert.same({ false, "mobile" }, safe())
			UNIT.buildDistance = 0
			assert.same({ true }, safe())
			UNIT.buildDistance = 100
		end)

		it("with the army of an ally there, 1.2 times the enemy, 1.1 not; not one that does not reach it", function()
			enemy(1000, 1000, 300)
			army(31, ALLIED, 950, 1100) -- it is there: it does not have to arrive before the builder
			army(32, OURS, 500, 5000)
			army(33, OURS, 950, 5000, { isBuilder = true })
			assert.same({ false, "mobile" }, safe())
			army(34, OURS, 950, 100)
			assert.same({ true }, safe())
		end)

		describe("for a commander, by its strength (order 116)", function()
			local COM = { category = "commander", metalCost = 2700, mtype = "bot", buildDistance = 100 }

			before_each(function()
				world:place(10, "tank", OURS, 1)
			end)

			local function safeFor(unitID)
				world.frame = world.frame + 1
				return { control:SafeAt(COM, 1000, 100, unitID) }
			end

			it("two thirds of its metal by its health; none for another builder", function()
				assert.equal(1800, control:Strength(COM, 10))
				world.units[10].health = 50
				assert.equal(900, control:Strength(COM, 10))
				assert.equal(0, control:Strength(COM, 999)) -- gone
				assert.is_nil(control:Strength(UNIT, 10))
			end)

			it("a place is safe with 1.2 times the enemy, ours there do not count; a tower keeps it away", function()
				enemy(1000, 1500, 300)
				assert.same({ true }, safeFor(10))
				enemy(1000, 1, 300)
				army(31, OURS, 1000, 5000)
				assert.same({ false, "mobile" }, safeFor(10))
				assert.near(1800 / 1501, control:StayRatio(COM, 1000, 100, OURS, 10), 1e-9)
				enemyam.LIST[1], enemyam.LIST[2] = nil, nil
				tower[world.grid:RawPosToIndex(1000, 100)] = 1
				assert.same({ false, "tower" }, safeFor(10))
			end)

			it("the same cell of a road in the same frame: lost to a builder, not to the commander", function()
				local i = world.grid:RawPosToIndex(1000, 100)
				enemy(1000, 200, 300)
				assert.same({ true, false, true }, {
					control:cellUnsafe(i),
					control:cellUnsafe(i, control:Strength(COM, 10)),
					control:cellUnsafe(i),
				})
			end)

			it("looks 10 seconds ahead, a dot by its speed now; a builder 2, a dot still", function()
				local function metal(unitID)
					world.frame = world.frame + 1
					local TYPE = unitID and COM or UNIT
					return (select(3, control:StayRatio(TYPE, 1000, 100, OURS, unitID)))
				end
				enemy(1000 + 700, 400, 300)
				enemyam.LIST[1].UNIT.speed = 40 -- 380 in 2 seconds, 700 in 10
				assert.same({ 0, 400 }, { metal(), metal(10) })
				world:place(950, "tank", ENEMY, 1)
				enemyam.LIST[1] = { id = 950, x = 1000 + 700, z = 100 } -- a dot: 500, 600 with what fades
				enemyam.DotMetal = function()
					return 130
				end
				world.units[950].speed = 0
				assert.same({ 0, 0 }, { metal(), metal(10) })
				world.units[950].speed, world.units[950].vx = 1, -1 -- elmos a frame
				assert.same({ 0, 130 }, { metal(), metal(10) })
				world.units[950] = nil -- the engine gives none
				assert.same({ 0, 0 }, { metal(), metal(10) })
			end)

			-- order 132 (pandaro): the seconds ahead are only of who comes closer to the place asked
			describe("the way of an enemy", function()
				local foe ---@type table the enemy in the engine, at 1700, 100: 700 from the place, range 300

				before_each(function()
					world:place(950, "tank", ENEMY, 1)
					foe = world.units[950]
					enemy(1700, 400, 300)
					enemyam.LIST[1].id, enemyam.LIST[1].UNIT.speed = 950, 40
				end)

				-- the metal counted at x, 100: for the commander, for another builder, for a push
				local function counted(vx, vz, x)
					foe.vx, foe.vz = vx, vz
					foe.speed = math.sqrt(vx * vx + vz * vz)
					world.frame = world.frame + 1
					local com = select(3, control:StayRatio(COM, x or 1000, 100, OURS, 10))
					local builder = select(3, control:RatioAt(x or 1000, 100, "mobile"))
					return { com, builder, (control:FoesAt(x or 1000, 100, 10)) }
				end

				it("still or away it counts by its range alone, for the commander only", function()
					assert.same({ 0, 0, 400 }, counted(0, 0))
					assert.same({ 0, 0, 400 }, counted(1, 0))
					assert.same({ 0, 0, 400 }, counted(0.1, 1))
					assert.same({ 400, 0, 400 }, counted(-1, 0))
					assert.same({ 400, 0, 400 }, counted(-0.1, 1)) -- askew: a little closer
					assert.same({ 400, 400, 400 }, counted(0, 0, 1400)) -- it may fire there now
					assert.same({ 400, 400, 400 }, counted(-1, 0, 1400))
				end)

				it("by the place asked, not by where the commander is", function()
					foe.vx = 1 -- away from the commander and from 1000, to 2000: 500 from both, 480 with its range
					enemyam.LIST[1].x, enemyam.LIST[1].UNIT.metalCost = 1500, 1800
					assert.same({ true }, safeFor(10))
					assert.same({ false, "mobile" }, { control:SafeAt(COM, 2000, 100, 10) })
				end)

				it("a dot that goes away counts by its range alone", function()
					enemyam.LIST[1] = { id = 950, x = 1700, z = 100 } -- 500 of range
					enemyam.DotMetal = function()
						return 130
					end
					assert.same({ 0, 0, 130 }, counted(1, 0))
					assert.same({ 130, 0, 130 }, counted(-1, 0))
				end)

				it("not known, or of one remembered, it counts as one that comes", function()
					assert.same({ 0, 0, 400 }, counted(0, 0))
					world.units[950] = nil
					world.frame = world.frame + 1
					assert.equal(400, (select(3, control:StayRatio(COM, 1000, 100, OURS, 10))))
					enemyam.LIST[1] = nil
					local GONE = { id = 95, metal = 70, UNIT = { RANGE = { G = 300 }, speed = 40 }, layer = "G" }
					GONE.x, GONE.z = 1700, 100
					enemyam.MEMORY[95] = GONE
					world.frame = world.frame + 1
					assert.equal(70, (select(3, control:RatioAt(1000, 100, nil, nil, 1800))))
				end)
			end)
		end)

		it("holds or not where it is: the towers only in a cell they cover, never with the base under one", function()
			local x = 1000
			local HOME = world.grid.CELLS[cell(1, 6)]
			world.ally.alliesam.Base = function(_, teamId)
				if teamId == OURS then
					return HOME.POS.x, HOME.POS.z
				end
			end
			-- as after a look at the base of OURS, with an enemy tower over it or not
			local function stay(homeFired)
				world.frame = world.frame + 1
				tower[cell(1, 6)] = homeFired and 1 or nil
				control:LookHome(OURS, UNIT)
				return control:StayRatio(UNIT, x, 100, OURS)
			end
			assert.is_nil(stay(false))
			enemyam.STATICS[900] = {
				POS = { x = 1300, z = 100 },
				UNIT = { category = "turret", metalCost = 300, RANGE = { G = 600 } },
			}
			enemy(1000, 100, 300)
			army(31, OURS, 1000, 200)
			assert.equal(2, stay(false)) -- the tower fires there, but its cell is not covered: the tank alone
			tower[world.grid:RawPosToIndex(x, 100)] = 1
			assert.equal(0.5, stay(false))
			assert.equal(2, stay(true))
			tower[cell(1, 6)] = nil
			assert.equal(2, (control:StayRatio(UNIT, x, 100, OURS))) -- till the next look
			assert.equal(0.5, (control:StayRatio(UNIT, x, 100, ALLIED))) -- the base of another team
			assert.same({ 0.5, 200, 400 }, { stay(false) }) -- and ours and theirs
			tower[cell(1, 6)] = 1
			control:LookHome(OURS, nil) -- no builder yet
			control:LookHome(ALLIED, UNIT) -- no base
			assert.same({ [OURS] = false, [ALLIED] = false }, control.HOME_FIRED)
			tower[cell(1, 6)] = nil
			enemyam.STATICS[900] = nil
		end)

		it("counts both sides where they may be in FLEE_AHEAD seconds, not for the road nor for the votes", function()
			enemy(1000 + 390, 200, 300)
			UNIT.buildDistance = 0
			assert.same({ true }, safe())
			enemyam.LIST[1].UNIT.speed = 50 -- 2 seconds: 400
			assert.same({ false, "mobile" }, safe())
			assert.equal(0, control:RatioAt(1000, 100))
			local foes, near = control:MetalAt(1000, 100), control:MetalAt(1390 - 300, 100)
			assert.same({ true, 200 }, { foes < 200, near }) -- as it is now: past its range at 390
			army(31, OURS, 1000 - 390, 200, { speed = 50 }) -- the same of ours: even
			world.frame = world.frame + 1
			assert.near(1, control:RatioAt(1000, 100), 1e-9)
			UNIT.buildDistance = 100
		end)

		it("counts a dot of the radar within the range EnemyAM.UNKNOWN_RANGE", function()
			table.insert(enemyam.LIST, { x = 1590, z = 100 }) -- 500 and 100: 600
			assert.same({ false, "mobile" }, safe())
		end)

		-- order 147 (pandaro): danger is who can hit it
		describe("for a builder that flies", function()
			local PLANE = { mtype = "air", buildDistance = 100 }

			before_each(function()
				world.env.AirSwitch.ON = true
			end)

			local function foe(mtype, category, G, A)
				local UNIT = { mtype = mtype, category = category, metalCost = 200, RANGE = { G = G, A = A } }
				UNIT.DPS = { G = G, A = A }
				enemyam.LIST[1] = { x = 1000, z = 100, UNIT = UNIT }
			end

			-- at 1000, 100: if it may go there, if it stays there, if the cell is on a safe road
			local function safeFor(BUILDER)
				world.frame = world.frame + 1
				local ratio = control:StayRatio(BUILDER, 1000, 100, OURS)
				local i, flies = world.grid:RawPosToIndex(1000, 100), world.env.AirSwitch.Flies(BUILDER)
				local may = control:SafeAt(BUILDER, 1000, 100)
				return may, ratio == nil, not control:cellUnsafe(i, nil, flies)
			end

			it("a tank on the place does not stop it, a mobile antiair and a fighter do, one of both both", function()
				for _, CASE in ipairs({
					{ "bot", "attack", 300, 0, false, true },
					{ "bot", "antiair", 0, 300, true, false },
					{ "air", "fighter", 0, 300, true, false },
					{ "bot", "attack", 300, 300, false, false },
				}) do
					foe(CASE[1], CASE[2], CASE[3], CASE[4])
					local walks, flies = CASE[5], CASE[6]
					assert.same({ walks, walks, walks }, { safeFor(UNIT) })
					assert.same({ flies, flies, flies }, { safeFor(PLANE) })
				end
			end)

			it("ours are the ones that hit those: an antiair, a fighter, not a tank", function()
				foe("bot", "antiair", 0, 300)
				army(31, OURS, 950, 1000, { RANGE = { G = 300, A = 0 } })
				assert.is_false((safeFor(PLANE)))
				army(32, OURS, 950, 100, { RANGE = { G = 0, A = 300 } })
				army(33, OURS, 950, 140, { RANGE = { G = 0, A = 300 }, mtype = "air" })
				assert.is_true((safeFor(PLANE)))
			end)

			it("a dot of the air, a fighter remembered and an antiair tower count, a dot of the ground not", function()
				enemyam.LIST[1] = { x = 1000, z = 100, layer = "G" }
				assert.is_true((safeFor(PLANE)))
				enemyam.LIST[1].layer = "A"
				assert.is_false((safeFor(PLANE)))
				enemyam.LIST[1] = nil
				local FIGHTER = { RANGE = { G = 0, A = 300 } }
				enemyam.MEMORY[95] = { id = 95, metal = 200, UNIT = FIGHTER, layer = "A", INDEX = 1, x = 1000, z = 100 }
				assert.is_false((safeFor(PLANE)))
				assert.is_true((safeFor(UNIT)))
				enemyam.MEMORY[95] = nil
				enemyam.STATICS[900] = {
					POS = { x = 1000, z = 100 },
					UNIT = { category = "turret", metalCost = 300, RANGE = { G = 0, A = 600 } },
				}
				assert.is_false((safeFor(PLANE)))
				enemyam.STATICS[900] = nil
			end)

			it("with the switch off nothing is counted apart: the same as for the others", function()
				world.env.AirSwitch.ON = false
				local asked = 0
				local BalanceUnits = world.env.ControlAM.BalanceUnits
				world.env.ControlAM.BalanceUnits = function(ai, B, air)
					asked = asked + (air and 1 or 0)
					return BalanceUnits(ai, B, air)
				end
				foe("bot", "attack", 300, 0)
				assert.is_false((safeFor(PLANE)))
				world.env.ControlAM.BalanceUnits = BalanceUnits
				assert.equal(0, asked)
			end)
		end)

		it("never where an enemy tower covers it, however strong ours", function()
			tower[world.grid:RawPosToIndex(1000, 100)] = 100
			army(31, OURS, 950, 1000)
			assert.same({ false, "tower" }, safe())
		end)

		it("counts an enemy remembered where it was last, until that place is seen empty", function()
			local GONE = { id = 95, metal = 200, UNIT = { RANGE = { G = 300 } }, layer = "G", x = 1000, z = 100 }
			enemyam.MEMORY[95] = GONE
			assert.same({ false, "mobile" }, safe())
			assert.is_true(control:cellUnsafe(world.grid:RawPosToIndex(1000, 100)))
			assert.same({ 200, 200, 0, 0 }, {
				(control:MetalAt(1000, 100)),
				(control:MetalAt(1000, 100, "moving")),
				(control:MetalAt(1000, 100, "seen")),
				(control:MetalAt(1000, 100, "mobile")),
			})
			army(31, OURS, 950, 240)
			assert.same({ true }, safe())
			ours[1] = nil
			GONE.layer = "A"
			assert.same({ true }, safe())
			GONE.layer, GONE.out = "G", true
			assert.same({ true }, safe())
			assert.is_false(control:cellUnsafe(world.grid:RawPosToIndex(1000, 100)))
		end)

		it(
			"who is in it, by its type: who fires at the ground, no bomber nor building but a tower (order 137)",
			function()
				local function weighs(mtype, category, range, isImmobile)
					local DPS = { G = range > 0 and 10 or 0 }
					return world.env.ControlAM.InBalance({
						mtype = mtype,
						category = category,
						RANGE = { G = range },
						DPS = DPS,
						isImmobile = isImmobile,
					})
				end
				assert.is_true(weighs("bot", "attack", 200))
				assert.is_false(weighs("bot", "radar", 0))
				assert.is_true(weighs("air", "gunship", 200))
				assert.is_false(weighs("air", "bomber", 200))
				assert.is_false(weighs("air", "fighter", 200))
				assert.is_true(weighs(nil, "turret", 400, true))
				assert.is_false(weighs(nil, "mex", 0, true))
				assert.is_false(weighs(nil, "lab", 100, true))
			end
		)

		it("the army of a team as if it were there, with the towers and the other teams there (order 102)", function()
			army(31, OURS, 950, 240) -- not counted again
			army(32, ALLIED, 950, 1000)
			army(33, OURS, 950, 7, { isImmobile = true, category = "turret" })
			ours[3].x, ours[3].z = 950, 100
			army(34, ALLIED, 5000, 500)
			assert.same({ math.huge, 300, 0 }, { control:LocalRatio(1000, 100, OURS, 300) })
			assert.same({ math.huge, 1307, 0 }, { control:LocalRatio(1000, 100, OURS, 300, 0, true) }) -- whole (order 138)
			enemy(1000, 200, 300)
			world.frame = world.frame + 1
			assert.equal(200, control:FoesAt(1000, 100))
			assert.same({ 1307 / 200, 1307, 200 }, { control:LocalRatio(1000, 100, OURS, 300) })
			assert.same({ 307 / 200, 307, 200 }, { control:LocalRatio(1000, 100, ALLIED, 60) })
		end)

		it("counts with ahead the enemies that may be there by then (order 118)", function()
			enemy(3000, 200, 300)
			enemyam.LIST[1].UNIT.speed = 60
			assert.equal(0, control:FoesAt(1000, 100))
			assert.equal(0, control:FoesAt(1000, 100, 10))
			assert.equal(200, control:FoesAt(1000, 100, 30))
			assert.same({ 1.5, 300, 200 }, { control:LocalRatio(1000, 100, OURS, 300, 30) })
			assert.equal(math.huge, (control:LocalRatio(1000, 100, OURS, 300)))
		end)

		it("a tower under way in our sight weighs nothing for the army, whole for the others (order 136)", function()
			enemy(1000, 200, 300)
			local TOWER = { category = "turret", metalCost = 600, RANGE = { G = 300 } }
			enemyam.STATICS[900] = { id = 900, POS = { x = 1000, z = 100 }, UNIT = TOWER }
			world:place(900, "turret", ENEMY, 1)
			army(32, ALLIED, 950, 400)
			local unit = world.units[900]
			local function counted() -- the army: its ratio and the enemies there; then a builder and a commander worth 1800
				world.frame = world.frame + 1
				local foes = control:MetalAt(1000, 100)
				return {
					(control:LocalRatio(1000, 100, OURS, 400)),
					control:FoesAt(1000, 100),
					foes,
					(control:RatioAt(1000, 100)),
					(control:RatioAt(1000, 100, nil, nil, 1800)),
				}
			end
			local WHOLE = { 1, 800, 800, 0.5, 2.25 }
			unit.nanoframe = true
			assert.same({ 4, 200, 200, 0.5, 2.25 }, counted())
			unit.hidden = true
			assert.same(WHOLE, counted())
			unit.hidden, unit.nanoframe = nil, nil
			assert.same(WHOLE, counted())
			enemyam.STATICS[900] = nil
		end)

		it("tells the enemies apart: seen, remembered, towers", function()
			enemy(1000, 1, 300)
			enemyam.MEMORY[95] = { id = 95, metal = 10, UNIT = { RANGE = { G = 300 } }, layer = "G", x = 1000, z = 100 }
			enemyam.STATICS[900] = {
				POS = { x = 1000, z = 100 },
				UNIT = { category = "turret", metalCost = 100, RANGE = { G = 300 } },
			}
			local GOT = {}
			for n, which in ipairs({ "mobile", "moving", "seen", "all" }) do
				GOT[n] = control:MetalAt(1000, 100, which ~= "all" and which or nil)
			end
			assert.same({ 1, 11, 101, 111 }, GOT)
			enemyam.STATICS[900] = nil
		end)

		it("counts the enemies as before, and ours as before where one may fire, else 0: cases by chance", function()
			local random = math.random
			math.randomseed(31)
			local reachPart = world.env.ControlAM.ReachPart
			local function sum(XS, ZS, MS, RS, first, last, x, z)
				local metal = 0
				for n = first, last do
					metal = metal + MS[n] * reachPart(RS[n], (XS[n] - x) ^ 2 + (ZS[n] - z) ^ 2)
				end
				return metal
			end
			local function before(x, z, which) -- both sides counted in every place
				local B = control:balance()
				local X, Z, M, R = B.FOES_X, B.FOES_Z, B.FOES_M, B.FOES_R
				local foes = sum(X, Z, M, R, 1, B.foesMobile, x, z)
				if which == nil or which == "moving" then
					foes = sum(X, Z, M, R, 1, which and B.foesMoving or B.foesCount, x, z)
				elseif which == "seen" then
					foes = foes + sum(X, Z, M, R, B.foesMoving + 1, B.foesCount, x, z)
				end
				return foes, sum(B.OURS_X, B.OURS_Z, B.OURS_M, B.OURS_R, 1, B.oursCount, x, z)
			end
			local with, without = 0, 0
			for case = 1, 300 do
				enemyam.LIST, enemyam.MEMORY, enemyam.STATICS = {}, {}, {}
				for n = #ours, 1, -1 do
					ours[n] = nil
				end
				for n = 1, random(0, 3) do
					enemy(random(1, 2000), random(50, 900), random(100, 700))
					army(30 + n, n == 1 and ALLIED or OURS, random(1, 2000), random(50, 900))
				end
				if random() < 0.5 then
					local LOST = { RANGE = { G = random(100, 700) } }
					enemyam.MEMORY[95] = { id = 95, metal = 70, UNIT = LOST, layer = "G", x = random(1, 2000), z = 100 }
				end
				if random() < 0.5 then
					enemyam.STATICS[900] = {
						POS = { x = random(1, 2000), z = 100 },
						UNIT = { category = "turret", metalCost = 110, RANGE = { G = random(100, 700) } },
					}
				end
				world.frame = world.frame + 1
				local x, z = random(1, 2000), random(1, 400)
				for _, which in ipairs({ "all", "seen", "moving", "mobile" }) do
					local asked = which ~= "all" and which or nil
					local foes, metal = before(x, z, asked)
					local text = which .. " case " .. case
					assert.same({ foes, foes > 0 and metal or 0 }, { control:MetalAt(x, z, asked) }, text)
					with = with + (foes > 0 and metal > 0 and 1 or 0)
					without = without + (foes == 0 and metal > 0 and 1 or 0)
				end
			end
			assert.is_true(with >= 50 and without >= 50)
			enemyam.STATICS[900] = nil
		end)

		it("says tower for one that covers only where the builder may stand", function()
			enemyam.STATICS[900] = {
				POS = { x = 1390, z = 100 },
				UNIT = { category = "turret", metalCost = 100, RANGE = { G = 300 } },
			}
			assert.same({ false, "tower" }, safe())
			assert.same({ false, "tower" }, safe(true))
			enemyam.STATICS[900] = nil
		end)

		it("MayFire: an enemy known but the one named, in sight, remembered or a tower (order 103)", function()
			assert.is_false(control:MayFire(1000, 100))
			enemy(1000, 200, 300)
			enemyam.LIST[1].id = 90
			world.frame = world.frame + 1
			assert.same({ true, false, false }, {
				control:MayFire(1000, 100),
				control:MayFire(1000, 100, 90),
				control:MayFire(1000 + 360, 100), -- the range and REACH_FADE
			})
			enemyam.MEMORY[95] = { metal = 200, UNIT = { RANGE = { G = 300 } }, layer = "G", x = 1000, z = 100 }
			world.frame = world.frame + 1
			assert.same({ true, true }, { control:MayFire(1000, 100, 90), control:MayFire(1000, 100, 95) })
			enemyam.LIST[1], enemyam.MEMORY[95] = nil, nil
			local UNIT_TOWER = { category = "turret", metalCost = 100, RANGE = { G = 300 } }
			enemyam.STATICS[900] = { id = 900, POS = { x = 1000, z = 100 }, UNIT = UNIT_TOWER }
			world.frame = world.frame + 1
			assert.same({ true, false }, { control:MayFire(1000, 100), control:MayFire(1000, 100, 900) })
			enemyam.STATICS[900] = nil
		end)

		it("reads the units once a frame, whoever asks", function()
			local ControlAM, reads = world.env.ControlAM, 0
			local BalanceUnits = ControlAM.BalanceUnits
			ControlAM.BalanceUnits = function(...)
				reads = reads + 1
				return BalanceUnits(...)
			end
			safe()
			control:SafeAt(UNIT, 500, 100)
			control:MetalAt(500, 500)
			control:cellUnsafe(1)
			assert.equal(1, reads)
			safe()
			assert.equal(2, reads)
		end)
	end)

	describe("the estimate of a fight", function() -- of a force of 648 at 200, 100, on the ground
		local CIRCLE, FORCE = 800, 648
		local FIGHT ---@type table
		local BLOBS ---@type table<string, table[]>

		before_each(function()
			FIGHT = world.env.ControlAM.NewFight()
			BLOBS = { STATIC = {}, G = {}, A = {}, S = {} }
			enemyam.Blobs = function(_, kind)
				return BLOBS[kind]
			end
			world.ally.alliesam.TURRET_LIST = {}
		end)

		local function enemy(x, z, threat, kind) -- a blob of the enemy of this threat on the ground
			local BLOB = {
				radius = 0,
				POS = { x = x, z = z },
				KNOWN = {
					count = 1,
					THREAT = { G = threat, A = 0, S = 0, W = 0 },
					RANGE = { G = 0, A = 0, S = 0, W = 0 },
				},
				GUESS = { THREAT = { G = 0, A = 0, S = 0, W = 0 } },
			}
			table.insert(BLOBS[kind or "G"], BLOB)
			return BLOB
		end

		local function turret(x, z, ground, air, range) -- its range (500 if nil) on the layers it hits
			range = range or 500
			local UNIT = {
				THREAT = { G = ground, A = air, S = 0, W = 0 },
				RANGE = { G = ground > 0 and range or 0, A = air > 0 and range or 0, S = 0, W = 0 },
			}
			table.insert(world.ally.alliesam.TURRET_LIST, { x = x, z = z, UNIT = UNIT })
		end

		local function estimate(force, TARGET)
			return control:Estimate(FIGHT, force, CIRCLE, "G", 200, 100, TARGET)
		end

		it("is our metal over theirs, against the blobs within the circle and their radius", function()
			local InFight = world.env.ControlAM.InFight
			assert.equal(1, FIGHT.estimate)
			local BLOB = enemy(200 + CIRCLE + 50, 100, 100)
			assert.is_false(InFight(BLOB, 200, 100, CIRCLE))
			assert.equal(math.huge, estimate(300))
			BLOB.radius = 50
			assert.is_true(InFight(BLOB, 200, 100, CIRCLE))
			assert.equal(3, estimate(300))
			assert.same({
				ours = 300,
				squad = 300,
				turrets = 0,
				enemy = 100,
				radius = CIRCLE,
				blobs = 1,
				known = 1,
				estimate = 3,
			}, FIGHT)
		end)

		it("reaches a blob with buildings by their range on the layer, on the ground with no layer", function()
			local InFight = world.env.ControlAM.InFight
			local BLOB = enemy(200 + CIRCLE + 50, 100, 100, "STATIC")
			BLOB.KNOWN.RANGE.G = 50
			assert.is_true(InFight(BLOB, 200, 100, CIRCLE))
			assert.is_true(InFight(BLOB, 200, 100, CIRCLE, "G"))
			assert.is_false(InFight(BLOB, 200, 100, CIRCLE, "A"))
			assert.equal(3, estimate(300))
		end)

		it("the mobile enemies closer to it than us, out of its circle, that hit the layer: metal, how many", function()
			local function closer(layer) -- we are at 200 + 2000
				return { control:CloserEnemies(layer or "G", CIRCLE, 2200, 100, 200, 100) }
			end
			assert.same({ 0, 0 }, closer())
			enemy(200 + 1999, 100, 100)
			enemy(200 + 2000, 100, 7) -- as far as us
			enemy(200 + 2500, 100, 7)
			enemy(200 + CIRCLE, 100, 7) -- in the fight: the estimate counts it
			enemy(200 + 1500, 100, 7, "STATIC")
			enemy(200 + 1500, 100, 0).KNOWN.THREAT.A = 50 -- it hits only the air
			assert.same({ 100, 1 }, closer())
			enemy(200 + CIRCLE + 1, 100, 30, "A")
			enemy(200, 100 + 1500, 0, "S").GUESS.THREAT.G = 20
			assert.same({ 150, 3 }, closer())
			assert.same({ 50, 1 }, closer("A"))
		end)

		it("counts the dots of the radar of a blob that hit the layer: two on the ground, 240", function()
			local BLOB = enemy(400, 100, 0)
			BLOB.KNOWN.count, BLOB.GUESS.THREAT.G = 0, 240
			assert.equal(FORCE / 240, estimate(FORCE))
			assert.same({ 240, 1, 0 }, { FIGHT.enemy, FIGHT.blobs, FIGHT.known })
			BLOB.GUESS.THREAT.G, BLOB.GUESS.THREAT.A = 0, 240 -- dots in the air: they do not hit the ground
			assert.equal(math.huge, estimate(FORCE))
		end)

		it("does not count a blob that hits only the air, nor buildings that do not shoot", function()
			enemy(400, 100, 0).KNOWN.THREAT.A = 300
			enemy(500, 100, 0, "STATIC")
			assert.equal(math.huge, estimate(FORCE))
			assert.equal(2, FIGHT.blobs)
		end)

		it("adds the metal of our turrets that reach the fight and hit the layer: not an antiair", function()
			enemy(400, 100, 324)
			turret(300, 300, 85, 0)
			turret(300, 300, 0, 80)
			turret(200 + CIRCLE + 100, 100, 440, 0) -- out of its reach
			assert.equal((FORCE + 85) / 324, estimate(FORCE))
			assert.same({ 85, FORCE }, { FIGHT.turrets, FIGHT.squad })
		end)

		it("counts our turrets by their range, not by the circle of the squad (order 95)", function()
			enemy(400, 100, 324)
			turret(300, 100, 85, 0, 99) -- in the circle, it does not reach
			assert.equal(FORCE / 324, estimate(FORCE))
			assert.equal(0, FIGHT.turrets)
			turret(200 + CIRCLE + 100, 100, 440, 0, CIRCLE + 100) -- out of the circle, it reaches
			assert.equal((FORCE + 440) / 324, estimate(FORCE))
			assert.equal(440, FIGHT.turrets)
		end)

		it("counts the target wherever it is", function()
			local TARGET = enemy(200 + 3 * CIRCLE, 100, 324)
			assert.equal(math.huge, estimate(FORCE))
			assert.equal(2, estimate(FORCE, TARGET))
		end)
	end)

	it("counts the alliances at the start: ours and the one of the enemy", function()
		assert.equal(2, control:Alliances())
	end)
end)
