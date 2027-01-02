--who is beyond the line, and why (order 88, pandaro: "when you find units beyond the line alone you must tell me, and
--tell me where this decision comes from"). The black box only: a line beyond when a unit of the ground of
--ours (the army, the builders, the rez, the commander; no scouts) is found beyond the line (as TacticTM:Beyond, by AheadNow), one
--when it is back or dead. why: who gave its last order, written where the order is given (the field why of MilitaryB and
--BuildersB): place, reinforce (of the block that goes to the army), guard (of the group of raiders, that waits), fight, leak, gather, push, return, mex, geo, tower, help, rez, flee, and what these do not cover: step
--(the step back out of a range, order 61), rally, lab (no order yet but the one of its lab), the
--job of a builder that makes something else. line: the place where it was at the look before is beyond the line now, so
--the line went back over it
---@type table<string, string> the why of the jobs of a builder that are under another name
local JOBS = { mex2 = "mex", defence = "tower", llt = "tower", wrecks = "rez" }

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

function MilitaryTM.JobWhy(job) --the why of the order of a builder for its job
	return JOBS[job] or job
end

local function kindOf(behaviour)
	if behaviour.isCommander ~= nil then --a BuildersB
		return behaviour.isCommander and "commander" or "builder"
	end
	return behaviour.rez and "rez" or "army"
end

function MilitaryTM:overNear(behaviour, x, z) --the other units of the army within GATHER_REACH of x, z
	local near, far = 0, MilitaryTM.GATHER_REACH * MilitaryTM.GATHER_REACH
	local GUARDS = self.ai.raidertm.GUARDS
	local function count(OTHERS)
		for _, other in ipairs(OTHERS) do
			local otherX, otherZ = nil, nil ---@type number?, number?
			local once = not (other.guard and OTHERS ~= GUARDS) --one lent to the army is in both
			if once and other ~= behaviour and other.UNIT.mtype ~= "air" and not other.support then
				otherX, otherZ = other:Position()
			end
			near = near + ((otherX and Toolbox.DistanceSquared(x, z, otherX, otherZ) <= far) and 1 or 0)
		end
	end
	for _, SQUAD in ipairs(self.SQUADS) do
		count(SQUAD.MEMBERS)
	end
	count(GUARDS)
	return near
end

--"[SGO bb] <frame> <team> beyond event=out unit=12 def=armpw kind=army why=leak state=line post=-3 job=- depth=310 near=2
--frames=0": of out how far beyond the line it is, of in and dead the farthest it was, and for how many frames
function MilitaryTM:overLine(behaviour, event, x, z, frame)
	local tactictm = self.ai.tactictm
	local text = string.format(
		"event=%s unit=%d def=%s kind=%s why=%s state=%s post=%s job=%s depth=%d near=%d frames=%d",
		event,
		behaviour.id,
		behaviour.UNIT.name,
		kindOf(behaviour),
		behaviour.overWhy,
		tactictm:State(),
		tostring(behaviour.post or "-"),
		behaviour.job or "-",
		behaviour.overDepth,
		self:overNear(behaviour, x, z),
		frame - behaviour.overFrame
	)
	DebugGM.BB(frame, self.teamId, "beyond", text)
end

local function depthAt(tactictm, x, z) --how far beyond the line, as it is, x, z is; nil if it is not (TacticTM:Beyond)
	local depth = tactictm:AheadNow(x, z)
	return depth and depth > MilitaryTM.LINE_MOVE and depth or nil
end

--one unit: beyond the line now or not, as at the look before or not
function MilitaryTM:overUnit(behaviour, frame)
	local x, _, z = spGetUnitPosition(behaviour.id)
	if not x or behaviour.UNIT.mtype == "air" then
		return
	end
	local tactictm = self.ai.tactictm
	local depth, lastX, lastZ = depthAt(tactictm, x, z), behaviour.overX, behaviour.overZ
	if depth then
		if behaviour.overFrame then
			behaviour.overDepth = math.max(behaviour.overDepth, depth)
		else
			behaviour.overFrame, behaviour.overDepth = frame, depth
			behaviour.overWhy = lastX and depthAt(tactictm, lastX, lastZ) and "line" or behaviour.why
			self:overLine(behaviour, "out", x, z, frame)
		end
	elseif behaviour.overFrame then
		self:overLine(behaviour, "in", x, z, frame)
		behaviour.overFrame = nil
	end
	behaviour.overX, behaviour.overZ = x, z
end

function MilitaryTM:overLook(frame) --every unit, at every turn of the plan
	if not DebugGM.BLACKBOX then
		return
	end
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			self:overUnit(behaviour, frame)
		end
	end
	for _, behaviour in ipairs(self.SUPPORTS) do
		self:overUnit(behaviour, frame)
	end
	local builderstm = self.ai.builderstm
	for _, builder in ipairs(builderstm and builderstm.LIST or {}) do
		if builder.ready then
			self:overUnit(builder, frame)
		end
	end
end

function MilitaryTM:OverDead(behaviour) --a unit is dead: where it died looked at too
	if not DebugGM.BLACKBOX or behaviour.isScout then
		return
	end
	local frame = spGetGameFrame()
	self:overUnit(behaviour, frame)
	if behaviour.overFrame then
		self:overLine(behaviour, "dead", behaviour.overX, behaviour.overZ, frame)
		behaviour.overFrame = nil
	end
end
