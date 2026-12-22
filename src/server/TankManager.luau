--!strict
-- TankManager.luau: Beheert teams, player loadouts, 3D tank-spawns (avatar uit het luik), HP, XP en score.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local TankBuilder = require(Shared.TankBuilder)
local Remotes = require(Shared.Remotes)

local ArenaManager = require(script.Parent.ArenaManager)

export type PlayerRecord = {
	player: Player,
	team: string,
	loadout: TankConfig.Loadout,
	level: number,
	xp: number,
	hp: number,
	maxHP: number,
	alive: boolean,
	lastFireTime: number,
	turretYaw: number,
	tank: TankBuilder.BuiltTank?,
}

local TankManager = {}

local records: { [Player]: PlayerRecord } = {}
local tanksFolder: Folder
local teamScores = { Blue = 0, Red = 0 }

local function syncScores()
	ReplicatedStorage:SetAttribute("BlueScore", teamScores.Blue)
	ReplicatedStorage:SetAttribute("RedScore", teamScores.Red)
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
	bb.Parent = pivot

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, 0, 0, 14)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Text = rec.player.DisplayName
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

local function cleanupTank(rec: PlayerRecord)
	if rec.tank then
		-- Maak character los van seat voordat model weg gaat
		local char = rec.player.Character
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Sit = false
			end
			for _, desc in ipairs(char:GetDescendants()) do
				if desc:IsA("Weld") and desc.Name == "SeatWeld" then
					desc:Destroy()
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
	local built = TankBuilder.Build(rec.loadout, rec.team, spawnCF)
	built.model.Name = "Tank_" .. player.Name
	built.model:SetAttribute("OwnerUserId", player.UserId)
	built.model:SetAttribute("Team", rec.team)
	built.model:SetAttribute("Hull", rec.loadout.hull)
	built.model:SetAttribute("Turret", rec.loadout.turret)
	built.model:SetAttribute("Shape", rec.loadout.shape)
	built.model.Parent = tanksFolder

	attachOverheadBillboard(rec, built.turretPivot)
	rec.tank = built

	-- Zet avatar gewichtloos & zonder eigen botsing zodat de tank soepel rijdt en de avatar uit het luik steekt
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Massless = true
			desc.CanCollide = false
		end
	end

	hum.JumpPower = 0
	hum.JumpHeight = 0
	hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	hrp.CFrame = built.seat.CFrame * CFrame.new(0, 1.5, 0)

	built.seat.Disabled = false
	built.seat:Sit(hum)

	-- Geef netwerk-eigendom aan de speler voor 60 FPS lag-vrije tankbesturing
	pcall(function()
		built.chassis:SetNetworkOwner(player)
	end)

	updateOverheadBar(rec)
	pushState(rec)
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
		local charPlayer = Players:GetPlayerFromCharacter(model)
		if charPlayer and records[charPlayer] then
			return records[charPlayer]
		end
		model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model") or nil
	end
	return nil
end

function TankManager.AwardXP(rec: PlayerRecord, amount: number)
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

	if attackerRec then
		Remotes.Get("EffectFX"):FireClient(attackerRec.player, {
			kind = "HitMarker",
			damage = math.round(damage),
			position = hitPos,
		})
	end

	if knockbackVec and targetRec.tank then
		-- Stuur knockback-puls naar de eigenaar van de tank
		Remotes.Get("EffectFX"):FireClient(targetRec.player, {
			kind = "Knockback",
			impulse = knockbackVec,
		})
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

		-- Snelle arcade-respawn (2.5 sec)
		task.delay(2.5, function()
			if targetRec.player.Parent == Players then
				TankManager.SpawnTank(targetRec.player)
			end
		end)
	end
end

function TankManager.Init()
	tanksFolder = Instance.new("Folder")
	tanksFolder.Name = "TankyTanks"
	tanksFolder.Parent = workspace

	syncScores()

	Players.PlayerAdded:Connect(function(player)
		local rec: PlayerRecord = {
			player = player,
			team = pickBalancedTeam(),
			loadout = TankConfig.GetDefaultLoadout(),
			level = 1,
			xp = 0,
			hp = 100,
			maxHP = 100,
			alive = false,
			lastFireTime = 0,
			turretYaw = 0,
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

	-- Live loadout & statpoint updates
	Remotes.Get("UpdateLoadout").OnServerEvent:Connect(function(player, rawLoadout)
		local rec = records[player]
		if not rec then
			return
		end
		rec.loadout = TankConfig.SanitizeLoadout(rawLoadout, rec.level)
		if rec.alive and rec.tank then
			local curCF = rec.tank.chassis.CFrame
			local ratio = rec.hp / math.max(1, rec.maxHP)
			TankManager.SpawnTank(player, curCF, ratio)
		else
			pushState(rec)
		end
	end)

	-- Turret aim-synchronisatie zodat andere spelers zien waar je mikt
	Remotes.Get("UpdateAim").OnServerEvent:Connect(function(player, yaw)
		local rec = records[player]
		if not rec or not rec.alive or not rec.tank then
			return
		end
		if typeof(yaw) ~= "number" or yaw ~= yaw then
			return
		end
		rec.turretYaw = yaw
		local baseY = rec.tank.turretMotor.C0.Position.Y
		rec.tank.turretMotor.C0 = CFrame.new(0, baseY, 0) * CFrame.Angles(0, yaw, 0)
	end)
end

return TankManager
