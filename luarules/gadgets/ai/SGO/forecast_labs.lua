--what the labs may expect of a choice before they make it (order 146, 7, pandaro), methods of ForecastTM: the black box only, no
--choice reads it.
--The gap of the level 2: a line t2gap a minute from when a builder of ours can build the advanced lab (LabsTM:T2Lab) until it
--starts, and one when it starts. In how many seconds the metal pays it, and the share of the army (ControlAM:ArmyShare) then: making
--it our army stays and theirs grows as in the last GAP_MINUTES, not making it both grow. The same after each of
--GAP_AFTER, for the bottom of the gap comes after the lab (order 147, pandaro): making it our army stays for all that
--time, as if the metal went on to the level 2. The metal only: the build power is not counted
--Beside it (order 148, pandaro), making it, after each of WAR_AFTER, with the war that goes on as in the last WAR_MINUTES: theirs
--grows by what they make, how much the army that we know has grown and what died of it (GapKilled), as if nothing of it died
--any more; ours, that makes no more, loses as much as it has lost (GapLost)

local GAP_MINUTES = 5 --the second window of the trends of EconomyTM
local GAP_AFTER = { 2, 4, 6 } ---@type integer[] minutes from now (pandaro)
local WAR_MINUTES = 3 --(pandaro)
local WAR_AFTER = { 2, 4 } ---@type integer[] minutes from now (pandaro)

local spGetGameFrame = Spring.GetGameFrame

function ForecastTM:initGap()
	--the two armies as ArmyShare counts them, theirs without the dark, at every minute until the advanced lab starts:
	--minute of the game -> ours, theirs, frame, and gapKilled and gapLost then
	self.ARMIES = {} ---@type table<integer, table?>
	self.armiesMinute = -1 ---@type integer the last one
	--in metal since the start: of the armies of the enemy dead, over their teams alive, and of the army of the team dead
	self.gapKilled, self.gapLost = 0, 0 ---@type number, number
end

function ForecastTM:GapKilled(UNIT, metal) --an enemy died (MilitaryTM:UnitDead): of its army, as EnemyAM counts it, or not
	if DebugGM.BLACKBOX and not UNIT.isImmobile and UNIT.maxRange > 0 and UNIT.category ~= "commander" then
		self.gapKilled = self.gapKilled + metal / self.ai.enemyam:TeamsAlive()
	end
end

function ForecastTM:GapLost(metal) --a unit of the army of the team died (LabsTM:UnitDead)
	if DebugGM.BLACKBOX then
		self.gapLost = self.gapLost + metal
	end
end

--at the turn of the choices (LabsTM:ChoiceTurn)
function ForecastTM:GapTurn(frame)
	local labstm = self.ai.labstm
	if not DebugGM.BLACKBOX or labstm.T2.STARTED.lab > 0 then
		return
	end
	local minute = math.floor(frame / Toolbox.MINUTE)
	if minute == self.armiesMinute then
		return
	end
	self.armiesMinute = minute
	local _, _, _, _, ours, theirs = self.ai.controlam:ArmyShare(self.teamId)
	self.ARMIES[minute] = { ours = ours, theirs = theirs, frame = frame, killed = self.gapKilled, lost = self.gapLost }
	local defId = labstm:T2Lab()
	for _, builder in ipairs(defId and self.ai.builderstm.LIST or {}) do
		if builder.ready and self.ai.builderstm:builds(builder, defId) then
			self:gapLine("wait", defId, frame)
			return
		end
	end
end

function ForecastTM:GapStart(defId) --from LabsTM:t2Created: an advanced building of ours started, the first lab only
	local labstm = self.ai.labstm
	if DebugGM.BLACKBOX and labstm.T2.STARTED.lab == 1 and labstm:t2KindOf(defId) == "lab" then
		self:gapLine("start", defId, spGetGameFrame())
	end
end

--"[SGO bb] <frame> <team> t2gap event=wait lab=armalab cost=2900 stored=500 income=20.0 secs=120.0 ours=3000 theirs=2500
--dark=600 share=0.492 oursmin=250.0 theirsmin=200.0 minutes=5.0 sharemake=0.459 sharenot=0.492
--make2=0.459 not2=0.492 make4=0.426 not4=0.493 make6=0.397 not6=0.494 theirsmade=300.0 ourslost=40.0 warminutes=3.0
--war2=0.440 war4=0.390": event=wait, or start; the metal stored and its
--income (EconomyTM) and the seconds to pay the lab (-1 with no income); the armies now and what ArmyShare adds to theirs
--for the dark, and the share; how much each army grew a minute in the last minutes (as many as minutes says, 0 without
--an older count); the share when the lab is paid, making it and not, and the
--same after 2, 4 and 6 minutes (-1 if not known). The dark is made again by our army then. Then the war: how much metal of army
--they make a minute and we lose, in the last minutes (warminutes), and the share after 2 and 4 minutes making it
function ForecastTM:gapLine(event, defId, frame)
	local economytm, UNIT = self.ai.economytm, self.ai.armygm.DEFS[defId]
	local stored, income = economytm:Now("metal", "level"), economytm:Now("metal", "income")
	local lacks = math.max(0, UNIT.metalCost - stored)
	local seconds = lacks == 0 and 0 or income > 0 and lacks / income or -1
	local share, _, cover, certainty, ours, theirs, dark = self.ai.controlam:ArmyShare(self.teamId)
	local last = math.floor(frame / Toolbox.MINUTE)
	local function oldest(count) --of the last count minutes, nil if none
		for minute = last - count, last - 1 do
			if self.ARMIES[minute] then
				return self.ARMIES[minute]
			end
		end
	end
	local OLD, WAR = oldest(GAP_MINUTES), oldest(WAR_MINUTES)
	local minutes = OLD and (frame - OLD.frame) / Toolbox.MINUTE or 0
	local oursMin = OLD and (ours - OLD.ours) / minutes or 0
	local theirsMin = OLD and (theirs - OLD.theirs) / minutes or 0
	local unseen = (1 - cover) * (1 - certainty)
	local function shareOf(metal, foes) --as ArmyShare: 0.5 with no army
		local all = metal + foes + metal * unseen
		return all > 0 and metal / all or 0.5
	end
	local function sharesAfter(after) --minutes; making it and not
		if not OLD then
			return -1, -1
		end
		local theirsThen, oursThen = math.max(0, theirs + theirsMin * after), math.max(0, ours + oursMin * after)
		return shareOf(ours, theirsThen), shareOf(oursThen, theirsThen)
	end
	local make, no = -1, -1
	if seconds >= 0 then
		make, no = sharesAfter(seconds * Toolbox.SECOND / Toolbox.MINUTE)
	end
	local text = "event=%s lab=%s cost=%d stored=%d income=%.1f secs=%.1f ours=%d theirs=%d dark=%d share=%.3f"
		.. " oursmin=%.1f theirsmin=%.1f minutes=%.1f sharemake=%.3f sharenot=%.3f"
	text = string.format(
		text,
		event,
		UNIT.name,
		UNIT.metalCost,
		stored,
		income,
		seconds,
		ours,
		theirs,
		dark,
		share,
		oursMin,
		theirsMin,
		minutes,
		make,
		no
	)
	for _, after in ipairs(GAP_AFTER) do
		local made, notMade = sharesAfter(after)
		text = text .. string.format(" make%d=%.3f not%d=%.3f", after, made, after, notMade)
	end
	local warMinutes = WAR and (frame - WAR.frame) / Toolbox.MINUTE or 0
	local made = WAR and math.max(0, theirs - WAR.theirs + self.gapKilled - WAR.killed) / warMinutes or 0
	local lost = WAR and (self.gapLost - WAR.lost) / warMinutes or 0
	text = text .. string.format(" theirsmade=%.1f ourslost=%.1f warminutes=%.1f", made, lost, warMinutes)
	for _, after in ipairs(WAR_AFTER) do
		local war = WAR and shareOf(math.max(0, ours - lost * after), theirs + made * after) or -1
		text = text .. string.format(" war%d=%.3f", after, war)
	end
	DebugGM.BB(frame, self.teamId, "t2gap", text)
end
