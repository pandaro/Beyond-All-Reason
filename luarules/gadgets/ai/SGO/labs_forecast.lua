shard_include("toolbox")
shard_include("debug_gm")

--what the labs may expect of a choice before they make it (order 146, 7, pandaro), methods of LabsTM: the black box only, no
--choice reads it.
--The gap of the level 2: a line t2gap a minute from when a builder of ours can build the advanced lab (T2Lab) until it
--starts, and one when it starts. In how many seconds the metal pays it, and the share of the army (ControlAM:ArmyShare) then: making
--it our army stays and theirs grows as in the last GAP_MINUTES, not making it both grow. The metal only: the build power is
--not counted

local GAP_MINUTES = 5 --the second window of the trends of EconomyTM

local spGetGameFrame = Spring.GetGameFrame

function LabsTM:initForecast()
	--the two armies as ArmyShare counts them, theirs without the dark, at every minute until the advanced lab starts:
	--minute of the game -> ours, theirs, frame
	self.ARMIES = {} ---@type table<integer, table?>
	self.armiesMinute = -1 ---@type integer the last one
end

--at the turn of the choices (ChoiceTurn)
function LabsTM:gapTurn(frame)
	if not DebugGM.BLACKBOX or self.T2.STARTED.lab > 0 then
		return
	end
	local minute = math.floor(frame / Toolbox.MINUTE)
	if minute == self.armiesMinute then
		return
	end
	self.armiesMinute = minute
	local _, _, _, _, ours, theirs = self.ai.controlam:ArmyShare(self.teamId)
	self.ARMIES[minute] = { ours = ours, theirs = theirs, frame = frame }
	local defId = self:T2Lab()
	for _, builder in ipairs(defId and self.ai.builderstm.LIST or {}) do
		if builder.ready and self.ai.builderstm:builds(builder, defId) then
			self:gapLine("wait", defId, frame)
			return
		end
	end
end

function LabsTM:gapStart(defId) --from t2Created: an advanced building of ours started, the first lab only
	if DebugGM.BLACKBOX and self.T2.STARTED.lab == 1 and self:t2KindOf(defId) == "lab" then
		self:gapLine("start", defId, spGetGameFrame())
	end
end

--"[SGO bb] <frame> <team> t2gap event=wait lab=armalab cost=2900 stored=500 income=20.0 secs=120.0 ours=3000 theirs=2500
--dark=600 share=0.492 oursmin=250.0 theirsmin=200.0 minutes=5.0 sharemake=0.459 sharenot=0.492": event=wait, or start; the metal stored and its
--income (EconomyTM) and the seconds to pay the lab (-1 with no income); the armies now and what ArmyShare adds to theirs
--for the dark, and the share; how much each army grew a minute in the last minutes (as many as minutes says, 0 without
--an older count); the share when the lab is paid, making it and not (-1 if not known). The dark is made again by our army then
function LabsTM:gapLine(event, defId, frame)
	local economytm, UNIT = self.ai.economytm, self.ai.armygm.DEFS[defId]
	local stored, income = economytm:Now("metal", "level"), economytm:Now("metal", "income")
	local lacks = math.max(0, UNIT.metalCost - stored)
	local seconds = lacks == 0 and 0 or income > 0 and lacks / income or -1
	local share, _, cover, certainty, ours, theirs, dark = self.ai.controlam:ArmyShare(self.teamId)
	local OLD, last = nil, math.floor(frame / Toolbox.MINUTE) ---@type table?, integer
	for minute = last - GAP_MINUTES, last - 1 do
		OLD = OLD or self.ARMIES[minute]
	end
	local minutes = OLD and (frame - OLD.frame) / Toolbox.MINUTE or 0
	local oursMin = OLD and (ours - OLD.ours) / minutes or 0
	local theirsMin = OLD and (theirs - OLD.theirs) / minutes or 0
	local make, no = -1, -1
	if OLD and seconds >= 0 then
		local after, unseen = seconds * Toolbox.SECOND / Toolbox.MINUTE, (1 - cover) * (1 - certainty)
		local theirsThen, oursThen = math.max(0, theirs + theirsMin * after), math.max(0, ours + oursMin * after)
		local function shareOf(metal) --as ArmyShare: 0.5 with no army
			local all = metal + theirsThen + metal * unseen
			return all > 0 and metal / all or 0.5
		end
		make, no = shareOf(ours), shareOf(oursThen)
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
	DebugGM.BB(frame, self.teamId, "t2gap", text)
end
