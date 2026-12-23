--!strict
-- ViewmodelController.luau: Modular first-person viewmodel with real Roblox R6 arms, live FireMode + Barrel assembly, 2D Aim Style angling (Right-Offset / Sweep / Blink), ADS, and Melee/Air-Slam animations.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)

local ViewmodelController = {}

local localPlayer = Players.LocalPlayer

local GUNMETAL = Color3.fromRGB(44, 48, 54)
local DARK_STEEL = Color3.fromRGB(30, 33, 38)
local POLYMER = Color3.fromRGB(58, 60, 64)
local BARREL_STEEL = Color3.fromRGB(78, 84, 92)
local WOOD_GRIP = Color3.fromRGB(108, 76, 54)
local BRASS = Color3.fromRGB(196, 162, 86)
local OPTIC_LENS = Color3.fromRGB(115, 155, 185)
local RED_DOT = Color3.fromRGB(235, 76, 68)

local vmModel: Model? = nil
local vmRoot: Part? = nil
local vmMuzzleOffset: CFrame = CFrame.new(0, 0.06, -2.7)
local pumpPart: Part? = nil
local pumpBaseOffset: CFrame? = nil
local leftArmPart: Part? = nil
local leftArmBaseOffset: CFrame? = nil
local boltPart: Part? = nil
local boltBaseOffset: CFrame? = nil
local currentGunKey = ""
local currentTeam = "Blue"

-- Spring states
local recoilZ = 0
local recoilZVel = 0
local recoilPitch = 0
local recoilPitchVel = 0
local recoilRoll = 0
local recoilRollVel = 0

local swayX = 0
local swayY = 0
local bobPhase = 0
local bobAmount = 0
local landDip = 0
local landDipVel = 0
local equipProgress = 1
local adsAlpha = 0
local slideAlpha = 0
local pumpPhase = 0
local boltKick = 0
local reloadTilt = 0
local meleePhase = 0
local meleeIsSlam = false
local smoothAimOffX = 0
local smoothAimOffY = 0

local wasGrounded = true

local function makeVMPart(name: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?, parent: Instance, root: Part): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = root.CFrame * offset
	p.Color = color
	p.Material = mat or Enum.Material.Metal
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CollisionGroup = "AvatarNoCollide"
	p.Parent = parent
	p:SetAttribute("RelCF", offset)
	return p
end

local function destroyViewmodel()
	if vmModel then
		vmModel:Destroy()
		vmModel = nil
		vmRoot = nil
		pumpPart = nil
		pumpBaseOffset = nil
		leftArmPart = nil
		leftArmBaseOffset = nil
		boltPart = nil
		boltBaseOffset = nil
	end
end

local function computeR6ArmTransform(shoulderPos: Vector3, handPos: Vector3): (CFrame, number)
	local diff = handPos - shoulderPos
	local len = math.max(0.4, diff.Magnitude)
	local dir = diff.Unit
	local upAxis = -dir
	local ref = Vector3.new(0, 1, 0)
	if math.abs(upAxis:Dot(ref)) > 0.95 then
		ref = Vector3.new(0, 0, 1)
	end
	local rightAxis = ref:Cross(upAxis).Unit
	local backAxis = rightAxis:Cross(upAxis).Unit
	local mid = (shoulderPos + handPos) * 0.5
	return CFrame.fromMatrix(mid, rightAxis, upAxis, backAxis), len
end

local function buildRealPlayerR6Arms(m: Model, root: Part, fireMode: string, barrelId: string)
	local char = localPlayer.Character

	local hum = Instance.new("Humanoid")
	hum.Name = "VMHumanoid"
	hum.RigType = Enum.HumanoidRigType.R6
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.EvaluateStateMachine = false
	hum.Parent = m

	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.Transparency = 1
	torso.Anchored = true
	torso.CanCollide = false
	torso.CanQuery = false
	torso.CanTouch = false
	torso.CastShadow = false
	torso.CollisionGroup = "AvatarNoCollide"
	torso.CFrame = root.CFrame * CFrame.new(0, -1.8, 1.8)
	torso.Parent = m
	torso:SetAttribute("RelCF", CFrame.new(0, -1.8, 1.8))

	local leftColor = Color3.fromRGB(224, 192, 162)
	local rightColor = Color3.fromRGB(224, 192, 162)

	if char then
		local bc = char:FindFirstChildOfClass("BodyColors")
		if bc then
			leftColor = bc.LeftArmColor3
			rightColor = bc.RightArmColor3
			local bcClone = bc:Clone()
			bcClone.Parent = m
		else
			local la = char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("Left Arm")
			local ra = char:FindFirstChild("RightUpperArm") or char:FindFirstChild("Right Arm")
			if la and la:IsA("BasePart") then
				leftColor = la.Color
			end
			if ra and ra:IsA("BasePart") then
				rightColor = ra.Color
			end
		end

		local shirt = char:FindFirstChildOfClass("Shirt")
		if shirt then
			local shirtClone = shirt:Clone()
			shirtClone.Parent = m
		end
	end

	local rightHandPos = Vector3.new(0.14, -0.28, 0.12)
	local rightShoulderPos = Vector3.new(0.76, -0.78, 1.38)
	local rightCF, rightLen = computeR6ArmTransform(rightShoulderPos, rightHandPos)
	makeVMPart("Right Arm", Vector3.new(0.38, rightLen, 0.38), rightCF, rightColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, m, root)

	local leftHandZ = if barrelId == "SawedOff"
		then -0.68
		elseif fireMode == "Rapid" then -0.72
		elseif fireMode == "Scatter" then -1.22
		elseif barrelId == "Giga" then -1.36
		else -1.12
	local leftHandPos = Vector3.new(-0.06, -0.28, leftHandZ)
	local leftShoulderPos = Vector3.new(-1.32, -0.94, 0.72)
	local leftCF, leftLen = computeR6ArmTransform(leftShoulderPos, leftHandPos)
	leftArmBaseOffset = leftCF
	leftArmPart = makeVMPart("Left Arm", Vector3.new(0.38, leftLen, 0.38), leftCF, leftColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, m, root)
end

local function buildViewmodel(fireMode: string, barrelId: string, teamName: string)
	destroyViewmodel()

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	local palette = TankConfig.TEAM_COLORS[teamName] or TankConfig.TEAM_COLORS.Blue

	local m = Instance.new("Model")
	m.Name = "FPSViewmodel"

	local root = Instance.new("Part")
	root.Name = "VMRoot"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.CollisionGroup = "AvatarNoCollide"
	root.CFrame = CFrame.new(0, -100, 0)
	root.Parent = m
	m.PrimaryPart = root

	local function add(name: string, size: Vector3, off: CFrame, col: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
		return makeVMPart(name, size, off, col, mat, shape, m, root)
	end

	buildRealPlayerR6Arms(m, root, fireMode, barrelId)

	-- 1. FIRE MODE BODY (Receiver, Bolt/Pump, Magazine, Optic)
	if fireMode == "Rapid" then
		add("Receiver", Vector3.new(0.26, 0.34, 1.3), CFrame.new(0, 0, -0.15), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.14, 0.06, -0.1)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.32), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("Grip", Vector3.new(0.22, 0.44, 0.24), CFrame.new(0, -0.32, 0.22) * CFrame.Angles(math.rad(15), 0, 0), POLYMER, Enum.Material.SmoothPlastic)
		add("StickMag", Vector3.new(0.18, 0.76, 0.22), CFrame.new(0, -0.45, -0.42) * CFrame.Angles(math.rad(-10), 0, 0), DARK_STEEL, Enum.Material.Metal)
		add("SightBase", Vector3.new(0.22, 0.06, 0.34), CFrame.new(0, 0.20, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightFrameL", Vector3.new(0.03, 0.2, 0.06), CFrame.new(-0.1, 0.31, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightFrameR", Vector3.new(0.03, 0.2, 0.06), CFrame.new(0.1, 0.31, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightTop", Vector3.new(0.23, 0.03, 0.06), CFrame.new(0, 0.41, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("RedDot", Vector3.new(0.025, 0.025, 0.025), CFrame.new(0, 0.32, -0.1), RED_DOT, Enum.Material.Neon)
	elseif fireMode == "Heavy" then
		add("Receiver", Vector3.new(0.3, 0.4, 1.55), CFrame.new(0, 0, -0.12), DARK_STEEL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.18, 0.08, 0.02)
		boltPart = add("HeavyBolt", Vector3.new(0.14, 0.1, 0.38), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("BoxMag", Vector3.new(0.22, 0.54, 0.4), CFrame.new(0, -0.42, -0.4), GUNMETAL, Enum.Material.Metal)
		add("ScopeMount", Vector3.new(0.16, 0.12, 0.72), CFrame.new(0, 0.24, -0.15), DARK_STEEL, Enum.Material.Metal)
		add("ScopeTube", Vector3.new(1.15, 0.28, 0.28), CFrame.new(0, 0.42, -0.22) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("ScopeLens", Vector3.new(0.05, 0.23, 0.23), CFrame.new(0, 0.42, -0.8) * CFrame.Angles(0, math.rad(90), 0), OPTIC_LENS, Enum.Material.Glass, Enum.PartType.Cylinder)
	elseif fireMode == "Scatter" then
		add("Receiver", Vector3.new(0.32, 0.38, 1.25), CFrame.new(0, 0, -0.05), GUNMETAL, Enum.Material.Metal)
		add("Stock", Vector3.new(0.26, 0.38, 0.9), CFrame.new(0, -0.08, 0.9) * CFrame.Angles(math.rad(-8), 0, 0), WOOD_GRIP, Enum.Material.Wood)
		pumpBaseOffset = CFrame.new(0, -0.1, -1.2)
		pumpPart = add("PumpForend", Vector3.new(0.34, 0.26, 0.8), pumpBaseOffset :: CFrame, WOOD_GRIP, Enum.Material.Wood)
		add("RearSightL", Vector3.new(0.05, 0.08, 0.1), CFrame.new(-0.08, 0.23, 0.2), DARK_STEEL, Enum.Material.Metal)
		add("RearSightR", Vector3.new(0.05, 0.08, 0.1), CFrame.new(0.08, 0.23, 0.2), DARK_STEEL, Enum.Material.Metal)
	elseif fireMode == "SingleShot" then
		add("Receiver", Vector3.new(0.26, 0.34, 1.38), CFrame.new(0, 0, -0.08), BARREL_STEEL, Enum.Material.Metal)
		add("WoodStock", Vector3.new(0.26, 0.4, 1.15), CFrame.new(0, -0.12, 1.0) * CFrame.Angles(math.rad(-10), 0, 0), WOOD_GRIP, Enum.Material.Wood)
		boltBaseOffset = CFrame.new(0.14, 0.22, 0.24)
		boltPart = add("BrassHammer", Vector3.new(0.12, 0.24, 0.18), boltBaseOffset :: CFrame, BRASS, Enum.Material.Metal)
		add("IronL", Vector3.new(0.04, 0.12, 0.08), CFrame.new(-0.07, 0.22, 0.1), DARK_STEEL, Enum.Material.Metal)
		add("IronR", Vector3.new(0.04, 0.12, 0.08), CFrame.new(0.07, 0.22, 0.1), DARK_STEEL, Enum.Material.Metal)
	else -- Auto
		add("Receiver", Vector3.new(0.28, 0.38, 1.4), CFrame.new(0, 0, -0.1), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.15, 0.06, -0.1)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.34), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("CurvedMag", Vector3.new(0.2, 0.65, 0.3), CFrame.new(0, -0.44, -0.42) * CFrame.Angles(math.rad(-14), 0, 0), DARK_STEEL, Enum.Material.Metal)
		add("OpticBase", Vector3.new(0.22, 0.06, 0.42), CFrame.new(0, 0.22, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticL", Vector3.new(0.03, 0.2, 0.08), CFrame.new(-0.1, 0.33, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticR", Vector3.new(0.03, 0.2, 0.08), CFrame.new(0.1, 0.33, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticTop", Vector3.new(0.23, 0.03, 0.08), CFrame.new(0, 0.43, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("RedDot", Vector3.new(0.024, 0.024, 0.024), CFrame.new(0, 0.34, -0.12), RED_DOT, Enum.Material.Neon)
	end

	-- 2. BARREL MODULE (Front Assembly + Muzzle Tip)
	if barrelId == "Piercer" then
		add("PiercerHandguard", Vector3.new(0.28, 0.28, 1.35), CFrame.new(0, 0.03, -1.45), DARK_STEEL, Enum.Material.Metal)
		add("PiercerBarrel", Vector3.new(1.5, 0.14, 0.14), CFrame.new(0, 0.06, -2.8) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("PiercerCollar", Vector3.new(0.22, 0.24, 0.24), CFrame.new(0, 0.06, -3.4) * CFrame.Angles(0, math.rad(90), 0), palette.accent, Enum.Material.Metal, Enum.PartType.Cylinder)
		vmMuzzleOffset = CFrame.new(0, 0.06, -3.65)
	elseif barrelId == "Explosive" then
		add("Drum", Vector3.new(0.64, 0.78, 0.78), CFrame.new(0, -0.08, -0.82) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("LauncherBarrel", Vector3.new(1.25, 0.4, 0.4), CFrame.new(0, 0.09, -1.72) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("MuzzleCollar", Vector3.new(0.18, 0.46, 0.46), CFrame.new(0, 0.09, -2.32) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(196, 118, 42), Enum.Material.Metal, Enum.PartType.Cylinder)
		vmMuzzleOffset = CFrame.new(0, 0.09, -2.5)
	elseif barrelId == "SawedOff" then
		add("StubbyL", Vector3.new(0.75, 0.15, 0.15), CFrame.new(-0.08, 0.06, -1.12) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("StubbyR", Vector3.new(0.75, 0.15, 0.15), CFrame.new(0.08, 0.06, -1.12) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		vmMuzzleOffset = CFrame.new(0, 0.06, -1.55)
	elseif barrelId == "Giga" then
		add("FlutedBarrel", Vector3.new(3.7, 0.24, 0.24), CFrame.new(0, 0.1, -2.9) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("MuzzleBrake", Vector3.new(0.6, 0.4, 0.84), CFrame.new(0, 0.1, -5.05), DARK_STEEL, Enum.Material.Metal)
		add("HazardBand", Vector3.new(0.62, 0.12, 0.2), CFrame.new(0, 0.1, -4.85), Color3.fromRGB(196, 118, 42), Enum.Material.Metal)
		vmMuzzleOffset = CFrame.new(0, 0.1, -5.55)
	else -- Standard
		add("Handguard", Vector3.new(0.26, 0.28, 1.05), CFrame.new(0, 0.02, -1.28), POLYMER, Enum.Material.SmoothPlastic)
		add("Barrel", Vector3.new(0.95, 0.14, 0.14), CFrame.new(0, 0.05, -2.2) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		vmMuzzleOffset = CFrame.new(0, 0.05, -2.75)
	end

	m.Parent = cam
	vmModel = m
	vmRoot = root
	currentGunKey = fireMode .. "|" .. barrelId
	currentTeam = teamName
	equipProgress = 0
end

function ViewmodelController.GetMuzzleWorldPosition(): Vector3?
	if vmRoot and vmModel and vmModel.Parent then
		return (vmRoot.CFrame * vmMuzzleOffset).Position
	end
	return nil
end

function ViewmodelController.NotifyFire(fireMode: string, barrelId: string)
	local fm = TankConfig.FIRE_MODES[fireMode] or TankConfig.FIRE_MODES.Auto
	local adsScale = if adsAlpha > 0.5 then 0.65 else 1.0
	local gigaBoost = if barrelId == "Giga" then 2.6 else 1.0
	recoilZVel += fm.recoilZ * 26 * adsScale * gigaBoost
	recoilPitchVel += fm.recoilPitch * 22 * adsScale * gigaBoost
	recoilRollVel += ((math.random() - 0.5) * 2) * 1.4 * adsScale
	boltKick = 1.0

	if fireMode == "Scatter" then
		pumpPhase = 1.0
	end
	if fireMode == "Heavy" or fireMode == "SingleShot" or barrelId == "Explosive" then
		reloadTilt = 1.0
	end
end

function ViewmodelController.NotifyMelee(isAirSlam: boolean)
	meleePhase = 1.0
	meleeIsSlam = isAirSlam
	if isAirSlam then
		landDipVel -= 7.0
	end
end

function ViewmodelController.GetTargetFOV(fireMode: string, barrelId: string, isAiming: boolean, isSliding: boolean, isWallrunning: boolean): number
	if isAiming then
		if barrelId == "Giga" then
			return 38
		end
		local fm = TankConfig.FIRE_MODES[fireMode] or TankConfig.FIRE_MODES.Auto
		return fm.adsFov
	end
	if isSliding then
		return 78
	end
	if isWallrunning then
		return 75
	end
	return 70
end

function ViewmodelController.Update(
	dt: number,
	visible: boolean,
	fireMode: string,
	barrelId: string,
	teamName: string,
	mouseDeltaX: number,
	mouseDeltaY: number,
	horizSpeed: number,
	isGrounded: boolean,
	vertVel: number,
	isAimingDownSights: boolean,
	isSliding: boolean,
	aimOffsetX: number,
	aimOffsetY: number
)
	if not visible then
		if vmModel then
			destroyViewmodel()
		end
		wasGrounded = isGrounded
		return
	end

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	local gunKey = fireMode .. "|" .. barrelId
	if not vmModel or currentGunKey ~= gunKey or currentTeam ~= teamName then
		buildViewmodel(fireMode, barrelId, teamName)
	end
	if not vmModel or not vmRoot then
		return
	end

	local safeDt = math.min(dt, 0.05)

	if isGrounded and not wasGrounded then
		landDipVel -= math.clamp(math.abs(vertVel) * 0.08, 1.5, 5.5)
	end
	wasGrounded = isGrounded

	local stiff = 165
	local damp = 18

	local az = -stiff * recoilZ - damp * recoilZVel
	recoilZVel += az * safeDt
	recoilZ = math.clamp(recoilZ + recoilZVel * safeDt, -0.1, 1.6)

	local ap = -stiff * recoilPitch - damp * recoilPitchVel
	recoilPitchVel += ap * safeDt
	recoilPitch = math.clamp(recoilPitch + recoilPitchVel * safeDt, -0.1, 0.8)

	local ar = -130 * recoilRoll - 16 * recoilRollVel
	recoilRollVel += ar * safeDt
	recoilRoll = math.clamp(recoilRoll + recoilRollVel * safeDt, -0.25, 0.25)

	local al = -140 * landDip - 15 * landDipVel
	landDipVel += al * safeDt
	landDip = math.clamp(landDip + landDipVel * safeDt, -0.45, 0.2)

	local targetADS = if isAimingDownSights then 1 else 0
	adsAlpha += (targetADS - adsAlpha) * math.clamp(safeDt * 14, 0, 1)

	local targetSlide = if isSliding then 1 else 0
	slideAlpha += (targetSlide - slideAlpha) * math.clamp(safeDt * 12, 0, 1)

	smoothAimOffX += (aimOffsetX - smoothAimOffX) * math.clamp(safeDt * 18, 0, 1)
	smoothAimOffY += (aimOffsetY - smoothAimOffY) * math.clamp(safeDt * 18, 0, 1)

	equipProgress = math.min(1, equipProgress + safeDt * 4.5)
	local equipEase = 1 - (1 - equipProgress) ^ 3

	local swayMult = 1 - adsAlpha * 0.72
	local targetSwayX = math.clamp(-mouseDeltaX * 0.0028, -0.12, 0.12) * swayMult
	local targetSwayY = math.clamp(mouseDeltaY * 0.0028, -0.1, 0.1) * swayMult
	swayX += (targetSwayX - swayX) * math.clamp(safeDt * 12, 0, 1)
	swayY += (targetSwayY - swayY) * math.clamp(safeDt * 12, 0, 1)

	local targetBob = if isGrounded and not isSliding and horizSpeed > 1.2 then math.clamp(horizSpeed / 22, 0, 1.2) * (1 - adsAlpha * 0.75) else 0
	bobAmount += (targetBob - bobAmount) * math.clamp(safeDt * 10, 0, 1)
	if bobAmount > 0.01 then
		bobPhase += safeDt * math.clamp(horizSpeed * 0.45, 7, 15)
	end
	local bobX = math.cos(bobPhase) * 0.045 * bobAmount
	local bobY = math.abs(math.sin(bobPhase)) * 0.048 * bobAmount

	reloadTilt = math.max(0, reloadTilt - safeDt * 2.4)
	boltKick = math.max(0, boltKick - safeDt * 11)
	if pumpPhase > 0 then
		pumpPhase = math.max(0, pumpPhase - safeDt * 2.1)
	end
	if meleePhase > 0 then
		meleePhase = math.max(0, meleePhase - safeDt * (if meleeIsSlam then 2.6 else 3.8))
	end

	local hipBase = CFrame.new(0.76, -0.73, if barrelId == "Giga" then -2.1 else -1.94)
	local adsBase = CFrame.new(0.0, if fireMode == "Heavy" then -0.50 else -0.44, -1.34)

	local adsOffCF = adsBase * CFrame.new(smoothAimOffX * 1.45, -smoothAimOffY * 0.75, 0)
	local hipOffCF = hipBase * CFrame.new(smoothAimOffX * 0.75, -smoothAimOffY * 0.45, 0)
	local baseOffset = hipOffCF:Lerp(adsOffCF, adsAlpha)

	local aimYawRad = -smoothAimOffX * 1.15
	local aimPitchRad = -smoothAimOffY * 0.85
	local aimCantRoll = -smoothAimOffX * 0.35

	local meleeWave = math.sin(meleePhase * math.pi)
	local meleeZ = if meleeIsSlam then -0.55 * meleeWave else -0.75 * meleeWave
	local meleeY = if meleeIsSlam then -0.42 * meleeWave else 0.06 * meleeWave
	local meleePitch = if meleeIsSlam then -0.65 * meleeWave else -0.22 * meleeWave
	local meleeYaw = if meleeIsSlam then 0 else 0.52 * meleeWave
	local meleeRoll = if meleeIsSlam then 0.25 * meleeWave else -0.45 * meleeWave

	local equipDrop = (1 - equipEase) * -0.55
	local equipPitch = (1 - equipEase) * -0.45
	local tiltRoll = math.sin(reloadTilt * math.pi) * 0.24 - slideAlpha * math.rad(18) * (1 - adsAlpha * 0.65)
	local slideDrop = -0.12 * slideAlpha * (1 - adsAlpha * 0.7)

	local animCF = CFrame.new(
		swayX + bobX,
		swayY - bobY + landDip + equipDrop + slideDrop + meleeY,
		recoilZ + meleeZ
	) * CFrame.Angles(
		recoilPitch + equipPitch + swayY * 0.9 + aimPitchRad + meleePitch,
		swayX * 1.4 + aimYawRad + meleeYaw,
		recoilRoll + tiltRoll + aimCantRoll + meleeRoll
	)

	local finalRootCF = cam.CFrame * baseOffset * animCF
	vmRoot.CFrame = finalRootCF

	local pumpStroke = math.sin(pumpPhase * math.pi) * 0.42
	for _, child in ipairs(vmModel:GetChildren()) do
		if child:IsA("BasePart") and child ~= vmRoot then
			local rel = child:GetAttribute("RelCF") :: CFrame?
			if rel then
				if child == pumpPart and pumpBaseOffset then
					child.CFrame = finalRootCF * pumpBaseOffset * CFrame.new(0, 0, pumpStroke)
				elseif child == leftArmPart and leftArmBaseOffset and pumpPart then
					child.CFrame = finalRootCF * leftArmBaseOffset * CFrame.new(0, 0, pumpStroke * 0.85)
				elseif child == boltPart and boltBaseOffset then
					child.CFrame = finalRootCF * boltBaseOffset * CFrame.new(0, 0, boltKick * 0.22)
				else
					child.CFrame = finalRootCF * rel
				end
			end
		end
	end
end

return ViewmodelController
