--!strict
-- TankController.luau: Snappy camera-relative WASD, upright ramp walking, standard R15 animations, R6-arm first-person viewmodel, Giga Sniper launch, and exact crosshair firing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local TankCamera = require(script.Parent.TankCamera)
local ViewmodelController = require(script.Parent.ViewmodelController)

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
local gigaLaunched = false

-- Ground slide state (C / LeftControl / LeftShift)
local slideTimeLeft = 0
local slideCooldownEnd = 0
local slideDir = Vector3.new(0, 0, -1)

-- Client-side zero-desync Beam tracer callbacks injected from Main.client.luau
local localBeamFn: ((Vector3, Vector3, Color3, number, number?) -> ())? = nil
local localGigaBeamFn: ((Vector3, Vector3) -> ())? = nil
local localFlashFn: ((Vector3, number, number, Color3, number) -> ())? = nil

-- Standard Roblox R15 animation tracks loaded from the character's built-in Animate script (zero asset uploads)
local animBoundChar: Model? = nil
local animTracks: {
	idle: AnimationTrack?,
	run: AnimationTrack?,
	jump: AnimationTrack?,
	fall: AnimationTrack?,
} = {}
local currentAnimState = ""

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

local function findAnimIn(parent: Instance?, folderName: string): Animation?
	if not parent then
		return nil
	end
	local folder = parent:FindFirstChild(folderName)
	if folder then
		local anim = folder:FindFirstChildOfClass("Animation")
		if anim then
			return anim
		end
	end
	return nil
end

local function ensureStandardAnimations(char: Model)
	if animBoundChar == char then
		return
	end
	animBoundChar = char
	currentAnimState = ""
	table.clear(animTracks)

	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end

	-- Read standard Roblox R15 animations from the character's built-in Animate script
	local animateScript = char:FindFirstChild("Animate")
	if animateScript and animateScript:IsA("LocalScript") then
		animateScript.Disabled = true
	end

	local function loadOrFallback(folderName: string, fallbackId: string, looped: boolean, priority: Enum.AnimationPriority): AnimationTrack?
		local anim = findAnimIn(animateScript, folderName)
		if not anim then
			anim = Instance.new("Animation")
			anim.AnimationId = fallbackId
		end
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(anim :: Animation)
		end)
		if ok and track then
			track.Looped = looped
			track.Priority = priority
			return track
		end
		return nil
	end

	animTracks.idle = loadOrFallback("idle", "rbxassetid://507766666", true, Enum.AnimationPriority.Idle)
	animTracks.run = loadOrFallback("run", "rbxassetid://507767714", true, Enum.AnimationPriority.Movement)
		or loadOrFallback("walk", "rbxassetid://507777826", true, Enum.AnimationPriority.Movement)
	animTracks.jump = loadOrFallback("jump", "rbxassetid://507765000", false, Enum.AnimationPriority.Action)
	animTracks.fall = loadOrFallback("fall", "rbxassetid://507767968", true, Enum.AnimationPriority.Movement)
end

local function stopAllStandardAnims()
	for _, track in pairs(animTracks) do
		if track and track.IsPlaying then
			track:Stop(0.1)
		end
	end
	currentAnimState = ""
end

local function stepStandardR15Animations(horizSpeed: number, isGrounded: boolean, vertVel: number)
	local char = localPlayer.Character
	if not char then
		return
	end
	ensureStandardAnimations(char)

	local desiredState: string
	if not isGrounded then
		desiredState = if vertVel > 2 then "jump" else "fall"
	elseif horizSpeed > 1.2 then
		desiredState = "run"
	else
		desiredState = "idle"
	end

	if desiredState ~= currentAnimState then
		currentAnimState = desiredState
		for name, track in pairs(animTracks) do
			if track then
				if name == desiredState then
					if not track.IsPlaying then
						track:Play(0.12)
					end
				elseif track.IsPlaying then
					track:Stop(0.14)
				end
			end
		end
	end

	if desiredState == "run" and animTracks.run and animTracks.run.IsPlaying then
		animTracks.run:AdjustSpeed(math.clamp(horizSpeed / 14, 0.7, 2.2))
	end
end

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

	for model in pairs(remoteYaws) do
		if not model.Parent then
			remoteYaws[model] = nil
		end
	end
end

function TankController.SetLocalBeamSpawner(
	beamFn: (Vector3, Vector3, Color3, number, number?) -> (),
	gigaFn: (Vector3, Vector3) -> (),
	flashFn: (Vector3, number, number, Color3, number) -> ()
)
	localBeamFn = beamFn
	localGigaBeamFn = gigaFn
	localFlashFn = flashFn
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

function TankController.TriggerGigaLaunch(launchVel: Vector3)
	if not activeTank or not activeTank.PrimaryPart then
		return
	end
	gigaLaunched = true
	isOnWall = false

	local chassis = activeTank.PrimaryPart
	local linVel = chassis:FindFirstChild("DriveVelocity") :: LinearVelocity?
	local alignOri = chassis:FindFirstChild("HullAlign") :: AlignOrientation?
	if linVel then
		linVel.Enabled = false
	end
	if alignOri then
		alignOri.Enabled = false
	end

	local col = activeTank:FindFirstChild("CollisionCylinder")
	if col and col:IsA("BasePart") then
		col.CanCollide = false
	end

	chassis.AssemblyLinearVelocity = launchVel
	chassis.AssemblyAngularVelocity = Vector3.new(10, 7, -9)
	TankCamera.AddShake(1.5)
end

local function tryJump(isPressEvent: boolean)
	if gigaLaunched or not activeTank or not activeTank.PrimaryPart then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end

	local chassis = activeTank.PrimaryPart
	local derived = TankConfig.ComputeDerived(currentLoadout)
	local isCharacterMode = activeTank:GetAttribute("EntityMode") == "Character"
	local now = os.clock()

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
	if workspace.CurrentCamera then
		table.insert(ignore, workspace.CurrentCamera)
	end
	params.FilterDescendantsInstances = ignore

	local groundHit = workspace:Raycast(chassis.Position, Vector3.new(0, -2.9, 0), params)

	if isCharacterMode then
		if now - lastJumpTime < 0.22 then
			return
		end
		local jumpVel = if derived.hull.jumpPower > 0 then 68 else 54

		if groundHit then
			-- Slide-jump cancel: carry forward slide momentum into the jump!
			if slideTimeLeft > 0 then
				externalImpulse += slideDir * 14
				slideTimeLeft = 0
			end
			lastJumpTime = now
			airJumpsLeft = if derived.hull.jumpPower > 0 then 1 else 0
			chassis.AssemblyLinearVelocity = Vector3.new(
				chassis.AssemblyLinearVelocity.X,
				jumpVel,
				chassis.AssemblyLinearVelocity.Z
			)
		elseif isOnWall then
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
			lastJumpTime = now
			airJumpsLeft -= 1
			chassis.AssemblyLinearVelocity = Vector3.new(
				chassis.AssemblyLinearVelocity.X,
				jumpVel * 0.95,
				chassis.AssemblyLinearVelocity.Z
			)
			TankCamera.AddShake(0.14)
		end
	else
		if derived.hull.jumpPower > 0 and (now - lastJumpTime) >= 1.25 and groundHit then
			lastJumpTime = now
			chassis.AssemblyLinearVelocity = Vector3.new(
				chassis.AssemblyLinearVelocity.X,
				derived.hull.jumpPower,
				chassis.AssemblyLinearVelocity.Z
			)
			TankCamera.AddShake(0.2)
		end
	end
end

local function tryStartSlide()
	if gigaLaunched or not activeTank or not activeTank.PrimaryPart then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end
	local now = os.clock()
	if slideTimeLeft > 0 or now < slideCooldownEnd then
		return
	end

	local chassis = activeTank.PrimaryPart
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { activeTank }
	if localPlayer.Character then
		table.insert(ignore, localPlayer.Character)
	end
	if workspace.CurrentCamera then
		table.insert(ignore, workspace.CurrentCamera)
	end
	params.FilterDescendantsInstances = ignore

	local groundHit = workspace:Raycast(chassis.Position, Vector3.new(0, -3.2, 0), params)
	if not groundHit then
		return
	end

	-- Slide in current WASD direction (or forward along camera if standing still)
	local moveFwd = (if UserInputService:IsKeyDown(Enum.KeyCode.W) then 1 else 0) - (if UserInputService:IsKeyDown(Enum.KeyCode.S) then 1 else 0)
	local moveRight = (if UserInputService:IsKeyDown(Enum.KeyCode.D) then 1 else 0) - (if UserInputService:IsKeyDown(Enum.KeyCode.A) then 1 else 0)
	local camCF = CFrame.Angles(0, TankCamera.GetYaw(), 0)
	local wish = camCF.LookVector * moveFwd + camCF.RightVector * moveRight
	if wish.Magnitude > 0.05 then
		slideDir = Vector3.new(wish.X, 0, wish.Z).Unit
	else
		slideDir = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z).Unit
	end

	slideTimeLeft = 0.62
	slideCooldownEnd = now + 0.92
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
		elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.LeftShift then
			tryStartSlide()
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
		gigaLaunched = false
		slideTimeLeft = 0
		surfaceNormal = Vector3.new(0, 1, 0)
		externalImpulse = Vector3.zero
		if tank then
			local initYaw = (tank:GetAttribute("HullYaw") :: number?) or 0
			hullForward = CFrame.Angles(0, initYaw, 0).LookVector
			TankCamera.SetYaw(initYaw)
		end
	end

	renderRemoteTanks(dt, activeTank)

	local isSliding = slideTimeLeft > 0
	if isSliding then
		slideTimeLeft = math.max(0, slideTimeLeft - dt)
		if slideTimeLeft <= 0 then
			isSliding = false
		end
	end

	TankCamera.SetSliding(isSliding)
	local isADS = TankCamera.IsAimingDownSights() and activeTank ~= nil and activeTank:GetAttribute("EntityMode") == "Character" and not gigaLaunched
	TankCamera.SetTargetFOV(ViewmodelController.GetTargetADSFov(currentLoadout.turret, isADS))
	TankCamera.Update(dt, activeTank)

	local mdx, mdy = TankCamera.ConsumeMouseDelta()

	if not activeTank or not activeTank.PrimaryPart then
		ViewmodelController.Update(dt, false, currentLoadout.turret, "Blue", 0, 0, 0, true, 0, false, false)
		return
	end

	if gigaLaunched or activeTank:GetAttribute("GigaLaunched") == true then
		ViewmodelController.Update(dt, false, currentLoadout.turret, "Blue", 0, 0, 0, false, 0, false, false)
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
	if workspace.CurrentCamera then
		table.insert(ignore, workspace.CurrentCamera)
	end
	params.FilterDescendantsInstances = ignore

	local curUp = chassis.CFrame.UpVector
	local curPos = chassis.Position

	-- 1. SURFACE / RAMP (with front-edge lookahead so wedges climb silky-smooth) / WALLCLIMBER DETECTION
	local targetNormal = Vector3.new(0, 1, 0)
	local clinging = false
	local onRamp = false

	local downRay = workspace:Raycast(curPos, -curUp * 4.8, params)
	local isGrounded = (downRay ~= nil and downRay.Distance <= 2.9)
	if downRay and downRay.Normal.Y >= 0.72 then
		targetNormal = downRay.Normal
		onRamp = (downRay.Normal.Y < 0.995)
	end

	-- Look slightly ahead in movement direction so ramp slope kicks in BEFORE the front rim touches a wedge toe
	if not onRamp and hasMoveInput and isGrounded then
		local aheadDir = safeUnit(Vector3.new(groundWish.X, 0, groundWish.Z), hullForward)
		local aheadOrigin = curPos + aheadDir * 1.45 + Vector3.new(0, 1.0, 0)
		local aheadRay = workspace:Raycast(aheadOrigin, Vector3.new(0, -4.5, 0), params)
		if aheadRay and aheadRay.Normal.Y >= 0.72 and aheadRay.Normal.Y < 0.995 then
			targetNormal = aheadRay.Normal
			onRamp = true
		end
	end

	if hull.canWallClimb or hull.canWallHover then
		local probeDir = if hasMoveInput then safeUnit(groundWish, hullForward) else hullForward
		if isOnWall and hasMoveInput then
			local wallUp = safeUnit(projectOnPlane(Vector3.new(0, 1, 0), surfaceNormal), Vector3.new(0, 1, 0))
			local wallRight = safeUnit(projectOnPlane(camCF.RightVector, surfaceNormal), safeUnit(wallUp:Cross(surfaceNormal), Vector3.new(1, 0, 0)))
			probeDir = safeUnit(wallUp * moveFwd + wallRight * moveRight, hullForward)
		end

		local frontRay = workspace:Raycast(curPos, probeDir * 5.2, params)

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

	-- 2. SNAPPY CAMERA-RELATIVE MOVEMENT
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

	if isSliding then
		-- Fast ground slide: bursts forward at 1.85x speed (up to 2.15x downhill on ramps!) with smooth taper
		local slideSlopeDir = safeUnit(projectOnPlane(slideDir, surfaceNormal), slideDir)
		local downhillBonus = if slideSlopeDir.Y < -0.05 then 1.2 else 1.0
		local progress = math.clamp(slideTimeLeft / 0.62, 0, 1)
		local slideMult = (1.15 + 0.72 * progress) * downhillBonus
		desiredVel = slideSlopeDir * (effectiveSpeed * slideMult)
		hullForward = rotateTowardOnPlane(hullForward, slideSlopeDir, surfaceNormal, 18 * dt)
	elseif wishVec.Magnitude > 0.01 then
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

	if hull.bounceFactor > 0 and desiredVel.Magnitude > 6 and (os.clock() - lastBounceTime) >= 0.25 then
		local hit = workspace:Raycast(curPos, desiredVel.Unit * 4.5, params)
		if hit and hit.Normal.Y < 0.5 then
			lastBounceTime = os.clock()
			local reflected = desiredVel - 2 * desiredVel:Dot(hit.Normal) * hit.Normal
			externalImpulse += reflected.Unit * (effectiveSpeed * hull.bounceFactor)
			TankCamera.AddShake(0.28)
		end
	end

	desiredVel += externalImpulse
	externalImpulse *= math.max(0, 1 - dt * 7.5)
	if externalImpulse.Magnitude < 0.2 then
		externalImpulse = Vector3.zero
	end

	local isCharacterMode = activeTank:GetAttribute("EntityMode") == "Character"
	if isCharacterMode and UserInputService:IsKeyDown(Enum.KeyCode.Space) and not UserInputService:GetFocusedTextBox() then
		tryJump(false)
	end

	local justJumped = (os.clock() - lastJumpTime) < 0.32

	if isOnWall and not justJumped then
		linVel.MaxAxesForce = Vector3.new(150000, 150000, 150000)
		linVel.VectorVelocity = desiredVel - surfaceNormal * 14
	elseif onRamp and not justJumped then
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

	-- Keep character/tank strictly UPRIGHT on flat floor AND walkable ramps/wedges! Only tilt on vertical walls (Wallclimber/Hover)
	if isOnWall and surfaceNormal.Y < 0.72 then
		local baseFwd = safeUnit(projectOnPlane(Vector3.new(0, 1, 0), surfaceNormal), Vector3.new(0, 0, -1))
		local baseRight = safeUnit(baseFwd:Cross(surfaceNormal), Vector3.new(1, 0, 0))
		local orthoFwd = safeUnit(surfaceNormal:Cross(baseRight), baseFwd)
		alignOri.CFrame = CFrame.fromMatrix(Vector3.zero, baseRight, surfaceNormal, -orthoFwd)
	else
		alignOri.CFrame = CFrame.identity
	end

	local localHullFwd = chassis.CFrame:VectorToObjectSpace(hullForward)
	local hullYaw = math.atan2(-localHullFwd.X, -localHullFwd.Z)
	if hullMotor then
		hullMotor.C0 = CFrame.Angles(0, hullYaw, 0)
	end

	local curVel = chassis.AssemblyLinearVelocity
	local horizSpeed = Vector3.new(curVel.X, 0, curVel.Z).Magnitude

	-- Play standard Roblox R15 walk/run/jump/idle animations in Character Mode
	if isCharacterMode then
		stepStandardR15Animations(horizSpeed, isGrounded or isOnWall, curVel.Y)
	else
		stopAllStandardAnims()
	end

	-- Update first-person R6-arm gun viewmodel (only visible in First-Person Character Mode)
	local showVM = isCharacterMode and TankCamera.IsFirstPerson() and not gigaLaunched
	local myTeam = (activeTank:GetAttribute("Team") :: string?) or "Blue"
	ViewmodelController.Update(dt, showVM, currentLoadout.turret, myTeam, mdx, mdy, horizSpeed, isGrounded or isOnWall, curVel.Y, isADS, isSliding)

	-- 3. 100% CLIENT-RENDERED AIM TOWARD 3D CROSSHAIR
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

	-- 4. EXACT CROSSHAIR FIRING + VIEWMODEL RECOIL
	if isFiring and TankCamera.IsGameplayActive() then
		local now = os.clock()
		if now - lastFireTime >= derived.cooldown then
			lastFireTime = now
			local aimPos = TankCamera.GetAimPos()
			local aimOrigin, aimDir = TankCamera.GetAimRay()
			Remotes.Get("Fire"):FireServer(aimPos, aimOrigin, aimDir)

			if showVM then
				ViewmodelController.NotifyFire(currentLoadout.turret)
			end

			-- Spawn instant zero-desync client Beam directly from the client barrel tip!
			local visualMuzzlePos: Vector3? = if showVM then ViewmodelController.GetMuzzleWorldPosition() else nil
			if not visualMuzzlePos then
				local worldMuzzle = activeTank:FindFirstChild("Muzzle", true)
				if worldMuzzle and worldMuzzle:IsA("Attachment") then
					visualMuzzlePos = worldMuzzle.WorldPosition
				end
			end
			if visualMuzzlePos then
				if localFlashFn then
					localFlashFn(visualMuzzlePos, 0.35, 1.15, Color3.fromRGB(255, 212, 138), 0.055)
				end
				local tDef = derived.turret
				if tDef.pierceAll and localGigaBeamFn then
					localGigaBeamFn(visualMuzzlePos, aimOrigin + aimDir * 540)
				elseif tDef.isHitscan and localBeamFn then
					local palette = TankConfig.TEAM_COLORS[myTeam] or TankConfig.TEAM_COLORS.Blue
					local width = math.clamp(derived.bulletRadius * 0.24, 0.14, 0.34)
					local pellets = tDef.pellets or 1
					local spreadDeg = tDef.spreadDeg or 0
					for _ = 1, pellets do
						local endPt = aimPos
						if spreadDeg > 0.1 then
							local dist = math.max(12, (aimPos - visualMuzzlePos).Magnitude)
							local rad = math.rad(spreadDeg)
							local baseCF = CFrame.lookAt(Vector3.zero, aimDir)
							local sprDir = (baseCF * CFrame.Angles((math.random() - 0.5) * 2 * rad, (math.random() - 0.5) * 2 * rad, 0)).LookVector
							endPt = aimOrigin + sprDir * dist
						end
						localBeamFn(visualMuzzlePos, endPt, palette.shot, width, 0.085)
					end
				end
			end

			if derived.turret.selfLaunchOffMap then
				local flatBack = Vector3.new(-aimDir.X, 0, -aimDir.Z)
				local launchDir = if flatBack.Magnitude > 0.05 then flatBack.Unit else Vector3.new(0, 0, 1)
				TankController.TriggerGigaLaunch(launchDir * 290 + Vector3.new(0, 135, 0))
			elseif derived.recoilImpulse > 0 then
				local pushBack = -safeUnit(projectOnPlane(aimDir, surfaceNormal), hullForward) * (derived.recoilImpulse / derived.massScale)
				externalImpulse += pushBack
				TankCamera.AddShake(0.12 + currentLoadout.stats.Force * 0.03)
			end
		end
	end
end

return TankController
