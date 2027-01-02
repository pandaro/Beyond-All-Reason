---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- what StaticAM keeps while nothing that it reads changed (order 157): after every event it is what it would be made from
-- nothing. Four teams of the alliance and two of the enemy, on the real AlliesAM, EnemyAM, PathGM and territory of ControlAM
local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local SIDE_X, SIDE_Z = 14, 7
local TEAMS = { 1, 2, 4, 5 }
local ENEMIES = { SgoAlly.ENEMY_TEAM, SgoAlly.ENEMY_TEAM2 }
local STARTS = { [1] = { 13, 1 }, [2] = { 13, 3 }, [4] = { 13, 5 }, [5] = { 13, 7 } }
STARTS[ENEMIES[1]], STARTS[ENEMIES[2]] = { 1, 2 }, { 1, 6 }

describe("SGO StaticAM, what it keeps", function()
	local world, ally, static, alliesam, enemyam ---@type table, table, table, table, table
	local turret, mex ---@type integer, integer

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM", SIDE_X, SIDE_Z)
		ally = world.ally
		turret, mex = world.ids.turret, world.ids.mex
		world.DEFS[turret].category, world.DEFS[turret].RANGE.G = "turret", 300
		for team, AT in pairs(STARTS) do
			world.starts[team] = world.grid.CELLS[cell(AT[1], AT[2])].POS
		end
		world.env.Spring.GetTeamList = function(allyId)
			return allyId == SgoAlly.ALLY and TEAMS or { 0, 1, 2, 3, 4, 5, 9 }
		end
		world.env.Spring.GetTeamAllyTeamID = function(team)
			return team == 9 and 5 or (team == 0 or team == 3) and 0 or SgoAlly.ALLY
		end
		alliesam:Init()
		enemyam = SgoAlly.add(world, "enemy_am", "EnemyAM")
		SgoAlly.add(world, "path_gm", "PathGM")
		world.env.VFS.Include("luarules/gadgets/ai/SGO/control_am.lua")
		local NETWORKS, LINKS = world.grid:NewDense(1), {}
		for i = 1, world.grid.gridArea do
			LINKS[i] = world.grid.NEIGHBOURS[i]
		end
		ally.mapgm.NETWORKS = { bot = NETWORKS }
		local control = setmetatable({ ai = ally, game = alliesam.game }, { __index = world.env.ControlAM })
		control.GROUNDS = { bot = { ready = true, mtype = "bot", NETWORKS = NETWORKS, LINKS = LINKS } }
		control.VERSION, control.BASES, control.POINTS = { G = 0 }, { OURS = {} }, {}
		control.TerritoryAt = function()
			return "neutral"
		end
		control.Changed = function() end
		control:initQuota()
		ally.controlam = control
		ally.ecoam = { TEAMS = {} }
		ally.damageam = { DAMAGE = { LIST = {} } }
		ally.zonesgm = {
			Zones = function()
				return {}
			end,
			ZoneAt = function()
				return 0
			end,
			CellZone = function()
				return 1
			end,
			Zone = function()
				return { kind = "land" }
			end,
			Chokes = function()
				return ally.zonesgm.CHOKES
			end,
			CHOKES = {},
		}
		for X = 3, 11, 2 do -- a choke in every row but one
			for Z = 1, SIDE_Z - 1 do
				local POS = world.grid.CELLS[cell(X, Z)].POS
				table.insert(ally.zonesgm.CHOKES, { x = POS.x, z = POS.z, width = 100 * X, a = 1 })
			end
		end
		static = SgoAlly.add(world, "static_am", "StaticAM")
		static.hits = function()
			return 0
		end
	end)

	local function layer(LAYER) -- the cells over 0
		local CELLS = {}
		for i = 1, world.grid.gridArea do
			CELLS[i] = LAYER:Get(i) > 0
		end
		return CELLS
	end

	local function sameCells(event) -- after a turn: the closed cells, the ones out of the bases, the reached, the paths
		world:turn(static)
		local GROUND = ally.controlam.GROUNDS.bot
		local again = setmetatable({}, { __index = static })
		again:initReach()
		again.shutVersion = false
		again.CLOSED, again.NEXT_CLOSED = world.grid:NewDense(), world.grid:NewDense()
		again.CLOSED_LIST, again.NEXT_CLOSED_LIST = {}, {}
		again:shutCells()
		again:closedChanged(true)
		again:freePaths(GROUND)
		again:reachFrom(GROUND)
		again:reach(GROUND)
		for _, name in ipairs({ "SHUT", "CLOSED", "REACHED" }) do
			assert.same(layer(again[name]), layer(static[name]), event .. ": " .. name)
		end
		assert.same(again.FREE, static.FREE, event .. ": the free paths")
	end

	-- at once, and after a turn: what is open in the lane of every team
	local function sameOpen(event)
		for _, when in ipairs({ "", " and a turn" }) do
			for _, asks in ipairs(TEAMS) do -- every team asks the ones of all, as TacticTM:raceOpen
				for _, team in ipairs(TEAMS) do
					for _, name in ipairs({ "OpenBreach", "OpenChokes" }) do
						local OPEN = static[name](static, team)
						local again = setmetatable({}, { __index = static })
						again:initOpen()
						local NEW = again[name](again, team)
						local text = string.format("%s%s: %s of %d, asked by %d", event, when, name, team, asks)
						assert.same({ NEW.count, NEW.free, NEW.inLane }, { OPEN.count, OPEN.free, OPEN.inLane }, text)
						for n = 1, NEW.count do
							assert.same({ NEW.X[n], NEW.Z[n] }, { OPEN.X[n], OPEN.Z[n] }, text)
							assert.equal(NEW.W and NEW.W[n], OPEN.W and OPEN.W[n], text)
						end
					end
				end
			end
			if when == "" then
				world:turn(static)
			end
		end
	end

	-- the events of the game, by name: each changes the world and tells it to the modules
	local DO = {}

	function DO.place(unitID, name, team, i, under)
		world:place(unitID, name, team, i).nanoframe = under
		alliesam:UnitCreated(world:engineUnit(unitID), world.ids[name], team)
	end

	function DO.finish(unitID)
		world.units[unitID].nanoframe = nil
		alliesam:UnitBuilt(world:engineUnit(unitID), world.ids[world.units[unitID].name], world.units[unitID].team)
	end

	function DO.die(unitID)
		alliesam:UnitDead(world:engineUnit(unitID))
		world.units[unitID] = nil
	end

	function DO.give(unitID, team)
		alliesam:UnitDead(world:engineUnit(unitID))
		world.units[unitID].team = team
		alliesam:UnitGiven(world:engineUnit(unitID), world.ids[world.units[unitID].name], team)
	end

	function DO.promise(builderID, team, i, defID)
		local POS = world.grid.CELLS[i].POS
		alliesam:Promise(team, builderID, POS.x, POS.z, 16, 16, 300, defID == turret and turret or nil, defID)
	end

	function DO.enemy(unitID, team, i)
		world:place(unitID, "mex", team, i)
		enemyam:UnitEnteredLos(unitID, team, SgoAlly.ALLY, mex)
	end

	local function events(check) -- every kind of event once, and the check after each
		local function after(event, ...)
			DO[event](...)
			check(event)
		end
		check("the start")
		after("promise", 50, 1, cell(6, 1), turret)
		after("promise", 50, 1, cell(6, 2), turret) -- at another place
		after("promise", 51, 2, cell(6, 4), mex)
		after("place", 10, "turret", 1, cell(6, 2), true)
		alliesam:Unpromise(50)
		check("the promise over")
		after("finish", 10)
		after("place", 11, "turret", 2, cell(6, 4))
		after("place", 12, "turret", 4, cell(6, 6))
		after("place", 13, "turret", 5, cell(6, 7), true)
		after("give", 11, 5)
		after("place", 20, "mex", 4, cell(7, 6)) -- the base moves over the towers
		after("place", 21, "mex", 4, cell(8, 6))
		alliesam.START_SEEN[4], alliesam.BASES[4] = true, nil
		check("the start of a base seen")
		after("die", 20)
		after("enemy", 60, ENEMIES[1], cell(4, 1))
		enemyam.DEAD[ENEMIES[2]] = true
		check("an enemy team dead")
		alliesam.DEAD[5] = true
		check("a team of ours dead")
		after("die", 10)
		alliesam.DEAD[5] = nil
		check("it is back")
		after("die", 12)
		after("die", 13)
		after("die", 11)
	end

	local function chance(steps, check) -- a game drawn by chance, and the check after every step
		local seed = 11
		local function draw(n) -- 1 to n
			seed = (seed * 137 + 187) % 65536
			return math.floor(seed / 65536 * n) + 1
		end
		for step = 1, steps do
			local unitID, team, i = 100 + draw(14), TEAMS[draw(#TEAMS)], cell(draw(SIDE_X), draw(SIDE_Z))
			local unit, kind = world.units[unitID], draw(5)
			if kind == 1 then
				DO.promise(200 + draw(4), team, i, draw(2) == 1 and turret or mex)
			elseif kind == 2 then
				alliesam:Unpromise(200 + draw(4))
			elseif not unit then
				DO.place(unitID, draw(2) == 1 and "turret" or "mex", team, i, draw(2) == 1)
			elseif kind == 3 then
				DO.give(unitID, team)
			elseif kind == 4 and unit.nanoframe then
				DO.finish(unitID)
			else
				DO.die(unitID)
			end
			check("step " .. step)
		end
	end

	describe("of the closed cells", function()
		it("is what is made from nothing, after every event", function()
			events(sameCells)
		end)

		it("is what is made from nothing, in a game drawn by chance", function()
			chance(150, sameCells)
		end)

		it("is not drawn again while no tower, no promise of one and no base changed", function()
			local drawn, walked = 0, 0
			static.shut = function(...)
				drawn = drawn + 1
				return world.env.StaticAM.shut(...)
			end
			static.InBases = function(...)
				walked = walked + 1
				return world.env.StaticAM.InBases(...)
			end
			DO.place(10, "turret", 1, cell(6, 2))
			world:turn(static)
			assert.is_true(drawn == 1 and walked > 0)
			walked = 0
			DO.promise(51, 2, cell(6, 4), mex)
			DO.place(70, "tank", 1, cell(6, 2))
			world:turn(static)
			assert.same({ 1, 0 }, { drawn, walked })
			DO.place(20, "mex", 1, cell(7, 6)) -- the base alone
			world:turn(static)
			assert.equal(1, drawn)
			assert.is_true(walked > 0)
		end)
	end)

	describe("of what is open in the lanes", function()
		it("is what is made from nothing, after every event, at once and after a turn", function()
			events(sameOpen)
		end)

		it("is what is made from nothing, in a game drawn by chance", function()
			chance(100, sameOpen)
		end)

		it("is made once for all who ask, and again when a tower, a base, a lane or the paths change", function()
			local made = 0
			static.breachPart = function(...)
				made = made + 1
				return world.env.StaticAM.breachPart(...)
			end
			local function asked() -- how many times the one of the team 1 was made, asked three times
				made = 0
				for _ = 1, 3 do
					static:OpenBreach(1)
				end
				return made / #TEAMS -- a path to the base of every team
			end
			world:turn(static)
			assert.equal(1, asked())
			assert.equal(0, asked())
			DO.place(70, "tank", 1, cell(6, 2)) -- not a tower
			assert.equal(0, asked())
			DO.promise(50, 1, cell(6, 1), turret)
			assert.equal(1, asked())
			alliesam:Unpromise(50)
			assert.equal(1, asked())
			DO.enemy(60, ENEMIES[1], cell(4, 1)) -- the lanes alone, at the next look
			assert.equal(0, asked())
			world.frame = world.frame + world.env.Schedule.STEP
			assert.equal(1, asked())
			DO.place(20, "mex", 1, cell(7, 6)) -- a base
			assert.equal(1, asked())
			static.freeStale = true
			world:turn(static)
			assert.equal(1, asked())
		end)

		it("asks the territory only where it did: with no path out of the bases nobody does", function()
			world:turn(static)
			static.FREE = {}
			ally.zonesgm.CHOKES = {}
			ally.controlam.territoryFrame = nil
			for _ = 1, 2 do
				static:OpenBreach(1)
				static:OpenChokes(1)
			end
			assert.is_nil(ally.controlam.territoryFrame)
		end)
	end)
end)
