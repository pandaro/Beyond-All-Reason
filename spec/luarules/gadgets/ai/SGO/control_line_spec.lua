---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY = SgoAlly.ENEMY_TEAM

-- order 150 (pandaro): the line of the enemy, by the algorithm of ours (front_line.lua, control_line.lua). Our base on the
-- west, theirs on the east, both at z 640; the map 2048 x 1536
describe("SGO ControlAM, the line of the enemy", function()
	local control, enemyam, world ---@type table, table, table
	local made ---@type integer the times it was made

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", 8, 6)
		world.DEFS[world.ids.turret].category = "turret"
		world.DEFS[world.ids.flak].category = "turret"
		local ally = world.ally
		ally.alliesam = {
			MiddleBase = function()
				return 128, 640
			end,
		}
		enemyam.MiddleBase = function() -- the real one moves with every building seen
			return 1920, 640
		end
		world.env.VFS.Include("luarules/gadgets/ai/SGO/control_am.lua")
		control = setmetatable({ ai = ally }, { __index = world.env.ControlAM })
		control:initEnemyLine()
		made = 0
		local Join = world.env.FrontLine.Join
		world.env.FrontLine.Join = function(...)
			made = made + 1
			return Join(...)
		end
	end)

	local function seen(id, name, X, Z)
		world:place(id, name, ENEMY, world.grid:GridToIndex(X, Z))
		enemyam:addStatic(id, world.DEFS[world.ids[name]], ENEMY)
	end

	it("through their base, square to the way, with no building seen: behind it, on it, ahead of it toward us", function()
		assert.equal(-100, control:EnemyAhead(2020, 640))
		assert.equal(0, control:EnemyAhead(1920, 1500))
		assert.equal(920, control:EnemyAhead(1000, 100))
		assert.equal(1, made)
	end)

	it("through the extractors and the towers of the ground seen, the closest to us at their place", function()
		seen(10, "mex", 6, 2) -- 1408, 384
		seen(11, "turret", 6, 5) -- 1408, 1152
		seen(12, "mex", 8, 3) -- 1920, 640: behind the first, within 45 degrees
		assert.equal(0, control:EnemyAhead(1408, 640))
		assert.equal(-256, control:EnemyAhead(1664, 640))
		assert.equal(208, control:EnemyAhead(1200, 1400))
	end)

	it("not through a lab, nor an antiair tower", function()
		seen(10, "lab", 3, 3)
		seen(11, "flak", 3, 4)
		assert.equal(920, control:EnemyAhead(1000, 100))
	end)

	it("made again only when one of those is seen or dies, and with none when their base moves", function()
		seen(10, "mex", 6, 2)
		assert.equal(208, control:EnemyAhead(1200, 400))
		seen(11, "lab", 7, 2)
		control:EnemyAhead(1200, 400)
		enemyam:addStatic(10, world.DEFS[world.ids.mex], ENEMY) -- seen again
		control:EnemyAhead(1200, 400)
		assert.equal(1, made)
		seen(12, "mex", 5, 2)
		assert.equal(-48, control:EnemyAhead(1200, 400))
		enemyam:removeStatic(12)
		assert.equal(208, control:EnemyAhead(1200, 400))
		assert.equal(3, made)
		enemyam:removeStatic(10)
		enemyam:removeStatic(11)
		assert.equal(720, control:EnemyAhead(1200, 400))
		enemyam.MiddleBase = function()
			return 1420, 640
		end
		assert.equal(220, control:EnemyAhead(1200, 400))
		control:EnemyAhead(1300, 400)
		assert.equal(5, made)
	end)

	it("none without a base of ours", function()
		world.ally.alliesam.MiddleBase = function() end
		assert.is_nil(control:EnemyAhead(1000, 100))
	end)
end)
