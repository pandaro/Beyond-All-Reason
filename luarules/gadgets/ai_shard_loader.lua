local gadget = gadget ---@type Gadget

function gadget:GetInfo()
	return {
		name = "Shard AI Loader",
		desc = "Shard by AF for Spring Lua",
		author = "eronoobos, based on gadget by raaar, and original AI by AF, maintained by Pandaro(bio)",
		date = "November 2026",
		license = "GNU GPL, v2 or later",
		layer = 999999,
		enabled = true,
	}
end

-- Loader of the Lua AIs written for the Shard runtime (luarules/gadgets/ai/<AI name>/boot.lua).
-- The AIs run only on the client that hosts their ally team; the synced side registers that host in the
-- public team rules param "aiHostPlayer" and relays the binary order messages of shard_runtime/ordercodec.lua,
-- only from the host of a team and only for units of that team.

local spEcho = Spring.Echo
local spGetTeamLuaAI = Spring.GetTeamLuaAI
local spGetGameFrame = Spring.GetGameFrame
local teamList = Spring.GetTeamList()

local AI_PATH = "luarules/gadgets/ai/"
local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime"
local LOADER_PATH = RUNTIME_PATH .. "/loader/"

local OrderCodec = VFS.Include(RUNTIME_PATH .. "/ordercodec.lua")

-- teams whose Lua AI has a Shard boot.lua
local aiTeams = {}
local shardEnabled = false

for i = 1, #teamList do
	local luaAI = spGetTeamLuaAI(teamList[i])
	if type(luaAI) == "string" and luaAI ~= "" and VFS.FileExists(AI_PATH .. luaAI .. "/boot.lua") then
		aiTeams[teamList[i]] = luaAI
		shardEnabled = true
	end
end

if not shardEnabled then
	spEcho("[AI Loader] ShardLua bot Deactivated!")
	return false
end

-- unit IDs travel as U16 in the order messages, below the value that marks a group
---@diagnostic disable-next-line: unnecessary-if
if Game.maxUnits > OrderCodec.GROUP_UNIT then
	spEcho("[AI Loader] Game.maxUnits does not fit the order format: ShardLua bot Deactivated!")
	return false
end

spEcho("[AI Loader] ShardLua bot Activated!")

if gadgetHandler:IsSyncedCode() then
	-- SYNCED CODE: host registry and order relay. No AI code runs here.

	local Relay = VFS.Include(LOADER_PATH .. "relay.lua")
	local Hosts = VFS.Include(LOADER_PATH .. "hosts.lua")
	Hosts.Setup(aiTeams, teamList, Relay.ForgetTeam)
	local Admission = VFS.Include(LOADER_PATH .. "admission.lua")
	Relay.Setup(Hosts.HostOf, Admission.Admitted(aiTeams))

	function gadget:Initialize()
		-- before the game starts players may still be connecting: keep the hosts chosen in the lobby
		Hosts.Register(nil, spGetGameFrame() > 0)
	end

	function gadget:GameStart()
		Hosts.Register(nil, true)
	end

	function gadget:PlayerRemoved(playerID, reason)
		Hosts.Register(playerID, true)
	end

	function gadget:RecvLuaMsg(msg, playerID)
		return Relay.Receive(msg, playerID)
	end

	function gadget:Shutdown()
		spEcho("Shard AI sync gadget shutdown")
		Relay.WriteCounters()
	end
else
	-- UNSYNCED CODE: the AIs, only on the client that hosts them

	local MemStats = VFS.Include(LOADER_PATH .. "memstats.lua")
	local Timers = VFS.Include(LOADER_PATH .. "timers.lua")
	local TeamStats = VFS.Include(LOADER_PATH .. "teamstats.lua")
	TeamStats.Setup(teamList)
	-- read by shardai.lua and unit.lua around their calls into modules and behaviours
	---@diagnostic disable-next-line: global-in-non-module
	ShardTimers = Timers
	local UnitRegistry = VFS.Include(LOADER_PATH .. "unitregistry.lua")
	local Delivery = VFS.Include(LOADER_PATH .. "delivery.lua")
	local Scheduler = VFS.Include(LOADER_PATH .. "scheduler.lua")
	local Types = VFS.Include(LOADER_PATH .. "types.lua")
	local Lifecycle = VFS.Include(LOADER_PATH .. "lifecycle.lua")
	Types.Setup({
		gadget = gadget,
		aiTeams = aiTeams,
		teamList = teamList,
		aiPath = AI_PATH,
		runtimePath = RUNTIME_PATH,
		Delivery = Delivery,
		UnitRegistry = UnitRegistry,
		Scheduler = Scheduler,
	})
	Lifecycle.Setup({
		gadget = gadget,
		aiTeams = aiTeams,
		teamList = teamList,
		Types = Types,
		Delivery = Delivery,
		UnitRegistry = UnitRegistry,
		Scheduler = Scheduler,
		MemStats = MemStats,
	})
	Scheduler.Setup({ Delivery = Delivery })

	-- the functions of every frame and every unit event
	local IsHosting = Lifecycle.IsHosting
	local StartAIsOnce = Lifecycle.StartAIsOnce
	local FlushOrders = Lifecycle.FlushOrders
	local UpdateAll = Delivery.UpdateAll
	local RunScheduledTurn = Scheduler.RunScheduledTurn
	local NextBehaviourTurn = Scheduler.NextBehaviourTurn
	local DeliverToShared = Delivery.DeliverToShared
	local DeliverToOwner = Delivery.DeliverToOwner
	local DeliverToAll = Delivery.DeliverToAll
	local DeliverSight = Delivery.DeliverSight
	local AddToUnitTables = UnitRegistry.AddToUnitTables
	local RemoveFromUnitTables = UnitRegistry.RemoveFromUnitTables
	local UnitDied = UnitRegistry.UnitDied
	local ExpireDeadUnits = UnitRegistry.ExpireDeadUnits
	local BeginMemoryFrame = MemStats.BeginFrame
	local EndMemoryFrame = MemStats.EndFrame
	local SafetyNet = MemStats.SafetyNet
	local ReportTeamStats = TeamStats.GameFrame

	function gadget:Initialize()
		spEcho("Looking for AIs")
		gadgetHandler:AddSyncAction("shard_host", Lifecycle.HostChanged)
		gadgetHandler:AddSyncAction("shard_relay_rejected", Lifecycle.RelayRejected)
		Lifecycle.AddHostedAIs()
		if not IsHosting() then
			spEcho("[AI Loader] no AI hosted on this client")
			return
		end
		Lifecycle.CatchUpAfterReload()
	end

	function gadget:GameStart()
		if IsHosting() then
			Lifecycle.StartAIs()
		end
	end

	function gadget:GameFrame(n)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		BeginMemoryFrame()
		NextBehaviourTurn()
		UpdateAll()
		RunScheduledTurn()
		SafetyNet(n)
		FlushOrders(n)
		ExpireDeadUnits(n)
		EndMemoryFrame(n)
		ReportTeamStats(n)
	end

	function gadget:UnitCreated(unitId, unitDefId, teamId, builderId)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		AddToUnitTables(unitId, teamId)
		-- an ID neither valid nor cached has no unit (Shard:shardify_unit): such an event reaches no AI
		local unit = Shard:shardify_unit(unitId)
		if unit == nil then
			return
		end
		DeliverToShared("UnitCreated", unit, unitDefId, teamId, builderId)
		DeliverToOwner(teamId, "UnitCreated", unit, unitDefId, teamId, builderId)
	end

	function gadget:UnitFinished(unitId, unitDefId, teamId)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		local unit = Shard:shardify_unit(unitId)
		if unit == nil then
			return
		end
		-- AIBase:UnitBuilt turns it into MyUnitBuilt, FriendlyUnitBuilt, EnemyUnitBuilt or NeutralUnitBuilt
		DeliverToAll("UnitBuilt", unit, unitDefId, teamId)
	end

	function gadget:UnitDestroyed(unitId, unitDefId, teamId, attackerId, attackerDefId, attackerTeamId)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		local unit = Shard:shardify_unit(unitId)
		if unit ~= nil then
			DeliverToAll("UnitDead", unit)
		end
		RemoveFromUnitTables(unitId)
		if unit ~= nil then
			-- kept a while, with its type and name, for the events that still name it, then dropped
			UnitDied(unitId, unit, spGetGameFrame())
		end
	end

	function gadget:UnitDamaged(
		unitId,
		unitDefId,
		unitTeamId,
		damage,
		paralyzer,
		weaponDefId,
		projectileId,
		attackerId,
		attackerDefId,
		attackerTeamId
	)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		local unit = Shard:shardify_unit(unitId)
		if unit == nil then
			return
		end
		local attacker = Shard:shardify_unit(attackerId)
		local damageObj = Shard:shardify_damage(damage, weaponDefId, paralyzer)
		DeliverToAll("UnitDamaged", unit, attacker, damageObj)
	end

	function gadget:UnitIdle(unitId, unitDefId, teamId)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		local unit = Shard:shardify_unit(unitId)
		if unit ~= nil then
			DeliverToAll("UnitIdle", unit)
		end
	end

	function gadget:UnitTaken(unitId, unitDefId, teamId, newTeamId)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		local unit = Shard:shardify_unit(unitId)
		if unit ~= nil then
			DeliverToAll("UnitDead", unit)
		end
		RemoveFromUnitTables(unitId)
	end

	-- the unit changed side for every AI, so every object hears of it again: AIBase:UnitGiven calls UnitCreated and,
	-- for a finished unit, UnitBuilt
	function gadget:UnitGiven(unitId, unitDefId, teamId, oldTeamId)
		if not IsHosting() then
			return
		end
		StartAIsOnce()
		AddToUnitTables(unitId, teamId)
		local unit = Shard:shardify_unit(unitId)
		if unit ~= nil then
			DeliverToAll("UnitGiven", unit, unitDefId, teamId, oldTeamId)
		end
	end

	function gadget:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
		if IsHosting() then
			StartAIsOnce()
			DeliverSight("UnitEnteredLos", unitID, unitTeam, allyTeam, unitDefID)
		end
	end

	function gadget:UnitLeftLos(unitID, unitTeam, allyTeam, unitDefID)
		if IsHosting() then
			StartAIsOnce()
			DeliverSight("UnitLeftLos", unitID, unitTeam, allyTeam, unitDefID)
		end
	end

	function gadget:UnitEnteredRadar(unitID, unitTeam, allyTeam, unitDefID)
		if IsHosting() then
			StartAIsOnce()
			DeliverSight("UnitEnteredRadar", unitID, unitTeam, allyTeam, unitDefID)
		end
	end

	function gadget:UnitLeftRadar(unitID, unitTeam, allyTeam, unitDefID)
		if IsHosting() then
			StartAIsOnce()
			DeliverSight("UnitLeftRadar", unitID, unitTeam, allyTeam, unitDefID)
		end
	end

	-- features go by their raw ID. The ones made before the first frame reach no AI: a module that wants them reads the map
	function gadget:FeatureCreated(featureID, allyTeam, sourceID)
		if IsHosting() and spGetGameFrame() > 0 then
			StartAIsOnce()
			DeliverToAll("FeatureCreated", featureID, allyTeam, sourceID)
		end
	end

	function gadget:FeatureDestroyed(featureID, allyTeam)
		if not IsHosting() then
			return
		end
		if spGetGameFrame() > 0 then
			StartAIsOnce()
			DeliverToAll("FeatureDestroyed", featureID, allyTeam)
		end
		Shard:unshardify_feature(featureID)
	end

	function gadget:GameProgress(serverFrameNum)
		Lifecycle.ServerFrame(serverFrameNum)
	end

	function gadget:TeamDied(teamID)
		if IsHosting() then
			Lifecycle.StopDeadTeam(teamID)
		end
	end

	function gadget:GameOver(winningAllyTeams)
		if not IsHosting() then
			return
		end
		Delivery.EndGameAll()
		Delivery.WriteErrorSummary()
		Timers.WriteSummary()
		TeamStats.WriteSummary()
	end

	function gadget:GameID(gameID)
		Lifecycle.SetGameID(gameID)
	end

	function gadget:Shutdown()
		spEcho("Shard AI unsync gadget shutdown")
		MemStats.WritePeak()
		Delivery.WriteErrorSummary()
		Timers.WriteSummary()
		if IsHosting() then
			TeamStats.WriteSummary()
		end
		gadgetHandler:RemoveSyncAction("shard_host")
		gadgetHandler:RemoveSyncAction("shard_relay_rejected")
	end
end
