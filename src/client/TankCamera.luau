--!strict
-- TankCamera.luau: First-Person Only camera (with optional Admin 3P Debug), visible own torso & legs, strafe/slide/wallrun roll tilt, and dynamic off-center/sweeping crosshair aim ray.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local TankCamera = {}

local localPlayer = Players.LocalPlayer

local yaw = 0
local pitch = -0.10
local distance = 0 -- First-Person Only by default!
local thirdPersonDebug = false
local overlayOpen = false
local rmbHeld = false
local shakeMag = 0
local lastAimPos = Vector3.new(0, 4, -50)
local lastAimOrigin = Vector3.new(0, 4, 0)
local lastAimDir = Vector3.new(0, 0, -1)
local lastVisMode = -1 -- -1 unset, 0 third-person, 1 first-person
local lastFadedTank: Model? = nil
local frameDeltaX = 0
local frameDeltaY = 0
local targetFov = 70
local slideDipOffset = 0
local targetSlideDip = 0
local slamDipOffset = 0
local slamDipVel = 0
local rollAngle = 0
local targetRoll = 0
local crosshairNormX = 0.5
local crosshairNormY = 0.5

-- Matches Roblox's native CameraInput mouse scale (input.Delta is already scaled by UserGameSettings.MouseSensitivity)
local YAW_SENSITIVITY = math.rad(0.5)
local PITCH_SENSITIVITY = math.rad(0.5) * 0.77
local MIN_PITCH = math.rad(-82)
local MAX_PITCH = math.rad(78)
local MIN_DIST = 0
local MAX_DIST = 26
local FIRST_PERSON_DIST = 1.6

-- Hide ONLY head, accessories, and arms in 1P so your real torso & legs stay visible when looking down!
local HIDDEN_1P_PARTS: { [string]: boolean } = {
	Head = true,
	HumanoidRootPart = true,
	LeftUpperArm = true,
	LeftLowerArm = true,
	LeftHand = true,
	RightUpperArm = true,
	RightLowerArm = true,
	RightHand = true,
	["Left Arm"] = true,
	["Right Arm"] = true,
}

local function isFirstPerson(): boolean
	return (not thirdPersonDebug) or distance <= FIRST_PERSON_DIST
end

local function shouldLockCenter(): boolean
	if overlayOpen then
		return false
	end
	return true
end

local function applyMouseBehavior()
	if overlayOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

local function applyPartsTransparency(root: Instance?, alpha: number)
	if not root then
		return
	end
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = alpha
		end
	end
end

local function applyCharacterFirstPersonVisibility(char: Model?, firstPerson: boolean)
	if not char then
		return
	end
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") then
			if not firstPerson then
				desc.LocalTransparencyModifier = 0
			else
				local isAccessoryPart = desc:FindFirstAncestorOfClass("Accessory") ~= nil
				if isAccessoryPart or HIDDEN_1P_PARTS[desc.Name] then
					desc.LocalTransparencyModifier = 1
				else
					-- Keep UpperTorso, LowerTorso, Legs & Feet cleanly visible!
					desc.LocalTransparencyModifier = 0
				end
			end
		end
	end
end

local function setOwnVisibility(tankModel: Model?, firstPerson: boolean)
	if lastFadedTank and lastFadedTank ~= tankModel then
		applyPartsTransparency(lastFadedTank, 0)
		lastFadedTank = nil
		lastVisMode = -1
	end
	local modeKey = if firstPerson then 1 else 0
	if modeKey == lastVisMode and lastFadedTank == tankModel then
		return
	end
	lastVisMode = modeKey
	lastFadedTank = tankModel
	applyCharacterFirstPersonVisibility(localPlayer.Character, firstPerson)
	-- Always hide own world firearm/backpack in 1P (we render the crisp R6 FPS viewmodel instead)
	applyPartsTransparency(tankModel, if firstPerson then 1 else 0)
end

function TankCamera.Init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rmbHeld = true
			applyMouseBehavior()
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rmbHeld = false
			applyMouseBehavior()
		end
	end)

	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if shouldLockCenter() then
				local adsSlow = if isFirstPerson() and rmbHeld then 0.65 else 1.0
				yaw -= input.Delta.X * YAW_SENSITIVITY * adsSlow
				pitch = math.clamp(pitch - input.Delta.Y * PITCH_SENSITIVITY * adsSlow, MIN_PITCH, MAX_PITCH)
				frameDeltaX += input.Delta.X
				frameDeltaY += input.Delta.Y
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed and thirdPersonDebug then
			local step = if distance < 6 then 1.2 else 2.2
			distance = math.clamp(distance - input.Position.Z * step, MIN_DIST, MAX_DIST)
			applyMouseBehavior()
		end
	end)
end

function TankCamera.SetOverlayOpen(open: boolean)
	overlayOpen = open
	if open then
		rmbHeld = false
	end
	applyMouseBehavior()
end

function TankCamera.SetThirdPersonDebug(enabled: boolean)
	thirdPersonDebug = enabled
	distance = if enabled then 16 else 0
	lastVisMode = -1
	applyMouseBehavior()
end

function TankCamera.GetThirdPersonDebug(): boolean
	return thirdPersonDebug
end

function TankCamera.IsMouseLocked(): boolean
	return shouldLockCenter()
end

function TankCamera.IsFirstPerson(): boolean
	return isFirstPerson()
end

function TankCamera.IsAimingDownSights(): boolean
	return isFirstPerson() and rmbHeld and not overlayOpen
end

function TankCamera.IsGameplayActive(): boolean
	return not overlayOpen
end

function TankCamera.SetTargetFOV(fov: number)
	targetFov = fov
end

function TankCamera.SetSliding(sliding: boolean)
	targetSlideDip = if sliding then -1.85 else 0
end

function TankCamera.SetRollTarget(rad: number)
	targetRoll = rad
end

function TankCamera.TriggerSlamDip()
	slamDipVel = -14
end

function TankCamera.SetCrosshairNorm(nx: number, ny: number)
	crosshairNormX = math.clamp(nx, 0.15, 0.85)
	crosshairNormY = math.clamp(ny, 0.15, 0.85)
end

function TankCamera.GetCrosshairNorm(): (number, number)
	return crosshairNormX, crosshairNormY
end

function TankCamera.ConsumeMouseDelta(): (number, number)
	local dx, dy = frameDeltaX, frameDeltaY
	frameDeltaX = 0
	frameDeltaY = 0
	return dx, dy
end

function TankCamera.AddShake(amount: number)
	shakeMag = math.min(1.8, shakeMag + amount)
end

function TankCamera.GetYaw(): number
	return yaw
end

function TankCamera.SetYaw(newYaw: number)
	yaw = newYaw
end

function TankCamera.GetAimPos(): Vector3
	return lastAimPos
end

function TankCamera.GetAimRay(): (Vector3, Vector3)
	return lastAimOrigin, lastAimDir
end

function TankCamera.Update(dt: number, tankModel: Model?)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	local safeDt = math.min(dt, 0.05)

	-- Smooth FOV, slide crouch dip, air-slam landing punch, and strafe/slide/wallrun roll tilt
	cam.FieldOfView += (targetFov - cam.FieldOfView) * math.clamp(safeDt * 13, 0, 1)
	slideDipOffset += (targetSlideDip - slideDipOffset) * math.clamp(safeDt * 14, 0, 1)
	rollAngle += (targetRoll - rollAngle) * math.clamp(safeDt * 12, 0, 1)

	local slamAcc = -150 * slamDipOffset - 16 * slamDipVel
	slamDipVel += slamAcc * safeDt
	slamDipOffset = math.clamp(slamDipOffset + slamDipVel * safeDt, -1.2, 0.25)

	if not tankModel or not tankModel.PrimaryPart then
		setOwnVisibility(nil, false)
		return
	end

	cam.CameraType = Enum.CameraType.Scriptable
	applyMouseBehavior()

	local chassis = tankModel.PrimaryPart
	local fp = isFirstPerson()
	setOwnVisibility(tankModel, fp)

	-- Keep camera anchored strictly to stable Chassis at true R15 eye height (+4.28) + forward clearance so looking down shows your full torso & legs cleanly
	local flatLook = CFrame.Angles(0, yaw, 0).LookVector
	local forwardClearance = if fp then flatLook * 0.58 else Vector3.zero
	local eyePos = chassis.Position + Vector3.new(0, 4.28 + slideDipOffset + slamDipOffset, 0) + forwardClearance
	local thirdPersonFocus = chassis.Position + Vector3.new(0, 6.8 + slideDipOffset * 0.85, 0)

	local effectiveDist = if thirdPersonDebug then distance else 0
	local rawT = math.clamp(effectiveDist / 8, 0, 1)
	local blendT = rawT * rawT * (3 - 2 * rawT)
	local focusPos = eyePos:Lerp(thirdPersonFocus, blendT)

	local rotCF = CFrame.fromEulerAnglesYXZ(pitch, yaw, rollAngle)
	local desiredOffset = rotCF:VectorToWorldSpace(Vector3.new(0, 0.8 * blendT, effectiveDist))
	local desiredPos = focusPos + desiredOffset

	local camParams = RaycastParams.new()
	camParams.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = { tankModel, cam }
	if localPlayer.Character then
		table.insert(ignoreList, localPlayer.Character)
	end
	local projectiles = workspace:FindFirstChild("TankyProjectiles")
	if projectiles then
		table.insert(ignoreList, projectiles)
	end
	camParams.FilterDescendantsInstances = ignoreList

	local finalPos = desiredPos
	if effectiveDist > 0.5 then
		local clipVec = desiredPos - eyePos
		if clipVec.Magnitude > 0.05 then
			local clipHit = workspace:Raycast(eyePos, clipVec, camParams)
			if clipHit then
				finalPos = clipHit.Position - clipVec.Unit * 0.85
			end
		end
	end

	if shakeMag > 0.005 then
		local sx = (math.random() - 0.5) * shakeMag
		local sy = (math.random() - 0.5) * shakeMag
		finalPos += Vector3.new(sx, sy, 0)
		shakeMag *= math.max(0, 1 - safeDt * 14)
	else
		shakeMag = 0
	end

	cam.CFrame = CFrame.new(finalPos) * rotCF

	-- Exact crosshair aim ray (supports Center, Right-Offset, Sweep, and Focus!)
	local aimOrigin: Vector3
	local aimDir: Vector3
	if math.abs(crosshairNormX - 0.5) < 0.002 and math.abs(crosshairNormY - 0.5) < 0.002 then
		aimOrigin = cam.CFrame.Position
		aimDir = cam.CFrame.LookVector
	else
		local vp = cam.ViewportSize
		local ray = cam:ViewportPointToRay(vp.X * crosshairNormX, vp.Y * crosshairNormY)
		aimOrigin = ray.Origin
		aimDir = ray.Direction.Unit
	end

	lastAimOrigin = aimOrigin
	lastAimDir = aimDir

	local aimHit = workspace:Raycast(aimOrigin, aimDir * 540, camParams)
	local worldDist = if aimHit and aimHit.Distance >= 1.5 then aimHit.Distance else 480

	-- Generous enemy hit spherecast so crosshair aims reliably onto enemies instead of the ground behind them
	local enemyAimPos: Vector3? = nil
	local tanksFolder = workspace:FindFirstChild("TankyTanks")
	if tanksFolder then
		local myTeam = tankModel:GetAttribute("Team")
		local enemyModels: { Instance } = {}
		for _, m in ipairs(tanksFolder:GetChildren()) do
			if m:IsA("Model") and m ~= tankModel and m:GetAttribute("Team") ~= myTeam then
				table.insert(enemyModels, m)
				local ownerUid = m:GetAttribute("OwnerUserId")
				if typeof(ownerUid) == "number" then
					local otherPlr = Players:GetPlayerByUserId(ownerUid)
					if otherPlr and otherPlr.Character then
						table.insert(enemyModels, otherPlr.Character)
					end
				end
			end
		end
		if #enemyModels > 0 then
			local tankParams = RaycastParams.new()
			tankParams.FilterType = Enum.RaycastFilterType.Include
			tankParams.FilterDescendantsInstances = enemyModels
			local tankHit = workspace:Spherecast(aimOrigin, 0.9, aimDir * worldDist, tankParams)
			if tankHit and tankHit.Distance >= 1.5 and tankHit.Distance <= worldDist + 1.5 then
				enemyAimPos = tankHit.Position
			end
		end
	end

	if enemyAimPos then
		lastAimPos = enemyAimPos
	elseif aimHit and aimHit.Distance >= 1.5 then
		lastAimPos = aimHit.Position
	else
		lastAimPos = aimOrigin + aimDir * 480
	end
end

return TankCamera
