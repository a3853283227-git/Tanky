--!strict
-- ArenaManager.luau: Grounded concrete/steel 360x360 multi-level tactical arena with ramps, atmosphere, and lazy-subdividing voxel walls.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local ArenaManager = {}

local arenaFolder: Folder
local wallsFolder: Folder
local tempWallsFolder: Folder

local SUB_DIV = 3
local MINI_SIZE = TankConfig.BLOCK_SIZE / SUB_DIV
local LARGE_BLOCK_BOUND_RADIUS = TankConfig.BLOCK_SIZE * 0.87

local BLOCK_STYLES = {
	Standard = { color = Color3.fromRGB(162, 160, 154), material = Enum.Material.Concrete },
	Accent = { color = Color3.fromRGB(128, 122, 116), material = Enum.Material.Brick },
	Tower = { color = Color3.fromRGB(132, 120, 102), material = Enum.Material.Slate },
}

local FLOOR_COLOR = Color3.fromRGB(64, 68, 74)
local PLATFORM_COLOR = Color3.fromRGB(92, 96, 102)
local RAMP_COLOR = Color3.fromRGB(78, 84, 90)
local TRIM_COLOR = Color3.fromRGB(48, 52, 58)

local function setupGroundedLighting()
	Lighting.ClockTime = 14.2
	Lighting.GeographicLatitude = 32
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(56, 60, 68)
	Lighting.OutdoorAmbient = Color3.fromRGB(80, 86, 96)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25

	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atm then
		atm = Instance.new("Atmosphere")
		atm.Parent = Lighting
	end
	atm.Density = 0.25
	atm.Offset = 0.15
	atm.Color = Color3.fromRGB(178, 186, 194)
	atm.Decay = Color3.fromRGB(92, 102, 114)
	atm.Glare = 0.12
	atm.Haze = 1.4

	local cc = Lighting:FindFirstChild("GroundedGrade") :: ColorCorrectionEffect?
	if not cc then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "GroundedGrade"
		cc.Parent = Lighting
	end
	cc.Contrast = 0.08
	cc.Saturation = -0.14
	cc.Brightness = 0.0
	cc.TintColor = Color3.fromRGB(252, 248, 244)
end

local function makeAnchoredPart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = true
	p.Parent = parent
	return p
end

local function makeRamp(name: string, width: number, height: number, length: number, centerPos: Vector3, climbDir: Vector3, color: Color3, parent: Instance): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = Vector3.new(width, height, length)
	w.CFrame = CFrame.lookAt(centerPos, centerPos - climbDir.Unit)
	w.Color = color
	w.Material = Enum.Material.DiamondPlate
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Anchored = true
	w.CanCollide = true
	w.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.35, 0.0, 1, 1)
	w.Parent = parent
	return w
end

local function createDestructibleBlockAt(worldX: number, baseY: number, gridY: number, worldZ: number, style: { color: Color3, material: Enum.Material }, parent: Instance)
	local bs = TankConfig.BLOCK_SIZE
	local pos = Vector3.new(worldX, baseY + (gridY - 0.5) * bs, worldZ)
	local p = makeAnchoredPart("WallBlock", Vector3.new(bs - 0.08, bs - 0.08, bs - 0.08), CFrame.new(pos), style.color, parent, style.material)
	p:SetAttribute("Destructible", true)
	p:SetAttribute("IsMini", false)
	p:SetAttribute("BaseColor", style.color)
	return p
end

local function createMiniBlock(pos: Vector3, color: Color3, material: Enum.Material, parent: Instance, isTemp: boolean): Part
	local p = makeAnchoredPart("WallMini", Vector3.new(MINI_SIZE - 0.06, MINI_SIZE - 0.06, MINI_SIZE - 0.06), CFrame.new(pos), color, parent, material)
	p:SetAttribute("Destructible", true)
	p:SetAttribute("IsMini", true)
	p:SetAttribute("BaseColor", color)
	if isTemp then
		Debris:AddItem(p, 14)
	end
	return p
end

local function addMirroredStack(gx: number, gz: number, height: number, style: { color: Color3, material: Enum.Material }, baseY: number?)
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
				createDestructibleBlockAt(c[1] * bs, by, y, c[2] * bs, style, wallsFolder)
			end
		end
	end
end

function ArenaManager.BuildDestructibleWalls()
	wallsFolder:ClearAllChildren()
	tempWallsFolder:ClearAllChildren()

	-- 1. CENTRAL PLATEAU (+12 studs)
	addMirroredStack(4, 4, 3, BLOCK_STYLES.Tower, 12)
	addMirroredStack(4, 3, 2, BLOCK_STYLES.Accent, 12)
	addMirroredStack(3, 4, 2, BLOCK_STYLES.Accent, 12)
	addMirroredStack(0, 3, 2, BLOCK_STYLES.Standard, 12)

	-- 2. FLANK TERRACES (+8 studs)
	for _, gz in ipairs({ 3, 4, 5, 7 }) do
		addMirroredStack(18, gz, 2, BLOCK_STYLES.Standard, 8)
	end
	addMirroredStack(21, 5, 3, BLOCK_STYLES.Tower, 8)
	addMirroredStack(21, 0, 2, BLOCK_STYLES.Accent, 8)

	-- 3. GROUND LEVEL (Y = 0)
	addMirroredStack(11, 11, 4, BLOCK_STYLES.Tower, 0)
	addMirroredStack(11, 12, 3, BLOCK_STYLES.Accent, 0)
	addMirroredStack(12, 11, 3, BLOCK_STYLES.Accent, 0)

	for _, gx in ipairs({ 3, 4, 5 }) do
		addMirroredStack(gx, 14, 2, BLOCK_STYLES.Standard, 0)
	end
	for gx = -1, 1 do
		addMirroredStack(gx, 17, 2, BLOCK_STYLES.Accent, 0)
	end

	for gz = 14, 17 do
		addMirroredStack(15, gz, 3, BLOCK_STYLES.Accent, 0)
	end
	addMirroredStack(24, 14, 4, BLOCK_STYLES.Tower, 0)

	for gx = 6, 9 do
		addMirroredStack(gx, 21, 2, BLOCK_STYLES.Standard, 0)
	end
	addMirroredStack(9, 20, 3, BLOCK_STYLES.Tower, 0)
	addMirroredStack(16, 21, 2, BLOCK_STYLES.Standard, 0)
end

local function buildElevationGeometry(parent: Instance)
	local elevFolder = Instance.new("Folder")
	elevFolder.Name = "Elevation"
	elevFolder.Parent = parent

	-- 1. CENTRAL PLATEAU (+12 studs, 72x72) + 4 wide diamond-plate steel ramps
	local plat = makeAnchoredPart("CenterPlateau", Vector3.new(72, 12, 72), CFrame.new(0, 6, 0), PLATFORM_COLOR, elevFolder, Enum.Material.Concrete)
	plat.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.35, 0.0, 1, 1)

	makeAnchoredPart("CenterTrimN", Vector3.new(70, 0.14, 1.4), CFrame.new(0, 12.07, -34.5), TRIM_COLOR, elevFolder, Enum.Material.Metal).CanCollide = false
	makeAnchoredPart("CenterTrimS", Vector3.new(70, 0.14, 1.4), CFrame.new(0, 12.07, 34.5), TRIM_COLOR, elevFolder, Enum.Material.Metal).CanCollide = false
	makeAnchoredPart("CenterTrimW", Vector3.new(1.4, 0.14, 70), CFrame.new(-34.5, 12.07, 0), TRIM_COLOR, elevFolder, Enum.Material.Metal).CanCollide = false
	makeAnchoredPart("CenterTrimE", Vector3.new(1.4, 0.14, 70), CFrame.new(34.5, 12.07, 0), TRIM_COLOR, elevFolder, Enum.Material.Metal).CanCollide = false

	makeRamp("CenterRampNorth", 24, 12, 30, Vector3.new(0, 6, -51), Vector3.new(0, 0, 1), RAMP_COLOR, elevFolder)
	makeRamp("CenterRampSouth", 24, 12, 30, Vector3.new(0, 6, 51), Vector3.new(0, 0, -1), RAMP_COLOR, elevFolder)
	makeRamp("CenterRampWest", 24, 12, 30, Vector3.new(-51, 6, 0), Vector3.new(1, 0, 0), RAMP_COLOR, elevFolder)
	makeRamp("CenterRampEast", 24, 12, 30, Vector3.new(51, 6, 0), Vector3.new(-1, 0, 0), RAMP_COLOR, elevFolder)

	-- 2. EAST & WEST FLANK TERRACES (+8 studs, 42x108)
	for _, side in ipairs({ -1, 1 }) do
		local tag = if side < 0 then "West" else "East"
		local fx = side * 120
		local terrace = makeAnchoredPart("FlankTerrace" .. tag, Vector3.new(42, 8, 108), CFrame.new(fx, 4, 0), PLATFORM_COLOR, elevFolder, Enum.Material.Concrete)
		terrace.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.35, 0.0, 1, 1)

		makeAnchoredPart("FlankTrim" .. tag, Vector3.new(1.4, 0.14, 104), CFrame.new(fx - side * 19.5, 8.07, 0), TRIM_COLOR, elevFolder, Enum.Material.Metal).CanCollide = false

		makeRamp("FlankRamp" .. tag .. "N", 26, 8, 24, Vector3.new(fx, 4, -66), Vector3.new(0, 0, 1), RAMP_COLOR, elevFolder)
		makeRamp("FlankRamp" .. tag .. "S", 26, 8, 24, Vector3.new(fx, 4, 66), Vector3.new(0, 0, -1), RAMP_COLOR, elevFolder)
		makeRamp("FlankRamp" .. tag .. "Mid", 22, 8, 24, Vector3.new(side * 87, 4, 0), Vector3.new(side, 0, 0), RAMP_COLOR, elevFolder)
	end
end

function ArenaManager.Init()
	setupGroundedLighting()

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

	-- Weathered concrete arena slab
	local floor = makeAnchoredPart("ArenaFloor", Vector3.new(size, 4, size), CFrame.new(0, -2, 0), FLOOR_COLOR, arenaFolder, Enum.Material.Concrete)
	floor.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.4, 0.0, 1, 1)

	-- Muted tactical floor markings (no neon)
	local lineCol = Color3.fromRGB(142, 132, 98)
	makeAnchoredPart("MidLineW", Vector3.new(34, 0.1, 1.4), CFrame.new(-161, 0.05, 0), lineCol, arenaFolder, Enum.Material.Concrete).CanCollide = false
	makeAnchoredPart("MidLineE", Vector3.new(34, 0.1, 1.4), CFrame.new(161, 0.05, 0), lineCol, arenaFolder, Enum.Material.Concrete).CanCollide = false
	makeAnchoredPart("MidLineCenter", Vector3.new(70, 0.1, 1.4), CFrame.new(0, 12.05, 0), lineCol, arenaFolder, Enum.Material.Concrete).CanCollide = false

	makeAnchoredPart("BlueZone", Vector3.new(size - 12, 0.08, 32), CFrame.new(0, 0.04, -half + 24), Color3.fromRGB(54, 72, 92), arenaFolder, Enum.Material.Concrete).CanCollide = false
	makeAnchoredPart("RedZone", Vector3.new(size - 12, 0.08, 32), CFrame.new(0, 0.04, half - 24), Color3.fromRGB(98, 56, 56), arenaFolder, Enum.Material.Concrete).CanCollide = false

	-- Concrete perimeter walls (low enough for Giga Sniper ring-out!)
	local rimH = 18
	local rimT = 8
	local rimColor = Color3.fromRGB(52, 56, 62)
	makeAnchoredPart("RimNorth", Vector3.new(size + rimT * 2, rimH, rimT), CFrame.new(0, rimH / 2, -half - rimT / 2), rimColor, arenaFolder, Enum.Material.Concrete)
	makeAnchoredPart("RimSouth", Vector3.new(size + rimT * 2, rimH, rimT), CFrame.new(0, rimH / 2, half + rimT / 2), rimColor, arenaFolder, Enum.Material.Concrete)
	makeAnchoredPart("RimWest", Vector3.new(rimT, rimH, size), CFrame.new(-half - rimT / 2, rimH / 2, 0), rimColor, arenaFolder, Enum.Material.Concrete)
	makeAnchoredPart("RimEast", Vector3.new(rimT, rimH, size), CFrame.new(half + rimT / 2, rimH / 2, 0), rimColor, arenaFolder, Enum.Material.Concrete)

	buildElevationGeometry(arenaFolder)
	ArenaManager.BuildDestructibleWalls()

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
	local sampleColor = BLOCK_STYLES.Standard.color

	for _, entry in ipairs(largeToSplit) do
		local block = entry.part
		if not block.Parent then
			continue
		end
		local center = block.Position
		local baseColor = (block:GetAttribute("BaseColor") :: Color3?) or block.Color
		local mat = block.Material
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
						local mini = createMiniBlock(subPos, baseColor, mat, entry.folder, entry.isTemp)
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
	local block = makeAnchoredPart("TempCover", Vector3.new(bs - 0.1, bs - 0.1, bs - 0.1), CFrame.new(snapped), palette.secondary, tempWallsFolder, Enum.Material.Metal)
	block:SetAttribute("Destructible", true)
	block:SetAttribute("IsMini", false)
	block:SetAttribute("BaseColor", palette.secondary)
	Debris:AddItem(block, 18)
end

return ArenaManager
