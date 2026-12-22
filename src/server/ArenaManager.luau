--!strict
-- ArenaManager.luau: Bouwt een symmetrische arcade-arena met sloopbare blok-muren en een 5-minuten map-reset.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local ArenaManager = {}

local arenaFolder: Folder
local wallsFolder: Folder
local tempWallsFolder: Folder

local BLOCK_COLORS = {
	Standard = Color3.fromRGB(224, 228, 238),
	Accent = Color3.fromRGB(186, 198, 218),
	Tower = Color3.fromRGB(246, 206, 98),
}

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

local function createDestructibleBlock(gridX: number, gridY: number, gridZ: number, hp: number, color: Color3, parent: Instance)
	local bs = TankConfig.BLOCK_SIZE
	local pos = Vector3.new(gridX * bs, (gridY - 0.5) * bs, gridZ * bs)
	local p = makeAnchoredPart("WallBlock", Vector3.new(bs - 0.12, bs - 0.12, bs - 0.12), CFrame.new(pos), color, parent)
	p:SetAttribute("Destructible", true)
	p:SetAttribute("MaxHP", hp)
	p:SetAttribute("HP", hp)
	p:SetAttribute("BaseColor", color)
	return p
end

-- Spiegelt elk muurblok over X én Z voor gegarandeerd eerlijke PvP-symmetrie
local function addMirroredStack(gx: number, gz: number, height: number, hp: number, color: Color3)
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
				createDestructibleBlock(c[1], y, c[2], hp, color, wallsFolder)
			end
		end
	end
end

function ArenaManager.BuildDestructibleWalls()
	wallsFolder:ClearAllChildren()
	tempWallsFolder:ClearAllChildren()

	-- Centrale 4-hoge klimbare pilaren (geweldig voor Wallclimber & Zweef-romp!)
	addMirroredStack(2, 2, 4, 110, BLOCK_COLORS.Tower)
	addMirroredStack(2, 3, 3, 95, BLOCK_COLORS.Accent)
	addMirroredStack(3, 2, 3, 95, BLOCK_COLORS.Accent)

	-- Lange midden-dekking muren (sloopbaar om schietlijnen te openen)
	for gx = -1, 1 do
		addMirroredStack(gx, 6, 2, 75, BLOCK_COLORS.Standard)
	end

	-- Flank-muren van 4 hoog zodat Wallclimber en Zweef-romp hoge hoeken kunnen pakken
	for gz = -2, 2 do
		addMirroredStack(9, gz, 4, 90, BLOCK_COLORS.Accent)
	end

	-- L-vormige bunkers richting de team-spawns
	for gx = 4, 6 do
		addMirroredStack(gx, 9, 2, 85, BLOCK_COLORS.Standard)
	end
	addMirroredStack(6, 8, 3, 85, BLOCK_COLORS.Tower)
	addMirroredStack(6, 7, 2, 80, BLOCK_COLORS.Standard)
end

function ArenaManager.Init()
	-- Verwijder eventuele standaard Studio Baseplate zodat onze arcade-vloer schoon ligt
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

	-- Strakke arcade-vloer (onverwoestbaar, zoals gekozen)
	local floor = makeAnchoredPart("ArenaFloor", Vector3.new(size, 4, size), CFrame.new(0, -2, 0), Color3.fromRGB(52, 60, 74), arenaFolder)
	floor.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.4, 0.0, 1, 1)

	-- Subtiele middenlijn en team-zones
	makeAnchoredPart("MidLine", Vector3.new(size - 4, 0.12, 1.5), CFrame.new(0, 0.06, 0), Color3.fromRGB(110, 124, 146), arenaFolder, Enum.Material.Neon).CanCollide = false
	makeAnchoredPart("BlueZone", Vector3.new(size - 8, 0.1, 24), CFrame.new(0, 0.05, -half + 16), Color3.fromRGB(40, 88, 152), arenaFolder).CanCollide = false
	makeAnchoredPart("RedZone", Vector3.new(size - 8, 0.1, 24), CFrame.new(0, 0.05, half - 16), Color3.fromRGB(152, 46, 56), arenaFolder).CanCollide = false

	-- Onverwoestbare buitenmuren (ook 18 hoog zodat Wallclimber/Zweef-romp de randen kan gebruiken!)
	local rimH = 22
	local rimT = 6
	local rimColor = Color3.fromRGB(36, 42, 54)
	makeAnchoredPart("RimNorth", Vector3.new(size + rimT * 2, rimH, rimT), CFrame.new(0, rimH / 2, -half - rimT / 2), rimColor, arenaFolder)
	makeAnchoredPart("RimSouth", Vector3.new(size + rimT * 2, rimH, rimT), CFrame.new(0, rimH / 2, half + rimT / 2), rimColor, arenaFolder)
	makeAnchoredPart("RimWest", Vector3.new(rimT, rimH, size), CFrame.new(-half - rimT / 2, rimH / 2, 0), rimColor, arenaFolder)
	makeAnchoredPart("RimEast", Vector3.new(rimT, rimH, size), CFrame.new(half + rimT / 2, rimH / 2, 0), rimColor, arenaFolder)

	ArenaManager.BuildDestructibleWalls()

	-- 5-minuten TvT map-reset timer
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
	local randX = math.random(-48, 48)
	if teamName == "Blue" then
		-- Kijkt naar +Z (midden van arena)
		return CFrame.lookAt(Vector3.new(randX, 3.2, -half + 16), Vector3.new(randX, 3.2, 0))
	else
		-- Kijkt naar -Z (midden van arena)
		return CFrame.lookAt(Vector3.new(randX, 3.2, half - 16), Vector3.new(randX, 3.2, 0))
	end
end

function ArenaManager.DamageBlock(block: BasePart, damage: number, hitPos: Vector3)
	if not block or not block.Parent then
		return
	end
	if block:GetAttribute("Destructible") ~= true then
		return
	end

	local hp = (block:GetAttribute("HP") :: number? or 50) - damage
	local maxHP = block:GetAttribute("MaxHP") :: number? or 100
	local baseColor = block:GetAttribute("BaseColor") :: Color3? or block.Color

	if hp <= 0 then
		local pos = block.Position
		local col = block.Color
		block:Destroy()
		Remotes.Get("EffectFX"):FireAllClients({
			kind = "BlockBreak",
			position = pos,
			color = col,
		})
	else
		block:SetAttribute("HP", hp)
		local ratio = math.clamp(hp / maxHP, 0.15, 1)
		-- Donkere tint als schade-indicator + korte hit-flash
		local damagedColor = baseColor:Lerp(Color3.fromRGB(48, 42, 46), 1 - ratio)
		block.Color = Color3.new(1, 1, 1)
		task.delay(0.06, function()
			if block and block.Parent then
				block.Color = damagedColor
			end
		end)
		Remotes.Get("EffectFX"):FireAllClients({
			kind = "BlockHit",
			position = hitPos,
			color = baseColor,
		})
	end
end

function ArenaManager.SpawnTemporaryCover(position: Vector3, teamName: string)
	local bs = TankConfig.BLOCK_SIZE
	-- Snap losjes naar het blok-grid zodat dekking strak aansluit
	local snapped = Vector3.new(
		math.round(position.X / bs) * bs,
		math.max(bs * 0.5, math.round((position.Y - bs * 0.5) / bs) * bs + bs * 0.5),
		math.round(position.Z / bs) * bs
	)
	local half = TankConfig.ARENA_SIZE / 2 - bs
	snapped = Vector3.new(
		math.clamp(snapped.X, -half, half),
		math.clamp(snapped.Y, bs * 0.5, 24),
		math.clamp(snapped.Z, -half, half)
	)

	local palette = TankConfig.TEAM_COLORS[teamName] or TankConfig.TEAM_COLORS.Blue
	local block = makeAnchoredPart("TempCover", Vector3.new(bs - 0.15, bs - 0.15, bs - 0.15), CFrame.new(snapped), palette.primary, tempWallsFolder)
	block:SetAttribute("Destructible", true)
	block:SetAttribute("MaxHP", 65)
	block:SetAttribute("HP", 65)
	block:SetAttribute("BaseColor", palette.primary)
	Debris:AddItem(block, 18)
end

return ArenaManager
