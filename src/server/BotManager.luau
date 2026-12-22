--!strict
-- BotManager.luau: Creator/Studio admin controls and simulation bots (Active AI or Target Dummy).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local ArenaManager = require(script.Parent.ArenaManager)
local TankManager = require(script.Parent.TankManager)
local CombatManager = require(script.Parent.CombatManager)

local BotManager = {}

local MAX_BOTS = 12
local botMode: string = "Active" -- "Active" | "Dummy"

type BotBrain = {
	strafeSign: number,
	nextStrafeSwap: number,
	wanderDir: Vector3,
	nextWanderSwap: number,
}

local brains: { [string]: BotBrain } = {}

local function isAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return false
end

local function getBrain(botId: string): BotBrain
	local b = brains[botId]
	if not b then
		local angle = math.random() * math.pi * 2
		b = {
			strafeSign = if math.random() < 0.5 then -1 else 1,
			nextStrafeSwap = os.clock() + 1.5 + math.random() * 2.0,
			wanderDir = Vector3.new(math.cos(angle), 0, math.sin(angle)),
			nextWanderSwap = os.clock() + 2.0 + math.random() * 2.0,
		}
		brains[botId] = b
	end
	return b
end

local function findNearestEnemy(rec: TankManager.PlayerRecord, myPos: Vector3): (TankManager.PlayerRecord?, number)
	local best: TankManager.PlayerRecord? = nil
	local bestDist = math.huge
	for _, other in ipairs(TankManager.GetAllRecords()) do
		if other ~= rec and other.alive and other.tank and other.team ~= rec.team then
			local d = (other.tank.chassis.Position - myPos).Magnitude
			if d < bestDist then
				bestDist = d
				best = other
			end
		end
	end
	return best, bestDist
end

local function stepBot(rec: TankManager.PlayerRecord, dt: number, now: number)
	if not rec.alive or not rec.tank or not rec.botId then
		return
	end

	local chassis = rec.tank.chassis
	local linVel = chassis:FindFirstChild("DriveVelocity") :: LinearVelocity?
	local alignOri = chassis:FindFirstChild("HullAlign") :: AlignOrientation?
	local turretMotor = rec.tank.turretMotor
	if not linVel or not alignOri then
		return
	end

	-- Decay knockback impulse
	local imp = rec.botImpulse
	rec.botImpulse = imp * math.max(0, 1 - dt * 6.5)
	if rec.botImpulse.Magnitude < 0.2 then
		rec.botImpulse = Vector3.zero
	end

	if botMode == "Dummy" then
		linVel.MaxAxesForce = Vector3.new(120000, 0, 120000)
		linVel.VectorVelocity = Vector3.new(imp.X, 0, imp.Z)
		return
	end

	local brain = getBrain(rec.botId)
	local derived = TankConfig.ComputeDerived(rec.loadout)
	local myPos = chassis.Position
	local target, dist = findNearestEnemy(rec, myPos)

	local moveDir = Vector3.zero

	if target and target.tank then
		local targetPos = target.tank.chassis.Position
		local flatDiff = Vector3.new(targetPos.X - myPos.X, 0, targetPos.Z - myPos.Z)
		local flatDir = if flatDiff.Magnitude > 0.1 then flatDiff.Unit else Vector3.new(0, 0, -1)

		if now >= brain.nextStrafeSwap then
			brain.strafeSign = -brain.strafeSign
			brain.nextStrafeSwap = now + 1.4 + math.random() * 2.2
		end

		local rightDir = Vector3.new(-flatDir.Z, 0, flatDir.X) * brain.strafeSign
		if dist > 48 then
			moveDir = (flatDir * 0.85 + rightDir * 0.45).Unit
		elseif dist < 24 then
			moveDir = (-flatDir * 0.65 + rightDir * 0.75).Unit
		else
			moveDir = rightDir
		end

		-- Aim turret toward target
		local localAim = chassis.CFrame:PointToObjectSpace(targetPos + Vector3.new(0, 1.5, 0))
		local desiredYaw = math.atan2(-localAim.X, -localAim.Z)
		local baseY = turretMotor.C0.Position.Y
		turretMotor.C0 = CFrame.new(0, baseY, 0) * CFrame.Angles(0, desiredYaw, 0)

		-- Fire with slight arcade spread so bots feel fun to dodge
		if dist < 120 and (now - rec.lastFireTime) >= (derived.cooldown * 1.45) then
			local spread = Vector3.new((math.random() - 0.5) * 4.5, 0.8, (math.random() - 0.5) * 4.5)
			CombatManager.FireFromRecord(rec, targetPos + spread)
		end
	else
		if now >= brain.nextWanderSwap then
			local angle = math.random() * math.pi * 2
			brain.wanderDir = Vector3.new(math.cos(angle), 0, math.sin(angle))
			brain.nextWanderSwap = now + 2.0 + math.random() * 2.5
		end
		moveDir = brain.wanderDir
	end

	-- Simple wall obstacle steering
	if moveDir.Magnitude > 0.05 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local exclude: { Instance } = { rec.tank.model }
		local projs = workspace:FindFirstChild("TankyProjectiles")
		if projs then
			table.insert(exclude, projs)
		end
		params.FilterDescendantsInstances = exclude

		local hit = workspace:Raycast(myPos + Vector3.new(0, 1.0, 0), moveDir * 9, params)
		if hit then
			local normalFlat = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
			if normalFlat.Magnitude > 0.1 then
				local tangent = Vector3.new(-normalFlat.Z, 0, normalFlat.X).Unit * brain.strafeSign
				moveDir = (tangent + normalFlat.Unit * 0.4).Unit
				brain.wanderDir = moveDir
			end
		end
	end

	local desiredVel = moveDir * (derived.moveSpeed * 0.82) + imp
	linVel.MaxAxesForce = Vector3.new(120000, 0, 120000)
	linVel.VectorVelocity = Vector3.new(desiredVel.X, 0, desiredVel.Z)

	if moveDir.Magnitude > 0.05 then
		local up = Vector3.new(0, 1, 0)
		local rightAxis = moveDir:Cross(up)
		if rightAxis.Magnitude > 0.01 then
			rightAxis = rightAxis.Unit
			local orthoFwd = up:Cross(rightAxis).Unit
			alignOri.CFrame = CFrame.fromMatrix(Vector3.zero, rightAxis, up, -orthoFwd)
		end
	end
end

function BotManager.Init()
	ReplicatedStorage:SetAttribute("BotAIMode", botMode)

	Remotes.Get("AdminAction").OnServerEvent:Connect(function(player, action: any)
		if not isAdmin(player) then
			return
		end
		if typeof(action) ~= "string" then
			return
		end

		local adminRec = TankManager.GetRecord(player)
		local myTeam = if adminRec then adminRec.team else "Blue"
		local enemyTeam = if myTeam == "Blue" then "Red" else "Blue"

		if action == "SpawnEnemyBot" then
			if #TankManager.GetBotRecords() < MAX_BOTS then
				TankManager.SpawnBot(enemyTeam)
			end
		elseif action == "SpawnAllyBot" then
			if #TankManager.GetBotRecords() < MAX_BOTS then
				TankManager.SpawnBot(myTeam)
			end
		elseif action == "ToggleBotMode" then
			botMode = if botMode == "Active" then "Dummy" else "Active"
			ReplicatedStorage:SetAttribute("BotAIMode", botMode)
		elseif action == "ClearBots" then
			table.clear(brains)
			TankManager.ClearBots()
		elseif action == "ResetWalls" then
			ArenaManager.BuildDestructibleWalls()
			Remotes.Get("EffectFX"):FireAllClients({
				kind = "ArenaReset",
			})
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, rec in ipairs(TankManager.GetBotRecords()) do
			stepBot(rec, dt, now)
		end
	end)
end

return BotManager
