--!strict
-- ViewmodelController.luau: First-person viewmodel with real player Roblox R6 arms, 6 detailed 3D guns, Aim Style canting (Right-Offset / Sweep), ADS, slide/wallrun tilt, and Melee/Air-Slam bash animations.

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
local OPTIC_LENS = Color3.fromRGB(115, 155, 185)
local RED_DOT = Color3.fromRGB(235, 76, 68)

local vmModel: Model? = nil
local vmRoot: Part? = nil
local vmMuzzleOffset: CFrame = CFrame.new(0, 0.08, -2.5)
local pumpPart: Part? = nil
local pumpBaseOffset: CFrame? = nil
local leftArmPart: Part? = nil
local leftArmBaseOffset: CFrame? = nil
local boltPart: Part? = nil
local boltBaseOffset: CFrame? = nil
local currentWeaponId = ""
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

local wasGrounded = true

type WeaponOffsets = {
	hip: CFrame,
	ads: CFrame,
	recoilZ: number,
	recoilPitch: number,
	adsFov: number,
}

local WEAPON_OFFSETS: { [string]: WeaponOffsets } = {
	AssaultRifle = {
		hip = CFrame.new(0.76, -0.72, -1.95),
		ads = CFrame.new(0.0, -0.44, -1.35),
		recoilZ = 0.22,
		recoilPitch = 0.08,
		adsFov = 54,
	},
	SMG = {
		hip = CFrame.new(0.72, -0.7, -1.78),
		ads = CFrame.new(0.0, -0.42, -1.25),
		recoilZ = 0.16,
		recoilPitch = 0.06,
		adsFov = 58,
	},
	Shotgun = {
		hip = CFrame.new(0.78, -0.76, -1.95),
		ads = CFrame.new(0.0, -0.46, -1.42),
		recoilZ = 0.48,
		recoilPitch = 0.24,
		adsFov = 58,
	},
	PiercingDMR = {
		hip = CFrame.new(0.78, -0.74, -2.05),
		ads = CFrame.new(0.0, -0.49, -1.25),
		recoilZ = 0.36,
		recoilPitch = 0.16,
		adsFov = 42,
	},
	GrenadeLauncher = {
		hip = CFrame.new(0.82, -0.8, -1.9),
		ads = CFrame.new(0.0, -0.52, -1.35),
		recoilZ = 0.52,
		recoilPitch = 0.28,
		adsFov = 56,
	},
	GigaSniper = {
		hip = CFrame.new(0.86, -0.8, -2.15),
		ads = CFrame.new(0.0, -0.68, -1.25),
		recoilZ = 1.2,
		recoilPitch = 0.55,
		adsFov = 36,
	},
}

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

-- Computes exact R6 arm CFrame & length from shoulderPos (+Y sleeve end) to handPos (-Y hand end)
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

local function buildRealPlayerR6Arms(m: Model, root: Part, weaponId: string)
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

	local leftHandZ = if weaponId == "SMG"
		then -0.62
		elseif weaponId == "Shotgun" then -1.25
		elseif weaponId == "GigaSniper" then -1.38
		else -1.12
	local leftHandPos = Vector3.new(-0.06, -0.28, leftHandZ)
	local leftShoulderPos = Vector3.new(-1.32, -0.94, 0.72)
	local leftCF, leftLen = computeR6ArmTransform(leftShoulderPos, leftHandPos)
	leftArmBaseOffset = leftCF
	leftArmPart = makeVMPart("Left Arm", Vector3.new(0.38, leftLen, 0.38), leftCF, leftColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, m, root)
end

local function buildViewmodel(weaponId: string, teamName: string)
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

	buildRealPlayerR6Arms(m, root, weaponId)

	if weaponId == "SMG" then
		add("Receiver", Vector3.new(0.28, 0.36, 1.35), CFrame.new(0, 0, -0.15), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.15, 0.06, -0.1)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.34), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("Grip", Vector3.new(0.22, 0.44, 0.24), CFrame.new(0, -0.32, 0.22) * CFrame.Angles(math.rad(15), 0, 0), POLYMER, Enum.Material.SmoothPlastic)
		add("StickMag", Vector3.new(0.18, 0.76, 0.22), CFrame.new(0, -0.45, -0.42) * CFrame.Angles(math.rad(-10), 0, 0), DARK_STEEL, Enum.Material.Metal)
		add("Suppressor", Vector3.new(0.85, 0.2, 0.2), CFrame.new(0, 0.05, -1.18) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("SightBase", Vector3.new(0.22, 0.06, 0.34), CFrame.new(0, 0.21, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightFrameL", Vector3.new(0.03, 0.2, 0.06), CFrame.new(-0.1, 0.32, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightFrameR", Vector3.new(0.03, 0.2, 0.06), CFrame.new(0.1, 0.32, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightTop", Vector3.new(0.23, 0.03, 0.06), CFrame.new(0, 0.42, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("RedDot", Vector3.new(0.025, 0.025, 0.025), CFrame.new(0, 0.33, -0.1), RED_DOT, Enum.Material.Neon)
		vmMuzzleOffset = CFrame.new(0, 0.05, -1.65)
	elseif weaponId == "Shotgun" then
		add("Receiver", Vector3.new(0.3, 0.38, 1.25), CFrame.new(0, 0, -0.05), GUNMETAL, Enum.Material.Metal)
		add("Stock", Vector3.new(0.26, 0.38, 0.9), CFrame.new(0, -0.08, 0.9) * CFrame.Angles(math.rad(-8), 0, 0), WOOD_GRIP, Enum.Material.Wood)
		add("TopBarrel", Vector3.new(2.05, 0.18, 0.18), CFrame.new(0, 0.11, -1.62) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("MagTube", Vector3.new(1.75, 0.16, 0.16), CFrame.new(0, -0.06, -1.48) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		pumpBaseOffset = CFrame.new(0, -0.09, -1.25)
		pumpPart = add("PumpForend", Vector3.new(0.34, 0.26, 0.82), pumpBaseOffset :: CFrame, WOOD_GRIP, Enum.Material.Wood)
		add("FrontBead", Vector3.new(0.05, 0.07, 0.05), CFrame.new(0, 0.23, -2.52), Color3.fromRGB(224, 184, 92), Enum.Material.Metal)
		add("RearSightL", Vector3.new(0.05, 0.08, 0.1), CFrame.new(-0.08, 0.23, 0.2), DARK_STEEL, Enum.Material.Metal)
		add("RearSightR", Vector3.new(0.05, 0.08, 0.1), CFrame.new(0.08, 0.23, 0.2), DARK_STEEL, Enum.Material.Metal)
		vmMuzzleOffset = CFrame.new(0, 0.11, -2.7)
	elseif weaponId == "PiercingDMR" then
		add("Receiver", Vector3.new(0.28, 0.38, 1.55), CFrame.new(0, 0, -0.1), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.16, 0.07, -0.05)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.38), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("Handguard", Vector3.new(0.28, 0.28, 1.35), CFrame.new(0, 0.03, -1.45), DARK_STEEL, Enum.Material.Metal)
		add("Barrel", Vector3.new(1.35, 0.14, 0.14), CFrame.new(0, 0.06, -2.72) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("BoxMag", Vector3.new(0.2, 0.52, 0.38), CFrame.new(0, -0.4, -0.4), DARK_STEEL, Enum.Material.Metal)
		add("ScopeMount", Vector3.new(0.16, 0.12, 0.72), CFrame.new(0, 0.24, -0.15), DARK_STEEL, Enum.Material.Metal)
		add("ScopeTube", Vector3.new(1.15, 0.28, 0.28), CFrame.new(0, 0.42, -0.22) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("ScopeFrontLens", Vector3.new(0.05, 0.23, 0.23), CFrame.new(0, 0.42, -0.8) * CFrame.Angles(0, math.rad(90), 0), OPTIC_LENS, Enum.Material.Glass, Enum.PartType.Cylinder)
		vmMuzzleOffset = CFrame.new(0, 0.06, -3.45)
	elseif weaponId == "GrenadeLauncher" then
		add("Frame", Vector3.new(0.38, 0.44, 1.25), CFrame.new(0, 0.02, -0.05), GUNMETAL, Enum.Material.Metal)
		add("Drum", Vector3.new(0.68, 0.84, 0.84), CFrame.new(0, -0.08, -0.58) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("Barrel", Vector3.new(1.3, 0.42, 0.42), CFrame.new(0, 0.09, -1.52) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("MuzzleCollar", Vector3.new(0.18, 0.48, 0.48), CFrame.new(0, 0.09, -2.14) * CFrame.Angles(0, math.rad(90), 0), palette.accent, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("LeafSightL", Vector3.new(0.04, 0.22, 0.06), CFrame.new(-0.12, 0.34, -0.9), DARK_STEEL, Enum.Material.Metal)
		add("LeafSightR", Vector3.new(0.04, 0.22, 0.06), CFrame.new(0.12, 0.34, -0.9), DARK_STEEL, Enum.Material.Metal)
		vmMuzzleOffset = CFrame.new(0, 0.09, -2.3)
	elseif weaponId == "GigaSniper" then
		add("HeavyReceiver", Vector3.new(0.42, 0.56, 2.0), CFrame.new(0, 0.02, -0.25), DARK_STEEL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.24, 0.1, 0.1)
		boltPart = add("HeavyBolt", Vector3.new(0.18, 0.12, 0.42), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("HeavyMag", Vector3.new(0.3, 0.72, 0.62), CFrame.new(0, -0.48, -0.45), GUNMETAL, Enum.Material.Metal)
		add("FlutedBarrel", Vector3.new(3.8, 0.24, 0.24), CFrame.new(0, 0.1, -3.05) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("MuzzleBrake", Vector3.new(0.62, 0.42, 0.85), CFrame.new(0, 0.1, -5.2), DARK_STEEL, Enum.Material.Metal)
		add("HazardBand", Vector3.new(0.64, 0.12, 0.2), CFrame.new(0, 0.1, -5.0), Color3.fromRGB(196, 118, 42), Enum.Material.Metal)
		add("MegaScope", Vector3.new(1.6, 0.38, 0.38), CFrame.new(0, 0.52, -0.35) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("ScopeGlass", Vector3.new(0.06, 0.32, 0.32), CFrame.new(0, 0.52, -1.16) * CFrame.Angles(0, math.rad(90), 0), OPTIC_LENS, Enum.Material.Glass, Enum.PartType.Cylinder)
		vmMuzzleOffset = CFrame.new(0, 0.1, -5.7)
	else -- AssaultRifle
		add("Receiver", Vector3.new(0.28, 0.38, 1.4), CFrame.new(0, 0, -0.1), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.15, 0.06, -0.1)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.34), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("Handguard", Vector3.new(0.26, 0.28, 1.05), CFrame.new(0, 0.02, -1.28), POLYMER, Enum.Material.SmoothPlastic)
		add("CurvedMag", Vector3.new(0.2, 0.65, 0.3), CFrame.new(0, -0.44, -0.42) * CFrame.Angles(math.rad(-14), 0, 0), DARK_STEEL, Enum.Material.Metal)
		add("Barrel", Vector3.new(0.95, 0.14, 0.14), CFrame.new(0, 0.05, -2.2) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("OpticBase", Vector3.new(0.22, 0.06, 0.42), CFrame.new(0, 0.22, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticL", Vector3.new(0.03, 0.2, 0.08), CFrame.new(-0.1, 0.33, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticR", Vector3.new(0.03, 0.2, 0.08), CFrame.new(0.1, 0.33, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticTop", Vector3.new(0.23, 0.03, 0.08), CFrame.new(0, 0.43, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("RedDot", Vector3.new(0.024, 0.024, 0.024), CFrame.new(0, 0.34, -0.12), RED_DOT, Enum.Material.Neon)
		vmMuzzleOffset = CFrame.new(0, 0.05, -2.75)
	end

	m.Parent = cam
	vmModel = m
	vmRoot = root
	currentWeaponId = weaponId
	currentTeam = teamName
	equipProgress = 0
end

function ViewmodelController.GetMuzzleWorldPosition(): Vector3?
	if vmRoot and vmModel and vmModel.Parent then
		return (vmRoot.CFrame * vmMuzzleOffset).Position
	end
	return nil
end

function ViewmodelController.NotifyFire(weaponId: string)
	local cfg = WEAPON_OFFSETS[weaponId] or WEAPON_OFFSETS.AssaultRifle
	local adsScale = if adsAlpha > 0.5 then 0.65 else 1.0
	recoilZVel += cfg.recoilZ * 26 * adsScale
	recoilPitchVel += cfg.recoilPitch * 22 * adsScale
	recoilRollVel += ((math.random() - 0.5) * 2) * 1.4 * adsScale
	boltKick = 1.0

	if weaponId == "Shotgun" then
		pumpPhase = 1.0
	end
	if weaponId == "PiercingDMR" or weaponId == "GrenadeLauncher" then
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

function ViewmodelController.GetTargetFOV(weaponId: string, isAiming: boolean, isSliding: boolean, isWallrunning: boolean): number
	if isAiming then
		local cfg = WEAPON_OFFSETS[weaponId] or WEAPON_OFFSETS.AssaultRifle
		return cfg.adsFov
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
	weaponId: string,
	teamName: string,
	mouseDeltaX: number,
	mouseDeltaY: number,
	horizSpeed: number,
	isGrounded: boolean,
	vertVel: number,
	isAimingDownSights: boolean,
	isSliding: boolean,
	aimOffsetX: number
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

	if not vmModel or currentWeaponId ~= weaponId or currentTeam ~= teamName then
		buildViewmodel(weaponId, teamName)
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

	local cfg = WEAPON_OFFSETS[weaponId] or WEAPON_OFFSETS.AssaultRifle
	-- Shift ADS & hip gun cleanly toward off-center or sweeping crosshair!
	local adsOffCF = cfg.ads * CFrame.new(smoothAimOffX * 1.45, 0, 0)
	local hipOffCF = cfg.hip * CFrame.new(smoothAimOffX * 0.75, 0, 0)
	local baseOffset = hipOffCF:Lerp(adsOffCF, adsAlpha)

	local aimYawRad = -smoothAimOffX * 1.15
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
		recoilPitch + equipPitch + swayY * 0.9 + meleePitch,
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
