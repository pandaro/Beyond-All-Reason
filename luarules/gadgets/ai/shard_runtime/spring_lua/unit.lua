
ShardUnit = class(function(a, id)
	a.id = id
	a.className = "unit"
	local udefid = Spring.GetUnitDefID(id)
	a.UnitDefID = udefid
	a.type = Shard:shardify_unittype(udefid)
end)

-- the type of a unit def name, nil for an unknown name
local function TypeByName(name)
	local def = UnitDefNames[name]
	return def and Shard:shardify_unittype(def.id)
end

function ShardUnit:Unit_to_id(unit)
	local gid = unit
	if type(unit) == "table" then
		if unit["id"] ~= nil then
			gid = unit.id
		else
			-- error!
			return false
		end
	end
	return gid
end

function ShardUnit:ID()
	return self.id
end

function ShardUnit:Team()
	return Spring.GetUnitTeam(self.id)
end

function ShardUnit:Radius()
	return Spring.GetUnitRadius(self.id)
end

function ShardUnit:AllyTeam()
	return Spring.GetUnitAllyTeam(self.id)
end

function ShardUnit:isNeutral()
	return Spring.GetUnitNeutral(self.id)
end

function ShardUnit:IsMine(myTeam)
	return (myTeam == self:Team())
end

function ShardUnit:IsNotMine(myTeam)
	return (myTeam ~= self:Team())
end

function ShardUnit:IsFriendly(myAllyTeam)
	return (myAllyTeam == self:AllyTeam())
end

function ShardUnit:IsEnemy(myAllyTeam)
	return (myAllyTeam ~= self:AllyTeam())
end

function ShardUnit:Stunned()
	local _, stunned = Spring.GetUnitIsStunned(self.id)
	return stunned
end

function ShardUnit:Name()
	return self.type:Name()
end

function ShardUnit:InList(unitTypeNames)
	for i, name in ipairs(unitTypeNames) do
		if name == self:Name() then
			return true
		end
		if name == self:ID() then
			return true
		end
		if name == self:Type() then
			return true
		end
	end
	return false
end

function ShardUnit:IsAlive()
	if Spring.GetUnitIsDead(self.id) == false then
		return true
	else
		return false -- cause return true for a short period and then nil
	end
end

--- The LOS state of the unit for an ally team: the raw bits unless raw is false
function ShardUnit:GetLos(allyTeamID, raw)
	if raw == nil then
		raw = true
	end
	return Spring.GetUnitLosState(self.id, allyTeamID, raw)
end

function ShardUnit:IsCloaked()
	return self:Cloaked()
end

function ShardUnit:Cloaked()
	return Spring.GetUnitIsCloaked(self.id)
end

function ShardUnit:GetUnitIsBuilding()
	return Spring.GetUnitIsBuilding(self.id)
end

function ShardUnit:GetCurrentBuildPower()
	return Spring.GetUnitCurrentBuildPower(self.id)
end

function ShardUnit:IsBlocking()
	return Spring.GetUnitBlocking(self.id)
end

function ShardUnit:CurrentStockpile()
	local numStockpiled, numStockpileQued, buildPercent = Spring.GetUnitStockpile(self.id)
	return numStockpiled, numStockpileQued, buildPercent
end

function ShardUnit:Type()
	return self.type
end

function ShardUnit:CanMove()
	return self:Type():CanMove()
end

function ShardUnit:CanDeploy()
	return self:Type():CanDeploy()
end

function ShardUnit:CanMorph()
	return self:Type():CanMorph()
end

function ShardUnit:IsBeingBuilt()
	return Spring.GetUnitIsBeingBuilt(self.id)
end

function ShardUnit:CanAssistBuilding(unit) -- IUnit* unit) -- the unit that is under construction to help with
	return true -- not sure when this would not be true in Spring
end

function ShardUnit:CanMoveWhenDeployed()
	-- what does deployed mean in the case of Spring?
	return false
end

function ShardUnit:CanFireWhenDeployed()
	return false
end

function ShardUnit:CanMorphWhenDeployed()
	return false
end

function ShardUnit:CanBuildWhenDeployed()
	return false
end

function ShardUnit:CanBuildWhenNotDeployed()
	return false
end

function ShardUnit:FactoryWait()
	local topQueue = Spring.GetFactoryCommands(self.id, 1)[1]
	if topQueue and topQueue.id ~= CMD.WAIT then
		self:SyncOrder(self.id, CMD.WAIT, { 0 }, 0)
	end
end

function ShardUnit:FactoryUnWait()
	local topQueue = Spring.GetFactoryCommands(self.id, 1)[1]
	if topQueue and topQueue.id == CMD.WAIT then
		self:SyncOrder(self.id, CMD.WAIT, { 0 }, 0)
	end
end

function ShardUnit:IsWaiting()
	local topQueue = Spring.GetFactoryCommands(self.id, 1)[1]
	if topQueue and topQueue.id == CMD.WAIT then
		return true
	end
end

function ShardUnit:getFactoryCommands()
	return Spring.GetFactoryCommands(self.id, 1)
end

function ShardUnit:GetUnitCommands(count)
	if count == 0 then
		-- to the engine a count of 0 asks for the length of the queue, a number and not a list of commands (a
		-- deprecated form, see Spring.GetUnitCommandCount): callers index the result, so they get an empty list
		Spring.Echo(self:Name(), self.id, "Get Unit Commands received 0 as parameter index")
		return {}
	end

	count = count or 1
	local currentOrder = Spring.GetUnitCommands(self.id, count)
	return currentOrder
end

function ShardUnit:Stop()
	self:SyncOrder(self.id, CMD.STOP, {}, 0)
end

function ShardUnit:Stockpile()
	self:SyncOrder(self.id, CMD.STOCKPILE, { 0 }, 0)
end

function ShardUnit:SelfDestruct()
	self:SyncOrder(self.id, CMD.SELFD, {}, 0)
end

function ShardUnit:Cloak()
	self:SyncOrder(self.id, CMD.CLOAK, { 1 }, 0)
end

function ShardUnit:UnCloak()
	self:SyncOrder(self.id, CMD.CLOAK, { 0 }, 0)
end

function ShardUnit:TurnOn()
	self:SyncOrder(self.id, CMD.ONOFF, { 1 }, 0)
end

function ShardUnit:TurnOff()
	self:SyncOrder(self.id, CMD.ONOFF, { 0 }, 0)
end

function ShardUnit:Guard(unit)
	local gid = self:Unit_to_id(unit)
	self:SyncOrder(self.id, CMD.GUARD, { gid }, 0)
end

function ShardUnit:Repair(unit)
	local gid = self:Unit_to_id(unit)
	self:SyncOrder(self.id, CMD.REPAIR, { gid }, 0)
end

function ShardUnit:DGun(p)
	return self:ManualFire(p)
end

function ShardUnit:ManualFire(p)
	self:SyncOrder(self.id, CMD.DGUN, { p.x, p.y, p.z }, 0)
end

function ShardUnit:Move(p, opts)
	local opts = opts or 0
	self:SyncOrder(self.id, CMD.MOVE, { p.x, p.y, p.z }, opts)
end

function ShardUnit:AttackMove(p)
	return self:MoveAndFire(p)
end

function ShardUnit:MoveAndFire(p)
	self:SyncOrder(self.id, CMD.FIGHT, { p.x, p.y, p.z }, 0)
end

function ShardUnit:Patrol(p)
	return self:MoveAndPatrol(p)
end

function ShardUnit:MoveAndPatrol(p)
	self:SyncOrder(self.id, CMD.PATROL, p, 0)
end

function ShardUnit:Build(t, p, f, opts) -- IUnitType*
	if type(t) == "string" then
		t = TypeByName(t)
		if t == nil then
			return
		end
	end

	opts = opts or { 0 }
	f = f or 0
	p = p or self:GetPosition()
	self:SyncOrder(self.id, -t:ID(), { p.x, p.y, p.z, f }, opts)
end

function ShardUnit:Reclaim(thing) --IMapFeature* mapFeature)
	if not thing then
		return
	end
	local gid = self:Unit_to_id(thing)
	if thing.className == "feature" then
		self:SyncOrder(self.id, CMD.RECLAIM, { gid + Game.maxUnits }, 0)
	elseif thing.className == "unit" then
		self:SyncOrder(self.id, CMD.RECLAIM, { gid }, 0)
	end
end

function ShardUnit:AreaReclaim(p, radius) --Position p, double radius)
	self:SyncOrder(self.id, CMD.RECLAIM, { p.x, p.y, p.z, radius }, 0)
end

function ShardUnit:Resurrect(thing) --IMapFeature* mapFeature)
	if not thing then
		return
	end
	local gid = self:Unit_to_id(thing)
	if thing.className == "feature" then
		self:SyncOrder(self.id, CMD.RESURRECT, { gid + Game.maxUnits }, 0)
	elseif thing.className == "unit" then
		self:SyncOrder(self.id, CMD.RESURRECT, { gid }, 0)
	end
	return false
end

function ShardUnit:AreaResurrect(p, radius) --Position p, double radius)
	self:SyncOrder(self.id, CMD.RESURRECT, { p.x, p.y, p.z, radius }, 0)
end

function ShardUnit:AttackPos(pos)
	self:SyncOrder(self.id, CMD.ATTACK, { pos.x, pos.y, pos.z }, 0)
end

function ShardUnit:Attack(unit)
	local gid = self:Unit_to_id(unit)
	self:SyncOrder(self.id, CMD.ATTACK, { gid }, 0)
end

function ShardUnit:AreaAttack(p, radius)
	self:SyncOrder(self.id, CMD.AREA_ATTACK, { p.x, p.y, p.z, radius }, 0)
end

function ShardUnit:AreaRepair(p, radius)
	self:SyncOrder(self.id, CMD.REPAIR, { p.x, p.y, p.z, radius }, 0)
end

function ShardUnit:RestoreTerrain(p, radius)
	self:SyncOrder(self.id, CMD.RESTORE, { p.x, p.y, p.z, radius }, 0)
end

function ShardUnit:Capture(unit)
	local gid = self:Unit_to_id(unit)
	self:SyncOrder(self.id, CMD.CAPTURE, { gid }, 0)
end

function ShardUnit:AreaCapture(p, radius)
	self:SyncOrder(self.id, CMD.CAPTURE, { p.x, p.y, p.z, radius }, 0)
end

function ShardUnit:HoldFire()
	self:SyncOrder(self.id, CMD.FIRE_STATE, { 0 }, 0)
end

function ShardUnit:ReturnFire()
	self:SyncOrder(self.id, CMD.FIRE_STATE, { 1 }, 0)
end

function ShardUnit:FireAtWill()
	self:SyncOrder(self.id, CMD.FIRE_STATE, { 2 }, 0)
end

function ShardUnit:HoldPosition()
	self:SyncOrder(self.id, CMD.MOVE_STATE, { 0 }, 0)
end

function ShardUnit:Manoeuvre()
	self:SyncOrder(self.id, CMD.MOVE_STATE, { 1 }, 0)
end

function ShardUnit:Roam()
	self:SyncOrder(self.id, CMD.MOVE_STATE, { 2 }, 0)
end

function ShardUnit:IdleModeFly()
	self:SyncOrder(self.id, CMD.IDLEMODE, { 0 }, 0)
end

function ShardUnit:IdleModeLand()
	self:SyncOrder(self.id, CMD.IDLEMODE, { 1 }, 0)
end

function ShardUnit:CurrentCommand()
	return Spring.GetUnitCurrentCommand(self.id)
end

function ShardUnit:GetPosition()
	local bpx, bpy, bpz = Spring.GetUnitPosition(self.id)
	if not bpx then
		return
	end
	if self.position == nil then
		self.position = {}
	end
	local position = self.position
	position.x = bpx
	position.y = bpy
	position.z = bpz

	return position
end

function ShardUnit:GetRawPos()
	local bpx, bpy, bpz = Spring.GetUnitPosition(self.id)
	return bpx, bpy, bpz
end

function ShardUnit:GetHealthParams()
	local health, maxHealth, paralyzeDamage, captureProgress, buildProgress = Spring.GetUnitHealth(self.id)
	return health, maxHealth, paralyzeDamage, captureProgress, buildProgress, health --[[@as number]] / maxHealth
end

function ShardUnit:GetHealth()
	local health = Spring.GetUnitHealth(self.id)
	return health
end

function ShardUnit:GetMaxHealth()
	local _, maxHealth = Spring.GetUnitHealth(self.id)
	return maxHealth
end

function ShardUnit:ParalysisDamage()
	local _, _, paralyzeDamage = Spring.GetUnitHealth(self.id)
	return paralyzeDamage
end

function ShardUnit:CaptureProgress()
	local _, _, _, captureProgress = Spring.GetUnitHealth(self.id)
	return captureProgress
end

function ShardUnit:BuildProgress()
	local _, buildProgress = Spring.GetUnitIsBeingBuilt(self.id)
	return buildProgress
end

function ShardUnit:WeaponCount()
	return self:Type():WeaponCount()
end

function ShardUnit:MaxWeaponsRange()
	return Spring.GetUnitMaxRange(self.id)
end

function ShardUnit:CanBuild(uType)
	if type(uType) == "string" then
		uType = TypeByName(uType)
		if uType == nil then
			return false
		end
	end
	return self:Type():CanBuild(uType)
end

--- The build facing of the unit: 0 south, 1 east, 2 north, 3 west
function ShardUnit:GetFacing()
	return Spring.GetUnitBuildFacing(self.id)
end

function ShardUnit:GetResourceUsage(idx)
	local metalMake, metalUse, energyMake, energyUse = Spring.GetUnitResources(self.id)
	local SResourceTransfer = { gameframe = Spring.GetGameFrame(), rate = 1 }
	if Shard.resourceIds[idx] == "metal" then
		SResourceTransfer.generation = metalMake
		SResourceTransfer.consumption = metalUse
	elseif Shard.resourceIds[idx] == "energy" then
		SResourceTransfer.generation = energyMake
		SResourceTransfer.consumption = energyUse
	end
	return SResourceTransfer
end

function ShardUnit:TestMoveOrder(p)
	return Spring.TestMoveOrder(self.UnitDefID, p.x, p.y, p.z, nil, nil, nil, true, true, false)
end

function ShardUnit:SyncOrder(id, cmd, params, opts)
	-- the queue of the AI that owns the unit, which is not always the AI whose game is the global one
	local owner = Shard.AIsByTeamID and Shard.AIsByTeamID[Spring.GetUnitTeam(id)]
	if owner == nil then
		Spring.Echo("Shard Warning: unit " .. tostring(id) .. " is not of an AI hosted here, order dropped")
		return false
	end
	return owner.game:GiveOrder(id, cmd, params, opts, "1-1")
end

function ShardUnit:DrawHighlight(color, label, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawAddUnit") then
		Script.LuaUI.ShardDrawAddUnit(
			self.id,
			{ color[1], color[2], color[3], color[4] },
			label,
			Spring.GetUnitTeam(self.id),
			channel
		)
	end
end

function ShardUnit:EraseHighlight(color, label, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawEraseUnit") then
		Script.LuaUI.ShardDrawEraseUnit(
			self.id,
			{ color[1], color[2], color[3], color[4] },
			label,
			Spring.GetUnitTeam(self.id),
			channel
		)
	end
end
