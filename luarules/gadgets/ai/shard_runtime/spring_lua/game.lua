---@class ShardGame
---@field ai table the object whose game this is, set by its Init
---@field warnedNoOutbox boolean?
---@field resources table<string, table> the table of each resource, refilled at each call
---@field resourceList table[] metal and energy, for GetResources
local game = {}

game.resources = { metal = {}, energy = {} }
game.resourceList = { game.resources.metal, game.resources.energy }

-- prints 'message' to ingame chat console
function game:SendToConsole(...)
	Spring.Echo(...)
	return true
end

function game:Frame() -- returns int/game frame number
	return Spring.GetGameFrame() -- Spring Gadget API
end

function game:IsPaused() -- if the game is paused, returns true
	local _, _, paused = Spring.GetGameSpeed()
	return paused
end

function game:GetTypeByName(typename) -- returns unittype
	if not UnitDefNames[typename] then
		Spring.Echo('shard: debug: could not find "' .. typename .. '" in UnitDefNames')
		return nil
	end
	local def = UnitDefNames[typename] --[[@as table]]
	return Shard:shardify_unittype(def.id)
end

function game:GetUnitLos(id, bitmask)
	if bitmask == nil then
		bitmask = true
	end
	return Spring.GetUnitLosState(id, self.ai.allyId, bitmask)
end

function game:ReadFile(filename) -- returns string with file contents
	return VFS.LoadFile(filename)
end

function game:FileExists(filename) -- returns boolean
	return VFS.FileExists(filename)
end

function game:GetTeamID()
	return self.ai.id
end

function game:GetAllyTeamID()
	return self.ai.allyId
end

function game:getUnitsInCylinder(pos, range)
	return Spring.GetUnitsInCylinder(pos.x, pos.z, range)
end

function game:GetTeamUnitDefCount(team, unitDef)
	return Spring.GetTeamUnitDefCount(team, unitDef)
end

function game:GetTeamUnitsByDefs(team, unitDef)
	return Spring.GetTeamUnitsByDefs(team, unitDef)
end

function game:GetUnitSeparation(Id1, Id2, d2d, surface)
	return Spring.GetUnitSeparation(Id1, Id2, d2d, surface)
end

function game:GetEnemies()
	local ev = self.ai.enemyUnitIds
	if not ev then
		return {}
	end
	local e = {}
	local n = 0
	for uID, _ in pairs(ev) do
		n = n + 1
		e[n] = Shard:shardify_unit(uID)
	end
	return e
end

function game:GetUnits()
	local uv = self.ai.ownUnitIds
	if not uv then
		return {}
	end
	local u = {}
	local n = 0
	for uID, _ in pairs(uv) do
		n = n + 1
		u[n] = Shard:shardify_unit(uID)
	end
	return u
end

function game:GetFriendlies()
	local fv = self.ai.friendlyUnitIds
	if not fv then
		return {}
	end
	local f = {}
	local n = 0
	for uID, _ in pairs(fv) do
		n = n + 1
		f[n] = Shard:shardify_unit(uID)
	end
	return f
end

function game:GameName() -- returns the shortname of this game
	return Game.gameShortName
end

function game:AddMarker(position, label) -- adds a marker
	Spring.MarkerAddPoint(position.x, position.y, position.z, label)
	return true
end
function game:DrawDisplay(onOff)
	self.ai.drawDebug = onOff
	if Script.LuaUI("ShardDrawDisplay") then
		Script.LuaUI.ShardDrawDisplay(onOff)
	end
end

--- The resources of this AI's team: the field names are the engine's (Spring.GetTeamResources)
--
-- The table of a resource is filled again and handed back at the next call for that resource: copy a number to
-- keep it. Nil for an unknown name and for an object without a team (ally, global).
---@param name string "metal" or "energy"
---@return table?
function game:GetResourceByName(name)
	local teamID = self.ai.id
	local resource = self.resources[name]
	if resource == nil and type(name) == "string" then
		name = string.lower(name)
		resource = self.resources[name]
	end
	if teamID == nil or resource == nil then
		return nil
	end
	local currentLevel, storage, pull, income, expense, share, sent, received =
		Spring.GetTeamResources(teamID, name --[[@as ResourceName]])
	resource.currentLevel = currentLevel
	resource.storage = storage
	resource.pull = pull
	resource.income = income
	resource.expense = expense
	resource.share = share
	resource.sent = sent
	resource.received = received
	return resource
end

--- The resource at idx of Shard.resourceIds (1 metal, 2 energy), as GetResourceByName
---@param idx integer
---@return table?
function game:GetResource(idx)
	return self:GetResourceByName(Shard.resourceIds[idx])
end

function game:GetResourceCount() -- return the number of resources
	return 2
end

--- The last sample of the engine's statistics history of a team, with its totals since the start of the game.
--- A call allocates the engine's tables: not for every frame.
---@param teamID integer? the team of this AI when omitted
---@return TeamStats? stats nil when there is no sample, or for an object with no team and no teamID
function game:GetTeamStats(teamID)
	teamID = teamID or self.ai.id
	if teamID == nil then
		return nil
	end
	-- not Spring.GetTeamUnitStats, which gives only six unit counts
	local count = Spring.GetTeamStatsHistory(teamID) --[[@as integer?]]
	if count == nil or count < 1 then
		return nil
	end
	local history = Spring.GetTeamStatsHistory(teamID, count)
	return history and history[1]
end

function game:GetUnitByID(unit_id) -- returns a Shard unit when given an engine unit ID number
	return Shard:shardify_unit(unit_id)
end

local function warnOrders(game, text)
	if game.ai ~= nil then
		game.ai:Warn(text)
	else
		Spring.Echo("Shard Warning: " .. text)
	end
end

-- The i-th entry of an optional array argument.
local function arrayEntry(array, i)
	if type(array) == "table" then
		return array[i]
	end
	return nil
end

-- The timeout of the command at `i`: its entry of an array, or the one value given for them all.
local function timeoutEntry(timeout, i)
	if type(timeout) == "table" then
		return timeout[i]
	end
	return timeout
end

--- Queues orders in the outbox of this AI, with the methods of STAI's Tool:GiveOrder
--
-- '1-1': one command to one unit: id, cmd, params and options of the command
-- '2-1': commands to one unit: id, then arrays cmd, params and options with an entry per command; they stay together
-- '1-2': one command to units: an array of ids, then cmd, params and options as in '1-1'; one record in the message
-- '2-2': a command each to units: arrays id, cmd, params and options; id[i] gets cmd[i], params[i] and options[i]
--        as Spring.GiveOrderArrayToUnitArray(units, commands, true) did, up to the shorter of id and cmd
--
-- params: nil, a number, an array of numbers or a position table; options: a CMD.OPT_* mask or an array of names
--
-- timeout: nil, or the game frame, absolute as in the engine, after which a mobile unit drops the order and goes
-- on with its queue; with '2-1' and '2-2' one for all or an array with an entry per command
--
-- A call travels in one message of at most 20 records: '2-1' takes at most 20 commands, '1-2' at most 5100 units
-- (records of 255); a larger call is dropped whole, with a warning
--
-- @return boolean whether every order was queued
function game:GiveOrder(id, cmd, params, options, method, timeout)
	local outbox = self.ai and self.ai.outbox ---@type ShardOutbox?
	if outbox == nil then
		if not self.warnedNoOutbox then
			self.warnedNoOutbox = true
			warnOrders(self, "no outbox for this AI: its orders are dropped")
		end
		return false
	end
	if method == "1-1" then
		return outbox:Queue(id, cmd, params, options, timeout)
	elseif method == "2-1" then
		if type(cmd) ~= "table" or (params ~= nil and type(params) ~= "table") or type(options) == "number" then
			warnOrders(self, "GiveOrder '2-1' takes arrays of commands, params and options; orders dropped")
			return false
		end
		outbox:BeginGroup()
		for i = 1, #cmd do
			outbox:Queue(id, cmd[i], arrayEntry(params, i), arrayEntry(options, i), timeoutEntry(timeout, i))
		end
		return outbox:EndGroup()
	elseif method == "1-2" then
		if type(id) ~= "table" or type(cmd) ~= "number" then
			warnOrders(self, "GiveOrder '1-2' takes an array of units and one command; orders dropped")
			return false
		end
		return outbox:QueueGroup(id, cmd, params, options, timeout)
	elseif method == "2-2" then
		if
			type(id) ~= "table"
			or type(cmd) ~= "table"
			or (params ~= nil and type(params) ~= "table")
			or type(options) == "number"
		then
			warnOrders(self, "GiveOrder '2-2' takes arrays of units, commands, params and options; orders dropped")
			return false
		end
		local queued = true
		for i = 1, math.min(#id, #cmd) do
			local frameLimit = timeoutEntry(timeout, i)
			queued = outbox:Queue(id[i], cmd[i], arrayEntry(params, i), arrayEntry(options, i), frameLimit) and queued
		end
		return queued
	end
	warnOrders(self, "GiveOrder: unknown method " .. tostring(method))
	return false
end

function game:Pause() -- pauses the game
	Spring.SendCommands("pause")
end

--- Metal and energy, as GetResourceByName; the list is the same table at every call
---@return table[]?
function game:GetResources()
	if self:GetResourceByName("metal") == nil then
		return nil
	end
	self:GetResourceByName("energy")
	return self.resourceList
end

return game
