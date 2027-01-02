---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, LAND, DEEP = SgoAlly.ENEMY_TEAM, SgoAlly.LAND, SgoAlly.DEEP
local gas = SgoAlly.gas

describe("SGO AlliesAM", function()
	local alliesam ---@type table
	local world ---@type table

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
	end)

	local function round() -- a turn for each of teams 1 and 2
		world:turn(alliesam)
		world:turn(alliesam)
	end

	-- the metal by cell that the drawing makes
	local function ally(i)
		alliesam:countUnits()
		return alliesam.ALLY:GetMarked(i)
	end

	it("is an ally module named alliesam", function()
		assert.same({ "AlliesAM", "alliesam", "ally" }, { alliesam:Name(), alliesam:internalName(), alliesam:Scope() })
	end)

	it("does a step every Schedule.STEP frames, whatever the period of its turns", function()
		assert.equal(57, world.env.Schedule.STEP) -- a turn of the 8v8 before the calendar
		local stepsAt = SgoAlly.stepsAt
		assert.same({ 1, 1, 1 }, stepsAt(world, alliesam, { 0, 57, 114 })) -- the 8v8 before the calendar: as then
		assert.same({ 0, 0, 0, 1, 0, 0, 0, 1 }, stepsAt(world, alliesam, { 129, 144, 159, 174, 189, 204, 219, 234 }))
		assert.same({ 2, 3, 3 }, stepsAt(world, alliesam, { 384, 534, 684 })) -- every 150 frames
	end)

	describe("the metal by cell, for the drawing", function()
		it("only while the drawing is on, and nothing old when it is on again (order 128)", function()
			local drawn = {}
			alliesam.map = { EraseAll = function() end }
			alliesam.ai.gridgm.DrawCell = function(_, _, i)
				drawn[#drawn + 1] = i
			end
			world:place(10, "tank", 1, LAND)
			round()
			assert.same({ {}, {} }, { alliesam.ALLY.LIST, drawn })
			alliesam.drawDebug = true
			round()
			assert.same({ { LAND }, { LAND } }, { alliesam.ALLY.LIST, drawn })
			alliesam.drawDebug = false
			world:place(10, "tank", 1, 5)
			round()
			alliesam.drawDebug = true
			alliesam:DrawDebug()
			assert.same({ { 5 }, { LAND, 5 } }, { alliesam.ALLY.LIST, drawn })
		end)

		it("counts armed and unarmed, mobile and immobile apart, by layer", function()
			world:place(10, "tank", 1, LAND)
			world:place(11, "con", 1, LAND)
			world:place(12, "plane", 1, LAND)
			world:place(13, "turret", 1, LAND)
			world:place(14, "lab", 1, LAND)
			world:place(15, "sub", 1, DEEP)
			round()

			local CELL = ally(LAND)
			assert.same({ 100, 80, 0 }, gas(CELL.ARMED))
			assert.same({ 60, 0, 0 }, gas(CELL.UNARMED))
			assert.same({ 300, 0, 0 }, gas(CELL.TURRETS))
			assert.same({ 700, 0, 0 }, gas(CELL.BUILDINGS))
			assert.same({ 0, 0, 200 }, gas(ally(DEEP).ARMED))
		end)

		it("counts layer X by the water of the cell", function()
			world:place(10, "amphibious", 1, LAND)
			world:place(11, "amphibious", 1, DEEP)
			world:place(12, "mex", 1, DEEP)
			round()

			assert.same({ 150, 0, 0 }, gas(ally(LAND).ARMED))
			assert.same({ 0, 0, 150 }, gas(ally(DEEP).ARMED))
			assert.same({ 0, 0, 50 }, gas(ally(DEEP).BUILDINGS))
		end)

		it("of all the teams of the alliance, without the enemies", function()
			world:place(10, "tank", 1, LAND)
			world:place(11, "tank", 2, LAND)
			world:place(12, "con", 2, 5)
			world:place(13, "tank", ENEMY, LAND)
			round()

			assert.same({ 200, 0, 0 }, gas(ally(LAND).ARMED))
			assert.same({ 60, 0, 0 }, gas(ally(5).UNARMED))
		end)

		it("skips what is being built, the hats and what is out of the map", function()
			world:place(10, "lab", 1, LAND).nanoframe = true
			world:place(11, "hat", 1, LAND)
			world:place(12, "plane", 1, LAND).z = 5000
			round()

			assert.is_nil(ally(LAND))
			assert.same({}, alliesam.ALLY.LIST)
		end)
	end)

	describe("the turrets", function()
		before_each(function() -- what the cover is told, in world.calls
			for _, method in ipairs({ "AddTurret", "RemoveTurret" }) do
				alliesam[method] = function(_, CARD)
					world.calls[#world.calls + 1] = { method, CARD.UNIT.name, CARD.INDEX }
				end
			end
		end)

		local function roundCalls() -- what the cover was told in a round
			world.calls = {}
			round()
			return world.calls
		end

		it("tells the cover a turret with no event once, at the count of its team, of any of the alliance", function()
			world:place(10, "turret", 1, LAND)
			world:place(11, "flak", 2, 5)
			world:turn(alliesam)
			assert.same({ { "AddTurret", "turret", LAND } }, world.calls)

			world:turn(alliesam)
			assert.same({ { "AddTurret", "turret", LAND }, { "AddTurret", "flak", 5 } }, world.calls)
			assert.same({}, roundCalls())
			assert.same({}, roundCalls())
		end)

		-- order 125
		it("tells a turret at the event that finishes, gives, takes or kills it, once, and not at the count", function()
			local turret = world.ids.turret
			local function told(event, teamId) -- what the cover was told by the event, nothing by the round after it
				world.calls = {}
				alliesam[event](alliesam, world:engineUnit(10), turret, teamId)
				local calls = world.calls
				if event == "UnitDead" then -- taken by nobody yet, or dead: the engine does not count it
					world.units[10] = nil
				end
				assert.same({}, roundCalls())
				return calls
			end
			local ADDED, REMOVED = { { "AddTurret", "turret", LAND } }, { { "RemoveTurret", "turret", LAND } }
			world:place(10, "turret", 1, LAND).nanoframe = true
			assert.same({}, told("UnitCreated", 1))
			world.units[10].nanoframe = nil
			assert.same(ADDED, told("UnitBuilt", 1))
			assert.same(REMOVED, told("UnitDead", 1))
			world:place(10, "turret", 2, LAND)
			assert.same(ADDED, told("UnitGiven", 2))
			assert.same(REMOVED, told("UnitDead", 2))
			world:place(10, "turret", 1, LAND)
			assert.same(ADDED, told("UnitBuilt", 1)) -- its creation went unheard
		end)

		it("tells only the immobile armed ones that are built, in the map, and ours", function()
			for unitID, name in ipairs({ "tank", "con", "lab", "mex", "hat" }) do
				world:place(unitID, name, 1, LAND)
			end
			world:place(10, "turret", 1, LAND).nanoframe = true
			world:place(11, "turret", 1, LAND).x = -50
			world:place(12, "turret", ENEMY, LAND)
			assert.same({}, roundCalls())

			world.units[10].nanoframe = nil
			assert.same({ { "AddTurret", "turret", LAND } }, roundCalls())
		end)

		it("tells a turret gone with no event at the end of the round, and forgets it", function()
			for unitID = 10, 13 do
				world:place(unitID, "turret", 1, unitID - 5)
			end
			round()
			world.units[11], world.units[13] = nil, nil

			assert.same({ { "RemoveTurret", "turret", 8 }, { "RemoveTurret", "turret", 6 } }, roundCalls())
			assert.equal(2, #alliesam.TURRET_LIST)
			assert.same({ true, true }, { alliesam:Unit(10) ~= nil, alliesam:Unit(11).dead })
			assert.same({}, roundCalls())
		end)

		it("adds again a turret that comes back, and not one that changes team in the alliance", function()
			world:place(10, "turret", 1, LAND)
			world:place(11, "turret", 1, 5)
			round()
			world.units[10] = nil
			round()
			world:place(10, "turret", 1, LAND)
			world.units[11].team = 2

			assert.same({ { "AddTurret", "turret", LAND } }, roundCalls())
		end)

		it("takes another unit with the ID of a dead turret for another turret", function()
			world:place(10, "turret", 1, LAND)
			round()
			world:place(10, "flak", 1, LAND)
			assert.same({ { "RemoveTurret", "turret", LAND }, { "AddTurret", "flak", LAND } }, roundCalls())

			world.calls = {}
			alliesam:UnitDead(world:engineUnit(10)) -- the same type in another place: the events tell it
			world:place(10, "flak", 1, 5)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.flak, 1)
			assert.same({ { "RemoveTurret", "flak", LAND }, { "AddTurret", "flak", 5 } }, world.calls)
			assert.equal("flak", alliesam:Unit(10).UNIT.name)
			assert.same({}, roundCalls())
		end)
	end)

	describe("the register", function()
		local function ids(LIST) -- the unit IDs of a list of cards, in order
			local IDS = {}
			for n, CARD in ipairs(LIST) do
				IDS[n] = CARD.id
			end
			table.sort(IDS)
			return IDS
		end

		it("a unit created, finished, dead: its card, in the lists of its team, then out", function()
			world:place(10, "turret", 1, LAND).nanoframe = true
			alliesam:UnitCreated(world:engineUnit(10), world.ids.turret, 1)
			local CARD = alliesam:Unit(10)
			assert.same(
				{ 10, 1, "turret", false, false },
				{ CARD.id, CARD.team, CARD.UNIT.name, CARD.finished, CARD.given }
			)
			assert.same({ world.units[10].x, world.units[10].z, LAND }, { CARD.x, CARD.z, CARD.INDEX })
			assert.same({ { 10 }, { 10 }, { 10 }, {} }, {
				ids(alliesam:List(1, "BUILDING")),
				ids(alliesam:List(1, "ARMED")),
				ids(alliesam:List(1, "UNFINISHED")),
				ids(alliesam.TURRET_LIST),
			})
			assert.same({ { 10 }, {} }, { ids(alliesam.AT[LAND] or {}), ids(alliesam:List(2, "BUILDING")) })
			world.units[10].nanoframe = nil
			alliesam:UnitBuilt(world:engineUnit(10), world.ids.turret, 1)
			assert.same(
				{ true, {}, { 10 } },
				{ CARD.finished, ids(alliesam:List(1, "UNFINISHED")), ids(alliesam.TURRET_LIST) }
			)
			alliesam:UnitDead(world:engineUnit(10))
			world.units[10] = nil
			assert.same({ true, {}, {}, {} }, {
				alliesam:Unit(10).dead,
				ids(alliesam:List(1, "BUILDING")),
				ids(alliesam.AT[LAND] or {}),
				ids(alliesam.TURRET_LIST),
			})
			world:turn(alliesam) -- the modules of the team heard of it: the card is gone
			assert.is_nil(alliesam:Unit(10))
		end)

		-- order 145, S3
		describe("the start of a team of ours", function()
			local function born(unitID, team, i) -- a commander of the team, in the middle of the cell i
				local unit = world:place(unitID, "commander", team, i)
				alliesam:UnitCreated(world:engineUnit(unitID), world.ids.commander, team)
				return unit
			end

			local function again(frame, ffa) -- the module made again with the engine's starts at 5, 5
				world.starts, world.frame = { { x = 5, z = 5 }, { x = 5, z = 5 } }, frame
				world.env.BAR = { Utilities = { Gametype = {
					IsFFA = function()
						return ffa
					end,
				} } }
				alliesam:Init()
			end

			it("is where its first commander is born, not where the engine says", function()
				again(0, false)
				local unit = born(10, 1, LAND)
				local x, z = unit.x, unit.z
				born(11, 1, LAND + 2)
				assert.same({ x, z }, { alliesam:Start(1) })
				assert.same({ x, z }, { alliesam:Base(1) })
				assert.same({ 5, 5 }, { alliesam:Start(2) }) -- no commander yet
			end)

			it("is the one of the engine for a commander that comes later", function()
				again(900, false)
				born(10, 1, LAND)
				assert.same({ 5, 5 }, { alliesam:Start(1) })
			end)

			it("is not known with more than two alliances till its commander is there, late too", function()
				again(900, true)
				assert.is_nil(alliesam:Start(1))
				local unit = born(10, 1, LAND)
				assert.same({ unit.x, unit.z }, { alliesam:Start(1) })
			end)
		end)

		-- order 102: its own start is seen at the first turn
		it("an unarmed building makes the base of its team, from its start on, till it dies or is given", function()
			alliesam.STARTS[1], alliesam.STARTS[2] = { x = 5, z = 5 }, { x = 7, z = 7 }
			alliesam.BASES = {}
			world.inLos = function()
				return true
			end
			world:turn(alliesam)
			assert.same({ 5, 5, 7, 7 }, { (alliesam:Base(1)), (select(2, alliesam:Base(1))), alliesam:Base(2) })
			world:place(10, "mex", 1, LAND).nanoframe = true
			alliesam:UnitCreated(world:engineUnit(10), world.ids.mex, 1)
			world:place(11, "turret", 1, LAND + 1)
			alliesam:UnitCreated(world:engineUnit(11), world.ids.turret, 1)
			local X, Z = world.units[10].x, world.units[10].z
			assert.same({ X, Z }, { alliesam:Base(1) })
			world.units[10].team = 2
			alliesam:UnitGiven(world:engineUnit(10), world.ids.mex, 2)
			assert.same({ 5, 5 }, { alliesam:Base(1) })
			assert.same({ X, Z }, { alliesam:Base(2) })
			alliesam:UnitDead(world:engineUnit(10))
			assert.same({ 7, 7 }, { alliesam:Base(2) })
		end)

		it("lists by the category of ArmyGM, and only the teams of the alliance", function()
			world:place(10, "mex", 1, LAND)
			world:place(11, "mex", 2, LAND)
			world:place(12, "tank", 1, 5)
			world:place(13, "mex", ENEMY, LAND)
			for unitID = 10, 13 do
				local unit = world.units[unitID]
				alliesam:UnitCreated(world:engineUnit(unitID), world.ids[unit.name], unit.team)
			end
			assert.same({ { 10 }, { 11 }, { 12 }, { 10, 11 } }, {
				ids(alliesam:List(1, "mex")),
				ids(alliesam:List(2, "mex")),
				ids(alliesam:List(1, "attack")),
				ids(alliesam.AT[LAND] or {}),
			})
			assert.same({ nil, nil }, { alliesam:Unit(13), alliesam:Unit(12).x })
		end)

		it("InBase: within BASE_REACH of the base of that team; true without a base", function()
			local reach = world.env.Toolbox.BASE_REACH
			alliesam.STARTS[1], alliesam.STARTS[2] = { x = 0, z = 0 }, nil
			assert.same({ true, false, true }, {
				alliesam:InBase(1, reach, 0),
				alliesam:InBase(1, reach + 1, 0),
				alliesam:InBase(2, reach + 1, 0),
			})
			alliesam.STARTS[2], alliesam.BASES[2] = { x = reach + 1, z = 0 }, nil
			assert.is_true(alliesam:InBase(2, reach + 1, 0))
			assert.is_false(alliesam:InBase(2, 0, 0))
		end)

		it("has a place in range on a layer: of a tower of the team, built or under way", function()
			world.DEFS[world.ids.turret].category = "turret"
			world:place(10, "turret", 1, LAND).nanoframe = true
			alliesam:UnitCreated(world:engineUnit(10), world.ids.turret, 1)
			local x, z = world.units[10].x, world.units[10].z
			assert.same({ true, false, false, false }, {
				alliesam:TeamCovers(1, "G", x + 500, z),
				alliesam:TeamCovers(1, "G", x + 501, z),
				alliesam:TeamCovers(1, "A", x, z),
				alliesam:TeamCovers(2, "G", x, z),
			})
		end)

		it("has finished a building of the team with a key, on a layer; no more once it is dead", function()
			world.DEFS[world.ids.turret].category = "turret"
			world:place(10, "turret", 1, LAND)
			world:place(11, "turret", 2, LAND).nanoframe = true
			for unitID = 10, 11 do
				alliesam:UnitCreated(world:engineUnit(unitID), world.ids.turret, unitID - 9)
			end
			assert.same({ true, true, false, false, false }, {
				alliesam:HasFinished(1, "turret"),
				alliesam:HasFinished(1, "turret", "G"),
				alliesam:HasFinished(1, "turret", "A"),
				alliesam:HasFinished(1, "factory"),
				alliesam:HasFinished(2, "turret"), -- under way
			})
			alliesam:UnitDead(world:engineUnit(10))
			assert.is_false(alliesam:HasFinished(1, "turret"))
		end)

		it("has a fusion of a kind finished and alive: of the team, of that kind, not under way", function()
			local fusion = world.ids.turret
			world.DEFS[fusion].category, world.DEFS[fusion].name = "fusion", "corfus" -- of any side
			world:place(10, "turret", 1, LAND)
			world:place(11, "turret", 2, LAND).nanoframe = true
			for unitID = 10, 11 do
				alliesam:UnitCreated(world:engineUnit(unitID), fusion, unitID - 9)
			end
			assert.same({ true, false, false }, {
				alliesam:FusionAlive(1, "fusion"),
				alliesam:FusionAlive(1, "afusion"),
				alliesam:FusionAlive(2, "fusion"),
			})
			alliesam:UnitDead(world:engineUnit(10))
			assert.is_false(alliesam:FusionAlive(1, "fusion"))
		end)

		it("has the place of the nano turrets: the highest lab, else one under way, else the one given", function()
			local function centre(teamId, x, z)
				return { alliesam:NanoCentre(teamId, x, z) }
			end
			local function at(unitID)
				local CARD = alliesam:Unit(unitID)
				return { CARD.x, CARD.z, true }
			end
			local function add(unitID, name, teamId, i, under)
				world:place(unitID, name, teamId, i).nanoframe = under
				alliesam:UnitCreated(world:engineUnit(unitID), world.ids[name], teamId)
			end
			world.DEFS[world.ids.lab].category = "factory"
			world.DEFS[world.ids.silo].category = "factory" -- of level 2
			assert.same({ 70, 80, false }, centre(1, 70, 80))
			assert.same({ nil, nil, false }, centre(1))
			add(10, "silo", 1, LAND, true)
			assert.same(at(10), centre(1, 70, 80)) -- under way, the only one
			add(11, "lab", 1, 5)
			assert.same(at(11), centre(1, 70, 80)) -- finished, of a lower level
			add(12, "silo", 1, 7)
			add(13, "silo", 1, 3)
			assert.same(at(12), centre(1, 70, 80)) -- of two of a level the first
			assert.same({ 70, 80, false }, centre(2, 70, 80)) -- of another team
		end)

		it("has the distance of the closest nano turret finished of the team; -1 without one", function()
			world.DEFS[world.ids.nano].category = "nano"
			world:place(10, "nano", 1, LAND)
			world:place(11, "nano", 1, 5).nanoframe = true
			for unitID = 10, 11 do
				alliesam:UnitCreated(world:engineUnit(unitID), world.ids.nano, 1)
			end
			local CARD, UNDER = alliesam:Unit(10), alliesam:Unit(11)
			assert.near(5, alliesam:NanoDistance(1, CARD.x + 3, CARD.z + 4), 1e-9)
			assert.is_true(alliesam:NanoDistance(1, UNDER.x, UNDER.z) > 0) -- under way: the other one
			assert.equal(-1, alliesam:NanoDistance(2, CARD.x, CARD.z))
		end)

		it("a unit given, finished or not: it came from another team", function()
			world:place(10, "lab", 1, LAND)
			world:place(11, "nano", 1, 5).nanoframe = true
			alliesam:UnitGiven(world:engineUnit(10), world.ids.lab, 1, 2)
			alliesam:UnitGiven(world:engineUnit(11), world.ids.nano, 1, ENEMY)
			assert.same({ true, true }, { alliesam:Unit(10).given, alliesam:Unit(10).finished })
			assert.same({ true, false }, { alliesam:Unit(11).given, alliesam:Unit(11).finished })
			world:place(12, "lab", 1, 6)
			alliesam:UnitCreated(world:engineUnit(12), world.ids.lab, 1)
			assert.is_false(alliesam:Unit(12).given)
		end)

		it("a unit there whole at its creation: resurrected, nobody built it (order 128)", function()
			world:place(10, "lab", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.lab, 1)
			alliesam:UnitBuilt(world:engineUnit(10), world.ids.lab, 1)
			world:place(11, "nano", 1, 5).nanoframe = true
			alliesam:UnitCreated(world:engineUnit(11), world.ids.nano, 1)
			world.units[11].nanoframe = nil
			alliesam:UnitBuilt(world:engineUnit(11), world.ids.nano, 1)
			assert.same({ true, true }, { alliesam:Unit(10).finished, alliesam:Unit(11).finished })
			assert.same({ true, false }, { alliesam:Unit(10).whole, alliesam:Unit(11).whole })
		end)

		it("a unit of a team without events: its card at the count of its team", function()
			world:place(10, "turret", 2, LAND)
			world:place(11, "tank", 2, LAND).nanoframe = true
			world:turn(alliesam) -- team 1
			assert.is_nil(alliesam:Unit(10))
			world:turn(alliesam) -- team 2
			assert.same({ true, false }, { alliesam:Unit(10).finished, alliesam:Unit(11).finished })
			world.units[11].nanoframe = nil
			round()
			assert.is_true(alliesam:Unit(11).finished)
		end)

		it("a unit gone without an event: its card goes at the end of the round that did not find it", function()
			world:place(10, "turret", 2, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.turret, 2)
			round()
			world.units[10] = nil
			world:turn(alliesam)
			assert.is_false(alliesam:Unit(10).dead)
			world:turn(alliesam)
			assert.is_true(alliesam:Unit(10).dead)
			assert.same({}, ids(alliesam:List(2, "BUILDING")))
		end)

		it("a unit just dead that the engine still gives: no new card at the count, one for a live unit", function()
			local unit = world:place(10, "turret", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.turret, 1)
			unit.dead = true
			alliesam:UnitDead(world:engineUnit(10))
			round()
			assert.is_nil(alliesam:Unit(10))
			assert.same({}, alliesam:List(1, "ARMED"))
			assert.is_nil(ally(LAND))

			world.units[10] = nil
			world:place(10, "turret", 1, LAND)
			round()
			assert.is_false(alliesam:Unit(10).dead)
		end)

		it("an ID that comes back for another unit with no event: a new card", function()
			world:place(10, "turret", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.turret, 1)
			local OLD = alliesam:Unit(10)
			world:place(10, "mex", 1, 5)
			world:turn(alliesam)
			local CARD = alliesam:Unit(10)
			assert.same({ true, "mex", 5 }, { OLD.dead, CARD.UNIT.name, CARD.INDEX })
			assert.same({ { 10 }, {} }, { ids(alliesam:List(1, "mex")), ids(alliesam:List(1, "ARMED")) })
		end)

		-- order 95, 28e: for the shot of the dgun
		describe("our metal in the strip of a shot", function()
			local x, z ---@type number, number the place of the shot

			before_each(function()
				local POS = world.grid.CELLS[LAND].POS
				x, z = POS.x, POS.z
			end)

			local function unit(unitID, name, teamId, dx, dz) -- its card made there, dx, dz from the shot
				local UNIT = world:place(unitID, name, teamId, LAND)
				UNIT.x, UNIT.z = x + dx, z + dz
				alliesam:UnitCreated(world:engineUnit(unitID), world.ids[name], teamId)
				return UNIT
			end

			it("Near: in the circle, a building by its card, a mobile unit where it is now, not skipID", function()
				unit(10, "commander", 1, 0, 0)
				local tower = unit(11, "turret", 1, 100, 0) -- 300, on the edge
				world.DEFS[world.ids.mex].xsize, world.DEFS[world.ids.mex].zsize = 8, 8
				local mex = unit(12, "mex", 2, 0, 0) -- out of it by 1, with its side
				local halfX = alliesam:Unit(12).halfX
				assert.is_true(halfX > 0)
				alliesam:Unit(12).x, mex.x = x + 101 + halfX, x + 101 + halfX
				local tank = unit(13, "tank", 2, 500, 0) -- 100
				assert.equal(1, alliesam:Near(x, z, 100, 10))
				assert.same({ x + 100, z, 300 }, { alliesam.NEAR_X[1], alliesam.NEAR_Z[1], alliesam.NEAR_M[1] })
				tower.x, tank.x, tank.z = x + 500, x, z + 60
				assert.equal(2, alliesam:Near(x, z, 100, 10))
				assert.same({ x, z + 60, 100 }, { alliesam.NEAR_X[2], alliesam.NEAR_Z[2], alliesam.NEAR_M[2] })
				assert.equal(3, alliesam:Near(x, z, 100))
				world.units[13] = nil -- the engine gives no place
				assert.equal(1, alliesam:Near(x, z, 100, 10))
			end)

			it("StripMetal: as long as the range and half wide on each side, not behind", function()
				local tank = unit(13, "tank", 1, 0, 0)
				local function strip(dx, dz, toX) -- its metal, with the tank dx, dz from the shot
					tank.x, tank.z = x + dx, z + dz
					return alliesam:StripMetal(alliesam:Near(x, z, 1000), x, z, x + toX, z, 250, 18)
				end
				assert.same({ 100, 100, 0 }, { strip(50, 18, 100), strip(50, -18, 100), strip(50, 19, 100) })
				assert.same({ 100, 0 }, { strip(250, 0, 100), strip(251, 0, 100) }) -- past the target too
				assert.same({ 100, 0, 100 }, { strip(0, 0, 100), strip(-1, 0, 100), strip(-1, 0, -100) })
				assert.same({ 100, 0 }, { strip(50, 0, 0), strip(0, 50, 0) }) -- the target there: along x
			end)

			-- order 145, S1
			it("StripMetal: a building counts if the strip touches its footprint, its middle out of it too", function()
				world.DEFS[world.ids.lab].xsize, world.DEFS[world.ids.lab].zsize = 12, 8 -- 48 by 32 on each side
				local LAB = world.DEFS[world.ids.lab]
				unit(14, "lab", 1, 0, 0)
				local CARD = alliesam:Unit(14)
				local function strip(dx, dz, toX, toZ)
					CARD.x, CARD.z = x + dx, z + dz
					local near = alliesam:Near(x, z, 268)
					return alliesam:StripMetal(near, x, z, x + toX, z + toZ, 250, 18)
				end
				local metal = LAB.metalCost
				assert.same(
					{ metal, metal, 0 },
					{ strip(100, 0, 100, 0), strip(100, 49, 100, 0), strip(100, 51, 100, 0) }
				)
				assert.same({ metal, 0 }, { strip(297, 0, 100, 0), strip(299, 0, 100, 0) })
				assert.same({ metal, 0 }, { strip(-47, 0, 100, 0), strip(-49, 0, 100, 0) })
				-- a shot along the diagonal: 18 and (48 + 32) / sqrt(2) from the line, 74.6
				assert.same({ metal, 0 }, { strip(152, 48, 100, 100), strip(154, 46, 100, 100) })
			end)
		end)

		it("reads the place of a building once, of a mobile unit never, and none at the counts (order 128)", function()
			world:place(10, "turret", 1, LAND)
			world:place(11, "tank", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.turret, 1)
			alliesam:UnitCreated(world:engineUnit(11), world.ids.tank, 1)
			for _ = 1, 3 do
				round()
			end
			assert.same({ 1, 0 }, { world.positionReads[10], world.positionReads[11] or 0 })
		end)

		it("the footprint of a building as it faces", function()
			world.DEFS[world.ids.lab].xsize, world.DEFS[world.ids.lab].zsize = 6, 4
			world:place(10, "lab", 1, LAND)
			world:place(11, "lab", 1, 5).facing = 1
			alliesam:UnitCreated(world:engineUnit(10), world.ids.lab, 1)
			alliesam:UnitCreated(world:engineUnit(11), world.ids.lab, 1)
			local A, B = alliesam:Unit(10), alliesam:Unit(11)
			assert.same({ 24, 16, 16, 24 }, { A.halfX, A.halfZ, B.halfX, B.halfZ })
			assert.same({ 10, 11 }, ids(alliesam.LAB_LIST))
		end)

		it(
			"BuildingOn: a building of the alliance under a footprint, in its cell or the next ones, until it dies",
			function()
				world.DEFS[world.ids.lab].xsize, world.DEFS[world.ids.lab].zsize = 6, 4 -- 24 and 16 elmos from the middle
				local POS = world.grid.CELLS[LAND].POS
				world:place(10, "lab", 2, LAND).nanoframe = true
				alliesam:UnitCreated(world:engineUnit(10), world.ids.lab, 2)
				assert.is_nil(alliesam:BuildingOn(POS.x + 32, POS.z, 8, 8)) -- side by side
				assert.equal(10, alliesam:BuildingOn(POS.x + 31, POS.z, 8, 8).id)
				assert.equal(10, alliesam:BuildingOn(POS.x, POS.z + 23, 8, 8).id)
				local size = world.grid.gridSize -- from the next cell to the east
				assert.equal(10, alliesam:BuildingOn(POS.x + size / 2 + 4, POS.z, size / 2 - 8 + 4, 8).id)
				assert.is_nil(alliesam:BuildingOn(-100, POS.z, 8, 8)) -- out of the map
				assert.is_nil(alliesam:BuildingOn(POS.x, POS.z, 0, 0, 2)) -- not of the team 2
				assert.equal(10, alliesam:BuildingOn(POS.x, POS.z, 0, 0, 1).id)
				alliesam:UnitDead(world:engineUnit(10))
				assert.is_nil(alliesam:BuildingOn(POS.x, POS.z, 8, 8))
			end
		)

		it("PromiseOn: a place promised to a builder of another team, until it is not, one for a builder", function()
			local POS = world.grid.CELLS[LAND].POS
			alliesam:Promise(2, 50, POS.x, POS.z, 16, 16)
			assert.equal(50, alliesam:PromiseOn(POS.x + 31, POS.z, 16, 16, 1).builder)
			assert.is_nil(alliesam:PromiseOn(POS.x + 32, POS.z, 16, 16, 1)) -- side by side
			assert.is_nil(alliesam:PromiseOn(POS.x, POS.z, 16, 16, 2)) -- of the team that asks
			alliesam:Promise(2, 50, POS.x + 200, POS.z, 16, 16) -- another place: the first is free
			assert.is_nil(alliesam:PromiseOn(POS.x, POS.z, 16, 16, 1))
			assert.equal(50, alliesam:PromiseOn(POS.x + 200, POS.z, 0, 0, 1).builder)
			alliesam:Unpromise(50)
			alliesam:Unpromise(50)
			assert.is_nil(alliesam:PromiseOn(POS.x + 200, POS.z, 0, 0, 1))
		end)

		it("PromiseOn with a frame: only a promise to a builder that arrives by then", function()
			local POS = world.grid.CELLS[LAND].POS
			alliesam:Promise(2, 50, POS.x, POS.z, 16, 16, 300)
			assert.equal(50, alliesam:PromiseOn(POS.x, POS.z, 16, 16, 1, 300).builder)
			assert.is_nil(alliesam:PromiseOn(POS.x, POS.z, 16, 16, 1, 299))
		end)

		it("keeps in the promise the tower that the builder goes to make, until it ends", function()
			local POS, OF = world.grid.CELLS[LAND].POS, alliesam.PROMISE_OF
			alliesam:Promise(2, 50, POS.x, POS.z, 16, 16, 300, 7)
			assert.same({ 7, POS.x, POS.z }, { OF[50].tower, OF[50].x, OF[50].z })
			alliesam:Promise(2, 50, POS.x, POS.z, 16, 16, 300) -- not a tower
			assert.is_nil(OF[50].tower)
			alliesam:Unpromise(50)
			assert.is_nil(OF[50])
			world:place(51, "con", 2, LAND)
			alliesam:UnitCreated(world:engineUnit(51), world.ids.con, 2)
			alliesam:Promise(2, 51, POS.x, POS.z, 16, 16, 300, 7)
			alliesam:UnitDead(world:engineUnit(51))
			assert.is_nil(OF[51])
		end)

		it("Planned: a tower that a builder of the team goes to make, until its promise ends", function()
			local POS, turret, mex = world.grid.CELLS[LAND].POS, world.ids.turret, world.ids.mex
			local function planned(teamId, layer, apart)
				return alliesam:Planned(teamId, layer, POS.x + apart, POS.z)
			end
			assert.is_false(planned(2, "G", 0))
			alliesam:Promise(2, 50, POS.x, POS.z, 16, 16, 300, turret, turret)
			assert.same({ true, false }, { planned(2, "G", 500), planned(2, "G", 501) }) -- its range is 500
			assert.is_false(planned(2, "A", 0)) -- a layer that it does not hit
			assert.is_false(planned(1, "G", 0)) -- of another team
			alliesam:Unpromise(50)
			assert.is_false(planned(2, "G", 0))
			alliesam:Promise(2, 50, POS.x, POS.z, 16, 16, 300, nil, mex) -- not a tower
			assert.same({ false, mex }, { planned(2, "G", 0), alliesam.PROMISE_OF[50].defID })
		end)

		it("ends the promise of a builder that dies or changes team, if its team does not", function()
			local POS = world.grid.CELLS[LAND].POS
			world:place(50, "con", 2, LAND)
			alliesam:UnitCreated(world:engineUnit(50), world.ids.con, 2)
			alliesam:Promise(2, 50, POS.x, POS.z, 16, 16)
			alliesam:UnitDead(world:engineUnit(50))
			assert.is_nil(alliesam:PromiseOn(POS.x, POS.z, 16, 16, 1))
			world:place(51, "con", 2, LAND)
			alliesam:UnitCreated(world:engineUnit(51), world.ids.con, 2)
			alliesam:Promise(2, 51, POS.x, POS.z, 16, 16)
			world.units[51].team = 1
			alliesam:UnitGiven(world:engineUnit(51), world.ids.con, 1)
			assert.is_nil(alliesam:PromiseOn(POS.x, POS.z, 16, 16, 1))
		end)

		describe("the flight of a builder", function()
			local function fled(unitID)
				return { alliesam:Fled(unitID), { alliesam:FledFrom(unitID) } }
			end

			before_each(function()
				world:place(50, "con", 2, LAND)
				alliesam:UnitCreated(world:engineUnit(50), world.ids.con, 2)
			end)

			it("on its card, until it is over", function()
				assert.same({ false, {} }, fled(50))
				alliesam:SetFled(2, 50, world.ids.con, 300, 400, 90)
				assert.same({ true, { 300, 400, 90 } }, fled(50))
				alliesam:FledOver(50)
				assert.same({ false, {} }, fled(50))
				alliesam:FledOver(99) -- no card: nothing
				assert.same({ false, {} }, fled(99))
			end)

			it("read from the card of a dead one until the next turn, then gone with it", function()
				alliesam:SetFled(2, 50, world.ids.con, 300, 400, 90)
				alliesam:UnitDead(world:engineUnit(50))
				world.units[50] = nil
				assert.is_true(alliesam:Unit(50).dead)
				assert.same({ true, { 300, 400, 90 } }, fled(50))
				world:turn(alliesam)
				assert.is_nil(alliesam:Unit(50))
				assert.same({ false, {} }, fled(50))
			end)

			it("not of the team that the builder is given to", function()
				alliesam:SetFled(2, 50, world.ids.con, 300, 400, 90)
				alliesam:UnitDead(world:engineUnit(50))
				world.units[50].team = 1
				alliesam:UnitGiven(world:engineUnit(50), world.ids.con, 1, 2)
				assert.same({ 1, false }, { alliesam:Unit(50).team, alliesam:Unit(50).dead })
				assert.same({ false, {} }, fled(50))
			end)

			it("makes the card of a unit that has none", function()
				world:place(51, "con", 2, LAND)
				assert.is_nil(alliesam:Unit(51))
				alliesam:SetFled(2, 51, world.ids.con, 300, 400, 90)
				assert.equal(2, alliesam:Unit(51).team)
				assert.same({ true, { 300, 400, 90 } }, fled(51))
			end)
		end)

		it("keeps one list of the labs, that who asks PathGM for a road gives it as it is", function()
			local LIST = alliesam.LAB_LIST
			world:place(10, "lab", 2, LAND).nanoframe = true
			alliesam:UnitCreated(world:engineUnit(10), world.ids.lab, 2)
			assert.same({ 10 }, ids(LIST))
			alliesam:UnitDead(world:engineUnit(10))
			assert.same({}, ids(LIST))
		end)
	end)

	it("draws only when asked, once a round", function()
		world:place(10, "tank", 1, LAND)
		round()
		assert.same({}, world.drawings)

		alliesam.drawDebug = true
		round()
		assert.same({ "EraseAll", 6 }, world.drawings[1])
		assert.equal(2, #world.drawings)
	end)

	describe("the players", function()
		before_each(function()
			world.env.DebugGM.LINES.event = true
		end)

		local function kinds()
			local KINDS = {}
			for _, EVENT in ipairs(SgoAlly.events(world)) do
				KINDS[#KINDS + 1] = EVENT.kind .. " " .. EVENT.team
			end
			return KINDS
		end

		-- order 95: without a unit alive; pandaro, 24 December: without a mobile unit, builder or army, nor a lab
		it("a team without a mobile unit nor a lab is dead, from the first turn, until it has one again", function()
			world:place(20, "con", 1, LAND) -- a builder is enough
			world:place(21, "tank", 2, LAND)
			world.units[21].dead = true
			for unitID, name in pairs({ [22] = "turret", [23] = "mex", [24] = "nano", [25] = "hat" }) do
				world:place(unitID, name, 2, LAND) -- no building but a lab keeps it alive
			end
			world.frame = 1
			alliesam:Update()
			assert.same({ [2] = true }, alliesam.DEAD)
			world:place(26, "lab", 2, LAND)
			alliesam:Update()
			assert.same({}, alliesam.DEAD)
			world.units[26].dead = true
			alliesam:Update()
			assert.same({ [2] = true }, alliesam.DEAD)
			world.units[21].dead = nil -- one given to it
			alliesam:Update()
			assert.same({}, alliesam.DEAD)
			world.units[20].dead = true -- our builder: of the type asked first, gone
			world:place(27, "turret", 1, LAND)
			alliesam:Update()
			assert.same({ [1] = true }, alliesam.DEAD)
		end)

		it("follows the labs and the economy of the allies from their events", function()
			world:place(10, "lab", 2, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.lab, 2)
			alliesam:UnitBuilt(world:engineUnit(10), world.ids.lab, 2)
			world:place(11, "fusion", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(11), world.ids.fusion, 1)
			world:place(12, "tank", ENEMY, LAND)
			alliesam:UnitCreated(world:engineUnit(12), world.ids.tank, ENEMY)

			assert.same({ "lab 2", "lab 2", "tier 1", "class 1", "eco 1" }, kinds())
			assert.same({ "finished", 1 }, { alliesam.SHOWN[2].LABS.bot1.state, alliesam.SHOWN[2].LABS.bot1.alive })
			assert.same({ 2, 1 }, { alliesam:Player(1).level, alliesam.SHOWN[1].ECO.fusion })
			assert.is_nil(alliesam:Player(ENEMY))

			alliesam:UnitDead(world:engineUnit(11))
			assert.equal(0, alliesam.SHOWN[1].ECO.fusion)
		end)

		it("takes a lab given finished as it came: finished, with no event of a start", function()
			world:place(10, "lab", 2, LAND)
			alliesam:UnitGiven(world:engineUnit(10), world.ids.lab, 2, 1)

			assert.same({ "lab 2" }, kinds())
			assert.equal("kind=bot level=1 state=finished", SgoAlly.events(world)[1].text)
			assert.same({ "finished", 1 }, { alliesam.SHOWN[2].LABS.bot1.state, alliesam.SHOWN[2].LABS.bot1.alive })
		end)

		local function build(unitID, name, team) -- created and finished
			world:place(unitID, name, team, LAND)
			alliesam:UnitCreated(world:engineUnit(unitID), world.ids[name], team)
			alliesam:UnitBuilt(world:engineUnit(unitID), world.ids[name], team)
		end

		local function tiers()
			local TIERS = {}
			for _, EVENT in ipairs(SgoAlly.events(world)) do
				if EVENT.kind == "energyTier" then
					TIERS[#TIERS + 1] = EVENT.team .. ":" .. EVENT.text:match("tier=(%d+)$")
				end
			end
			return TIERS
		end

		it("puts every player in an absolute tier of its energy, that doubles from ENERGY_FIRST", function()
			build(10, "fusion", 1)
			build(11, "fusion", 2)
			build(12, "fusion", 2)
			build(13, "fusion", 2)

			assert.same({ 1, 3 }, { alliesam.SHOWN[1].energyTier, alliesam.SHOWN[2].energyTier })
			assert.same({ 750, 2250 }, { alliesam.SHOWN[1].energy, alliesam.SHOWN[2].energy })
			assert.same({ "1:1", "2:1", "2:2", "2:3" }, tiers())

			alliesam:UnitDead(world:engineUnit(13))
			alliesam:UnitDead(world:engineUnit(12))
			alliesam:UnitDead(world:engineUnit(11))
			assert.same({ 1, 0 }, { alliesam.SHOWN[1].energyTier, alliesam.SHOWN[2].energyTier })
			assert.same({ "2:2", "2:1", "2:0" }, { tiers()[5], tiers()[6], tiers()[7] })
		end)

		it("counts the tiers from 500, and compares no player in tier 0", function()
			local Players = world.env.Players
			assert.same({ 0, 1, 1, 2, 4, 5 }, {
				Players.TierOf(499),
				Players.TierOf(500),
				Players.TierOf(999),
				Players.TierOf(1000),
				Players.TierOf(4000),
				Players.TierOf(8000),
			})
		end)

		it("writes a line for every event only with the mod option sgo_event_lines", function()
			world.env.DebugGM.LINES.event = false
			build(10, "lab", 1)
			assert.same({}, world.echoes)

			SgoAlly.MOD_OPTIONS = { sgo_event_lines = "1" }
			local loud, loudWorld = SgoAlly.new("allies_am", "AlliesAM")
			SgoAlly.MOD_OPTIONS = {}
			loudWorld:place(10, "lab", 1, LAND)
			loud:UnitCreated(loudWorld:engineUnit(10), loudWorld.ids.lab, 1)
			assert.matches("^%[SGO event%] lab team 1 ally=1 frame=0 ", loudWorld.echoes[1])
		end)

		it("tells where a unit of a new class is", function()
			world:place(10, "flak", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.flak, 1)

			local POS = world.grid.CELLS[LAND].POS
			local text = string.format("class=antiair name=flak x=%.4g z=%.4g", POS.x, POS.z)
			assert.equal(text, SgoAlly.events(world)[1].text)
		end)

		it("puts an enemy in a tier of the energy of its buildings seen", function()
			local enemyam = SgoAlly.add(world, "enemy_am", "EnemyAM")
			world.env.DebugGM.LINES.event = true -- the file of EnemyAM read debug_gm.lua again
			world:place(20, "fusion", ENEMY, LAND)
			enemyam:UnitEnteredLos(20, ENEMY, SgoAlly.ALLY, world.ids.fusion)

			assert.same({ 0, 1 }, { alliesam.SHOWN[1].energyTier, enemyam.SHOWN[ENEMY].energyTier })
		end)
	end)
end)
