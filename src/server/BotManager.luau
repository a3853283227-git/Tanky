--!strict
-- BotManager.luau: Creator/Studio admin controls (bots, global speed, arena reset) and fair simulation bot AI.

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
local globalSpeedMult = 1.0

type BotBrain = {
	strafeSign: number,
	nextStrafeSwap: number,
	wanderDir: Vector3,
	nextWanderSwap: number,
	laggedAimPos: Vector3?,
	lastAttrSync: number,
	hullYaw: number,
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
			laggedAimPos = nil,
			lastAttrSync = 0,
			hullYaw = 0,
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

local function hasLineOfSight(rec: TankManager.PlayerRecord, target: TankManager.PlayerRecord, fromPos: Vector3, toPos: Vector3): (boolean, boolean)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	if rec.tank then
		table.insert(exclude, rec.tank.model)
	end
	local projs = workspace:FindFirstChild("TankyProjectiles")
	if projs then
		table.insert(exclude, projs)
	end
	params.FilterDescendantsInstances = exclude

	local hit = workspace:Raycast(fromPos, toPos - fromPos, params)
	if not hit then
		return true, false
	end
	local hitRec = TankManager.GetRecordFromPart(hit.Instance)
	if hitRec == target then
		return true, false
	end
	local blockedByDestructible = hit.Instance:GetAttribute("Destructible") == true
	return false, blockedByDestructible
end

local function stepBot(rec: TankManager.PlayerRecord, dt: number, now: number)
	if not rec.alive or not rec.tank or not rec.botId then
		return
	end

	local chassis = rec.tank.chassis
	local linVel = chassis:FindFirstChild("DriveVelocity") :: LinearVelocity?
	local alignOri = chassis:FindFirstChild("HullAlign") :: AlignOrientation?
	if not linVel or not alignOri then
		return
	end

	-- Keep fixed circular cylinder collider strictly upright & non-spinning
	alignOri.CFrame = CFrame.identity

	-- Decay knockback impulse
	local imp = rec.botImpulse
	rec.botImpulse = imp * math.max(0, 1 - dt * 7.5)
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
		local targetPos = target.tank.chassis.Position + Vector3.new(0, 1.5, 0)
		-- Reaction lag: bot tracks slightly behind moving players so snappy strafing reliably dodges shots
		if brain.laggedAimPos == nil then
			brain.laggedAimPos = targetPos
		else
			brain.laggedAimPos = brain.laggedAimPos:Lerp(targetPos, math.clamp(dt * 3.0, 0, 1))
		end

		local aimPoint = brain.laggedAimPos :: Vector3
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

		local localAim = chassis.CFrame:PointToObjectSpace(aimPoint)
		rec.turretYaw = math.atan2(-localAim.X, -localAim.Z)

		-- Calmer fire cadence + line-of-sight check + distance-scaled inaccuracy spread
		if dist < 185 and (now - rec.lastFireTime) >= (derived.cooldown * 2.35) then
			local eyeFrom = myPos + Vector3.new(0, 2.2, 0)
			local canSee, blockedByWall = hasLineOfSight(rec, target, eyeFrom, targetPos)
			if canSee or (blockedByWall and math.random() < 0.22) then
				local spreadMag = 4.5 + dist * 0.09
				local spread = Vector3.new(
					(math.random() - 0.5) * 2 * spreadMag,
					(math.random() - 0.5) * 2.2,
					(math.random() - 0.5) * 2 * spreadMag
				)
				CombatManager.FireFromRecord(rec, aimPoint + spread)
			end
		end
	else
		brain.laggedAimPos = nil
		if now >= brain.nextWanderSwap then
			local angle = math.random() * math.pi * 2
			brain.wanderDir = Vector3.new(math.cos(angle), 0, math.sin(angle))
			brain.nextWanderSwap = now + 2.0 + math.random() * 2.5
		end
		moveDir = brain.wanderDir
	end

	-- Simple wall obstacle steering + ramp slope detection
	local navParams = RaycastParams.new()
	navParams.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { rec.tank.model }
	local projs = workspace:FindFirstChild("TankyProjectiles")
	if projs then
		table.insert(exclude, projs)
	end
	navParams.FilterDescendantsInstances = exclude

	if moveDir.Magnitude > 0.05 then
		local hit = workspace:Raycast(myPos + Vector3.new(0, 1.0, 0), moveDir * 9, navParams)
		if hit and hit.Normal.Y < 0.72 then
			local normalFlat = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
			if normalFlat.Magnitude > 0.1 then
				local tangent = Vector3.new(-normalFlat.Z, 0, normalFlat.X).Unit * brain.strafeSign
				moveDir = (tangent + normalFlat.Unit * 0.4).Unit
				brain.wanderDir = moveDir
			end
		end
		brain.hullYaw = math.atan2(-moveDir.X, -moveDir.Z)
	end

	-- Drive smoothly up and down ramps
	local downHit = workspace:Raycast(myPos, Vector3.new(0, -4.5, 0), navParams)
	local botNormal = if downHit and downHit.Normal.Y >= 0.72 then downHit.Normal else Vector3.new(0, 1, 0)
	local botOnRamp = botNormal.Y < 0.995

	if botOnRamp then
		local slopeFwd = Vector3.new(0, 0, -1) - botNormal * Vector3.new(0, 0, -1):Dot(botNormal)
		slopeFwd = if slopeFwd.Magnitude > 0.01 then slopeFwd.Unit else Vector3.new(0, 0, -1)
		local slopeRight = slopeFwd:Cross(botNormal).Unit
		local orthoFwd = botNormal:Cross(slopeRight).Unit
		alignOri.CFrame = CFrame.fromMatrix(Vector3.zero, slopeRight, botNormal, -orthoFwd)

		local slopeMove = moveDir - botNormal * moveDir:Dot(botNormal)
		if slopeMove.Magnitude > 0.01 then
			slopeMove = slopeMove.Unit * (derived.moveSpeed * globalSpeedMult * 0.85)
		end
		local desiredVel = slopeMove + imp - botNormal * 5
		linVel.MaxAxesForce = Vector3.new(120000, 80000, 120000)
		linVel.VectorVelocity = desiredVel
	else
		local desiredVel = moveDir * (derived.moveSpeed * globalSpeedMult * 0.85) + imp
		linVel.MaxAxesForce = Vector3.new(120000, 0, 120000)
		linVel.VectorVelocity = Vector3.new(desiredVel.X, 0, desiredVel.Z)
	end

	-- Sync turret & hull yaw attributes cleanly for 60 FPS client interpolation
	if now - brain.lastAttrSync >= 0.075 then
		brain.lastAttrSync = now
		rec.tank.model:SetAttribute("TurretYaw", rec.turretYaw)
		rec.tank.model:SetAttribute("HullYaw", brain.hullYaw)
	end
end

function BotManager.Init()
	ReplicatedStorage:SetAttribute("BotAIMode", botMode)
	ReplicatedStorage:SetAttribute("GlobalSpeedMult", globalSpeedMult)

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
		elseif action == "SpeedUp" then
			globalSpeedMult = math.clamp(math.round((globalSpeedMult + 0.25) * 100) / 100, 0.5, 3.0)
			ReplicatedStorage:SetAttribute("GlobalSpeedMult", globalSpeedMult)
		elseif action == "SpeedDown" then
			globalSpeedMult = math.clamp(math.round((globalSpeedMult - 0.25) * 100) / 100, 0.5, 3.0)
			ReplicatedStorage:SetAttribute("GlobalSpeedMult", globalSpeedMult)
		elseif action == "SpeedReset" then
			globalSpeedMult = 1.0
			ReplicatedStorage:SetAttribute("GlobalSpeedMult", globalSpeedMult)
		elseif action == "ToggleEntityMode" then
			local curMode = TankManager.GetEntityMode()
			TankManager.SetEntityMode(if curMode == "Tank" then "Character" else "Tank")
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
