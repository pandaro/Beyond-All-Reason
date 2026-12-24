--the fields of UNIT that the data of a unit gets wrong: name of the unit -> field -> value, for its scavenger copy too
---@type table<string, table<string, any>>
ArmyExceptions = {
	--a submarine with the movement class of a ship (BOAT3)
	armexcalibur = { mtype = "sub" },
	--its file of BAR has no minwaterdepth, the twins coruwgeo and leguwgeo have 6
	armuwgeo = { minWaterDepth = 6, needsWater = true, mtype = "sub", LAYER = "S" },
	--a ship that the data takes for a hover: the torpedoes that need a ship hit it, and it never leaves the water
	leganavybattleship = { mtype = "shp" },
	--hovers on the water and on the ground: the torpedoes hit it only in the water (Toolbox.ThreatLayerAt)
	legfloat = { floats = true },
	--the drones of the commander that fly (mod option assistdronesenabled): planes that build, without the parameter
	--drone of the others. Drones as them (D95-35): no tower of the antiair for them
	armassistdrone = { drone = true },
	corassistdrone = { drone = true },
	legassistdrone = { drone = true },
}
