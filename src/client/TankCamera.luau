--!strict
-- TankCamera.luau: 3D third-person camera with smooth zoom all the way into commander first-person view.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local TankCamera = {}

local localPlayer = Players.LocalPlayer

local yaw = 0
local pitch = -0.18
local distance = 18
local mouseLocked = true
local shakeMag = 0
local lastAimPos = Vector3.new(0, 4, -50)
local lastCharAlpha = -1

-- Matches Roblox's native CameraInput mouse scale (input.Delta is already scaled by UserGameSettings.MouseSensitivity)
local YAW_SENSITIVITY = math.rad(0.5)
local PITCH_SENSITIVITY = math.rad(0.5) * 0.77
local MIN_PITCH = math.rad(-60)
local MAX_PITCH = math.rad(55)
local MIN_DIST = 0
local MAX_DIST = 28

local function setCharacterLocalTransparency(alpha: number)
	if math.abs(alpha - lastCharAlpha) < 0.01 then
		return
	end
	lastCharAlpha = alpha
	local char = localPlayer.Character
	if not char then
		return
	end
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = alpha
		end
	end
end

function TankCamera.Init()
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement and mouseLocked then
			yaw -= input.Delta.X * YAW_SENSITIVITY
			pitch = math.clamp(pitch - input.Delta.Y * PITCH_SENSITIVITY, MIN_PITCH, MAX_PITCH)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			local step = if distance < 6 then 1.2 else 2.2
			distance = math.clamp(distance - input.Position.Z * step, MIN_DIST, MAX_DIST)
		end
	end)
end

function TankCamera.SetMouseLocked(locked: boolean)
	mouseLocked = locked
	if locked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function TankCamera.IsMouseLocked(): boolean
	return mouseLocked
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

function TankCamera.Update(dt: number, tankModel: Model?)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	if not tankModel or not tankModel.PrimaryPart then
		setCharacterLocalTransparency(0)
		return
	end

	cam.CameraType = Enum.CameraType.Scriptable

	if mouseLocked and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end

	local chassis = tankModel.PrimaryPart

	-- Commander eye position (first-person anchor) vs elevated third-person pivot
	local head = localPlayer.Character and localPlayer.Character:FindFirstChild("Head")
	local eyePos = if head and head:IsA("BasePart")
		then head.Position + Vector3.new(0, 0.35, 0)
		else chassis.Position + Vector3.new(0, 4.6, 0)
	local thirdPersonFocus = chassis.Position + Vector3.new(0, 7.2, 0)

	-- Smoothly blend focus from eye level (distance = 0) up to elevated third-person (distance >= 8)
	local rawT = math.clamp(distance / 8, 0, 1)
	local blendT = rawT * rawT * (3 - 2 * rawT)
	local focusPos = eyePos:Lerp(thirdPersonFocus, blendT)

	-- Hide own avatar smoothly when zoomed into commander first-person so head/hair never blocks view
	local charAlpha = if distance <= 1.6
		then 1
		elseif distance < 2.8 then 1 - ((distance - 1.6) / 1.2)
		else 0
	setCharacterLocalTransparency(charAlpha)

	local rotCF = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	local desiredOffset = rotCF:VectorToWorldSpace(Vector3.new(0, 0.8 * blendT, distance))
	local desiredPos = focusPos + desiredOffset

	-- Raycast params (ignore own tank, character, and projectiles)
	local camParams = RaycastParams.new()
	camParams.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = { tankModel }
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

	-- Compute exact 3D crosshair aim point
	local aimHit = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 360, camParams)
	if aimHit then
		lastAimPos = aimHit.Position
	else
		lastAimPos = cam.CFrame.Position + cam.CFrame.LookVector * 300
	end
end

return TankCamera
