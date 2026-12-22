--!strict
-- TankController.luau: Snappy camera-relative WASD, fixed cylinder collision alignment, and 60 FPS client-rendered turrets & hulls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local TankCamera = require(script.Parent.TankCamera)

local TankController = {}

local localPlayer = Players.LocalPlayer
local currentLoadout: TankConfig.Loadout = TankConfig.GetDefaultLoadout()
local activeTank: Model? = nil

local hullForward = Vector3.new(0, 0, -1)
local surfaceNormal = Vector3.new(0, 1, 0)
local isOnWall = false
local isFiring = false
local lastFireTime = 0
local lastAimSync = 0
local lastJumpTime = 0
local airJumpsLeft = 0
local lastBounceTime = 0
local externalImpulse = Vector3.zero

-- Smooth client-side interpolation cache for remote tanks & bots
local remoteYaws: { [Model]: { turret: number, hull: number } } = {}

local function getMyTank(): Model?
	local tanksFolder = workspace:FindFirstChild("TankyTanks")
	if not tanksFolder then
		return nil
	end
	for _, child in ipairs(tanksFolder:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == localPlayer.UserId then
			return child
		end
	end
	return nil
end

local function projectOnPlane(vec: Vector3, normal: Vector3): Vector3
	return vec - normal * vec:Dot(normal)
end

local function safeUnit(vec: Vector3, fallback: Vector3): Vector3
	if vec.Magnitude > 0.001 then
		return vec.Unit
	end
	return fallback
end

local function lerpAngle(a: number, b: number, alpha: number): number
	local diff = ((b - a + math.pi) % (math.pi * 2)) - math.pi
	return a + diff * alpha
end

-- Rotate currentDir toward targetDir around axis (shortest arc, clamped to maxAngle)
local function rotateTowardOnPlane(currentDir: Vector3, targetDir: Vector3, axis: Vector3, maxAngle: number): Vector3
	local c = safeUnit(projectOnPlane(currentDir, axis), targetDir)
	local t = safeUnit(projectOnPlane(targetDir, axis), c)
	local dot = math.clamp(c:Dot(t), -1, 1)
	local cross = c:Cross(t)
	local sinVal = cross:Dot(axis)
	local signedAngle = math.atan2(sinVal, dot)
	if math.abs(signedAngle) <= maxAngle then
		return t
	end
	local stepAngle = if signedAngle > 0 then maxAngle else -maxAngle
	local rot = CFrame.fromAxisAngle(axis, stepAngle)
	return safeUnit(rot:VectorToWorldSpace(c), t)
end

-- Smoothly render all other players' and bots' turrets & hulls on the client at 60 FPS
local function renderRemoteTanks(dt: number, myTank: Model?)
	local tanksFolder = workspace:FindFirstChild("TankyTanks")
	if not tanksFolder then
		return
	end
	local alpha = math.clamp(dt * 16, 0, 1)

	for _, child in ipairs(tanksFolder:GetChildren()) do
		if child:IsA("Model") and child ~= myTank and child.PrimaryPart then
			local chassis = child.PrimaryPart
			local targetTurret = (child:GetAttribute("TurretYaw") :: number?) or 0
			local targetHull = (child:GetAttribute("HullYaw") :: number?) or 0

			local state = remoteYaws[child]
			if not state then
				state = { turret = targetTurret, hull = targetHull }
				remoteYaws[child] = state
			else
				state.turret = lerpAngle(state.turret, targetTurret, alpha)
				state.hull = lerpAngle(state.hull, targetHull, alpha)
			end

			local turretMotor = chassis:FindFirstChild("TurretMotor") :: Motor6D?
			if turretMotor then
				local baseY = turretMotor.C0.Position.Y
				turretMotor.C0 = CFrame.new(0, baseY, 0) * CFrame.Angles(0, state.turret, 0)
			end

			local hullMotor = chassis:FindFirstChild("HullMotor") :: Motor6D?
			if hullMotor then
				hullMotor.C0 = CFrame.Angles(0, state.hull, 0)
			end
		end
	end

	-- Cleanup stale cache entries
	for model in pairs(remoteYaws) do
		if not model.Parent then
			remoteYaws[model] = nil
		end
	end
end

function TankController.SetLoadout(loadout: TankConfig.Loadout)
	currentLoadout = loadout
end

function TankController.GetActiveTank(): Model?
	return activeTank
end

function TankController.GetReloadProgress(): number
	local derived = TankConfig.ComputeDerived(currentLoadout)
	return math.clamp((os.clock() - lastFireTime) / math.max(0.05, derived.cooldown), 0, 1)
end

function TankController.ApplyExternalImpulse(impulse: Vector3)
	externalImpulse += impulse
end

local function tryJump(isPressEvent: boolean)
	if not activeTank or not activeTank.PrimaryPart then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end

	local chassis = activeTank.PrimaryPart
	local derived = TankConfig.ComputeDerived(currentLoadout)
	local isCharacterMode = activeTank:GetAttribute("EntityMode") == "Character"
	local now = os.clock()

	-- Build ground check params
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { activeTank }
	if localPlayer.Character then
		table.insert(ignore, localPlayer.Character)
	end
	local projs = workspace:FindFirstChild("TankyProjectiles")
	if projs then
		table.insert(ignore, projs)
	end
	params.FilterDescendantsInstances = ignore

	local groundHit = workspace:Raycast(chassis.Position, Vector3.new(0, -2.9, 0), params)

	if isCharacterMode then
		if now - lastJumpTime < 0.22 then
			return
		end
		local jumpVel = if derived.hull.jumpPower > 0 then 68 else 54

		if groundHit then
			lastJumpTime = now
			airJumpsLeft = if derived.hull.jumpPower > 0 then 1 else 0
			chassis.AssemblyLinearVelocity = Vector3.new(
				chassis.AssemblyLinearVelocity.X,
				jumpVel,
				chassis.AssemblyLinearVelocity.Z
			)
		elseif isOnWall then
			-- Wall-kick off vertical surfaces cleanly
			local wallNormal = surfaceNormal
			lastJumpTime = now
			isOnWall = false
			surfaceNormal = Vector3.new(0, 1, 0)
			externalImpulse += wallNormal * 24
			chassis.AssemblyLinearVelocity = Vector3.new(
				chassis.AssemblyLinearVelocity.X,
				jumpVel * 0.92,
				chassis.AssemblyLinearVelocity.Z
			)
		elseif isPressEvent and airJumpsLeft > 0 then
			-- Mid-air double-jump for Spring style in Character Mode
			lastJumpTime = now
			airJumpsLeft -= 1
			chassis.AssemblyLinearVelocity = Vector3.new(
				chassis.AssemblyLinearVelocity.X,
				jumpVel * 0.95,
				chassis.AssemblyLinearVelocity.Z
			)
			TankCamera.AddShake(0.18)
		end
	else
		-- Tank mode: Spring hull jump
		if derived.hull.jumpPower > 0 and (now - lastJumpTime) >= 1.25 and groundHit then
			lastJumpTime = now
			chassis.AssemblyLinearVelocity = Vector3.new(
				chassis.AssemblyLinearVelocity.X,
				derived.hull.jumpPower,
				chassis.AssemblyLinearVelocity.Z
			)
			TankCamera.AddShake(0.25)
		end
	end
end

function TankController.Init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 and TankCamera.IsGameplayActive() then
			isFiring = true
		elseif input.KeyCode == Enum.KeyCode.Space then
			tryJump(true)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			isFiring = false
		end
	end)
end

function TankController.Step(dt: number)
	local tank = getMyTank()
	if tank ~= activeTank then
		activeTank = tank
		isOnWall = false
		surfaceNormal = Vector3.new(0, 1, 0)
		externalImpulse = Vector3.zero
		if tank then
			local initYaw = (tank:GetAttribute("HullYaw") :: number?) or 0
			hullForward = CFrame.Angles(0, initYaw, 0).LookVector
			TankCamera.SetYaw(initYaw)
		end
	end

	-- Always render other players' & bots' turrets/hulls smoothly at 60 FPS
	renderRemoteTanks(dt, activeTank)

	TankCamera.Update(dt, activeTank)

	if not activeTank or not activeTank.PrimaryPart then
		return
	end

	local chassis = activeTank.PrimaryPart
	local linVel = chassis:FindFirstChild("DriveVelocity") :: LinearVelocity?
	local alignOri = chassis:FindFirstChild("HullAlign") :: AlignOrientation?
	local hullMotor = chassis:FindFirstChild("HullMotor") :: Motor6D?
	local turretMotor = chassis:FindFirstChild("TurretMotor") :: Motor6D?
	if not linVel or not alignOri then
		return
	end

	local derived = TankConfig.ComputeDerived(currentLoadout)
	local hull = derived.hull
	local speedMult = (ReplicatedStorage:GetAttribute("GlobalSpeedMult") :: number?) or 1.0
	local effectiveSpeed = derived.moveSpeed * speedMult

	-- Read direct 8-way WASD input
	local moveFwd = 0
	local moveRight = 0
	if not UserInputService:GetFocusedTextBox() then
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			moveFwd += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			moveFwd -= 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			moveRight += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			moveRight -= 1
		end
	end

	local hasMoveInput = (moveFwd ~= 0 or moveRight ~= 0)

	local camYaw = TankCamera.GetYaw()
	local camCF = CFrame.Angles(0, camYaw, 0)
	local groundWish = camCF.LookVector * moveFwd + camCF.RightVector * moveRight

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { activeTank }
	if localPlayer.Character then
		table.insert(ignore, localPlayer.Character)
	end
	local projs = workspace:FindFirstChild("TankyProjectiles")
	if projs then
		table.insert(ignore, projs)
	end
	params.FilterDescendantsInstances = ignore

	local curUp = chassis.CFrame.UpVector
	local curPos = chassis.Position

	-- 1. SURFACE / RAMP / WALLCLIMBER / WALL-HOVER DETECTION
	local targetNormal = Vector3.new(0, 1, 0)
	local clinging = false
	local onRamp = false

	local downRay = workspace:Raycast(curPos, -curUp * 4.8, params)
	if downRay and downRay.Normal.Y >= 0.72 then
		targetNormal = downRay.Normal
		onRamp = (downRay.Normal.Y < 0.995)
	end

	if hull.canWallClimb or hull.canWallHover then
		local probeDir = if hasMoveInput then safeUnit(groundWish, hullForward) else hullForward
		if isOnWall and hasMoveInput then
			local wallUp = safeUnit(projectOnPlane(Vector3.new(0, 1, 0), surfaceNormal), Vector3.new(0, 1, 0))
			local wallRight = safeUnit(projectOnPlane(camCF.RightVector, surfaceNormal), safeUnit(wallUp:Cross(surfaceNormal), Vector3.new(1, 0, 0)))
			probeDir = safeUnit(wallUp * moveFwd + wallRight * moveRight, hullForward)
		end

		local frontRay = workspace:Raycast(curPos, probeDir * 5.2, params)

		-- Only enter wall-cling mode on steep vertical walls (Normal.Y < 0.72), never on walkable ramps
		if frontRay and frontRay.Normal.Y < 0.72 and hasMoveInput then
			targetNormal = frontRay.Normal
			clinging = true
			onRamp = false
		elseif downRay and downRay.Normal.Y < 0.72 then
			targetNormal = downRay.Normal
			clinging = true
			onRamp = false
		elseif not downRay then
			targetNormal = Vector3.new(0, 1, 0)
			clinging = false
			onRamp = false
		end
	end

	isOnWall = clinging
	surfaceNormal = safeUnit(surfaceNormal:Lerp(targetNormal, math.clamp(dt * 16, 0, 1)), Vector3.new(0, 1, 0))

	-- 2. SNAPPY CAMERA-RELATIVE MOVEMENT & DECOUPLED HULL VISUAL ROTATION
	local planeFwd: Vector3
	local planeRight: Vector3
	if isOnWall then
		planeFwd = safeUnit(projectOnPlane(Vector3.new(0, 1, 0), surfaceNormal), Vector3.new(0, 1, 0))
		planeRight = safeUnit(projectOnPlane(camCF.RightVector, surfaceNormal), safeUnit(planeFwd:Cross(surfaceNormal), Vector3.new(1, 0, 0)))
	else
		planeFwd = safeUnit(projectOnPlane(camCF.LookVector, surfaceNormal), Vector3.new(0, 0, -1))
		planeRight = safeUnit(planeFwd:Cross(surfaceNormal), Vector3.new(1, 0, 0))
	end

	local wishVec = planeFwd * moveFwd + planeRight * moveRight
	local desiredVel = Vector3.zero

	if wishVec.Magnitude > 0.01 then
		local wishDir = wishVec.Unit
		desiredVel = wishDir * effectiveSpeed

		if hull.canStrafe then
			hullForward = rotateTowardOnPlane(hullForward, planeFwd, surfaceNormal, 18 * dt)
		else
			local snapTurnSpeed = 12 + derived.turnRate * 1.5
			hullForward = rotateTowardOnPlane(hullForward, wishDir, surfaceNormal, snapTurnSpeed * dt)
		end
	else
		hullForward = safeUnit(projectOnPlane(hullForward, surfaceNormal), planeFwd)
	end

	-- Rubber hull wall bounce (with cooldown)
	if hull.bounceFactor > 0 and desiredVel.Magnitude > 6 and (os.clock() - lastBounceTime) >= 0.25 then
		local hit = workspace:Raycast(curPos, desiredVel.Unit * 4.5, params)
		if hit and hit.Normal.Y < 0.5 then
			lastBounceTime = os.clock()
			local reflected = desiredVel - 2 * desiredVel:Dot(hit.Normal) * hit.Normal
			externalImpulse += reflected.Unit * (effectiveSpeed * hull.bounceFactor)
			TankCamera.AddShake(0.35)
		end
	end

	desiredVel += externalImpulse
	externalImpulse *= math.max(0, 1 - dt * 7.5)
	if externalImpulse.Magnitude < 0.2 then
		externalImpulse = Vector3.zero
	end

	-- Allow holding Space to auto-hop smoothly upon landing in Character Mode
	if activeTank:GetAttribute("EntityMode") == "Character" and UserInputService:IsKeyDown(Enum.KeyCode.Space) and not UserInputService:GetFocusedTextBox() then
		tryJump(false)
	end

	local justJumped = (os.clock() - lastJumpTime) < 0.32

	if isOnWall and not justJumped then
		linVel.MaxAxesForce = Vector3.new(150000, 150000, 150000)
		linVel.VectorVelocity = desiredVel - surfaceNormal * 14
	elseif onRamp and not justJumped then
		-- Hug ramp slope smoothly up and down without snagging or launching off edges
		linVel.MaxAxesForce = Vector3.new(150000, 95000, 150000)
		linVel.VectorVelocity = desiredVel - surfaceNormal * 6
	elseif hull.canWallHover and not justJumped then
		local ground = workspace:Raycast(curPos, Vector3.new(0, -6, 0), params)
		local hoverY = 0
		if ground then
			local err = 2.6 - ground.Distance
			hoverY = math.clamp(err * 18, -22, 26)
			linVel.MaxAxesForce = Vector3.new(150000, 65000, 150000)
		else
			linVel.MaxAxesForce = Vector3.new(150000, 0, 150000)
		end
		linVel.VectorVelocity = Vector3.new(desiredVel.X, hoverY, desiredVel.Z)
	else
		linVel.MaxAxesForce = Vector3.new(150000, 0, 150000)
		linVel.VectorVelocity = Vector3.new(desiredVel.X, 0, desiredVel.Z)
	end

	-- Keep fixed circular cylinder collider non-yaw-spinning (smoothly tilts onto ramps & vertical walls)
	if surfaceNormal.Y > 0.995 then
		alignOri.CFrame = CFrame.identity
	elseif surfaceNormal.Y >= 0.72 then
		-- Walkable ramp: project world -Z onto slope so zero yaw twist happens across floor <-> ramp <-> plateau
		local baseFwd = safeUnit(projectOnPlane(Vector3.new(0, 0, -1), surfaceNormal), Vector3.new(0, 0, -1))
		local baseRight = safeUnit(baseFwd:Cross(surfaceNormal), Vector3.new(1, 0, 0))
		local orthoFwd = safeUnit(surfaceNormal:Cross(baseRight), baseFwd)
		alignOri.CFrame = CFrame.fromMatrix(Vector3.zero, baseRight, surfaceNormal, -orthoFwd)
	else
		local baseFwd = safeUnit(projectOnPlane(Vector3.new(0, 1, 0), surfaceNormal), Vector3.new(0, 0, -1))
		local baseRight = safeUnit(baseFwd:Cross(surfaceNormal), Vector3.new(1, 0, 0))
		local orthoFwd = safeUnit(surfaceNormal:Cross(baseRight), baseFwd)
		alignOri.CFrame = CFrame.fromMatrix(Vector3.zero, baseRight, surfaceNormal, -orthoFwd)
	end

	-- Rotate visual hull cleanly via HullMotor (does NOT affect collision cylinder!)
	local localHullFwd = chassis.CFrame:VectorToObjectSpace(hullForward)
	local hullYaw = math.atan2(-localHullFwd.X, -localHullFwd.Z)
	if hullMotor then
		hullMotor.C0 = CFrame.Angles(0, hullYaw, 0)
	end

	-- 3. 100% CLIENT-RENDERED TURRET AIM TOWARD 3D CROSSHAIR
	if turretMotor then
		local aimPos = TankCamera.GetAimPos()
		local localAim = chassis.CFrame:PointToObjectSpace(aimPos)
		local desiredYaw = math.atan2(-localAim.X, -localAim.Z)
		local baseY = turretMotor.C0.Position.Y
		turretMotor.C0 = CFrame.new(0, baseY, 0) * CFrame.Angles(0, desiredYaw, 0)

		local now = os.clock()
		if now - lastAimSync >= 0.065 then
			lastAimSync = now
			Remotes.Get("UpdateAim"):FireServer(desiredYaw, hullYaw)
		end
	end

	-- 4. FIRING + OPTIONAL RECOIL (0 recoil on Basic cannon)
	if isFiring and TankCamera.IsGameplayActive() then
		local now = os.clock()
		if now - lastFireTime >= derived.cooldown then
			lastFireTime = now
			local aimPos = TankCamera.GetAimPos()
			Remotes.Get("Fire"):FireServer(aimPos)

			if derived.recoilImpulse > 0 then
				local fireDir = safeUnit(aimPos - chassis.Position, hullForward)
				local pushBack = -safeUnit(projectOnPlane(fireDir, surfaceNormal), hullForward) * (derived.recoilImpulse / derived.massScale)
				externalImpulse += pushBack
				TankCamera.AddShake(0.18 + currentLoadout.stats.Force * 0.06)
			end
		end
	end
end

return TankController
