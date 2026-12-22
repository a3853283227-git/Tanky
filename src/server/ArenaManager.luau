--!strict
-- ArenaManager.luau: Symmetrical 360x360 multi-level arcade arena with ramps, elevated plateaus, and lazy-subdividing voxel walls.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local ArenaManager = {}

local arenaFolder: Folder
local wallsFolder: Folder
local tempWallsFolder: Folder

local SUB_DIV = 3 -- Splits 6x6x6 wall blocks into 3x3x3 = 27 mini blocks (2x2x2 studs) on first impact
local MINI_SIZE = TankConfig.BLOCK_SIZE / SUB_DIV
local LARGE_BLOCK_BOUND_RADIUS = TankConfig.BLOCK_SIZE * 0.87

local BLOCK_COLORS = {
	Standard = Color3.fromRGB(224, 228, 238),
	Accent = Color3.fromRGB(186, 198, 218),
	Tower = Color3.fromRGB(246, 206, 98),
}

local PLATFORM_COLOR = Color3.fromRGB(68, 78, 96)
local RAMP_COLOR = Color3.fromRGB(84, 96, 118)
local TRIM_COLOR = Color3.fromRGB(122, 138, 164)

local function makeAnchoredPart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = true
	p.Parent = parent
	return p
end

-- WedgePart ramp: climbs smoothly in `climbDir` (local +Z is the high vertical face)
local function makeRamp(name: string, width: number, height: number, length: number, centerPos: Vector3, climbDir: Vector3, color: Color3, parent: Instance): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = Vector3.new(width, height, length)
	w.CFrame = CFrame.lookAt(centerPos, centerPos - climbDir.Unit)
	w.Color = color
	w.Material = Enum.Material.SmoothPlastic
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Anchored = true
	w.CanCollide = true
	w.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.35, 0.0, 1, 1)
	w.Parent = parent
	return w
end

local function createDestructibleBlockAt(worldX: number, baseY: number, gridY: number, worldZ: number, color: Color3, parent: Instance)
	local bs = TankConfig.BLOCK_SIZE
	local pos = Vector3.new(worldX, baseY + (gridY - 0.5) * bs, worldZ)
	local p = makeAnchoredPart("WallBlock", Vector3.new(bs - 0.08, bs - 0.08, bs - 0.08), CFrame.new(pos), color, parent)
	p:SetAttribute("Destructible", true)
	p:SetAttribute("IsMini", false)
	p:SetAttribute("BaseColor", color)
	return p
end

local function createMiniBlock(pos: Vector3, color: Color3, parent: Instance, isTemp: boolean): Part
	local p = makeAnchoredPart("WallMini", Vector3.new(MINI_SIZE - 0.06, MINI_SIZE - 0.06, MINI_SIZE - 0.06), CFrame.new(pos), color, parent)
	p:SetAttribute("Destructible", true)
	p:SetAttribute("IsMini", true)
	p:SetAttribute("BaseColor", color)
	if isTemp then
		Debris:AddItem(p, 14)
	end
	return p
end

-- Mirrors every wall stack across X and Z for guaranteed PvP symmetry, at any elevation baseY
local function addMirroredStack(gx: number, gz: number, height: number, color: Color3, baseY: number?)
	local by = baseY or 0
	local bs = TankConfig.BLOCK_SIZE
	local coords = {
		{ gx, gz },
		{ -gx, -gz },
	}
	if gx ~= 0 and gz ~= 0 then
		table.insert(coords, { -gx, gz })
		table.insert(coords, { gx, -gz })
	end

	local seen: { [string]: boolean } = {}
	for _, c in ipairs(coords) do
		local key = string.format("%d,%d", c[1], c[2])
		if not seen[key] then
			seen[key] = true
			for y = 1, height do
				createDestructibleBlockAt(c[1] * bs, by, y, c[2] * bs, color, wallsFolder)
			end
		end
	end
end

function ArenaManager.BuildDestructibleWalls()
	wallsFolder:ClearAllChildren()
	tempWallsFolder:ClearAllChildren()

	-- 1. CENTRAL PLATEAU (+12 studs, spans -36..+36 on X and Z)
	-- Corner towers + tactical high-ground cover (all destructible!)
	addMirroredStack(4, 4, 3, BLOCK_COLORS.Tower, 12)
	addMirroredStack(4, 3, 2, BLOCK_COLORS.Accent, 12)
	addMirroredStack(3, 4, 2, BLOCK_COLORS.Accent, 12)
	addMirroredStack(0, 3, 2, BLOCK_COLORS.Standard, 12)

	-- 2. FLANK TERRACES (+8 studs, X = +/-120, spans X +/-99..+/-141, Z -54..+54)
	-- Inner-edge sniper cover bunkers with center firing gap
	for _, gz in ipairs({ 3, 4, 5, 7 }) do
		addMirroredStack(18, gz, 2, BLOCK_COLORS.Standard, 8)
	end
	addMirroredStack(21, 5, 3, BLOCK_COLORS.Tower, 8)
	addMirroredStack(21, 0, 2, BLOCK_COLORS.Accent, 8)

	-- 3. GROUND LEVEL (Y = 0)
	-- Four 4-high climbable towers around the mid corners (great for Wallclimber & Hover!)
	addMirroredStack(11, 11, 4, BLOCK_COLORS.Tower, 0)
	addMirroredStack(11, 12, 3, BLOCK_COLORS.Accent, 0)
	addMirroredStack(12, 11, 3, BLOCK_COLORS.Accent, 0)

	-- Mid approach walls in front of north/south central ramps
	for _, gx in ipairs({ 3, 4, 5 }) do
		addMirroredStack(gx, 14, 2, BLOCK_COLORS.Standard, 0)
	end
	for gx = -1, 1 do
		addMirroredStack(gx, 17, 2, BLOCK_COLORS.Accent, 0)
	end

	-- Outer flank ground cover leading to the terrace ramps
	for gz = 14, 17 do
		addMirroredStack(15, gz, 3, BLOCK_COLORS.Accent, 0)
	end
	addMirroredStack(24, 14, 4, BLOCK_COLORS.Tower, 0)

	-- Spawn defense L-bunkers (wide spread for 360x360)
	for gx = 6, 9 do
		addMirroredStack(gx, 21, 2, BLOCK_COLORS.Standard, 0)
	end
	addMirroredStack(9, 20, 3, BLOCK_COLORS.Tower, 0)
	addMirroredStack(16, 21, 2, BLOCK_COLORS.Standard, 0)
end

local function buildElevationGeometry(parent: Instance)
	local elevFolder = Instance.new("Folder")
	elevFolder.Name = "Elevation"
	elevFolder.Parent = parent

	-- 1. CENTRAL PLATEAU (+12 studs, 72x72) + 4 wide smooth ramps
	local plat = makeAnchoredPart("CenterPlateau", Vector3.new(72, 12, 72), CFrame.new(0, 6, 0), PLATFORM_COLOR, elevFolder)
	plat.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.35, 0.0, 1, 1)

	-- Subtle trim edge lines on plateau (offset +0.06 above surface to prevent z-fighting)
	makeAnchoredPart("CenterTrimN", Vector3.new(70, 0.12, 1.2), CFrame.new(0, 12.06, -34.5), TRIM_COLOR, elevFolder).CanCollide = false
	makeAnchoredPart("CenterTrimS", Vector3.new(70, 0.12, 1.2), CFrame.new(0, 12.06, 34.5), TRIM_COLOR, elevFolder).CanCollide = false
	makeAnchoredPart("CenterTrimW", Vector3.new(1.2, 0.12, 70), CFrame.new(-34.5, 12.06, 0), TRIM_COLOR, elevFolder).CanCollide = false
	makeAnchoredPart("CenterTrimE", Vector3.new(1.2, 0.12, 70), CFrame.new(34.5, 12.06, 0), TRIM_COLOR, elevFolder).CanCollide = false

	-- 4 wide gentle ramps (24 wide, 12 high, 30 long = ~21.8 deg)
	makeRamp("CenterRampNorth", 24, 12, 30, Vector3.new(0, 6, -51), Vector3.new(0, 0, 1), RAMP_COLOR, elevFolder)
	makeRamp("CenterRampSouth", 24, 12, 30, Vector3.new(0, 6, 51), Vector3.new(0, 0, -1), RAMP_COLOR, elevFolder)
	makeRamp("CenterRampWest", 24, 12, 30, Vector3.new(-51, 6, 0), Vector3.new(1, 0, 0), RAMP_COLOR, elevFolder)
	makeRamp("CenterRampEast", 24, 12, 30, Vector3.new(51, 6, 0), Vector3.new(-1, 0, 0), RAMP_COLOR, elevFolder)

	-- 2. EAST & WEST FLANK TERRACES (+8 studs, 42x108) + North/South & Mid ramps
	for _, side in ipairs({ -1, 1 }) do
		local tag = if side < 0 then "West" else "East"
		local fx = side * 120
		local terrace = makeAnchoredPart("FlankTerrace" .. tag, Vector3.new(42, 8, 108), CFrame.new(fx, 4, 0), PLATFORM_COLOR, elevFolder)
		terrace.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.35, 0.0, 1, 1)

		makeAnchoredPart("FlankTrim" .. tag, Vector3.new(1.2, 0.12, 104), CFrame.new(fx - side * 19.5, 8.06, 0), TRIM_COLOR, elevFolder).CanCollide = false

		-- North & South entry ramps (26 wide, 8 high, 24 long = ~18.4 deg)
		makeRamp("FlankRamp" .. tag .. "N", 26, 8, 24, Vector3.new(fx, 4, -66), Vector3.new(0, 0, 1), RAMP_COLOR, elevFolder)
		makeRamp("FlankRamp" .. tag .. "S", 26, 8, 24, Vector3.new(fx, 4, 66), Vector3.new(0, 0, -1), RAMP_COLOR, elevFolder)

		-- Mid-side ramp connecting center arena directly up to flank terrace
		makeRamp("FlankRamp" .. tag .. "Mid", 22, 8, 24, Vector3.new(side * 87, 4, 0), Vector3.new(side, 0, 0), RAMP_COLOR, elevFolder)
	end
end

function ArenaManager.Init()
	local oldBaseplate = workspace:FindFirstChild("Baseplate")
	if oldBaseplate then
		oldBaseplate:Destroy()
	end
	local oldSpawn = workspace:FindFirstChild("SpawnLocation")
	if oldSpawn then
		oldSpawn:Destroy()
	end

	arenaFolder = Instance.new("Folder")
	arenaFolder.Name = "TankyArena"
	arenaFolder.Parent = workspace

	wallsFolder = Instance.new("Folder")
	wallsFolder.Name = "DestructibleWalls"
	wallsFolder.Parent = arenaFolder

	tempWallsFolder = Instance.new("Folder")
	tempWallsFolder.Name = "TempWalls"
	tempWallsFolder.Parent = arenaFolder

	local size = TankConfig.ARENA_SIZE
	local half = size / 2

	-- Indestructible arcade arena floor (360x360)
	local floor = makeAnchoredPart("ArenaFloor", Vector3.new(size, 4, size), CFrame.new(0, -2, 0), Color3.fromRGB(52, 60, 74), arenaFolder)
	floor.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.4, 0.0, 1, 1)

	-- Center line (split neatly around center plateau & flank terraces) and team spawn zones
	makeAnchoredPart("MidLineW", Vector3.new(34, 0.12, 1.5), CFrame.new(-161, 0.06, 0), Color3.fromRGB(110, 124, 146), arenaFolder, Enum.Material.Neon).CanCollide = false
	makeAnchoredPart("MidLineE", Vector3.new(34, 0.12, 1.5), CFrame.new(161, 0.06, 0), Color3.fromRGB(110, 124, 146), arenaFolder, Enum.Material.Neon).CanCollide = false
	makeAnchoredPart("MidLineCenter", Vector3.new(70, 0.12, 1.5), CFrame.new(0, 12.08, 0), Color3.fromRGB(110, 124, 146), arenaFolder, Enum.Material.Neon).CanCollide = false

	makeAnchoredPart("BlueZone", Vector3.new(size - 12, 0.1, 32), CFrame.new(0, 0.05, -half + 24), Color3.fromRGB(40, 88, 152), arenaFolder).CanCollide = false
	makeAnchoredPart("RedZone", Vector3.new(size - 12, 0.1, 32), CFrame.new(0, 0.05, half - 24), Color3.fromRGB(152, 46, 56), arenaFolder).CanCollide = false

	-- Indestructible outer rim walls
	local rimH = 28
	local rimT = 8
	local rimColor = Color3.fromRGB(36, 42, 54)
	makeAnchoredPart("RimNorth", Vector3.new(size + rimT * 2, rimH, rimT), CFrame.new(0, rimH / 2, -half - rimT / 2), rimColor, arenaFolder)
	makeAnchoredPart("RimSouth", Vector3.new(size + rimT * 2, rimH, rimT), CFrame.new(0, rimH / 2, half + rimT / 2), rimColor, arenaFolder)
	makeAnchoredPart("RimWest", Vector3.new(rimT, rimH, size), CFrame.new(-half - rimT / 2, rimH / 2, 0), rimColor, arenaFolder)
	makeAnchoredPart("RimEast", Vector3.new(rimT, rimH, size), CFrame.new(half + rimT / 2, rimH / 2, 0), rimColor, arenaFolder)

	buildElevationGeometry(arenaFolder)
	ArenaManager.BuildDestructibleWalls()

	-- 5-minute TvT map reset timer
	task.spawn(function()
		local effectRemote = Remotes.Get("EffectFX")
		local remaining = TankConfig.ARENA_RESET_SECONDS
		while true do
			ReplicatedStorage:SetAttribute("ArenaResetTimer", remaining)
			task.wait(1)
			remaining -= 1
			if remaining <= 0 then
				ArenaManager.BuildDestructibleWalls()
				effectRemote:FireAllClients({
					kind = "ArenaReset",
				})
				remaining = TankConfig.ARENA_RESET_SECONDS
			end
		end
	end)
end

function ArenaManager.GetSpawnCFrame(teamName: string): CFrame
	local half = TankConfig.ARENA_SIZE / 2
	local randX = math.random(-95, 95)
	if teamName == "Blue" then
		return CFrame.lookAt(Vector3.new(randX, 3.2, -half + 24), Vector3.new(randX, 3.2, 0))
	else
		return CFrame.lookAt(Vector3.new(randX, 3.2, half - 24), Vector3.new(randX, 3.2, 0))
	end
end

-- Subdivides hit 6x6x6 blocks into 2x2x2 mini blocks on demand and carves out a crater of mini chunks
function ArenaManager.CarveImpact(hitPos: Vector3, carveRadius: number, directHitPart: BasePart?, impactDir: Vector3?)
	local folders = { wallsFolder, tempWallsFolder }
	local largeToSplit: { { part: BasePart, folder: Folder, isTemp: boolean } } = {}
	local miniToDestroy: { BasePart } = {}

	local splitCheckDist = carveRadius + LARGE_BLOCK_BOUND_RADIUS

	for idx, folder in ipairs(folders) do
		local isTemp = (idx == 2)
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("BasePart") and child:GetAttribute("Destructible") == true then
				local dist = (child.Position - hitPos).Magnitude
				if child:GetAttribute("IsMini") == true then
					if dist <= carveRadius or child == directHitPart then
						table.insert(miniToDestroy, child)
					end
				else
					if dist <= splitCheckDist or child == directHitPart then
						table.insert(largeToSplit, { part = child, folder = folder, isTemp = isTemp })
					end
				end
			end
		end
	end

	local carvedPositions: { Vector3 } = {}
	local sampleColor = BLOCK_COLORS.Standard

	for _, entry in ipairs(largeToSplit) do
		local block = entry.part
		if not block.Parent then
			continue
		end
		local center = block.Position
		local baseColor = (block:GetAttribute("BaseColor") :: Color3?) or block.Color
		sampleColor = baseColor
		block:Destroy()

		local carvedFromThis = 0
		local closestRemaining: Part? = nil
		local closestDist = math.huge

		for ix = -1, 1 do
			for iy = -1, 1 do
				for iz = -1, 1 do
					local subPos = center + Vector3.new(ix * MINI_SIZE, iy * MINI_SIZE, iz * MINI_SIZE)
					local d = (subPos - hitPos).Magnitude
					if d <= carveRadius then
						carvedFromThis += 1
						if #carvedPositions < 10 then
							table.insert(carvedPositions, subPos)
						end
					else
						local mini = createMiniBlock(subPos, baseColor, entry.folder, entry.isTemp)
						if d < closestDist then
							closestDist = d
							closestRemaining = mini
						end
					end
				end
			end
		end

		if carvedFromThis == 0 and block == directHitPart and closestRemaining then
			if #carvedPositions < 10 then
				table.insert(carvedPositions, closestRemaining.Position)
			end
			closestRemaining:Destroy()
		end
	end

	for _, mini in ipairs(miniToDestroy) do
		if mini.Parent then
			sampleColor = (mini:GetAttribute("BaseColor") :: Color3?) or mini.Color
			if #carvedPositions < 10 then
				table.insert(carvedPositions, mini.Position)
			end
			mini:Destroy()
		end
	end

	if #carvedPositions > 0 then
		Remotes.Get("EffectFX"):FireAllClients({
			kind = "WallCarve",
			position = hitPos,
			color = sampleColor,
			chunks = carvedPositions,
			direction = impactDir or Vector3.new(0, 1, 0),
		})
	end
end

function ArenaManager.SpawnTemporaryCover(position: Vector3, teamName: string)
	local bs = TankConfig.BLOCK_SIZE
	local snapped = Vector3.new(
		math.round(position.X / bs) * bs,
		math.max(bs * 0.5, math.round((position.Y - bs * 0.5) / bs) * bs + bs * 0.5),
		math.round(position.Z / bs) * bs
	)
	local half = TankConfig.ARENA_SIZE / 2 - bs
	snapped = Vector3.new(
		math.clamp(snapped.X, -half, half),
		math.clamp(snapped.Y, bs * 0.5, 36),
		math.clamp(snapped.Z, -half, half)
	)

	local palette = TankConfig.TEAM_COLORS[teamName] or TankConfig.TEAM_COLORS.Blue
	local block = makeAnchoredPart("TempCover", Vector3.new(bs - 0.1, bs - 0.1, bs - 0.1), CFrame.new(snapped), palette.primary, tempWallsFolder)
	block:SetAttribute("Destructible", true)
	block:SetAttribute("IsMini", false)
	block:SetAttribute("BaseColor", palette.primary)
	Debris:AddItem(block, 18)
end

return ArenaManager
