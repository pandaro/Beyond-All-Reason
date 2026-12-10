local function GetGeos()
	local geos = {}
	local i = 1
	local features = Spring.GetAllFeatures()
	for ct = 1, #features do
		local featureID = features[ct]
		local featureDefID = Spring.GetFeatureDefID(featureID)
		if FeatureDefs[featureDefID].geoThermal == true then
			local x, _, z = Spring.GetFeaturePosition(featureID)
			local spot = {
				x = x,
				z = z,
				y = Spring.GetGroundHeight(x --[[@as number]], z --[[@as number]]),
			}
			geos[i] = spot
			i = i + 1
		end
	end
	return geos
end

local spots = GetGeos()

return spots
