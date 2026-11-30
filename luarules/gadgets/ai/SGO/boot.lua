-- outside the engine, shard_null gives the runtime, a null game and map, and the AI's shard_include
local ShardNull = nil
if not ShardSpringLua then
	ShardNull = require("shard_runtime/shard_null/boot")
	ShardNull.SetAIFolder("SGO")
end

shard_include("ai")

if ShardSpringLua then
	---@diagnostic disable-next-line: call-non-callable
	return SGO()
else
	---@diagnostic disable-next-line: call-non-callable
	ai = SGO()
	---@diagnostic disable-next-line: need-check-nil
	ShardNull.Start(ai, "SGO")
end
