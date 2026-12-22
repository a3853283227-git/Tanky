--!strict
-- TankController.luau: Besturing voor alle 5 rompen (Rups, Wallclimber, Zweef-romp, Spring-romp, Rubber-romp), turret-tracking en recoil.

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
			-- Spring-romp sprong!
			local derived = TankConfig.ComputeDerived(currentLoadout)
			if derived.hull.jumpPower > 0 and activeTank and activeTank.PrimaryPart then
				local now = os.clock()
				if now - lastJumpTime >= 1.25 then
					local chassis = activeTank.PrimaryPart
					-- Check of we op of vlakbij de grond zijn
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

	-- Input lezen (alleen wanneer geen tekstveld focus heeft)
	local throttle = 0
	local steer = 0
	if not UserInputService:GetFocusedTextBox() then
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			throttle += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			throttle -= 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			steer += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			steer -= 1
		end
	end

	-- Raycast setup (negeer eigen tank & projectielen)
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
	local curFwd = chassis.CFrame.LookVector
	local curPos = chassis.Position

	-- 1. SURFACE / WALLCLIMBER / WALL-HOVER DETECTIE
	local targetNormal = Vector3.new(0, 1, 0)
	local clinging = false

	if hull.canWallClimb or hull.canWallHover then
		-- Check muur direct voor ons (bij Wallclimber) of in beweegrichting (bij Zweef-romp)
		local probeDir = curFwd
		if hull.canWallHover then
			local camYaw = TankCamera.GetYaw()
			local camCF = CFrame.Angles(0, camYaw, 0)
			local wish = camCF.LookVector * throttle - camCF.RightVector * steer
			if wish.Magnitude > 0.1 then
				probeDir = wish.Unit
			end
		end

		local frontRay = workspace:Raycast(curPos, probeDir * 5.2, params)
		local downRay = workspace:Raycast(curPos, -curUp * 4.8, params)

		if frontRay and (throttle > 0 or (hull.canWallHover and (throttle ~= 0 or steer ~= 0))) then
			-- Klim of zweef de muur op!
			targetNormal = frontRay.Normal
			clinging = targetNormal.Y < 0.72
		elseif downRay then
			targetNormal = downRay.Normal
			clinging = targetNormal.Y < 0.72
		else
			-- Muur onder ons weggeblazen! Val direct los terug naar rechtop
			targetNormal = Vector3.new(0, 1, 0)
			clinging = false
		end
	end

	isOnWall = clinging
	surfaceNormal = safeUnit(surfaceNormal:Lerp(targetNormal, math.clamp(dt * 12, 0, 1)), Vector3.new(0, 1, 0))

	-- 2. HULL ORIENTATIE & BEWEGING
	local desiredVel = Vector3.zero
	if hull.canStrafe then
		-- ZEEF-ROMP: soepel camera-relatief strafen + tegen muren aan zweven
		local camYaw = TankCamera.GetYaw()
		local camLook = CFrame.Angles(0, camYaw, 0).LookVector
		local planeFwd = safeUnit(projectOnPlane(camLook, surfaceNormal), hullForward)
		local planeRight = safeUnit(planeFwd:Cross(surfaceNormal), Vector3.new(1, 0, 0))
		hullForward = planeFwd

		local moveDir = planeFwd * throttle - planeRight * steer
		if moveDir.Magnitude > 0.01 then
			desiredVel = moveDir.Unit * derived.moveSpeed
		end
	else
		-- RUPS / WALLCLIMBER / SPRING / RUBBER: sturen + gas geven
		local baseFwd = safeUnit(projectOnPlane(hullForward, surfaceNormal), safeUnit(projectOnPlane(curFwd, surfaceNormal), Vector3.new(0, 0, -1)))
		if steer ~= 0 then
			local rot = CFrame.fromAxisAngle(surfaceNormal, steer * derived.turnRate * dt)
			baseFwd = safeUnit(rot:VectorToWorldSpace(baseFwd), baseFwd)
		end
		hullForward = baseFwd
		desiredVel = hullForward * (throttle * derived.moveSpeed)
	end

	-- Rubber-romp muurstuiters!
	if hull.bounceFactor > 0 and desiredVel.Magnitude > 8 and (os.clock() - lastBounceTime) >= 0.25 then
		local hit = workspace:Raycast(curPos, desiredVel.Unit * 4.5, params)
		if hit and hit.Normal.Y < 0.5 then
			lastBounceTime = os.clock()
			local reflected = desiredVel - 2 * desiredVel:Dot(hit.Normal) * hit.Normal
			externalImpulse += reflected.Unit * (derived.moveSpeed * hull.bounceFactor)
			TankCamera.AddShake(0.35)
		end
	end

	-- Externe impulsen (recoil & knockback) afbouwen
	desiredVel += externalImpulse
	externalImpulse *= math.max(0, 1 - dt * 6.5)
	if externalImpulse.Magnitude < 0.2 then
		externalImpulse = Vector3.zero
	end

	-- Zet krachtlimieten: op een muur pakken we volledige 3D-grip + lichte zuigkracht tegen de muur
	if isOnWall then
		linVel.MaxAxesForce = Vector3.new(95000, 95000, 95000)
		linVel.VectorVelocity = desiredVel - surfaceNormal * 12
	elseif hull.canWallHover then
		-- Lichte hover-hoogte boven de vloer
		local ground = workspace:Raycast(curPos, Vector3.new(0, -6, 0), params)
		local hoverY = 0
		if ground then
			local err = 2.6 - ground.Distance
			hoverY = math.clamp(err * 16, -20, 24)
			linVel.MaxAxesForce = Vector3.new(85000, 55000, 85000)
		else
			linVel.MaxAxesForce = Vector3.new(85000, 0, 85000)
		end
		linVel.VectorVelocity = Vector3.new(desiredVel.X, hoverY, desiredVel.Z)
	else
		linVel.MaxAxesForce = Vector3.new(85000, 0, 85000)
		linVel.VectorVelocity = Vector3.new(desiredVel.X, 0, desiredVel.Z)
	end

	-- AlignOrientation houdt de romp strak op de grond of op de muur
	local rightAxis = safeUnit(hullForward:Cross(surfaceNormal), Vector3.new(1, 0, 0))
	local orthoFwd = safeUnit(surfaceNormal:Cross(rightAxis), hullForward)
	alignOri.CFrame = CFrame.fromMatrix(Vector3.zero, rightAxis, surfaceNormal, -orthoFwd)

	-- 3. TURRET MIKKEN NAAR 3D CROSSHAIR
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

	-- 4. SCHIETEN + RECOIL IMPULS
	if isFiring and TankCamera.IsMouseLocked() then
		local now = os.clock()
		if now - lastFireTime >= derived.cooldown then
			lastFireTime = now
			local aimPos = TankCamera.GetAimPos()
			Remotes.Get("Fire"):FireServer(aimPos)

			-- Recoil duwt je eigen tank achteruit (Kracht-stat = vette recoil-boosts!)
			local fireDir = safeUnit(aimPos - chassis.Position, curFwd)
			local pushBack = -safeUnit(projectOnPlane(fireDir, surfaceNormal), hullForward) * (derived.recoilImpulse / derived.massScale)
			externalImpulse += pushBack
			TankCamera.AddShake(0.2 + currentLoadout.stats.Force * 0.08)
		end
	end
end

return TankController
