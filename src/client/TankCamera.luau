--!strict
-- TankCamera.luau: Third-person & first-person camera with native Roblox sensitivity, ADS FOV zoom, exact crosshair aim ray, and 3P MouseLock toggle.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local TankCamera = {}

local localPlayer = Players.LocalPlayer

local yaw = 0
local pitch = -0.18
local distance = 18
local overlayOpen = false
local thirdPersonMouseLock = true
local rmbHeld = false
local shakeMag = 0
local lastAimPos = Vector3.new(0, 4, -50)
local lastAimOrigin = Vector3.new(0, 4, 0)
local lastAimDir = Vector3.new(0, 0, -1)
local lastFadeAlpha = -1
local lastFadedTank: Model? = nil
local frameDeltaX = 0
local frameDeltaY = 0
local targetFov = 70
local slideDipOffset = 0
local targetSlideDip = 0

-- Matches Roblox's native CameraInput mouse scale (input.Delta is already scaled by UserGameSettings.MouseSensitivity)
local YAW_SENSITIVITY = math.rad(0.5)
local PITCH_SENSITIVITY = math.rad(0.5) * 0.77
local MIN_PITCH = math.rad(-60)
local MAX_PITCH = math.rad(55)
local MIN_DIST = 0
local MAX_DIST = 28
local FIRST_PERSON_DIST = 1.6

local function isFirstPerson(): boolean
	return distance <= FIRST_PERSON_DIST
end

local function shouldLockCenter(): boolean
	if overlayOpen then
		return false
	end
	if isFirstPerson() then
		return true
	end
	return thirdPersonMouseLock
end

local function applyMouseBehavior()
	if overlayOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	elseif shouldLockCenter() then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	elseif rmbHeld then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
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

local function setOwnVisibility(tankModel: Model?, alpha: number)
	if lastFadedTank and lastFadedTank ~= tankModel then
		applyPartsTransparency(lastFadedTank, 0)
		lastFadedTank = nil
		lastFadeAlpha = -1
	end
	if math.abs(alpha - lastFadeAlpha) < 0.01 and lastFadedTank == tankModel then
		return
	end
	lastFadeAlpha = alpha
	lastFadedTank = tankModel
	applyPartsTransparency(localPlayer.Character, alpha)
	applyPartsTransparency(tankModel, alpha)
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
			if shouldLockCenter() or (not overlayOpen and rmbHeld) then
				local adsSlow = if isFirstPerson() and rmbHeld then 0.65 else 1.0
				yaw -= input.Delta.X * YAW_SENSITIVITY * adsSlow
				pitch = math.clamp(pitch - input.Delta.Y * PITCH_SENSITIVITY * adsSlow, MIN_PITCH, MAX_PITCH)
				frameDeltaX += input.Delta.X
				frameDeltaY += input.Delta.Y
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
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

function TankCamera.SetThirdPersonMouseLock(enabled: boolean)
	thirdPersonMouseLock = enabled
	applyMouseBehavior()
end

function TankCamera.GetThirdPersonMouseLock(): boolean
	return thirdPersonMouseLock
end

function TankCamera.SetMouseLocked(locked: boolean)
	overlayOpen = not locked
	applyMouseBehavior()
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
	targetSlideDip = if sliding then -1.9 else 0
end

function TankCamera.ConsumeMouseDelta(): (number, number)
	local dx, dy = frameDeltaX, frameDeltaY
	frameDeltaX = 0
	frameDeltaY = 0
	return dx, dy
end

function TankCamera.AddShake(amount: number)
	shakeMag = math.min(1.6, shakeMag + amount)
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

	-- Smooth FOV zoom for first-person ADS + camera crouch dip when sliding
	cam.FieldOfView += (targetFov - cam.FieldOfView) * math.clamp(dt * 14, 0, 1)
	slideDipOffset += (targetSlideDip - slideDipOffset) * math.clamp(dt * 14, 0, 1)

	if not tankModel or not tankModel.PrimaryPart then
		setOwnVisibility(nil, 0)
		return
	end

	cam.CameraType = Enum.CameraType.Scriptable
	applyMouseBehavior()

	local chassis = tankModel.PrimaryPart

	-- Anchor eyePos strictly to Chassis (NEVER the animated bobbing Head bone!) for silky-smooth jitter-free first-person
	local isChar = tankModel:GetAttribute("EntityMode") == "Character"
	local eyeHeight = if isChar then 3.85 else 4.6
	local eyePos = chassis.Position + Vector3.new(0, eyeHeight + slideDipOffset, 0)
	local thirdPersonFocus = chassis.Position + Vector3.new(0, 7.2 + slideDipOffset * 0.85, 0)

	local rawT = math.clamp(distance / 8, 0, 1)
	local blendT = rawT * rawT * (3 - 2 * rawT)
	local focusPos = eyePos:Lerp(thirdPersonFocus, blendT)

	local fadeAlpha = if distance <= FIRST_PERSON_DIST
		then 1
		elseif distance < 2.8 then 1 - ((distance - FIRST_PERSON_DIST) / 1.2)
		else 0
	setOwnVisibility(tankModel, fadeAlpha)

	local rotCF = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	local desiredOffset = rotCF:VectorToWorldSpace(Vector3.new(0, 0.8 * blendT, distance))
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
	if distance > 0.5 then
		local clipOrigin = eyePos
		local clipVec = desiredPos - clipOrigin
		if clipVec.Magnitude > 0.05 then
			local clipHit = workspace:Raycast(clipOrigin, clipVec, camParams)
			if clipHit then
				finalPos = clipHit.Position - clipVec.Unit * 0.85
			end
		end
	end

	if shakeMag > 0.005 then
		local sx = (math.random() - 0.5) * shakeMag
		local sy = (math.random() - 0.5) * shakeMag
		finalPos += Vector3.new(sx, sy, 0)
		shakeMag *= math.max(0, 1 - dt * 14)
	else
		shakeMag = 0
	end

	local lookTarget = focusPos + rotCF.LookVector * 120
	cam.CFrame = CFrame.lookAt(finalPos, lookTarget)

	-- Exact crosshair aim ray
	local aimOrigin: Vector3
	local aimDir: Vector3
	if shouldLockCenter() then
		aimOrigin = cam.CFrame.Position
		aimDir = cam.CFrame.LookVector
	else
		local mouseLoc = UserInputService:GetMouseLocation()
		local ray = cam:ViewportPointToRay(mouseLoc.X, mouseLoc.Y)
		aimOrigin = ray.Origin
		aimDir = ray.Direction
	end

	lastAimOrigin = aimOrigin
	lastAimDir = aimDir

	local aimHit = workspace:Raycast(aimOrigin, aimDir * 540, camParams)
	local worldDist = if aimHit and aimHit.Distance >= 2.0 then aimHit.Distance else 480

	-- Check enemy characters & tanks with a generous spherecast before falling back to ground behind them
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
			if tankHit and tankHit.Distance >= 2.0 and tankHit.Distance <= worldDist + 1.5 then
				enemyAimPos = tankHit.Position
			end
		end
	end

	if enemyAimPos then
		lastAimPos = enemyAimPos
	elseif aimHit and aimHit.Distance >= 2.0 then
		lastAimPos = aimHit.Position
	else
		lastAimPos = aimOrigin + aimDir * 480
	end
end

return TankCamera
