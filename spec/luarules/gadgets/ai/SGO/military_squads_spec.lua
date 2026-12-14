---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_squads.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD

describe("SGO military_squads", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
	end)

	-- a forming squad of n armpw (54 each) and the armwar given (270 each), at 100, 100
	local function squad(n, wars)
		local list = M.army(n)
		for _ = 1, wars or 0 do
			list[#list + 1] = M.unit("armwar")
		end
		return M.squadOf(list[1]), list
	end

	describe("the split", function()
		it("splitUnfit takes out the units that do not fit, whatever they cost", function()
			local SQUAD = squad(2, 1)
			local REST = militarytm.squadstm:splitUnfit(SQUAD, function(behaviour)
				return behaviour.UNIT.name == "armpw"
			end)
			assert.same({ 2, 108, 1, "armwar" }, { #SQUAD.MEMBERS, SQUAD.force, #REST.MEMBERS, REST.UNIT.name })
			assert.is_nil(militarytm.squadstm:splitUnfit(SQUAD, function()
				return true
			end))
		end)

		it("keepUnits keeps the dearest, the others to REST", function()
			local SQUAD = squad(3, 1)
			local REST = militarytm.squadstm:keepUnits(SQUAD, 2, nil)
			assert.same({ 2, 324, 2, 108 }, { #SQUAD.MEMBERS, SQUAD.force, #REST.MEMBERS, REST.force })
			assert.equal("armwar", SQUAD.MEMBERS[1].UNIT.name)
			assert.equal(REST, militarytm.squadstm:keepUnits(SQUAD, 1, REST))
			assert.equal(3, #REST.MEMBERS)
		end)

		-- order 23 (decision 84): no walk home, the rest merges at once in the squad that forms (goBack)
		it("placeRest: the squad that forms if the one that split formed and none forms now, else into it", function()
			local SQUAD = squad(4)
			local REST = militarytm.squadstm:keepUnits(SQUAD, 2, nil)
			militarytm.FORMING.bot = nil
			militarytm.squadstm:placeRest(REST, true)
			assert.equal(REST, militarytm.FORMING.bot)
			local OTHER = militarytm.squadstm:keepUnits(SQUAD, 1, nil)
			militarytm.squadstm:placeRest(OTHER, true) -- one forms already: it merges there
			assert.same({ REST, 3 }, { militarytm.FORMING.bot, #REST.MEMBERS })
			militarytm.squadstm:placeRest(nil, true) -- nothing to place
		end)
	end)

	describe("one attack, one squad", function()
		local LEAD, SQUAD ---@type table, table

		before_each(function()
			LEAD = squad(2)
			local MISSION = M.mission(50, 2000, 2000)
			militarytm:assign(LEAD, MISSION)
			SQUAD = squad(1)
			local Choose = MISSION.Choose
			MISSION.Choose = function(tm, ...) -- as chooseAttack: the attacks there have a lead
				tm.LEAD = LEAD
				return Choose(tm, ...)
			end
			militarytm:assign(SQUAD, MISSION)
		end)

		it("assign: the squad goes to the goal of its lead, active, joining it", function()
			assert.same(
				{ "active", LEAD.MISSION, LEAD, 2000 },
				{ SQUAD.state, SQUAD.MISSION, SQUAD.joining, SQUAD.GOAL.x }
			)
			assert.is_nil(militarytm.FORMING.bot)
		end)

		it("JoinNow: one squad within JOIN_REACH of the lead, or at the goal; apart, it goes on", function()
			SQUAD.centreX, LEAD.centreX = 0, 1000
			assert.is_false(militarytm:JoinNow(SQUAD))
			SQUAD.arrived = true
			assert.is_true(militarytm:JoinNow(SQUAD))
			assert.same({ true, 3, 1 }, { SQUAD.gone, #LEAD.MEMBERS, militarytm.counts.joined })
		end)

		it("JoinNow: a lead gone or on another goal is let go", function()
			LEAD.GOAL.blobId, LEAD.GOAL.cell = 7, 7
			assert.is_false(militarytm:JoinNow(SQUAD))
			assert.is_false(SQUAD.joining)
		end)
	end)

	describe("the support", function()
		it("without an active squad goes to the rally point, once; then guards the first unit of one", function()
			local radar = M.unit("armmark", 900, 600)
			assert.same({ true, false, true }, { radar.support, radar.attached, radar.waiting })
			assert.equal(1, #militarytm.SUPPORTS)
			local moves = #M.ordersOf(CMD.MOVE)
			militarytm.squadstm:supportWaits(radar, 900, 600)
			assert.equal(moves, #M.ordersOf(CMD.MOVE)) -- once
			local SQUAD = squad(2)
			militarytm:assign(SQUAD, M.mission(100, 2000, 2000))
			militarytm.squadstm:attach(radar)
			assert.same({ SQUAD, SQUAD.MEMBERS[1], false }, { radar.attached, radar.guarded, radar.waiting })
			assert.equal(CMD.GUARD, world.orders[#world.orders].commands[1])
		end)

		it("removeSupport takes it out of the list", function()
			local radar = M.unit("armmark")
			militarytm.squadstm:removeSupport(radar)
			assert.same({ 0, false, false }, { #militarytm.SUPPORTS, radar.attached, radar.guarded })
		end)

		it(
			"mayFollow: not a raid, a patrol of the air, a bombing; an antiair not an attack that planes did not hit",
			function()
				local radar, aa = M.unit("armmark"), M.unit("armjeth")
				local SQUAD = squad(2)
				assert.is_false(militarytm.squadstm:mayFollow(radar, SQUAD)) -- forming
				local MISSION = M.mission(100, 2000, 2000)
				militarytm:assign(SQUAD, MISSION)
				assert.is_true(militarytm.squadstm:mayFollow(radar, SQUAD))
				assert.is_true(militarytm.squadstm:mayFollow(aa, SQUAD)) -- not an attack
				for _, name in ipairs({ "airpatrol", "bomb" }) do -- the raid is off (decision 83): no mission raid
					MISSION.unfollowed = militarytm.MISSIONS[name].unfollowed
					assert.is_false(militarytm.squadstm:mayFollow(radar, SQUAD))
				end
				MISSION.unfollowed, MISSION.aaWhenHit = nil, militarytm.MISSIONS.attack.aaWhenHit
				assert.is_false(militarytm.squadstm:mayFollow(aa, SQUAD))
			end
		)
	end)
end)
