-- The size and shape of the whole map, in studs. Change a number here and press Play to see it.
--
--   The city is a big square at the world's centre, with the hub in the middle of it. Two plots
--   sit along each of its four sides, so every plot has the city right across the road.
--   (The plots' own size is set in src/workspace/Plots/Plot.model.json: change both together.)
local MapLayout = {}

MapLayout.PLOT = 640
MapLayout.ROAD = 32 -- between the plots and round the city
MapLayout.STREET = 26 -- between city blocks
MapLayout.HUB = 200 -- the plaza in the middle of the city, where nothing can be smashed
MapLayout.BLOCK = 85 -- about how wide a city block is

-- As wide as the two plots beside it, with the road between them.
MapLayout.CITY = MapLayout.PLOT * 2 + MapLayout.ROAD
-- From the centre to the edge of the map.
MapLayout.EDGE = MapLayout.CITY / 2 + MapLayout.ROAD + MapLayout.PLOT + MapLayout.ROAD

MapLayout.VERGE = 14 -- the strip of grass between the outer road and the mountains
-- The middle of the Studio test plot, hidden behind the mountains (client/Mountains).
MapLayout.TEST_PLOT = Vector3.new(0, 0, -MapLayout.EDGE - 560)

-- Where a road runs into the mountains: on the road at the tunnel's mouth, looking at the city.
MapLayout.tunnels = {}
for _, out in { Vector3.zAxis, -Vector3.zAxis, Vector3.xAxis, -Vector3.xAxis } do
	-- The road between the two plots on this side, and the ones that run past the city.
	for _, sideways in { -1, 0, 1 } do
		local along = Vector3.new(out.Z, 0, -out.X) * sideways * (MapLayout.CITY + MapLayout.ROAD) / 2
		local mouth = out * (MapLayout.EDGE + MapLayout.VERGE - 2) + along
		table.insert(MapLayout.tunnels, CFrame.lookAt(mouth, mouth - out))
	end
end

-- For each plot: `center`, `gate`, a point on the road between it and the city, and `cframe`, its
-- center turned so the plot's front (-Z) faces the city. That way everything on a plot is in the
-- same place compared to the city, whichever plot a player gets.
MapLayout.plots = {}
-- The empty squares at the map's corners.
MapLayout.corners = {}
do
	local out = MapLayout.CITY / 2 + MapLayout.ROAD + MapLayout.PLOT / 2 -- from the centre to a plot
	local along = (MapLayout.PLOT + MapLayout.ROAD) / 2 -- from the middle of a side to a plot
	local road = (MapLayout.CITY + MapLayout.ROAD) / 2
	-- One on each side first, so the first few players aren't all next door to each other.
	for _, half in { 1, -1 } do
		for _, side in { Vector3.zAxis, -Vector3.zAxis, Vector3.xAxis, -Vector3.xAxis } do
			local beside = Vector3.new(side.Z, 0, -side.X) * half * along
			local center = side * out + beside
			table.insert(MapLayout.plots, {
				center = center,
				gate = side * road + beside,
				cframe = CFrame.fromMatrix(center, Vector3.yAxis:Cross(side), Vector3.yAxis, side),
			})
		end
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			table.insert(MapLayout.corners, Vector3.new(x, 0, z) * out)
		end
	end
end

return MapLayout
