--the damage of the whole game by cell (order 151, pandaro), methods of DamageAM: next to DAMAGE and DEALT, that fade,
--what the alliance lost and dealt in the cell of the unit hit, in metal, that never does. Each cell on its own: who
--reads puts them together. Every cell of the four has its value and its part of the most of any cell (TollAt). No
--choice reads them: they are not the sums by target of the raids (SignalsAM:RaidHits). The black box only: lines toll
--and tollmost

local TOLL_FRAMES = 5 * Toolbox.MINUTE --from a list of the cells in the black box to the next one (pandaro)

local LAYER_OF = { lost = "DAMAGE", dealt = "DEALT" } ---@type table<string, string>

function DamageAM:initEver()
	self.LOST_EVER, self.DEALT_EVER = {}, {} ---@type table<integer, number?>, table<integer, number?> cell -> metal
	--the cells of the two with something, in order of arrival; the two that fade have none but of these
	self.EVER = {} ---@type integer[]
	--the most of any cell: of the two that fade found again as they fade, and raised by a hit as the others
	self.MOST = { lost = 0, dealt = 0, lostever = 0, dealtever = 0 } ---@type table<string, number>
	self.tollFrame = 0 ---@type integer of the last list
end

local function sumOf(CELL) --all its layers
	return CELL.G + CELL.A + CELL.S
end

--a hit in the cell i, CELL of DAMAGE (lost) or of DEALT with its metal already; side: lost or dealt
function DamageAM:everHit(side, i, CELL, metal)
	local MOST, LOST, DEALT = self.MOST, self.LOST_EVER, self.DEALT_EVER
	if not LOST[i] then
		self.EVER[#self.EVER + 1] = i
		LOST[i], DEALT[i] = 0, 0
	end
	local SUMS, ever = side == "lost" and LOST or DEALT, side == "lost" and "lostever" or "dealtever"
	SUMS[i] = SUMS[i] + metal
	MOST[ever] = math.max(MOST[ever], SUMS[i])
	MOST[side] = math.max(MOST[side], sumOf(CELL))
end

--the metal of the cell i and its part of the most of any cell, 0 to 1. name: lost, dealt, lostever, dealtever
function DamageAM:TollAt(name, i)
	local metal, most = 0, self.MOST[name] ---@type number, number
	if LAYER_OF[name] then
		local CELL = self[LAYER_OF[name]]:GetMarked(i)
		metal = CELL and sumOf(CELL) or 0
	else
		metal = (name == "lostever" and self.LOST_EVER or self.DEALT_EVER)[i] or 0
	end
	return metal, most > 0 and metal / most or 0
end

--what was dealt in the cell i over what was dealt and lost there, of the whole game or (fading) of late; nil with
--neither
function DamageAM:ExchangeAt(i, fading)
	local lost = self:TollAt(fading and "lost" or "lostever", i)
	local dealt = self:TollAt(fading and "dealt" or "dealtever", i)
	return lost + dealt > 0 and dealt / (lost + dealt) or nil
end

--every TOLL_FRAMES and at the end (event=end), by the first team of SGO for the alliance: for every cell with something
--"[SGO bb] <frame> <team> toll event=look cell=812 x=3000 z=2500 lost=120 dealt=80 lostever=540.5 dealtever=300.0", the
--two that fade and the two that do not, and "[SGO bb] <frame> <team> tollmost event=look cells=40 lost=300 dealt=250
--lostever=900.0 dealtever=1200.0", how many and the most of any cell
function DamageAM:tollLines(event)
	local AI, frame = self.ai.AIs and self.ai.AIs[1], self.game:Frame()
	if not DebugGM.BLACKBOX or not AI or event == "look" and frame < self.tollFrame + TOLL_FRAMES then
		return
	end
	self.tollFrame = frame
	local parts = " lost=%.1f dealt=%.1f lostever=%.1f dealtever=%.1f"
	for _, i in ipairs(self.EVER) do
		local POS = self.ai.gridgm.CELLS[i].POS
		local lost, dealt = self:TollAt("lost", i), self:TollAt("dealt", i)
		local text = "event=%s cell=%d x=%d z=%d" .. parts
		text = string.format(text, event, i, POS.x, POS.z, lost, dealt, self.LOST_EVER[i], self.DEALT_EVER[i])
		DebugGM.BB(frame, AI.id, "toll", text)
	end
	local MOST = self.MOST
	local text = "event=%s cells=%d" .. parts
	text = string.format(text, event, #self.EVER, MOST.lost, MOST.dealt, MOST.lostever, MOST.dealtever)
	DebugGM.BB(frame, AI.id, "tollmost", text)
end
