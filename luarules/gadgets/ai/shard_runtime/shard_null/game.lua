local game = {}

local function EmptyResource()
	return {
		currentLevel = 0,
		storage = 0,
		pull = 0,
		income = 0,
		expense = 0,
		share = 0,
		sent = 0,
		received = 0,
	}
end

game.resources = { metal = EmptyResource(), energy = EmptyResource() }
game.resourceList = { game.resources.metal, game.resources.energy }

-- prints 'message' to ingame chat console
function game:SendToConsole(...)
	print(...)
	return true
end

function game:Frame() -- returns int/game frame number
	return 0
end

function game:IsPaused() -- if the game is paused, returns true
	return true
end

function game:GetTypeByName(typename) -- returns unittype
	return nil
end

function game:ReadFile(filename) -- returns string with file contents
	return "" -- shard_null reads no files
end

function game:FileExists(filename) -- returns boolean
	return false -- shard_null reads no files, so none exists
end

function game:DrawDisplay(onOff) -- shows the AI's debug drawings; nothing to show outside the engine
	return false
end

-- orders go nowhere outside the engine
function game:GiveOrder(id, cmd, params, options, method, timeout)
	return false
end

function game:GetTeamID()
	return 0
end

function game:GetAllyTeamID()
	return 0
end

function game:GetEnemies()
	return {}
end

function game:GetUnits()
	return {}
end

function game:GetFriendlies()
	return {}
end

function game:GameName() -- returns the shortname of this game
	return "nullgame"
end

function game:AddMarker(position, label) -- adds a marker
	return false
end

function game:GetResource(idx) --  returns a Resource object
	return self.resourceList[idx]
end

function game:GetResourceCount() -- return the number of resources
	return 2
end

function game:GetResourceByName(name) -- returns a Resource object, takes the name of the resource
	return self.resources[name]
end

---@param teamID integer?
---@return TeamStats? stats always nil: there is no engine to keep a history
function game:GetTeamStats(teamID)
	return nil
end

function game:GetUnitByID(unit_id) -- returns a Shard unit when given an engine unit ID number
	return
end

function game:GetResources() -- returns a table of Resource objects, takes the name of the resource
	return self.resourceList
end

return game
