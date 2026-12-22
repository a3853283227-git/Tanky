--!strict
-- TankController.luau: Snappy camera-relative WASD controls for all 5 hulls, turret tracking, and optional recoil.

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
local lastBounceTime = 0
local externalImpulse = Vector3.zero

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

function TankController.Init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 and TankCamera.IsMouseLocked() then
			isFiring = true
		elseif input.KeyCode == Enum.KeyCode.Space then
			-- Spring hull jump
			local derived = TankConfig.ComputeDerived(currentLoadout)
			if derived.hull.jumpPower > 0 and activeTank and activeTank.PrimaryPart then
				local now = os.clock()
				if now - lastJumpTime >= 1.25 then
					local chassis = activeTank.PrimaryPart
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { activeTank }
					local groundHit = workspace:Raycast(chassis.Position, Vector3.new(0, -3.5, 0), params)
					if groundHit then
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
		if tank and tank.PrimaryPart then
			hullForward = safeUnit(projectOnPlane(tank.PrimaryPart.CFrame.LookVector, Vector3.new(0, 1, 0)), Vector3.new(0, 0, -1))
			TankCamera.SetYaw(math.atan2(-hullForward.X, -hullForward.Z))
		end
	end

	TankCamera.Update(dt, activeTank)

	if not activeTank or not activeTank.PrimaryPart then
		return
	end

	local chassis = activeTank.PrimaryPart
	local linVel = chassis:FindFirstChild("DriveVelocity") :: LinearVelocity?
	local alignOri = chassis:FindFirstChild("HullAlign") :: AlignOrientation?
	local turretMotor = chassis:FindFirstChild("TurretMotor") :: Motor6D?
	if not linVel or not alignOri then
		return
	end

	local derived = TankConfig.ComputeDerived(currentLoadout)
	local hull = derived.hull

	-- Read direct 8-way WASD input (not car steering)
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

	-- Compute camera-relative world wish vector on the ground first (used for wall probing too)
	local camYaw = TankCamera.GetYaw()
	local camCF = CFrame.Angles(0, camYaw, 0)
	local groundWish = camCF.LookVector * moveFwd + camCF.RightVector * moveRight

	-- Raycast params (ignore own tank, character, and projectiles)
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

	-- 1. SURFACE / WALLCLIMBER / WALL-HOVER DETECTION
	local targetNormal = Vector3.new(0, 1, 0)
	local clinging = false

	if hull.canWallClimb or hull.canWallHover then
		local probeDir = if hasMoveInput then safeUnit(groundWish, hullForward) else hullForward
		if isOnWall and hasMoveInput then
			local wallUp = safeUnit(projectOnPlane(Vector3.new(0, 1, 0), surfaceNormal), Vector3.new(0, 1, 0))
			local wallRight = safeUnit(projectOnPlane(camCF.RightVector, surfaceNormal), safeUnit(wallUp:Cross(surfaceNormal), Vector3.new(1, 0, 0)))
			probeDir = safeUnit(wallUp * moveFwd + wallRight * moveRight, hullForward)
		end

		local frontRay = workspace:Raycast(curPos, probeDir * 5.2, params)
		local downRay = workspace:Raycast(curPos, -curUp * 4.8, params)

		if frontRay and hasMoveInput then
			targetNormal = frontRay.Normal
			clinging = targetNormal.Y < 0.72
		elseif downRay then
			targetNormal = downRay.Normal
			clinging = targetNormal.Y < 0.72
		else
			-- Wall destroyed underneath: fall cleanly back upright
			targetNormal = Vector3.new(0, 1, 0)
			clinging = false
		end
	end

	isOnWall = clinging
	surfaceNormal = safeUnit(surfaceNormal:Lerp(targetNormal, math.clamp(dt * 16, 0, 1)), Vector3.new(0, 1, 0))

	-- 2. SNAPPY CAMERA-RELATIVE MOVEMENT & HULL ROTATION
	local planeFwd: Vector3
	local planeRight: Vector3
	if isOnWall then
		-- On vertical walls: W = up, S = down, A/D = camera left/right along the wall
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
		desiredVel = wishDir * derived.moveSpeed

		if hull.canStrafe then
			-- Hover hull glides instantly in any direction while keeping hull aligned to camera
			hullForward = rotateTowardOnPlane(hullForward, planeFwd, surfaceNormal, 18 * dt)
		else
			-- Other hulls snap crisply toward movement direction so claws/bumpers lead the way
			local snapTurnSpeed = 12 + derived.turnRate * 1.5
			hullForward = rotateTowardOnPlane(hullForward, wishDir, surfaceNormal, snapTurnSpeed * dt)
		end
	else
		hullForward = safeUnit(projectOnPlane(hullForward, surfaceNormal), planeFwd)
	end

	-- Rubber hull wall bounce (with cooldown)
	if hull.bounceFactor > 0 and desiredVel.Magnitude > 8 and (os.clock() - lastBounceTime) >= 0.25 then
		local hit = workspace:Raycast(curPos, desiredVel.Unit * 4.5, params)
		if hit and hit.Normal.Y < 0.5 then
			lastBounceTime = os.clock()
			local reflected = desiredVel - 2 * desiredVel:Dot(hit.Normal) * hit.Normal
			externalImpulse += reflected.Unit * (derived.moveSpeed * hull.bounceFactor)
			TankCamera.AddShake(0.35)
		end
	end

	-- Decay external impulses (knockback / non-basic recoil)
	desiredVel += externalImpulse
	externalImpulse *= math.max(0, 1 - dt * 7.5)
	if externalImpulse.Magnitude < 0.2 then
		externalImpulse = Vector3.zero
	end

	-- High force limits for crisp start/stop arcade feel
	if isOnWall then
		linVel.MaxAxesForce = Vector3.new(150000, 150000, 150000)
		linVel.VectorVelocity = desiredVel - surfaceNormal * 14
	elseif hull.canWallHover then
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

	-- Keep hull cleanly aligned to floor or wall surface
	local rightAxis = safeUnit(hullForward:Cross(surfaceNormal), Vector3.new(1, 0, 0))
	local orthoFwd = safeUnit(surfaceNormal:Cross(rightAxis), hullForward)
	alignOri.CFrame = CFrame.fromMatrix(Vector3.zero, rightAxis, surfaceNormal, -orthoFwd)

	-- 3. TURRET AIM TOWARD 3D CROSSHAIR
	if turretMotor then
		local aimPos = TankCamera.GetAimPos()
		local localAim = chassis.CFrame:PointToObjectSpace(aimPos)
		local desiredYaw = math.atan2(-localAim.X, -localAim.Z)
		local baseY = turretMotor.C0.Position.Y
		turretMotor.C0 = CFrame.new(0, baseY, 0) * CFrame.Angles(0, desiredYaw, 0)

		local now = os.clock()
		if now - lastAimSync >= 0.065 then
			lastAimSync = now
			Remotes.Get("UpdateAim"):FireServer(desiredYaw)
		end
	end

	-- 4. FIRING + OPTIONAL RECOIL (0 recoil on Basic cannon)
	if isFiring and TankCamera.IsMouseLocked() then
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
