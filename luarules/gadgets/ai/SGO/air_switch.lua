--order 147 (pandaro: for now the planes are off, by a flag): the switch of the air of that order, in one place: who starts
--with the airport (labs_choice.lua), its builders and the danger for who flies, the fighters that intercept
--(air_hunt.lua). Off, SGO is as before it: every rule of it asks AirSwitch.ON first. A game of the suite changes the two lines
local AIR_ON = 0 --@tune 0 1 1: on
local AIR_FORCED = 0 --@tune 0 1 1: for the tests, an alliance has its airport for sure, however many its players are

AirSwitch = {}
AirSwitch.ON = AIR_ON > 0 ---@type boolean
AirSwitch.FORCED = AIR_FORCED > 0 ---@type boolean

--the danger of a unit of type UNIT is who fires in the air, not who fires at the ground (ControlAM, EnemyAM:RoadCosts)
---@param UNIT table?
---@return boolean
function AirSwitch.Flies(UNIT)
	return AirSwitch.ON and UNIT ~= nil and UNIT.mtype == "air"
end
