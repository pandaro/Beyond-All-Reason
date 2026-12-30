shard_include("toolbox")
shard_include("debug_gm")

--what the labs may expect of a choice before they make it (order 146, 7 and 8, pandaro), methods of LabsTM: the black box only, no
--choice reads it.
--The gap of the level 2: a line t2gap a minute from when a builder of ours can build the advanced lab (T2Lab) until it
--starts, and one when it starts. In how many seconds the metal pays it, and the share of the army (ControlAM:ArmyShare) then: making
--it our army stays and theirs grows as in the last GAP_MINUTES, not making it both grow. The metal only: the build power is
--not counted
--The yield of a unit: when a lab of the ground or of the water chooses a unit of the army by the roles (fromRoles), a line yield
--for it and for each of the others that it could make by them: what its type gave and took so far, the whole alliance, for
--every metal spent on it, against the types that the enemy has now (yieldLines)

local GAP_MINUTES = 5 --the second window of the trends of EconomyTM

local spGetGameFrame = Spring.GetGameFrame

function LabsTM:initForecast()
	--the two armies as ArmyShare counts them, theirs without the dark, at every minute until the advanced lab starts:
	--minute of the game -> ours, theirs, frame
	self.ARMIES = {} ---@type table<integer, table?>
	self.armiesMinute = -1 ---@type integer the last one
	self.FOE_METAL = {} ---@type table<integer, number> of the enemy known: unit def ID -> metal (yieldLines), used again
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

--a main role or one of the movers may give the unit to the lab now: the conditions of leastHeld and roleOpen, asked again
--without the draw of roleUnit
function LabsTM:mayMake(UNIT, most)
	if UNIT.metalCost > most or not self:admits(UNIT) or self:reachOf(UNIT) <= 0 then
		return false
	end
	for _, ROLES in ipairs({ UnitRoles.MAIN, UnitRoles.MOVERS }) do
		for _, role in ipairs(ROLES) do
			local sign = self:roleOpen(role) and UnitRoles.Sign(UNIT, role)
			if sign and sign ~= "out" then
				return true
			end
		end
	end
	return false
end

--of BY_FOE (the metal dealt to or taken from each type of the enemy), the types that it has now (FOE, total the whole): the
--average by the metal of each, over spent, -1 with none or nothing spent; and the damage it rests on, not weighed
local function yieldOf(BY_FOE, FOE, total, spent)
	local weighed, metal = 0, 0
	for foe, damage in pairs(BY_FOE or {}) do
		local held = FOE[foe] or 0
		weighed, metal = weighed + damage * held, metal + (held > 0 and damage or 0)
	end
	return metal > 0 and spent > 0 and weighed / total / spent or -1, metal
end

--"[SGO bb] <frame> <team> yield lab=600 choice=armham unit=armrock made=no cost=120 spent=2400 dealt=0.3512 taken=0.2010
--ondealt=1500 ontaken=900": the lab and the unit that it chose; the unit of the line, if it is that one; its metal cost,
--the metal spent on its type; the damage in metal it did to the types that the enemy has now, each weighed by the
--part of the metal of the enemy known that it is, over spent, and the one it took from them (-1: none, or none made); on how much
--damage in metal, not weighed, each of the two rests
function LabsTM:yieldLines(rec, CANDIDATES, chosen)
	local damageam = self.ai.damageam ---@type table?
	if not DebugGM.BLACKBOX or not damageam then --none in some specs
		return
	end
	local DEFS, FOE, most = self.ai.armygm.DEFS, self.FOE_METAL, self:mostCost(rec.UNIT)
	local total = self.ai.enemyam:MetalByType(FOE)
	for _, defId in ipairs(CANDIDATES) do
		local UNIT = DEFS[defId]
		if defId == chosen or self:mayMake(UNIT, most) then
			local TRADE = damageam:TradeOf(defId) ---@type table?
			local spent = TRADE and TRADE.spent or 0
			local dealt, onDealt = yieldOf(TRADE and TRADE.dealt, FOE, total, spent)
			local taken, onTaken = yieldOf(TRADE and TRADE.taken, FOE, total, spent)
			local text = "lab=%d choice=%s unit=%s made=%s cost=%d spent=%d dealt=%.4f taken=%.4f ondealt=%d ontaken=%d"
			text = string.format(
				text,
				rec.id,
				DEFS[chosen].name,
				UNIT.name,
				defId == chosen and "yes" or "no",
				UNIT.metalCost,
				spent,
				dealt,
				taken,
				onDealt,
				onTaken
			)
			DebugGM.BB(spGetGameFrame(), self.teamId, "yield", text)
		end
	end
end
