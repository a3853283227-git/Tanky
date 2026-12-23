--!strict
-- TankController.luau: Trade-off First-Person Shooter controller with Wallrun + Wall-Jump, Slide, Air-Slam Melee, 5 Aim Styles (incl. Blink), and modular zero-desync client Beam firing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local TankCamera = require(script.Parent.TankCamera)
local ViewmodelController = require(script.Parent.ViewmodelController)

export type AimUIState = {
	style: string,
	nx: number,
	ny: number,
	prevBlinkX: number,
	prevBlinkY: number,
	blinkFlashAlpha: number,
	focusAlpha: number,
	airSlamReady: boolean,
	airSlamProgress: number,
	isAirborneHigh: boolean,
	wallrunSide: number,
}

local TankController = {}

local localPlayer = Players.LocalPlayer
local currentLoadout: TankConfig.Loadout = TankConfig.GetDefaultLoadout()
local activeTank: Model? = nil

local hullForward = Vector3.new(0, 0, -1)
local surfaceNormal = Vector3.new(0, 1, 0)
local isFiring = false
local lastFireTime = 0
local lastAimSync = 0
local lastJumpTime = 0
local externalImpulse = Vector3.zero
local gigaLaunched = false

-- Ground slide state (C / LeftControl / LeftShift)
local slideTimeLeft = 0
local slideCooldownEnd = 0
local slideDir = Vector3.new(0, 0, -1)

-- Wallrun state
local wallrunSide = 0
local wallrunNormal = Vector3.new(1, 0, 0)
local wallrunPart: Instance? = nil
local wallrunTimeLeft = 0
local lastWallPart: Instance? = nil
local lastWallCooldownEnd = 0

-- Air-Slam & Ground Melee state ([F])
local airSlamCooldownEnd = 0
local groundMeleeCooldownEnd = 0
local isAirborneHigh = false

-- Live Aim Style state (Center / RightOffset / Focus / Sweep / Blink)
local focusAlpha = 1.0
local crosshairNormX = 0.5
local crosshairNormY = 0.5
local blinkTargetX = 0.5
local blinkTargetY = 0.5
local prevBlinkX = 0.5
local prevBlinkY = 0.5
local blinkFlashUntil = 0

local localBeamFn: ((Vector3, Vector3, Color3, number, number?) -> ())? = nil
local localGigaBeamFn: ((Vector3, Vector3) -> ())? = nil
local localFlashFn: ((Vector3, number, number, Color3, number) -> ())? = nil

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

local function buildWorldRaycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	if activeTank then
		table.insert(ignore, activeTank)
	end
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
	return params
end

local function pickNextBlinkSpot()
	prevBlinkX = crosshairNormX
	prevBlinkY = crosshairNormY
	local bestX, bestY = 0.5, 0.5
	for _ = 1, 12 do
		local cx = 0.28 + math.random() * 0.44
		local cy = 0.32 + math.random() * 0.36
		local dist = math.sqrt((cx - prevBlinkX) ^ 2 + (cy - prevBlinkY) ^ 2)
		if dist >= 0.16 then
			bestX, bestY = cx, cy
			break
		end
		bestX, bestY = cx, cy
	end
	blinkTargetX = bestX
	blinkTargetY = bestY
	blinkFlashUntil = os.clock() + 0.30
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

local function renderRemoteFighters(dt: number, myTank: Model?)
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
	if currentLoadout.aimStyle ~= loadout.aimStyle then
		blinkTargetX = 0.5
		blinkTargetY = 0.5
		prevBlinkX = 0.5
		prevBlinkY = 0.5
		blinkFlashUntil = 0
	end
	currentLoadout = loadout
end

function TankController.GetActiveTank(): Model?
	return activeTank
end

function TankController.GetReloadProgress(): number
	local derived = TankConfig.ComputeDerived(currentLoadout)
	return math.clamp((os.clock() - lastFireTime) / math.max(0.05, derived.cooldown), 0, 1)
end

function TankController.GetAimUIState(): AimUIState
	local now = os.clock()
	local slamRem = math.max(0, airSlamCooldownEnd - now)
	local flashRem = math.max(0, blinkFlashUntil - now)
	return {
		style = currentLoadout.aimStyle,
		nx = crosshairNormX,
		ny = crosshairNormY,
		prevBlinkX = prevBlinkX,
		prevBlinkY = prevBlinkY,
		blinkFlashAlpha = math.clamp(flashRem / 0.30, 0, 1),
		focusAlpha = focusAlpha,
		airSlamReady = slamRem <= 0,
		airSlamProgress = math.clamp(1 - slamRem / 3.0, 0, 1),
		isAirborneHigh = isAirborneHigh,
		wallrunSide = wallrunSide,
	}
end

function TankController.ApplyExternalImpulse(impulse: Vector3)
	externalImpulse += impulse
end

function TankController.TriggerGigaLaunch(launchVel: Vector3)
	if not activeTank or not activeTank.PrimaryPart then
		return
	end
	gigaLaunched = true
	wallrunSide = 0
	wallrunTimeLeft = 0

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

local function tryJump()
	if gigaLaunched or not activeTank or not activeTank.PrimaryPart then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end

	local now = os.clock()
	if now - lastJumpTime < 0.22 then
		return
	end

	local chassis = activeTank.PrimaryPart
	local derived = TankConfig.ComputeDerived(currentLoadout)
	local params = buildWorldRaycastParams()
	local groundHit = workspace:Raycast(chassis.Position, Vector3.new(0, -2.9, 0), params)

	if groundHit then
		if slideTimeLeft > 0 then
			externalImpulse += slideDir * 14
			slideTimeLeft = 0
		end
		lastJumpTime = now
		wallrunSide = 0
		wallrunTimeLeft = 0
		chassis.AssemblyLinearVelocity = Vector3.new(
			chassis.AssemblyLinearVelocity.X,
			derived.jumpVel,
			chassis.AssemblyLinearVelocity.Z
		)
	elseif wallrunSide ~= 0 then
		local camCF = CFrame.Angles(0, TankCamera.GetYaw(), 0)
		local tangent = safeUnit(projectOnPlane(camCF.LookVector, wallrunNormal), camCF.LookVector)
		local kickNormal = wallrunNormal

		lastJumpTime = now
		lastWallPart = wallrunPart
		lastWallCooldownEnd = now + 0.42
		wallrunSide = 0
		wallrunPart = nil
		wallrunTimeLeft = 0

		externalImpulse += kickNormal * 34 + tangent * 12
		chassis.AssemblyLinearVelocity = Vector3.new(
			chassis.AssemblyLinearVelocity.X,
			derived.jumpVel * 0.94,
			chassis.AssemblyLinearVelocity.Z
		)
		TankCamera.AddShake(0.16)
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
	local params = buildWorldRaycastParams()
	local groundHit = workspace:Raycast(chassis.Position, Vector3.new(0, -3.2, 0), params)
	if not groundHit then
		return
	end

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

local function tryMeleeOrAirSlam()
	if gigaLaunched or not activeTank or not activeTank.PrimaryPart then
		return
	end
	if UserInputService:GetFocusedTextBox() or not TankCamera.IsGameplayActive() then
		return
	end

	local now = os.clock()
	local chassis = activeTank.PrimaryPart
	local curPos = chassis.Position
	local params = buildWorldRaycastParams()
	local downHit = workspace:Raycast(curPos, Vector3.new(0, -140, 0), params)

	if downHit and downHit.Distance >= 6.0 and now >= airSlamCooldownEnd then
		local landPos = downHit.Position
		local dropHeight = downHit.Distance

		wallrunSide = 0
		wallrunTimeLeft = 0
		slideTimeLeft = 0
		airSlamCooldownEnd = now + 3.0
		groundMeleeCooldownEnd = now + 0.55

		chassis.CFrame = CFrame.new(landPos + Vector3.new(0, 1.15, 0))
		chassis.AssemblyLinearVelocity = Vector3.zero
		externalImpulse = Vector3.zero

		Remotes.Get("MeleeAction"):FireServer("AirSlam", curPos, landPos, dropHeight)
		ViewmodelController.NotifyMelee(true)
		TankCamera.TriggerSlamDip()
		TankCamera.AddShake(0.65)
	elseif now >= groundMeleeCooldownEnd then
		groundMeleeCooldownEnd = now + 0.65
		local aimOrigin, aimDir = TankCamera.GetAimRay()
		Remotes.Get("MeleeAction"):FireServer("Strike", curPos, aimOrigin, aimDir)
		ViewmodelController.NotifyMelee(false)
		TankCamera.AddShake(0.14)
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
			tryJump()
		elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.LeftShift then
			tryStartSlide()
		elseif input.KeyCode == Enum.KeyCode.F then
			tryMeleeOrAirSlam()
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
		wallrunSide = 0
		wallrunPart = nil
		wallrunTimeLeft = 0
		gigaLaunched = false
		slideTimeLeft = 0
		surfaceNormal = Vector3.new(0, 1, 0)
		externalImpulse = Vector3.zero
		focusAlpha = 1.0
		blinkTargetX = 0.5
		blinkTargetY = 0.5
		if tank then
			local initYaw = (tank:GetAttribute("HullYaw") :: number?) or 0
			hullForward = CFrame.Angles(0, initYaw, 0).LookVector
			TankCamera.SetYaw(initYaw)
		end
	end

	renderRemoteFighters(dt, activeTank)

	local now = os.clock()
	local safeDt = math.min(dt, 0.05)

	local isSliding = slideTimeLeft > 0
	if isSliding then
		slideTimeLeft = math.max(0, slideTimeLeft - safeDt)
		if slideTimeLeft <= 0 then
			isSliding = false
		end
	end

	-- Update live Aim Style crosshair coordinates BEFORE camera computes the aim ray
	local styleDef = TankConfig.AIM_STYLES[currentLoadout.aimStyle] or TankConfig.AIM_STYLES.Center
	if styleDef.id == "RightOffset" then
		crosshairNormX = styleDef.offsetX or 0.68
		crosshairNormY = 0.50
	elseif styleDef.id == "Sweep" then
		local amp = styleDef.sweepAmplitude or 0.20
		local spd = styleDef.sweepSpeed or 2.15
		crosshairNormX = 0.50 + math.sin(now * spd) * amp
		crosshairNormY = 0.50
	elseif styleDef.id == "Blink" then
		local snap = math.clamp(safeDt * 28, 0, 1)
		crosshairNormX += (blinkTargetX - crosshairNormX) * snap
		crosshairNormY += (blinkTargetY - crosshairNormY) * snap
	else
		crosshairNormX = 0.50
		crosshairNormY = 0.50
	end
	TankCamera.SetCrosshairNorm(crosshairNormX, crosshairNormY)

	local isADS = TankCamera.IsAimingDownSights() and activeTank ~= nil and not gigaLaunched
	TankCamera.SetSliding(isSliding)
	TankCamera.SetTargetFOV(ViewmodelController.GetTargetFOV(currentLoadout.fireMode, currentLoadout.barrel, isADS, isSliding, wallrunSide ~= 0))
	TankCamera.Update(dt, activeTank)

	local mdx, mdy = TankCamera.ConsumeMouseDelta()

	if not activeTank or not activeTank.PrimaryPart then
		isAirborneHigh = false
		TankCamera.SetRollTarget(0)
		ViewmodelController.Update(dt, false, currentLoadout.fireMode, currentLoadout.barrel, "Blue", 0, 0, 0, true, 0, false, false, 0, 0)
		return
	end

	if gigaLaunched or activeTank:GetAttribute("GigaLaunched") == true then
		isAirborneHigh = false
		TankCamera.SetRollTarget(0)
		ViewmodelController.Update(dt, false, currentLoadout.fireMode, currentLoadout.barrel, "Blue", 0, 0, 0, false, 0, false, false, 0, 0)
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
	local params = buildWorldRaycastParams()
	local curPos = chassis.Position

	-- 1. GROUND & RAMP LOOKAHEAD
	local targetNormal = Vector3.new(0, 1, 0)
	local onRamp = false

	local downRay = workspace:Raycast(curPos, Vector3.new(0, -140, 0), params)
	local isGrounded = (downRay ~= nil and downRay.Distance <= 2.9)
	isAirborneHigh = (not isGrounded) and (downRay ~= nil and downRay.Distance >= 6.0)

	if isGrounded and downRay and downRay.Normal.Y >= 0.72 then
		targetNormal = downRay.Normal
		onRamp = (downRay.Normal.Y < 0.995)
	end

	if not onRamp and hasMoveInput and isGrounded then
		local aheadDir = safeUnit(Vector3.new(groundWish.X, 0, groundWish.Z), hullForward)
		local aheadOrigin = curPos + aheadDir * 1.45 + Vector3.new(0, 1.0, 0)
		local aheadRay = workspace:Raycast(aheadOrigin, Vector3.new(0, -4.5, 0), params)
		if aheadRay and aheadRay.Normal.Y >= 0.72 and aheadRay.Normal.Y < 0.995 then
			targetNormal = aheadRay.Normal
			onRamp = true
		end
	end

	surfaceNormal = safeUnit(surfaceNormal:Lerp(targetNormal, math.clamp(safeDt * 16, 0, 1)), Vector3.new(0, 1, 0))

	-- 2. WALLRUN DETECTION
	local justJumped = (now - lastJumpTime) < 0.24
	if isGrounded or isSliding then
		wallrunSide = 0
		wallrunPart = nil
		wallrunTimeLeft = 0
		if isGrounded then
			lastWallPart = nil
		end
	else
		local wallRayOrigin = curPos + Vector3.new(0, 1.4, 0)
		local rightHit = workspace:Raycast(wallRayOrigin, camCF.RightVector * 2.55, params)
		local leftHit = workspace:Raycast(wallRayOrigin, -camCF.RightVector * 2.55, params)

		local function isValidWall(hit: RaycastResult?): boolean
			if not hit then
				return false
			end
			if math.abs(hit.Normal.Y) > 0.25 then
				return false
			end
			if hit.Instance == lastWallPart and now < lastWallCooldownEnd then
				return false
			end
			return true
		end

		local chosenSide = 0
		local chosenHit: RaycastResult? = nil
		if wallrunSide == 1 and isValidWall(rightHit) then
			chosenSide = 1
			chosenHit = rightHit
		elseif wallrunSide == -1 and isValidWall(leftHit) then
			chosenSide = -1
			chosenHit = leftHit
		elseif isValidWall(rightHit) then
			chosenSide = 1
			chosenHit = rightHit
		elseif isValidWall(leftHit) then
			chosenSide = -1
			chosenHit = leftHit
		end

		local wantsForward = moveFwd > 0
		if chosenSide ~= 0 and chosenHit and wantsForward and not justJumped then
			if wallrunSide ~= chosenSide or wallrunPart ~= chosenHit.Instance then
				wallrunSide = chosenSide
				wallrunPart = chosenHit.Instance
				wallrunTimeLeft = 2.1
			else
				wallrunTimeLeft = math.max(0, wallrunTimeLeft - safeDt)
			end
			if wallrunTimeLeft > 0 then
				wallrunNormal = Vector3.new(chosenHit.Normal.X, 0, chosenHit.Normal.Z).Unit
			else
				lastWallPart = wallrunPart
				lastWallCooldownEnd = now + 0.55
				wallrunSide = 0
				wallrunPart = nil
			end
		else
			wallrunSide = 0
			wallrunPart = nil
			wallrunTimeLeft = 0
		end
	end

	-- 3. MOVEMENT & WALLRUN / SLIDE PHYSICS
	local planeFwd = safeUnit(projectOnPlane(camCF.LookVector, surfaceNormal), Vector3.new(0, 0, -1))
	local planeRight = safeUnit(planeFwd:Cross(surfaceNormal), Vector3.new(1, 0, 0))
	local wishVec = planeFwd * moveFwd + planeRight * moveRight
	local desiredVel = Vector3.zero

	if wallrunSide ~= 0 then
		local rawTangent = Vector3.new(-wallrunNormal.Z, 0, wallrunNormal.X)
		if rawTangent:Dot(camCF.LookVector) < 0 then
			rawTangent = -rawTangent
		end
		local wallTangent = safeUnit(rawTangent, camCF.LookVector)
		desiredVel = wallTangent * (effectiveSpeed * 1.28) - wallrunNormal * 5.0
		hullForward = rotateTowardOnPlane(hullForward, wallTangent, Vector3.new(0, 1, 0), 18 * safeDt)
	elseif isSliding then
		local slideSlopeDir = safeUnit(projectOnPlane(slideDir, surfaceNormal), slideDir)
		local downhillBonus = if slideSlopeDir.Y < -0.05 then 1.2 else 1.0
		local progress = math.clamp(slideTimeLeft / 0.62, 0, 1)
		local slideMult = (1.15 + 0.72 * progress) * downhillBonus
		desiredVel = slideSlopeDir * (effectiveSpeed * slideMult)
		hullForward = rotateTowardOnPlane(hullForward, slideSlopeDir, surfaceNormal, 18 * safeDt)
	elseif wishVec.Magnitude > 0.01 then
		local wishDir = wishVec.Unit
		desiredVel = wishDir * effectiveSpeed
		local snapTurnSpeed = 14 + derived.turnRate * 1.5
		hullForward = rotateTowardOnPlane(hullForward, wishDir, surfaceNormal, snapTurnSpeed * safeDt)
	else
		hullForward = safeUnit(projectOnPlane(hullForward, surfaceNormal), planeFwd)
	end

	desiredVel += externalImpulse
	externalImpulse *= math.max(0, 1 - safeDt * 7.5)
	if externalImpulse.Magnitude < 0.2 then
		externalImpulse = Vector3.zero
	end

	if UserInputService:IsKeyDown(Enum.KeyCode.Space) and not UserInputService:GetFocusedTextBox() then
		tryJump()
	end

	local curVel = chassis.AssemblyLinearVelocity
	if wallrunSide ~= 0 then
		local targetY = math.clamp(curVel.Y * 0.85, -2.0, 5.5)
		linVel.MaxAxesForce = Vector3.new(150000, 42000, 150000)
		linVel.VectorVelocity = Vector3.new(desiredVel.X, targetY, desiredVel.Z)
	elseif onRamp and not justJumped then
		linVel.MaxAxesForce = Vector3.new(150000, 95000, 150000)
		linVel.VectorVelocity = desiredVel - surfaceNormal * 6
	else
		linVel.MaxAxesForce = Vector3.new(150000, 0, 150000)
		linVel.VectorVelocity = Vector3.new(desiredVel.X, 0, desiredVel.Z)
	end

	alignOri.CFrame = CFrame.identity

	local localHullFwd = chassis.CFrame:VectorToObjectSpace(hullForward)
	local hullYaw = math.atan2(-localHullFwd.X, -localHullFwd.Z)
	if hullMotor then
		hullMotor.C0 = CFrame.Angles(0, hullYaw, 0)
	end

	local rollRad = 0
	if wallrunSide ~= 0 then
		rollRad = -wallrunSide * math.rad(14)
	elseif isSliding then
		rollRad = math.rad(-5.5)
	elseif hasMoveInput and isGrounded then
		rollRad = -moveRight * math.rad(2.0)
	end
	TankCamera.SetRollTarget(rollRad)

	local horizSpeed = Vector3.new(curVel.X, 0, curVel.Z).Magnitude

	if styleDef.id == "Focus" then
		local isSteady = isGrounded and not isSliding and wallrunSide == 0 and horizSpeed < 6.5
		if isSteady then
			focusAlpha = math.min(1.0, focusAlpha + safeDt * 2.2)
		else
			focusAlpha = math.max(0.0, focusAlpha - safeDt * 3.8)
		end
	else
		focusAlpha = 1.0
	end

	stepStandardR15Animations(horizSpeed, isGrounded or wallrunSide ~= 0, curVel.Y)

	local showVM = TankCamera.IsFirstPerson() and not gigaLaunched
	local myTeam = (activeTank:GetAttribute("Team") :: string?) or "Blue"
	ViewmodelController.Update(
		dt,
		showVM,
		currentLoadout.fireMode,
		currentLoadout.barrel,
		myTeam,
		mdx,
		mdy,
		horizSpeed,
		isGrounded or wallrunSide ~= 0,
		curVel.Y,
		isADS,
		isSliding,
		crosshairNormX - 0.5,
		crosshairNormY - 0.5
	)

	-- 4. CLIENT-RENDERED AIM
	if turretMotor then
		local aimPos = TankCamera.GetAimPos()
		local localAim = chassis.CFrame:PointToObjectSpace(aimPos)
		local desiredYaw = math.atan2(-localAim.X, -localAim.Z)
		local baseY = turretMotor.C0.Position.Y
		turretMotor.C0 = CFrame.new(0, baseY, 0) * CFrame.Angles(0, desiredYaw, 0)

		if now - lastAimSync >= 0.065 then
			lastAimSync = now
			Remotes.Get("UpdateAim"):FireServer(desiredYaw, hullYaw)
		end
	end

	-- 5. FIRING + ZERO-DESYNC CLIENT BEAM TRACERS + BLINK JUMP
	if isFiring and TankCamera.IsGameplayActive() then
		if now - lastFireTime >= derived.cooldown then
			lastFireTime = now
			local aimPos = TankCamera.GetAimPos()
			local aimOrigin, aimDir = TankCamera.GetAimRay()
			Remotes.Get("Fire"):FireServer(aimPos, aimOrigin, aimDir, focusAlpha)

			if showVM then
				ViewmodelController.NotifyFire(currentLoadout.fireMode, currentLoadout.barrel)
			end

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
				local bar = derived.barrel
				local fm = derived.fireMode
				local focusExtraSpread = if styleDef.id == "Focus" then (1.0 - focusAlpha) * (styleDef.maxMoveSpreadDeg or 6.5) else 0
				local maxRange = bar.maxRange or 540
				if bar.pierceAll and localGigaBeamFn then
					localGigaBeamFn(visualMuzzlePos, aimOrigin + aimDir * maxRange)
				elseif bar.isHitscan and localBeamFn then
					local palette = TankConfig.TEAM_COLORS[myTeam] or TankConfig.TEAM_COLORS.Blue
					local width = math.clamp(derived.bulletRadius * 0.24, 0.14, 0.34)
					local pellets = fm.pellets or 1
					local spreadDeg = derived.spreadDeg + focusExtraSpread
					for _ = 1, pellets do
						local dist = math.min(maxRange, math.max(12, (aimPos - aimOrigin).Magnitude))
						local endPt = aimOrigin + aimDir * dist
						if spreadDeg > 0.1 then
							local rad = math.rad(spreadDeg)
							local baseCF = CFrame.lookAt(Vector3.zero, aimDir)
							local sprDir = (baseCF * CFrame.Angles((math.random() - 0.5) * 2 * rad, (math.random() - 0.5) * 2 * rad, 0)).LookVector
							endPt = aimOrigin + sprDir * dist
						end
						localBeamFn(visualMuzzlePos, endPt, palette.shot, width, 0.085)
					end
				end
			end

			-- Blink Aim Style: jump crosshair to a brand-new spot after EVERY shot!
			if styleDef.id == "Blink" then
				pickNextBlinkSpot()
			end

			if derived.barrel.selfLaunchOffMap then
				local flatBack = Vector3.new(-aimDir.X, 0, -aimDir.Z)
				local launchDir = if flatBack.Magnitude > 0.05 then flatBack.Unit else Vector3.new(0, 0, 1)
				TankController.TriggerGigaLaunch(launchDir * 290 + Vector3.new(0, 135, 0))
			elseif derived.recoilImpulse > 0 then
				local pushBack = -safeUnit(projectOnPlane(aimDir, surfaceNormal), hullForward) * (derived.recoilImpulse / derived.massScale)
				externalImpulse += pushBack
				TankCamera.AddShake(0.10 + currentLoadout.stats.Impact * 0.04)
			end
		end
	end
end

return TankController
