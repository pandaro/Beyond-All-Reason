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

--the job of a static (roleJob): the chief its own jobs (staticJob); the others follow it, or are the chief if there is
--none. True if taken
function BuildersTM:groupJob(builder)
	local chief = self:groupChief()
	if chief == builder then
		return self:staticJob(builder)
	elseif not chief then
		self:newChief(builder, "chief", "nochief")
		return self:staticJob(builder)
	end
	builder.follower = true
	return self:follow(builder, chief)
end

function BuildersTM:leaveGroup(builder, why) --a follower out of the group: it looks for a job at the next turns
	builder.follower = false
	self:groupLine("leave", builder, why)
	self:release(builder)
	builder:Wait()
end

--the turn of the group (Update): a follower that became eco leaves; the chief again if dead or fled; every HELP_RECHECK
--frames, with the expanders short and the chief with no construction under way, the first follower that takes an
--extractor is an expander again (asRole), and the commander that follows takes its extractor if it has one; the line of
--the minute
function BuildersTM:groupTurn(frame)
	local tactictm = self.ai.tactictm
	for _, builder in ipairs(self.LIST) do
		if builder.follower and tactictm:BuilderRole(builder) ~= "static" then
			self:leaveGroup(builder, "eco")
		end
	end
	self:t2Roles() --builders_t2.lua
	local chief = self:groupChief()
	if chief and frame >= self.returnFrame + self.HELP_RECHECK then
		self.returnFrame = frame
		local short = not chief.buildingID and tactictm:ExpandersShort()
		for _, builder in ipairs(self.LIST) do
			if builder.isCommander and builder.job == "follow" and not builder.home then
				self:expanderMex(builder)
			elseif short and builder.follower and builder.ready and not builder.home then
				if self:asRole(builder, false, self.expanderMex) then
					builder.follower, short = false, false
					self:groupLine("leave", builder, "short")
				end
			end
		end
	end
	self:groupMinute(frame)
end

--"[SGO bb] <frame> <team> towergroup chief=21 followers=2 commander=yes" a minute
function BuildersTM:groupMinute(frame)
	if not DebugGM.BLACKBOX or frame < self.groupFrame + MINUTE then
		return
	end
	self.groupFrame = frame
	local followers, commander = 0, "no"
	for _, builder in ipairs(self.LIST) do
		followers = followers + (builder.follower and 1 or 0)
		commander = builder.isCommander and builder.job == "follow" and "yes" or commander
	end
	local text =
		string.format("chief=%d followers=%d commander=%s", self.chief and self.chief.id or 0, followers, commander)
	DebugGM.BB(frame, self.teamId, "towergroup", text)
end
