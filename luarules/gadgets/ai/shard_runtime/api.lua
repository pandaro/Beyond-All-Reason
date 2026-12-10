-- The API of one AI object: a game and a map of its own, over the engine or, outside it, over shard_null
local api = {}

function api.Position()
	return { x = 0, y = 0, z = 0 }
end

---@diagnostic disable-next-line: unnecessary-if
if ShardSpringLua then
	-- it's a LuaAI inside a game archive!
	api.game = shard_include("spring_lua/game")
	api.map = shard_include("spring_lua/map")
else
	-- who knows! Load a Null non-op API
	api.game = shard_include("shard_runtime/shard_null/game")
	api.map = shard_include("shard_runtime/shard_null/map")
end

api.game.map = api.map

return api
