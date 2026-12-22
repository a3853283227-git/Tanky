--!strict
-- TankCamera.luau: 3D third-person camera above/behind the tank with FPS mouse aim and elevated crosshair.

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

local BASE_SENSITIVITY = 0.0075
local MIN_PITCH = math.rad(-58)
local MAX_PITCH = math.rad(35)
local MIN_DIST = 11
local MAX_DIST = 28

local function getEffectiveSensitivity(): number
	local ok, mult = pcall(function()
		return UserSettings():GetService("UserGameSettings").MouseSensitivity
	end)
	local scale = if ok and typeof(mult) == "number" then math.clamp(mult, 0.1, 5) else 1
	return BASE_SENSITIVITY * scale
end

function TankCamera.Init()
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement and mouseLocked then
			local sens = getEffectiveSensitivity()
			yaw -= input.Delta.X * sens
			pitch = math.clamp(pitch - input.Delta.Y * sens, MIN_PITCH, MAX_PITCH)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			distance = math.clamp(distance - input.Position.Z * 1.8, MIN_DIST, MAX_DIST)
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
		return
	end

	cam.CameraType = Enum.CameraType.Scriptable

	if mouseLocked and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end

	local chassis = tankModel.PrimaryPart
	-- Elevated pivot keeps the tank/avatar in the lower viewport with crosshair clearly above your character
	local focusPos = chassis.Position + Vector3.new(0, 7.2, 0)
	local clipOrigin = chassis.Position + Vector3.new(0, 4.2, 0)

	local rotCF = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	local desiredOffset = rotCF:VectorToWorldSpace(Vector3.new(0, 0.8, distance))
	local desiredPos = focusPos + desiredOffset

	-- Prevent camera clipping into walls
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

	local clipHit = workspace:Raycast(clipOrigin, desiredPos - clipOrigin, camParams)
	local finalPos = if clipHit then clipHit.Position - (desiredPos - clipOrigin).Unit * 0.9 else desiredPos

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
