--the roles of the builders of level 2 (order 48, pandaro): the same three of the level 1, by the order they came out of
--the lab (BuildersB.exit). Methods of BuildersTM (builders_tm.lua). Counted: ours alive, out, not fled (home), not on
--their way to an ally (TacticTM:GiftOut). The defence: chosen when three are counted and none has the role, the third of
--them; it keeps it while alive and not fled. The others are counted without it, as rowPlace does with the chief: the
--first is mex (tryMex2, else the jobs of today: intentJob); the second eco (the jobs of today but the advanced
--extractors, else tryMex2); the third and later mex if the extractors to upgrade (BuildingsTM:UpgradeCount) over
--TacticTM.EXPANDERS_PER_SPOT, up, are more than the builders of level 2 on them before it (the comparison of the
--expanders of level 1), else they follow the defence. The defence makes the tower of level 2 by the vote (frontTower),
--else the jobs of today. The first jobs of the first (TacticTM:FirstT2Mex) and the gifts stay. A fled one has no role
--(the jobs of today); back, it takes the place it has. A line t2role at every change: unit, role, why

local spGetGameFrame = Spring.GetGameFrame

function BuildersTM:initT2Roles()
	self.t2Defence = nil ---@type table? the BuildersB of level 2 of the defence
	self.t2Mex, self.t2Eco = nil, nil ---@type table?, table? the first of the extractors, the eco
end

function BuildersTM:t2Counted(builder) --of level 2, out, not fled, not given to an ally
	return TacticTM.IsAdvanced(builder.UNIT)
		and builder.ready
		and builder.exit ~= nil
		and not builder.home
		and self.ai.tactictm.T2.GIFT.unitID ~= builder.id
end

function BuildersTM:t2Place(builder, skip) --the place of a counted builder among the counted ones, by exit, without skip
	local place = 1
	for _, other in ipairs(self.LIST) do
		if other ~= builder and other ~= skip and self:t2Counted(other) and other.exit < builder.exit then
			place = place + 1
		end
	end
	return place
end

function BuildersTM:t2MexWanted() --the extractors to upgrade over EXPANDERS_PER_SPOT, up
	local defID = self.DEFS.mex2
	local upgrades = defID and self.ai.buildingstm:UpgradeCount(defID) or 0
	return math.ceil(upgrades / TacticTM.EXPANDERS_PER_SPOT)
end

--the roles again (see the top), in BuildersB.t2role: mex, eco, defence, follow, nil; t2Defence, t2Mex, t2Eco. One of
--level 2 that follows and should not (another role, or another defence) leaves: its jobs at the next turns
function BuildersTM:t2Roles()
	local defence = self.t2Defence
	if defence and (self.BUILDERS[defence.id] ~= defence or not self:t2Counted(defence)) then
		defence = nil
	end
	if not defence then
		for _, builder in ipairs(self.LIST) do
			if self:t2Counted(builder) and self:t2Place(builder, nil) == 3 then
				defence = builder
			end
		end
	end
	self.t2Defence, self.t2Mex, self.t2Eco = defence, nil, nil
	local wanted = nil ---@type integer?
	for _, builder in ipairs(self.LIST) do
		local role, why = nil, builder.home and "fled" or "gift" ---@type string?, string
		if builder == defence then
			role, why = "defence", "third"
		elseif self:t2Counted(builder) then
			local place = self:t2Place(builder, defence)
			if place == 1 then
				role, why, self.t2Mex = "mex", "first", builder
			elseif place == 2 then
				role, why, self.t2Eco = "eco", "second", builder
			else
				wanted = wanted or self:t2MexWanted()
				role, why = wanted >= place - 1 and "mex" or "follow", wanted >= place - 1 and "many" or "few"
			end
		end
		if role ~= builder.t2role and TacticTM.IsAdvanced(builder.UNIT) then
			builder.t2role = role
			self:t2Line(builder, role, why)
		end
		local leader = role == "follow" and defence or nil
		if builder.job == "follow" and TacticTM.IsAdvanced(builder.UNIT) and builder.leaderID ~= (leader and leader.id) then
			self:release(builder)
			builder:Wait()
		end
	end
end

--"[SGO bb] <frame> <team> t2role unit=40 role=defence why=third"
function BuildersTM:t2Line(builder, role, why)
	if DebugGM.BLACKBOX then
		local text = string.format("unit=%d role=%s why=%s", builder.id, role or "none", why)
		DebugGM.BB(spGetGameFrame(), self.teamId, "t2role", text)
	end
end

--the job of a builder of level 2 by its role (see the top); true if taken
function BuildersTM:t2RoleJob(builder)
	self:t2Roles()
	local role = builder.t2role
	if role == "mex" and self:tryMex2(builder) then
		builder.need = "t2mex"
		return true
	elseif role == "eco" then
		if self:intentJob(builder, true) then
			return true
		elseif self:tryMex2(builder) then
			builder.need = "t2mex"
			return true
		end
		return false
	elseif role == "defence" and self:frontTower(builder, false) then
		builder.need = "t2tower"
		return true
	elseif role == "follow" then
		return self:follow(builder, self.t2Defence)
	end
	return self:intentJob(builder, false)
end
