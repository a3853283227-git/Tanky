--!strict
-- TankManager.luau: Manages teams, player & bot loadouts, 3D tank spawns (avatar out of hatch), HP, XP, and score.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local TankBuilder = require(Shared.TankBuilder)
local Remotes = require(Shared.Remotes)

local ArenaManager = require(script.Parent.ArenaManager)

export type PlayerRecord = {
	player: Player?,
	isBot: boolean,
	botId: string?,
	displayName: string,
	team: string,
	loadout: TankConfig.Loadout,
	level: number,
	xp: number,
	hp: number,
	maxHP: number,
	alive: boolean,
	lastFireTime: number,
	turretYaw: number,
	botImpulse: Vector3,
	tank: TankBuilder.BuiltTank?,
}

local TankManager = {}

local records: { [Player]: PlayerRecord } = {}
local botRecords: { [string]: PlayerRecord } = {}
local botCounter = 0
local tanksFolder: Folder
local teamScores = { Blue = 0, Red = 0 }
local entityMode = "Character" -- Default: Grounded Character Shooter ("Character" | "Tank")

local function syncScores()
	ReplicatedStorage:SetAttribute("BlueScore", teamScores.Blue)
	ReplicatedStorage:SetAttribute("RedScore", teamScores.Red)
end

local function syncBotCount()
	local count = 0
	for _ in pairs(botRecords) do
		count += 1
	end
	ReplicatedStorage:SetAttribute("BotCount", count)
end

local function pickBalancedTeam(): string
	local blueCount, redCount = 0, 0
	for _, rec in pairs(records) do
		if rec.team == "Blue" then
			blueCount += 1
		elseif rec.team == "Red" then
			redCount += 1
		end
	end
	if blueCount <= redCount then
		return "Blue"
	else
		return "Red"
	end
end

local function updateOverheadBar(rec: PlayerRecord)
	if not rec.tank then
		return
	end
	local model = rec.tank.model
	model:SetAttribute("HP", math.max(0, math.round(rec.hp)))
	model:SetAttribute("MaxHP", math.round(rec.maxHP))

	local gui = rec.tank.turretPivot:FindFirstChild("OverheadHP")
	if gui and gui:IsA("BillboardGui") then
		local fill = gui:FindFirstChild("BarFill", true)
		if fill and fill:IsA("Frame") then
			fill.Size = UDim2.fromScale(math.clamp(rec.hp / math.max(1, rec.maxHP), 0, 1), 1)
		end
	end
end

local function pushState(rec: PlayerRecord)
	if not rec.player then
		return
	end
	Remotes.Get("PlayerState"):FireClient(rec.player, {
		team = rec.team,
		loadout = rec.loadout,
		level = rec.level,
		xp = rec.xp,
		xpNeeded = rec.level * 100,
		hp = rec.hp,
		maxHP = rec.maxHP,
		alive = rec.alive,
	})
end

local function attachOverheadBillboard(rec: PlayerRecord, pivot: BasePart)
	local palette = TankConfig.TEAM_COLORS[rec.team] or TankConfig.TEAM_COLORS.Blue
	local bb = Instance.new("BillboardGui")
	bb.Name = "OverheadHP"
	bb.Adornee = pivot
	bb.Size = UDim2.fromOffset(110, 28)
	bb.StudsOffset = Vector3.new(0, 5.4, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 120
	if rec.player then
		-- Hide own overhead name & HP bar; other players still see it
		bb.PlayerToHideFrom = rec.player
	end
	bb.Parent = pivot

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, 0, 0, 14)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Text = rec.displayName
	nameLbl.TextColor3 = Color3.new(1, 1, 1)
	nameLbl.TextStrokeTransparency = 0.35
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 12
	nameLbl.Parent = bb

	local barBg = Instance.new("Frame")
	barBg.Size = UDim2.new(1, 0, 0, 8)
	barBg.Position = UDim2.fromOffset(0, 17)
	barBg.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
	barBg.BorderSizePixel = 0
	barBg.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = barBg

	local fill = Instance.new("Frame")
	fill.Name = "BarFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = palette.primary
	fill.BorderSizePixel = 0
	fill.Parent = barBg

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 4)
	fillCorner.Parent = fill
end

local function attachBotCommander(built: TankBuilder.BuiltTank, teamName: string)
	local palette = TankConfig.TEAM_COLORS[teamName] or TankConfig.TEAM_COLORS.Blue

	if built.entityMode == "Character" then
		-- Grounded upright tactical bot soldier
		local pivotCF = built.turretPivot.CFrame
		local parts = {
			{ name = "BotLeftLeg", size = Vector3.new(0.85, 2.0, 0.9), cf = pivotCF * CFrame.new(-0.48, -1.9, 0), col = Color3.fromRGB(48, 52, 56), mat = Enum.Material.Fabric },
			{ name = "BotRightLeg", size = Vector3.new(0.85, 2.0, 0.9), cf = pivotCF * CFrame.new(0.48, -1.9, 0), col = Color3.fromRGB(48, 52, 56), mat = Enum.Material.Fabric },
			{ name = "BotTorso", size = Vector3.new(1.9, 2.0, 1.0), cf = pivotCF * CFrame.new(0, 0.1, 0), col = palette.primary, mat = Enum.Material.Fabric },
			{ name = "BotLeftArm", size = Vector3.new(0.75, 1.9, 0.8), cf = pivotCF * CFrame.new(-1.35, 0.1, 0), col = palette.secondary, mat = Enum.Material.Fabric },
			{ name = "BotRightArm", size = Vector3.new(0.75, 1.9, 0.8), cf = pivotCF * CFrame.new(1.35, 0.15, -0.35), col = palette.secondary, mat = Enum.Material.Fabric },
			{ name = "BotHead", size = Vector3.new(1.3, 1.3, 1.3), cf = pivotCF * CFrame.new(0, 1.8, 0), col = Color3.fromRGB(196, 178, 158), mat = Enum.Material.SmoothPlastic },
			{ name = "BotHelmet", size = Vector3.new(1.42, 0.65, 1.42), cf = pivotCF * CFrame.new(0, 2.25, 0), col = palette.secondary, mat = Enum.Material.Metal },
			{ name = "BotVisor", size = Vector3.new(1.1, 0.3, 0.2), cf = pivotCF * CFrame.new(0, 1.88, -0.62), col = Color3.fromRGB(36, 42, 48), mat = Enum.Material.Glass },
		}
		for _, spec in ipairs(parts) do
			local p = Instance.new("Part")
			p.Name = spec.name
			p.Size = spec.size
			p.CFrame = spec.cf
			p.Color = spec.col
			p.Material = spec.mat or Enum.Material.SmoothPlastic
			p.CanCollide = false
			p.Massless = true
			p.Parent = built.model

			local w = Instance.new("WeldConstraint")
			w.Part0 = built.turretPivot
			w.Part1 = p
			w.Parent = built.turretPivot
		end
		return
	end

	local seatCF = built.seat.CFrame

	local torso = Instance.new("Part")
	torso.Name = "BotTorso"
	torso.Size = Vector3.new(1.5, 1.3, 1.0)
	torso.CFrame = seatCF * CFrame.new(0, 1.45, 0)
	torso.Color = palette.secondary
	torso.Material = Enum.Material.SmoothPlastic
	torso.CanCollide = false
	torso.Massless = true
	torso.Parent = built.model

	local head = Instance.new("Part")
	head.Name = "BotHead"
	head.Size = Vector3.new(1.25, 1.25, 1.25)
	head.CFrame = seatCF * CFrame.new(0, 2.55, 0)
	head.Color = Color3.fromRGB(235, 240, 248)
	head.Material = Enum.Material.SmoothPlastic
	head.CanCollide = false
	head.Massless = true
	head.Parent = built.model

	local visor = Instance.new("Part")
	visor.Name = "BotVisor"
	visor.Size = Vector3.new(1.0, 0.36, 0.25)
	visor.CFrame = seatCF * CFrame.new(0, 2.6, -0.58)
	visor.Color = palette.shot
	visor.Material = Enum.Material.Neon
	visor.CanCollide = false
	visor.Massless = true
	visor.Parent = built.model

	for _, p in ipairs({ torso, head, visor }) do
		local w = Instance.new("WeldConstraint")
		w.Part0 = built.turretPivot
		w.Part1 = p
		w.Parent = built.turretPivot
	end
end

local function cleanupTank(rec: PlayerRecord)
	if rec.tank then
		if rec.player then
			local char = rec.player.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Sit = false
					hum.PlatformStand = false
				end
				for _, desc in ipairs(char:GetDescendants()) do
					if (desc:IsA("Weld") and desc.Name == "SeatWeld") or (desc:IsA("WeldConstraint") and desc.Name == "CharacterAttachWeld") then
						desc:Destroy()
					end
				end
			end
		end
		rec.tank.model:Destroy()
		rec.tank = nil
	end
end

function TankManager.SpawnTank(player: Player, preserveCFrame: CFrame?, preserveHpRatio: number?)
	local rec = records[player]
	if not rec then
		return
	end
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not hrp or hum.Health <= 0 then
		return
	end

	cleanupTank(rec)

	local derived = TankConfig.ComputeDerived(rec.loadout)
	rec.maxHP = derived.maxHP
	rec.hp = if preserveHpRatio then math.clamp(rec.maxHP * preserveHpRatio, 1, rec.maxHP) else rec.maxHP
	rec.alive = true

	local spawnCF = preserveCFrame or ArenaManager.GetSpawnCFrame(rec.team)
	local built = TankBuilder.Build(rec.loadout, rec.team, spawnCF, entityMode)
	built.model.Name = "Tank_" .. player.Name
	built.model:SetAttribute("OwnerUserId", player.UserId)
	built.model:SetAttribute("Team", rec.team)
	built.model:SetAttribute("Hull", rec.loadout.hull)
	built.model:SetAttribute("Turret", rec.loadout.turret)
	built.model:SetAttribute("Shape", rec.loadout.shape)
	built.model:SetAttribute("EntityMode", entityMode)
	built.model.Parent = tanksFolder

	attachOverheadBillboard(rec, built.turretPivot)
	rec.tank = built
	rec.turretYaw = (built.model:GetAttribute("TurretYaw") :: number?) or 0

	-- Keep avatar weightless & in AvatarNoCollide group so Roblox Humanoid NEVER re-enables LowerTorso/UpperTorso floor/wall collision!
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Massless = true
			desc.CanCollide = false
			desc.CollisionGroup = "AvatarNoCollide"
		end
	end

	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.JumpPower = 0
	hum.JumpHeight = 0
	hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)

	if entityMode == "Character" then
		-- Stand avatar upright facing turret aim without seated bent legs
		hum.Sit = false
		hum.PlatformStand = true
		hrp.CFrame = built.turretPivot.CFrame * CFrame.new(0, 0.25, 0)
		local attachWeld = Instance.new("WeldConstraint")
		attachWeld.Name = "CharacterAttachWeld"
		attachWeld.Part0 = built.turretPivot
		attachWeld.Part1 = hrp
		attachWeld.Parent = hrp
	else
		hum.PlatformStand = false
		hrp.CFrame = built.seat.CFrame * CFrame.new(0, 1.5, 0)
		built.seat.Disabled = false
		built.seat:Sit(hum)
	end

	-- Grant network ownership to player for 60 FPS responsive controls
	pcall(function()
		built.chassis:SetNetworkOwner(player)
	end)

	updateOverheadBar(rec)
	pushState(rec)
end

function TankManager.RespawnBot(rec: PlayerRecord)
	if not rec.botId or not botRecords[rec.botId] then
		return
	end
	cleanupTank(rec)

	local derived = TankConfig.ComputeDerived(rec.loadout)
	rec.maxHP = derived.maxHP
	rec.hp = rec.maxHP
	rec.alive = true
	rec.botImpulse = Vector3.zero

	local spawnCF = ArenaManager.GetSpawnCFrame(rec.team)
	local built = TankBuilder.Build(rec.loadout, rec.team, spawnCF, entityMode)
	built.model.Name = "Tank_" .. rec.botId
	built.model:SetAttribute("BotId", rec.botId)
	built.model:SetAttribute("Team", rec.team)
	built.model:SetAttribute("Hull", rec.loadout.hull)
	built.model:SetAttribute("Turret", rec.loadout.turret)
	built.model:SetAttribute("Shape", rec.loadout.shape)
	built.model:SetAttribute("EntityMode", entityMode)
	built.model.Parent = tanksFolder

	attachBotCommander(built, rec.team)
	attachOverheadBillboard(rec, built.turretPivot)
	rec.tank = built
	rec.turretYaw = (built.model:GetAttribute("TurretYaw") :: number?) or 0

	pcall(function()
		built.chassis:SetNetworkOwner(nil)
	end)

	updateOverheadBar(rec)
end

function TankManager.SpawnBot(teamName: string, customLoadout: TankConfig.Loadout?): PlayerRecord
	botCounter += 1
	local botId = "Bot_" .. tostring(botCounter)
	local shapes = { "Dome", "Cylinder", "Box" }
	local hulls = { "Treads", "Wallclimber", "Hover", "Spring", "Rubber" }
	local turrets = { "AssaultRifle", "SMG", "Shotgun", "PiercingDMR" }

	local loadout = customLoadout or {
		shape = shapes[math.random(1, #shapes)],
		hull = hulls[math.random(1, #hulls)],
		turret = turrets[math.random(1, #turrets)],
		stats = {
			Armor = 3,
			Mobility = 3,
			BulletSize = 2,
			Force = 2,
			FireRate = 2,
			Damage = 3,
		},
	}

	local rec: PlayerRecord = {
		player = nil,
		isBot = true,
		botId = botId,
		displayName = string.format("%s Bot #%d", teamName, botCounter),
		team = teamName,
		loadout = loadout,
		level = 1,
		xp = 0,
		hp = 100,
		maxHP = 100,
		alive = false,
		lastFireTime = 0,
		turretYaw = 0,
		botImpulse = Vector3.zero,
		tank = nil,
	}

	botRecords[botId] = rec
	TankManager.RespawnBot(rec)
	syncBotCount()
	return rec
end

function TankManager.ClearBots()
	for id, rec in pairs(botRecords) do
		cleanupTank(rec)
		botRecords[id] = nil
	end
	syncBotCount()
end

function TankManager.GetBotRecords(): { PlayerRecord }
	local list: { PlayerRecord } = {}
	for _, rec in pairs(botRecords) do
		table.insert(list, rec)
	end
	return list
end

function TankManager.GetAllRecords(): { PlayerRecord }
	local list: { PlayerRecord } = {}
	for _, rec in pairs(records) do
		table.insert(list, rec)
	end
	for _, rec in pairs(botRecords) do
		table.insert(list, rec)
	end
	return list
end

function TankManager.GetRecord(player: Player): PlayerRecord?
	return records[player]
end

function TankManager.GetRecordFromPart(part: BasePart): PlayerRecord?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local uid = model:GetAttribute("OwnerUserId")
		if typeof(uid) == "number" then
			local owner = Players:GetPlayerByUserId(uid)
			if owner then
				return records[owner]
			end
		end
		local botId = model:GetAttribute("BotId")
		if typeof(botId) == "string" and botRecords[botId] then
			return botRecords[botId]
		end
		local charPlayer = Players:GetPlayerFromCharacter(model)
		if charPlayer and records[charPlayer] then
			return records[charPlayer]
		end
		model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model") or nil
	end
	return nil
end

function TankManager.AwardXP(rec: PlayerRecord, amount: number)
	if rec.isBot or not rec.player then
		return
	end
	rec.xp += amount
	while rec.xp >= rec.level * 100 do
		rec.xp -= rec.level * 100
		rec.level += 1
		Remotes.Get("EffectFX"):FireClient(rec.player, {
			kind = "LevelUp",
			level = rec.level,
		})
	end
	pushState(rec)
end

function TankManager.DamageTank(targetRec: PlayerRecord, damage: number, attackerRec: PlayerRecord?, hitPos: Vector3, knockbackVec: Vector3?)
	if not targetRec.alive or not targetRec.tank then
		return
	end

	targetRec.hp -= damage
	updateOverheadBar(targetRec)
	pushState(targetRec)

	if attackerRec and attackerRec.player then
		Remotes.Get("EffectFX"):FireClient(attackerRec.player, {
			kind = "HitMarker",
			damage = math.round(damage),
			position = hitPos,
		})
	end

	if knockbackVec and targetRec.tank then
		if targetRec.player then
			Remotes.Get("EffectFX"):FireClient(targetRec.player, {
				kind = "Knockback",
				impulse = knockbackVec,
			})
		elseif targetRec.isBot then
			targetRec.botImpulse += knockbackVec
		end
	end

	if targetRec.hp <= 0 then
		targetRec.alive = false
		local deathPos = targetRec.tank.chassis.Position
		local palette = TankConfig.TEAM_COLORS[targetRec.team] or TankConfig.TEAM_COLORS.Blue

		cleanupTank(targetRec)
		pushState(targetRec)

		Remotes.Get("EffectFX"):FireAllClients({
			kind = "TankExplode",
			position = deathPos,
			color = palette.primary,
		})

		if attackerRec and attackerRec ~= targetRec then
			teamScores[attackerRec.team] = (teamScores[attackerRec.team] or 0) + 1
			syncScores()
			TankManager.AwardXP(attackerRec, 45)
		end

		-- Fast arcade respawn (2.5s)
		task.delay(2.5, function()
			if targetRec.isBot then
				if targetRec.botId and botRecords[targetRec.botId] then
					TankManager.RespawnBot(targetRec)
				end
			elseif targetRec.player and targetRec.player.Parent == Players then
				TankManager.SpawnTank(targetRec.player)
			end
		end)
	end
end

function TankManager.GetEntityMode(): string
	return entityMode
end

function TankManager.SetEntityMode(newMode: string)
	if newMode ~= "Tank" and newMode ~= "Character" then
		return
	end
	if entityMode == newMode then
		return
	end
	entityMode = newMode
	ReplicatedStorage:SetAttribute("EntityMode", entityMode)

	-- Live-rebuild all alive players & bots in place
	for player, rec in pairs(records) do
		if rec.alive and rec.tank then
			local curPos = rec.tank.chassis.Position
			local ratio = rec.hp / math.max(1, rec.maxHP)
			TankManager.SpawnTank(player, CFrame.new(curPos) * CFrame.Angles(0, rec.turretYaw, 0), ratio)
		end
	end
	for _, botRec in pairs(botRecords) do
		if botRec.alive and botRec.tank then
			local curPos = botRec.tank.chassis.Position
			local ratio = botRec.hp / math.max(1, botRec.maxHP)
			local savedYaw = botRec.turretYaw
			cleanupTank(botRec)
			local built = TankBuilder.Build(botRec.loadout, botRec.team, CFrame.new(curPos) * CFrame.Angles(0, savedYaw, 0), entityMode)
			built.model.Name = "Tank_" .. (botRec.botId :: string)
			built.model:SetAttribute("BotId", botRec.botId)
			built.model:SetAttribute("Team", botRec.team)
			built.model:SetAttribute("Hull", botRec.loadout.hull)
			built.model:SetAttribute("Turret", botRec.loadout.turret)
			built.model:SetAttribute("Shape", botRec.loadout.shape)
			built.model:SetAttribute("EntityMode", entityMode)
			built.model.Parent = tanksFolder
			attachBotCommander(built, botRec.team)
			attachOverheadBillboard(botRec, built.turretPivot)
			botRec.tank = built
			botRec.turretYaw = savedYaw
			botRec.hp = math.clamp(botRec.maxHP * ratio, 1, botRec.maxHP)
			pcall(function()
				built.chassis:SetNetworkOwner(nil)
			end)
			updateOverheadBar(botRec)
		end
	end
end

function TankManager.TriggerGigaLaunch(rec: PlayerRecord, backDir: Vector3)
	if not rec.alive or not rec.tank then
		return
	end
	local model = rec.tank.model
	if model:GetAttribute("GigaLaunched") == true then
		return
	end
	model:SetAttribute("GigaLaunched", true)

	-- Disable collision cylinder so even with back flat against a wall, recoil blasts you off the map
	local col = model:FindFirstChild("CollisionCylinder")
	if col and col:IsA("BasePart") then
		col.CanCollide = false
	end

	local flatBack = Vector3.new(backDir.X, 0, backDir.Z)
	local launchDir = if flatBack.Magnitude > 0.05 then flatBack.Unit else Vector3.new(0, 0, 1)
	local launchVel = launchDir * 290 + Vector3.new(0, 135, 0)

	if rec.player then
		Remotes.Get("EffectFX"):FireClient(rec.player, {
			kind = "GigaLaunch",
			velocity = launchVel,
		})
	else
		rec.botImpulse += launchVel
	end

	-- Guaranteed ring-out death after dramatic flight off the arena
	local launchedModel = model
	task.delay(1.45, function()
		if rec.alive and rec.tank and rec.tank.model == launchedModel then
			TankManager.DamageTank(rec, 99999, nil, rec.tank.chassis.Position, nil)
		end
	end)
end

function TankManager.Init()
	pcall(function()
		PhysicsService:RegisterCollisionGroup("AvatarNoCollide")
	end)
	PhysicsService:CollisionGroupSetCollidable("AvatarNoCollide", "Default", false)
	PhysicsService:CollisionGroupSetCollidable("AvatarNoCollide", "AvatarNoCollide", false)

	tanksFolder = Instance.new("Folder")
	tanksFolder.Name = "TankyTanks"
	tanksFolder.Parent = workspace

	ReplicatedStorage:SetAttribute("EntityMode", entityMode)
	syncScores()
	syncBotCount()

	-- Out-of-bounds killzone watchdog (kills anyone launched off the arena or below the map)
	local oobLimit = TankConfig.ARENA_SIZE * 0.5 + 24
	local oobAccum = 0
	RunService.Heartbeat:Connect(function(dt)
		oobAccum += dt
		if oobAccum < 0.12 then
			return
		end
		oobAccum = 0
		for _, rec in ipairs(TankManager.GetAllRecords()) do
			if rec.alive and rec.tank then
				local p = rec.tank.chassis.Position
				if math.abs(p.X) > oobLimit or math.abs(p.Z) > oobLimit or p.Y < -14 then
					TankManager.DamageTank(rec, 99999, nil, p, nil)
				end
			end
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		local rec: PlayerRecord = {
			player = player,
			isBot = false,
			botId = nil,
			displayName = player.DisplayName,
			team = pickBalancedTeam(),
			loadout = TankConfig.GetDefaultLoadout(),
			level = 1,
			xp = 0,
			hp = 100,
			maxHP = 100,
			alive = false,
			lastFireTime = 0,
			turretYaw = 0,
			botImpulse = Vector3.zero,
			tank = nil,
		}
		records[player] = rec

		player.CharacterAdded:Connect(function()
			task.wait(0.15)
			if records[player] then
				TankManager.SpawnTank(player)
			end
		end)

		if player.Character then
			task.defer(function()
				TankManager.SpawnTank(player)
			end)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local rec = records[player]
		if rec then
			cleanupTank(rec)
			records[player] = nil
		end
	end)

	-- Live instant loadout & statpoint updates (only rebuild 3D tank when visual geometry changes)
	Remotes.Get("UpdateLoadout").OnServerEvent:Connect(function(player, rawLoadout)
		local rec = records[player]
		if not rec then
			return
		end
		local prev = rec.loadout
		local nextLoadout = TankConfig.SanitizeLoadout(rawLoadout, rec.level)
		rec.loadout = nextLoadout

		local needsVisualRebuild = prev.shape ~= nextLoadout.shape
			or prev.hull ~= nextLoadout.hull
			or prev.turret ~= nextLoadout.turret
			or prev.stats.Armor ~= nextLoadout.stats.Armor
			or prev.stats.BulletSize ~= nextLoadout.stats.BulletSize
			or prev.stats.Force ~= nextLoadout.stats.Force

		if rec.alive and rec.tank and needsVisualRebuild then
			local curPos = rec.tank.chassis.Position
			local ratio = rec.hp / math.max(1, rec.maxHP)
			TankManager.SpawnTank(player, CFrame.new(curPos) * CFrame.Angles(0, rec.turretYaw, 0), ratio)
		else
			local derived = TankConfig.ComputeDerived(nextLoadout)
			local ratio = rec.hp / math.max(1, rec.maxHP)
			rec.maxHP = derived.maxHP
			rec.hp = math.clamp(rec.maxHP * ratio, 1, rec.maxHP)
			updateOverheadBar(rec)
			pushState(rec)
		end
	end)

	-- Client-rendered turret & hull yaw sync via attributes (never overwrites Motor6D.C0 on server -> zero rubber-banding)
	Remotes.Get("UpdateAim").OnServerEvent:Connect(function(player, yaw, hullYaw)
		local rec = records[player]
		if not rec or not rec.alive or not rec.tank then
			return
		end
		if typeof(yaw) == "number" and yaw == yaw then
			rec.turretYaw = yaw
			rec.tank.model:SetAttribute("TurretYaw", yaw)
		end
		if typeof(hullYaw) == "number" and hullYaw == hullYaw then
			rec.tank.model:SetAttribute("HullYaw", hullYaw)
		end
	end)
end

return TankManager
