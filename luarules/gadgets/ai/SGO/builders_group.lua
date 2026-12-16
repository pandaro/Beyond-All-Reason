--the group of the towers (order 46, pandaro): one builder makes the towers until it dies, and the expanders with no
--extractor to take follow it. Methods of BuildersTM (builders_tm.lua).
--The chief, one for the team: the first expander of level 1 that finds no extractor nor geothermal to take
--(expansionJob); it does the jobs of a static (staticJob) and never expands again. The followers: the expanders that
--find none after it; each follows the chief with one order (BuildersB:Follow, a guard) and takes no job of its own; the
--recheck of the help does not take it away. Chief and followers are statics for TacticTM (SetStatic). A follower
--expands again only if TacticTM:ExpandersShort asks for it and the chief has no construction under way: one at a time,
--looked at every HELP_RECHECK frames (groupTurn). The commander follows the chief where it would make a tower
--(commanderJob), after its extractor: it looks at its extractor again every HELP_RECHECK frames. The eco stays out: the
--place in the row is counted without the chief (TacticTM:rowPlace); a follower that becomes eco leaves the group.
--The chief dead or fled (home): the first follower out of the lab that has not fled is the chief, and the others and
--the commander follow it; the old chief, back, follows. With no follower there is no chief, nobody follows (the
--commander has its jobs again), the old chief is an expander again, and the next expander with no extractor is chief.
--Black box: a line towergroup at every change, event=chief|follow|leave|promote with the unit and why, and one a minute
--with the chief, the followers and whether the commander follows

local MINUTE = 1800 --frames between two lines towergroup of the minute

local spGetGameFrame = Spring.GetGameFrame

function BuildersTM:initGroup()
	self.chief = nil ---@type table? the BuildersB of the chief
	self.groupFrame = 0 ---@type integer the frame of the last line towergroup of the minute
	self.returnFrame = 0 ---@type integer the frame of the last look at the followers that may expand
end

--"[SGO bb] <frame> <team> towergroup event=promote unit=23 why=dead"
function BuildersTM:groupLine(event, builder, why)
	if DebugGM.BLACKBOX then
		local text = string.format("event=%s unit=%d why=%s", event, builder.id, why)
		DebugGM.BB(spGetGameFrame(), self.teamId, "towergroup", text)
	end
end

function BuildersTM:newChief(builder, event, why) --the builder is the chief: static, out of the row of the eco
	self.chief, builder.follower = builder, false
	self.version = self.version + 1
	self.ai.tactictm:SetStatic(builder, true)
	self:groupLine(event, builder, why)
end

--the builder follows the leader (the chief; order 48: a builder of level 2), with one order: true
function BuildersTM:follow(builder, leader)
	if builder.job == "follow" and builder.leaderID == leader.id then
		return true
	end
	self:release(builder)
	builder:Follow(leader.id)
	builder.need = "follow"
	return true
end

--the chief alive and not fled; else the first follower out of the lab not fled becomes chief, and the others follow it.
--The chief, nil if none
function BuildersTM:groupChief()
	local old = self.chief
	if old and self.BUILDERS[old.id] == old and not old.home then
		return old
	end
	self.chief = nil
	local best = nil ---@type table?
	for _, other in ipairs(self.LIST) do
		if
			other.follower
			and other.ready
			and other.exit
			and not other.home
			and (not best or other.exit < best.exit)
		then
			best = other
		end
	end
	local alive = old ~= nil and self.BUILDERS[old.id] == old
	if not best and alive then --fled, with no follower: an expander again
		self.ai.tactictm:SetStatic(old, false)
		self:groupLine("leave", old, "fled")
	elseif alive then
		old.follower = true
		self:groupLine("follow", old, "fled")
	end
	if best then
		self:newChief(best, "promote", alive and "fled" or "dead")
	elseif old then
		self.version = self.version + 1 --the old chief is in the row again
	end
	for _, other in ipairs(self.LIST) do --the followers on their way to the old chief, and the commander; not of level 2
		if other.job == "follow" and other ~= best and old and other.leaderID == old.id then
			if best then
				self:follow(other, best)
			else
				self:release(other)
				other:Wait()
			end
		end
	end
	if best then --its jobs at the next turns (Update), or now if a job is looked for it
		self:release(best)
		best:Wait()
	end
	return best
end

--an expander found no extractor (expansionJob): the chief if there is none, else a follower. True if taken
function BuildersTM:joinGroup(builder)
	if not self:groupChief() then
		self:newChief(builder, "chief", "nomex")
		return self:staticJob(builder)
	end
	self.ai.tactictm:SetStatic(builder, true)
	builder.follower = true
	self:groupLine("follow", builder, "nomex")
	return self:follow(builder, self.chief)
end

--the job of a static (roleJob): the chief its own jobs (staticJob); the others follow the defence of level 2 if it leads
--(order 48), else the chief, or are the chief if there is none. True if taken
function BuildersTM:groupJob(builder)
	local chief = self:groupChief()
	if chief == builder then
		return self:staticJob(builder)
	elseif not chief then
		self:newChief(builder, "chief", "nochief")
		return self:staticJob(builder)
	end
	builder.follower = true
	return self:follow(builder, self:t2Leader(builder, "static") or chief)
end

function BuildersTM:leaveGroup(builder, why) --a follower out of the group: it looks for a job at the next turns
	builder.follower = false
	self:groupLine("leave", builder, why)
	self:release(builder)
	builder:Wait()
end

--the roles over the roles (order 48, pandaro): a builder of level 1 follows, with the same guard, the builder of level 2
--of its role (builders_t2.lua) if it leads (leads); else as before (the followers of the static the chief, eco and
--expansion their jobs). In every role one stays at the jobs of level 1, for what the level 2 does not build: of the eco
--the first of the row (nano turrets, storages, converters), of the static the chief (nano turrets of the front, radars,
--antiair, towers of level 1), of the expansion the ones that ExpandersShort asks for (none with no free and safe spot).
--An expander with no extractor follows the first of the extractors of level 2 if it leads, else it joins the group as
--before. The commander, the only one that moves from a role to another, follows the defence of level 2, else the first
--of the extractors (commanderLeader), else as before; while one leads it, t2Back does not call it home

--a builder of level 2 leads: alive, not fled, with a job (not waiting, not following)
function BuildersTM:leads(leader)
	return leader ~= nil
		and self.BUILDERS[leader.id] == leader
		and not leader.home
		and not leader.waiting
		and leader.job ~= nil
		and leader.job ~= "follow"
end

--the builder of level 2 that a builder of level 1 of the role follows (see above), nil if none: the eco the one of the
--eco but the first of the row; the static the defence but the chief; the expander the first of the extractors
function BuildersTM:t2Leader(builder, role)
	local leader = nil ---@type table?
	if role == "eco" and self.ai.tactictm:rowPlace(builder) ~= 1 then
		leader = self.t2Eco
	elseif role == "static" and builder ~= self.chief then
		leader = self.t2Defence
	elseif role == "expansion" then
		leader = self.t2Mex
	end
	return self:leads(leader) and leader or nil
end

function BuildersTM:commanderLeader() --the defence of level 2 if it leads, else the first of the extractors; nil
	if self:leads(self.t2Defence) then
		return self.t2Defence
	end
	return self:leads(self.t2Mex) and self.t2Mex or nil
end

function BuildersTM:FollowsT2(builder) --it follows a builder of level 2
	local leader = builder.job == "follow" and self.BUILDERS[builder.leaderID or 0] ---@type table?
	return leader ~= nil and leader ~= false and TacticTM.IsAdvanced(leader.UNIT)
end

--the turn of the group (Update): a follower that became eco leaves; the chief again if dead or fled; the roles of level
--2; every HELP_RECHECK frames the ones that follow (followTurn); the line of the minute
function BuildersTM:groupTurn(frame)
	local tactictm = self.ai.tactictm
	for _, builder in ipairs(self.LIST) do
		if builder.follower and tactictm:BuilderRole(builder) ~= "static" then
			self:leaveGroup(builder, "eco")
		end
	end
	self:t2Roles() --builders_t2.lua
	local chief = self:groupChief()
	if frame >= self.returnFrame + self.HELP_RECHECK then
		self.returnFrame = frame
		self:followTurn(chief)
	end
	self:groupMinute(frame)
end

--every HELP_RECHECK frames: one of level 1 that follows follows the leader of its role now (t2Leader; of the static
--the chief without), or leaves (its jobs at the next turns); with the expanders short, the first follower of the first
--of the extractors that takes an extractor (expanderMex) is an expander again, and with the chief with no construction
--under way the first follower of the group (asRole); one at a time each. The commander follows its leader
--(commanderTurn)
function BuildersTM:followTurn(chief)
	local tactictm = self.ai.tactictm
	local short = chief and not chief.buildingID and tactictm:ExpandersShort()
	local t2short = tactictm:ExpandersShort()
	for _, builder in ipairs(self.LIST) do
		local free = builder.ready and not builder.home
		if builder.isCommander and free then
			self:commanderTurn(builder, chief)
		elseif free and builder.job == "follow" and not TacticTM.IsAdvanced(builder.UNIT) then
			local role = tactictm:BuilderRole(builder)
			local want = self:t2Leader(builder, role) or role == "static" and chief or nil
			if not want then
				self:groupLine("leave", builder, "t2")
				self:release(builder)
				builder:Wait()
			elseif want.id ~= builder.leaderID then
				self:follow(builder, want)
				self:groupLine("follow", builder, want == chief and "chief" or "t2")
			elseif t2short and role == "expansion" and self:expanderMex(builder) then
				t2short = false
				self:groupLine("leave", builder, "short")
			elseif short and builder.follower and self:asRole(builder, false, self.expanderMex) then
				builder.follower, short = false, false
				self:groupLine("leave", builder, "short")
			end
		end
	end
end

--the commander that follows (followTurn): its leader of level 2 (commanderLeader) if it follows another; with none it
--leaves the one of level 2 it follows; following the chief, it takes its extractor if it has one
function BuildersTM:commanderTurn(builder, chief)
	if builder.job ~= "follow" then
		return
	end
	local leader = self:commanderLeader()
	local onChief = chief ~= nil and builder.leaderID == chief.id
	if leader and builder.leaderID ~= leader.id then
		self:follow(builder, leader)
	elseif not leader and not onChief then
		self:release(builder)
		builder:Wait()
	elseif onChief then
		self:expanderMex(builder)
	end
end

function BuildersTM:followersOf(leader) --the builders of level 1 that follow leader, but the commander; 0 without
	local count = 0
	for _, builder in ipairs(self.LIST) do
		local follows = leader and builder.job == "follow" and builder.leaderID == leader.id
		count = count + ((follows and not builder.isCommander and not TacticTM.IsAdvanced(builder.UNIT)) and 1 or 0)
	end
	return count
end

--"[SGO bb] <frame> <team> towergroup chief=21 followers=2 mex=40 mexfollow=1 eco=41 ecofollow=2 defence=0
--defencefollow=0 commander=chief" a minute: the chief and its followers, the builders of level 2 of the roles (0 if
--none) and the ones of level 1 that follow them; whom the commander follows: chief, t2mex, t2defence, none
function BuildersTM:groupMinute(frame)
	if not DebugGM.BLACKBOX or frame < self.groupFrame + MINUTE then
		return
	end
	self.groupFrame = frame
	local commander = "none"
	for _, builder in ipairs(self.LIST) do
		if builder.isCommander and builder.job == "follow" then
			local leader = builder.leaderID
			commander = self.chief and leader == self.chief.id and "chief"
				or self.t2Mex and leader == self.t2Mex.id and "t2mex"
				or self.t2Defence and leader == self.t2Defence.id and "t2defence"
				or commander
		end
	end
	local mex, eco, defence = self.t2Mex, self.t2Eco, self.t2Defence
	local text = string.format(
		"chief=%d followers=%d mex=%d mexfollow=%d eco=%d ecofollow=%d defence=%d defencefollow=%d commander=%s",
		self.chief and self.chief.id or 0,
		self:followersOf(self.chief),
		mex and mex.id or 0,
		self:followersOf(mex),
		eco and eco.id or 0,
		self:followersOf(eco),
		defence and defence.id or 0,
		self:followersOf(defence),
		commander
	)
	DebugGM.BB(frame, self.teamId, "towergroup", text)
end
