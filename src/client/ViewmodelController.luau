--!strict
-- ViewmodelController.luau: First-person camera-attached gun viewmodel with R6-style arms and 60 FPS spring animations (recoil, sway, walk bob, landing dip, pump/bolt cycle, equip, ADS).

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
local pumpPart: Part? = nil
local pumpBaseOffset: CFrame? = nil
local boltPart: Part? = nil
local boltBaseOffset: CFrame? = nil
local currentWeaponId = ""
local currentTeam = "Blue"

-- Spring states for silky procedural FPS animations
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
local pumpPhase = 0
local boltKick = 0
local reloadTilt = 0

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
		hip = CFrame.new(0.85, -0.78, -1.65),
		ads = CFrame.new(0.0, -0.44, -1.25),
		recoilZ = 0.22,
		recoilPitch = 0.08,
		adsFov = 54,
	},
	SMG = {
		hip = CFrame.new(0.8, -0.76, -1.5),
		ads = CFrame.new(0.0, -0.42, -1.18),
		recoilZ = 0.16,
		recoilPitch = 0.06,
		adsFov = 58,
	},
	Shotgun = {
		hip = CFrame.new(0.88, -0.82, -1.65),
		ads = CFrame.new(0.0, -0.46, -1.32),
		recoilZ = 0.48,
		recoilPitch = 0.24,
		adsFov = 58,
	},
	PiercingDMR = {
		hip = CFrame.new(0.88, -0.8, -1.75),
		ads = CFrame.new(0.0, -0.49, -1.15),
		recoilZ = 0.36,
		recoilPitch = 0.16,
		adsFov = 42,
	},
	GrenadeLauncher = {
		hip = CFrame.new(0.92, -0.86, -1.6),
		ads = CFrame.new(0.0, -0.52, -1.25),
		recoilZ = 0.52,
		recoilPitch = 0.28,
		adsFov = 56,
	},
	GigaSniper = {
		hip = CFrame.new(0.95, -0.86, -1.9),
		ads = CFrame.new(0.0, -0.68, -1.15),
		recoilZ = 1.2,
		recoilPitch = 0.55,
		adsFov = 36,
	},
}

local function getSkinColor(): Color3
	local char = localPlayer.Character
	if char then
		local bc = char:FindFirstChildOfClass("BodyColors")
		if bc then
			return bc.RightArmColor3
		end
		local head = char:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			return head.Color
		end
	end
	return Color3.fromRGB(224, 192, 162)
end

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
		boltPart = nil
		boltBaseOffset = nil
	end
end

local function buildViewmodel(weaponId: string, teamName: string)
	destroyViewmodel()

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	local palette = TankConfig.TEAM_COLORS[teamName] or TankConfig.TEAM_COLORS.Blue
	local skinCol = getSkinColor()
	local sleeveCol = palette.secondary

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
	root.CFrame = CFrame.new(0, -100, 0)
	root.Parent = m
	m.PrimaryPart = root

	local function add(name: string, size: Vector3, off: CFrame, col: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
		return makeVMPart(name, size, off, col, mat, shape, m, root)
	end

	-- CLASSIC R6 BLOCKY ARMS (clean 2-arm rig with sleeves & skin hands — crisp classic Roblox FPS look!)
	-- Right arm holding pistol grip / stock
	add("R6RightSleeve", Vector3.new(0.46, 0.46, 1.35), CFrame.new(0.32, -0.42, 0.85) * CFrame.Angles(math.rad(-14), math.rad(14), math.rad(-6)), sleeveCol, Enum.Material.Fabric)
	add("R6RightHand", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0.14, -0.28, 0.22) * CFrame.Angles(math.rad(-14), math.rad(14), 0), skinCol, Enum.Material.SmoothPlastic)

	-- Left arm supporting handguard / pump
	local leftZ = if weaponId == "SMG" then -0.45 elseif weaponId == "GigaSniper" then -1.15 else -0.82
	add("R6LeftSleeve", Vector3.new(0.46, 0.46, 1.55), CFrame.new(-0.56, -0.34, leftZ + 0.72) * CFrame.Angles(math.rad(-10), math.rad(-32), math.rad(10)), sleeveCol, Enum.Material.Fabric)
	add("R6LeftHand", Vector3.new(0.42, 0.42, 0.42), CFrame.new(-0.12, -0.18, leftZ) * CFrame.Angles(math.rad(-10), math.rad(-26), 0), skinCol, Enum.Material.SmoothPlastic)

	-- DETAILED 3D FIREARM GEOMETRY
	if weaponId == "SMG" then
		add("Receiver", Vector3.new(0.28, 0.36, 1.35), CFrame.new(0, 0, -0.15), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.15, 0.06, -0.1)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.34), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("Grip", Vector3.new(0.22, 0.44, 0.24), CFrame.new(0, -0.32, 0.22) * CFrame.Angles(math.rad(15), 0, 0), POLYMER, Enum.Material.SmoothPlastic)
		add("StickMag", Vector3.new(0.18, 0.76, 0.22), CFrame.new(0, -0.45, -0.42) * CFrame.Angles(math.rad(-10), 0, 0), DARK_STEEL, Enum.Material.Metal)
		add("Suppressor", Vector3.new(0.85, 0.2, 0.2), CFrame.new(0, 0.05, -1.18) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		-- Open reflex sight
		add("SightBase", Vector3.new(0.22, 0.06, 0.34), CFrame.new(0, 0.21, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightFrameL", Vector3.new(0.03, 0.2, 0.06), CFrame.new(-0.1, 0.32, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightFrameR", Vector3.new(0.03, 0.2, 0.06), CFrame.new(0.1, 0.32, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("SightTop", Vector3.new(0.23, 0.03, 0.06), CFrame.new(0, 0.42, -0.1), DARK_STEEL, Enum.Material.Metal)
		add("RedDot", Vector3.new(0.025, 0.025, 0.025), CFrame.new(0, 0.33, -0.1), RED_DOT, Enum.Material.Neon)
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
	elseif weaponId == "PiercingDMR" then
		add("Receiver", Vector3.new(0.28, 0.38, 1.55), CFrame.new(0, 0, -0.1), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.16, 0.07, -0.05)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.38), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("Handguard", Vector3.new(0.28, 0.28, 1.35), CFrame.new(0, 0.03, -1.45), DARK_STEEL, Enum.Material.Metal)
		add("Barrel", Vector3.new(1.35, 0.14, 0.14), CFrame.new(0, 0.06, -2.72) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("BoxMag", Vector3.new(0.2, 0.52, 0.38), CFrame.new(0, -0.4, -0.4), DARK_STEEL, Enum.Material.Metal)
		-- Mid-range scope (hollow ring look when ADS)
		add("ScopeMount", Vector3.new(0.16, 0.12, 0.72), CFrame.new(0, 0.24, -0.15), DARK_STEEL, Enum.Material.Metal)
		add("ScopeTube", Vector3.new(1.15, 0.28, 0.28), CFrame.new(0, 0.42, -0.22) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("ScopeFrontLens", Vector3.new(0.05, 0.23, 0.23), CFrame.new(0, 0.42, -0.8) * CFrame.Angles(0, math.rad(90), 0), OPTIC_LENS, Enum.Material.Glass, Enum.PartType.Cylinder)
	elseif weaponId == "GrenadeLauncher" then
		add("Frame", Vector3.new(0.38, 0.44, 1.25), CFrame.new(0, 0.02, -0.05), GUNMETAL, Enum.Material.Metal)
		add("Drum", Vector3.new(0.68, 0.84, 0.84), CFrame.new(0, -0.08, -0.58) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("Barrel", Vector3.new(1.3, 0.42, 0.42), CFrame.new(0, 0.09, -1.52) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("MuzzleCollar", Vector3.new(0.18, 0.48, 0.48), CFrame.new(0, 0.09, -2.14) * CFrame.Angles(0, math.rad(90), 0), palette.accent, Enum.Material.Metal, Enum.PartType.Cylinder)
		add("LeafSightL", Vector3.new(0.04, 0.22, 0.06), CFrame.new(-0.12, 0.34, -0.9), DARK_STEEL, Enum.Material.Metal)
		add("LeafSightR", Vector3.new(0.04, 0.22, 0.06), CFrame.new(0.12, 0.34, -0.9), DARK_STEEL, Enum.Material.Metal)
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
	else -- AssaultRifle
		add("Receiver", Vector3.new(0.28, 0.38, 1.4), CFrame.new(0, 0, -0.1), GUNMETAL, Enum.Material.Metal)
		boltBaseOffset = CFrame.new(0.15, 0.06, -0.1)
		boltPart = add("Bolt", Vector3.new(0.06, 0.1, 0.34), boltBaseOffset :: CFrame, BARREL_STEEL, Enum.Material.Metal)
		add("Handguard", Vector3.new(0.26, 0.28, 1.05), CFrame.new(0, 0.02, -1.28), POLYMER, Enum.Material.SmoothPlastic)
		add("CurvedMag", Vector3.new(0.2, 0.65, 0.3), CFrame.new(0, -0.44, -0.42) * CFrame.Angles(math.rad(-14), 0, 0), DARK_STEEL, Enum.Material.Metal)
		add("Barrel", Vector3.new(0.95, 0.14, 0.14), CFrame.new(0, 0.05, -2.2) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		-- Tactical reflex optic
		add("OpticBase", Vector3.new(0.22, 0.06, 0.42), CFrame.new(0, 0.22, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticL", Vector3.new(0.03, 0.2, 0.08), CFrame.new(-0.1, 0.33, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticR", Vector3.new(0.03, 0.2, 0.08), CFrame.new(0.1, 0.33, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("OpticTop", Vector3.new(0.23, 0.03, 0.08), CFrame.new(0, 0.43, -0.12), DARK_STEEL, Enum.Material.Metal)
		add("RedDot", Vector3.new(0.024, 0.024, 0.024), CFrame.new(0, 0.34, -0.12), RED_DOT, Enum.Material.Neon)
	end

	m.Parent = cam
	vmModel = m
	vmRoot = root
	currentWeaponId = weaponId
	currentTeam = teamName
	equipProgress = 0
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

function ViewmodelController.GetTargetADSFov(weaponId: string, isAiming: boolean): number
	if not isAiming then
		return 70
	end
	local cfg = WEAPON_OFFSETS[weaponId] or WEAPON_OFFSETS.AssaultRifle
	return cfg.adsFov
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
	isAimingDownSights: boolean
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

	-- Landing dip spring when touching down after jump
	if isGrounded and not wasGrounded then
		landDipVel -= math.clamp(math.abs(vertVel) * 0.08, 1.5, 5.5)
	end
	wasGrounded = isGrounded

	-- Damped harmonic springs for ultra-crisp recoil & landing recovery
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
	landDip = math.clamp(landDip + landDipVel * safeDt, -0.35, 0.2)

	-- Smooth ADS interpolation
	local targetADS = if isAimingDownSights then 1 else 0
	adsAlpha += (targetADS - adsAlpha) * math.clamp(safeDt * 14, 0, 1)

	-- Equip raise animation
	equipProgress = math.min(1, equipProgress + safeDt * 4.5)
	local equipEase = 1 - (1 - equipProgress) ^ 3

	-- Mouse sway (reduced cleanly while ADS)
	local swayMult = 1 - adsAlpha * 0.72
	local targetSwayX = math.clamp(-mouseDeltaX * 0.0028, -0.12, 0.12) * swayMult
	local targetSwayY = math.clamp(mouseDeltaY * 0.0028, -0.1, 0.1) * swayMult
	swayX += (targetSwayX - swayX) * math.clamp(safeDt * 12, 0, 1)
	swayY += (targetSwayY - swayY) * math.clamp(safeDt * 12, 0, 1)

	-- Rhythmic figure-8 walk bob
	local targetBob = if isGrounded and horizSpeed > 1.2 then math.clamp(horizSpeed / 22, 0, 1.2) * (1 - adsAlpha * 0.75) else 0
	bobAmount += (targetBob - bobAmount) * math.clamp(safeDt * 10, 0, 1)
	if bobAmount > 0.01 then
		bobPhase += safeDt * math.clamp(horizSpeed * 0.45, 7, 15)
	end
	local bobX = math.cos(bobPhase) * 0.045 * bobAmount
	local bobY = math.abs(math.sin(bobPhase)) * 0.048 * bobAmount

	-- Subtle reload/cycle tilt & moving mechanical parts
	reloadTilt = math.max(0, reloadTilt - safeDt * 2.4)
	boltKick = math.max(0, boltKick - safeDt * 11)
	if pumpPhase > 0 then
		pumpPhase = math.max(0, pumpPhase - safeDt * 2.1)
	end

	local cfg = WEAPON_OFFSETS[weaponId] or WEAPON_OFFSETS.AssaultRifle
	local baseOffset = cfg.hip:Lerp(cfg.ads, adsAlpha)

	local equipDrop = (1 - equipEase) * -0.55
	local equipPitch = (1 - equipEase) * -0.45
	local tiltRoll = math.sin(reloadTilt * math.pi) * 0.24

	local animCF = CFrame.new(
		swayX + bobX,
		swayY - bobY + landDip + equipDrop,
		recoilZ
	) * CFrame.Angles(
		recoilPitch + equipPitch + swayY * 0.9,
		swayX * 1.4,
		recoilRoll + tiltRoll
	)

	local finalRootCF = cam.CFrame * baseOffset * animCF
	vmRoot.CFrame = finalRootCF

	-- Update all viewmodel subparts cleanly (zero weld lag!)
	for _, child in ipairs(vmModel:GetChildren()) do
		if child:IsA("BasePart") and child ~= vmRoot then
			local rel = child:GetAttribute("RelCF") :: CFrame?
			if rel then
				if child == pumpPart and pumpBaseOffset then
					-- Smooth back-and-forth shotgun pump stroke
					local stroke = math.sin(pumpPhase * math.pi) * 0.42
					child.CFrame = finalRootCF * pumpBaseOffset * CFrame.new(0, 0, stroke)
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
