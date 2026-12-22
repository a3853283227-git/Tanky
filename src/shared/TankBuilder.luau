--!strict
-- TankBuilder.luau: Builds grounded Character loadouts with detailed 3D firearms (Assault Rifle, SMG, Shotgun, Piercing DMR, Grenade Launcher, Giga Sniper) plus optional Tank Mode.

local TankConfig = require(script.Parent.TankConfig)

local TankBuilder = {}

local GUNMETAL = Color3.fromRGB(46, 50, 56)
local DARK_STEEL = Color3.fromRGB(32, 35, 40)
local POLYMER = Color3.fromRGB(60, 62, 66)
local BARREL_STEEL = Color3.fromRGB(76, 82, 90)
local WOOD_GRIP = Color3.fromRGB(108, 76, 54)
local OPTIC_LENS = Color3.fromRGB(110, 148, 178)

local function makePart(props: {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	material: Enum.Material?,
	canCollide: boolean?,
	massless: boolean?,
	transparency: number?,
	parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.name
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color
	p.Shape = props.shape or Enum.PartType.Block
	p.Material = props.material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = if props.canCollide ~= nil then props.canCollide else false
	p.Massless = if props.massless ~= nil then props.massless else true
	p.Transparency = props.transparency or 0
	p.Anchored = false
	p.Parent = props.parent
	return p
end

local function weld(part0: BasePart, part1: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = part0
	w.Part1 = part1
	w.Parent = part0
end

-- Builds a grounded multi-part 3D firearm welded cleanly to turretPivot in right-hand tactical aim position
local function buildFirearm(weaponId: string, turretPivot: Part, turretCF: CFrame, palette: any, model: Model): { Attachment }
	local muzzles: { Attachment } = {}
	local gunOrigin = turretCF * CFrame.new(1.35, 0.32, -0.85)

	local function addGunPart(name: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?)
		local p = makePart({
			name = name,
			size = size,
			cframe = gunOrigin * offset,
			color = color,
			material = mat or Enum.Material.Metal,
			shape = shape,
			parent = model,
		})
		weld(turretPivot, p)
		return p
	end

	local function addMuzzle(zForward: number, yOffset: number?)
		local att = Instance.new("Attachment")
		att.Name = "Muzzle"
		att.Parent = turretPivot
		att.WorldCFrame = gunOrigin * CFrame.new(0, yOffset or 0.08, -zForward)
		table.insert(muzzles, att)
	end

	if weaponId == "SMG" then
		-- Compact tactical SMG: receiver, short rail, suppressor, extended stick magazine, foregrip
		addGunPart("Receiver", Vector3.new(0.32, 0.42, 1.45), CFrame.new(0, 0, -0.2), GUNMETAL, Enum.Material.Metal)
		addGunPart("Stock", Vector3.new(0.24, 0.34, 0.7), CFrame.new(0, -0.04, 0.8), POLYMER, Enum.Material.SmoothPlastic)
		addGunPart("PistolGrip", Vector3.new(0.24, 0.5, 0.28), CFrame.new(0, -0.36, 0.25) * CFrame.Angles(math.rad(16), 0, 0), POLYMER, Enum.Material.SmoothPlastic)
		addGunPart("StickMag", Vector3.new(0.2, 0.88, 0.24), CFrame.new(0, -0.52, -0.45) * CFrame.Angles(math.rad(-10), 0, 0), DARK_STEEL, Enum.Material.Metal)
		addGunPart("Barrel", Vector3.new(0.85, 0.2, 0.2), CFrame.new(0, 0.06, -1.25) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("ReflexSight", Vector3.new(0.22, 0.2, 0.35), CFrame.new(0, 0.3, -0.15), DARK_STEEL, Enum.Material.Metal)
		addMuzzle(1.75, 0.06)
	elseif weaponId == "Shotgun" then
		-- Tactical pump-action shotgun: wooden/polymer stock, dual tube barrel + under-tube, pump forend
		addGunPart("Receiver", Vector3.new(0.34, 0.44, 1.35), CFrame.new(0, 0, -0.1), GUNMETAL, Enum.Material.Metal)
		addGunPart("Stock", Vector3.new(0.28, 0.44, 1.15), CFrame.new(0, -0.12, 1.05) * CFrame.Angles(math.rad(-10), 0, 0), WOOD_GRIP, Enum.Material.Wood)
		addGunPart("TopBarrel", Vector3.new(2.15, 0.2, 0.2), CFrame.new(0, 0.12, -1.75) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("MagTube", Vector3.new(1.85, 0.18, 0.18), CFrame.new(0, -0.06, -1.6) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("PumpGrip", Vector3.new(0.36, 0.28, 0.95), CFrame.new(0, -0.1, -1.45), WOOD_GRIP, Enum.Material.Wood)
		addMuzzle(2.9, 0.12)
	elseif weaponId == "PiercingDMR" then
		-- Precision marksman rifle: long barrel, vented handguard, straight mag, mid-range optic
		addGunPart("Receiver", Vector3.new(0.32, 0.44, 1.65), CFrame.new(0, 0, -0.15), GUNMETAL, Enum.Material.Metal)
		addGunPart("Stock", Vector3.new(0.26, 0.44, 1.1), CFrame.new(0, -0.04, 1.15), POLYMER, Enum.Material.SmoothPlastic)
		addGunPart("Handguard", Vector3.new(0.3, 0.32, 1.45), CFrame.new(0, 0.04, -1.65), DARK_STEEL, Enum.Material.Metal)
		addGunPart("Barrel", Vector3.new(1.5, 0.16, 0.16), CFrame.new(0, 0.06, -3.05) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("BoxMag", Vector3.new(0.22, 0.58, 0.42), CFrame.new(0, -0.44, -0.45), DARK_STEEL, Enum.Material.Metal)
		addGunPart("ScopeBody", Vector3.new(1.2, 0.28, 0.28), CFrame.new(0, 0.38, -0.25) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("ScopeLens", Vector3.new(0.08, 0.24, 0.24), CFrame.new(0, 0.38, -0.86) * CFrame.Angles(0, math.rad(90), 0), OPTIC_LENS, Enum.Material.Glass, Enum.PartType.Cylinder)
		addMuzzle(3.9, 0.06)
	elseif weaponId == "GrenadeLauncher" then
		-- Heavy rotary drum grenade launcher
		addGunPart("Frame", Vector3.new(0.42, 0.48, 1.35), CFrame.new(0, 0.04, -0.1), GUNMETAL, Enum.Material.Metal)
		addGunPart("Stock", Vector3.new(0.28, 0.46, 1.05), CFrame.new(0, -0.06, 1.05), POLYMER, Enum.Material.SmoothPlastic)
		addGunPart("Drum", Vector3.new(0.75, 0.92, 0.92), CFrame.new(0, -0.08, -0.65) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("LauncherBarrel", Vector3.new(1.45, 0.48, 0.48), CFrame.new(0, 0.1, -1.65) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("MuzzleCollar", Vector3.new(0.22, 0.56, 0.56), CFrame.new(0, 0.1, -2.35) * CFrame.Angles(0, math.rad(90), 0), palette.accent, Enum.Material.Metal, Enum.PartType.Cylinder)
		addMuzzle(2.55, 0.1)
	elseif weaponId == "GigaSniper" then
		-- MASSIVE Anti-Materiel Giga Sniper: huge steel chassis, 5.5-stud heavy barrel, chunky rectangular muzzle brake, oversized scope & bipod
		addGunPart("HeavyReceiver", Vector3.new(0.48, 0.62, 2.2), CFrame.new(0, 0.04, -0.35), DARK_STEEL, Enum.Material.Metal)
		addGunPart("HeavyStock", Vector3.new(0.36, 0.58, 1.45), CFrame.new(0, -0.06, 1.4), POLYMER, Enum.Material.Metal)
		addGunPart("HeavyMag", Vector3.new(0.34, 0.78, 0.68), CFrame.new(0, -0.54, -0.55), GUNMETAL, Enum.Material.Metal)
		addGunPart("FlutedBarrel", Vector3.new(4.6, 0.28, 0.28), CFrame.new(0, 0.12, -3.7) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("MuzzleBrake", Vector3.new(0.68, 0.46, 0.95), CFrame.new(0, 0.12, -6.25), DARK_STEEL, Enum.Material.Metal)
		addGunPart("BrakeStripe", Vector3.new(0.7, 0.14, 0.22), CFrame.new(0, 0.12, -6.05), Color3.fromRGB(196, 118, 42), Enum.Material.Metal)
		addGunPart("MegaScope", Vector3.new(1.85, 0.42, 0.42), CFrame.new(0, 0.56, -0.45) * CFrame.Angles(0, math.rad(90), 0), DARK_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("MegaScopeLens", Vector3.new(0.1, 0.36, 0.36), CFrame.new(0, 0.56, -1.38) * CFrame.Angles(0, math.rad(90), 0), OPTIC_LENS, Enum.Material.Glass, Enum.PartType.Cylinder)
		-- Folded bipod under barrel
		addGunPart("BipodL", Vector3.new(0.12, 0.12, 1.15), CFrame.new(-0.26, -0.18, -2.5), DARK_STEEL, Enum.Material.Metal)
		addGunPart("BipodR", Vector3.new(0.12, 0.12, 1.15), CFrame.new(0.26, -0.18, -2.5), DARK_STEEL, Enum.Material.Metal)
		addMuzzle(6.85, 0.12)
	else -- AssaultRifle (default T1)
		addGunPart("Receiver", Vector3.new(0.32, 0.42, 1.5), CFrame.new(0, 0, -0.15), GUNMETAL, Enum.Material.Metal)
		addGunPart("Stock", Vector3.new(0.26, 0.4, 1.0), CFrame.new(0, -0.05, 1.05), POLYMER, Enum.Material.SmoothPlastic)
		addGunPart("PistolGrip", Vector3.new(0.24, 0.48, 0.28), CFrame.new(0, -0.36, 0.35) * CFrame.Angles(math.rad(16), 0, 0), POLYMER, Enum.Material.SmoothPlastic)
		addGunPart("Handguard", Vector3.new(0.3, 0.32, 1.15), CFrame.new(0, 0.03, -1.45), POLYMER, Enum.Material.SmoothPlastic)
		addGunPart("CurvedMag", Vector3.new(0.22, 0.72, 0.34), CFrame.new(0, -0.48, -0.45) * CFrame.Angles(math.rad(-14), 0, 0), DARK_STEEL, Enum.Material.Metal)
		addGunPart("Barrel", Vector3.new(1.1, 0.16, 0.16), CFrame.new(0, 0.06, -2.5) * CFrame.Angles(0, math.rad(90), 0), BARREL_STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
		addGunPart("Optic", Vector3.new(0.24, 0.24, 0.48), CFrame.new(0, 0.32, -0.2), DARK_STEEL, Enum.Material.Metal)
		addMuzzle(3.15, 0.06)
	end

	return muzzles
end

export type BuiltTank = {
	model: Model,
	chassis: Part,
	hullPivot: Part,
	hullMotor: Motor6D,
	turretPivot: Part,
	turretMotor: Motor6D,
	turretBaseY: number,
	seat: Seat,
	muzzles: { Attachment },
	entityMode: string,
}

function TankBuilder.Build(loadout: TankConfig.Loadout, teamName: string, spawnCFrame: CFrame, entityMode: string?): BuiltTank
	local mode = entityMode or "Character"
	local palette = TankConfig.TEAM_COLORS[teamName] or TankConfig.TEAM_COLORS.Blue
	local armorScale = 0.88 + loadout.stats.Armor * 0.06
	local barrelRadius = 0.45 + loadout.stats.BulletSize * 0.1
	local muzzleRingScale = 1.24 + loadout.stats.Force * 0.08

	local spawnLook = spawnCFrame.LookVector
	local initialYaw = math.atan2(-spawnLook.X, -spawnLook.Z)
	local rootCF = CFrame.new(spawnCFrame.Position)

	local model = Instance.new("Model")
	model.Name = "TankModel"

	local chassisHeight = 2.0
	local chassisW = 6.2 * armorScale
	local chassisL = 7.4 * armorScale
	local collisionDiameter = if mode == "Character" then (3.6 * armorScale) else (6.4 * armorScale)

	local chassis = makePart({
		name = "Chassis",
		size = Vector3.new(2.0, chassisHeight, 2.0),
		cframe = rootCF,
		color = palette.secondary,
		canCollide = false,
		massless = false,
		transparency = 1,
		parent = model,
	})
	chassis.CustomPhysicalProperties = PhysicalProperties.new(1.6, 0.35, 0.05, 1, 1)
	model.PrimaryPart = chassis

	if mode == "Character" then
		-- Rock-steady zero-friction narrow upright cylinder for Character Mode (zero ball-roll wobble, zero wedge snag with lookahead ramp lift, NO tank hitbox)
		local collider = makePart({
			name = "CollisionCylinder",
			size = Vector3.new(chassisHeight, 2.6, 2.6),
			cframe = rootCF * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.secondary,
			shape = Enum.PartType.Cylinder,
			canCollide = true,
			massless = true,
			transparency = 1,
			parent = model,
		})
		collider.CanQuery = false
		collider.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.0, 0.0, 100, 100)
		weld(chassis, collider)
	else
		local collider = makePart({
			name = "CollisionCylinder",
			size = Vector3.new(chassisHeight, collisionDiameter, collisionDiameter),
			cframe = rootCF * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.secondary,
			shape = Enum.PartType.Cylinder,
			canCollide = true,
			massless = true,
			transparency = 1,
			parent = model,
		})
		collider.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.05, 1, 1)
		weld(chassis, collider)

		local hitboxHeight = 5.2
		local hitboxDiameter = 7.0 * armorScale
		local hitbox = makePart({
			name = "TankHitbox",
			size = Vector3.new(hitboxHeight, hitboxDiameter, hitboxDiameter),
			cframe = rootCF * CFrame.new(0, (hitboxHeight - chassisHeight) * 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.primary,
			shape = Enum.PartType.Cylinder,
			canCollide = false,
			massless = true,
			transparency = 1,
			parent = model,
		})
		weld(chassis, hitbox)
	end

	local rootAtt = Instance.new("Attachment")
	rootAtt.Name = "RootAttachment"
	rootAtt.Parent = chassis

	local linVel = Instance.new("LinearVelocity")
	linVel.Name = "DriveVelocity"
	linVel.Attachment0 = rootAtt
	linVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	linVel.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	linVel.MaxAxesForce = Vector3.new(150000, 0, 150000)
	linVel.VectorVelocity = Vector3.zero
	linVel.Enabled = true
	linVel.Parent = chassis

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Name = "HullAlign"
	alignOri.Attachment0 = rootAtt
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.MaxTorque = 360000
	alignOri.Responsiveness = 48
	alignOri.CFrame = CFrame.identity
	alignOri.Enabled = true
	alignOri.Parent = chassis

	local hullCF = rootCF * CFrame.Angles(0, initialYaw, 0)
	local hullPivot = makePart({
		name = "HullPivot",
		size = Vector3.new(1, 1, 1),
		cframe = hullCF,
		color = palette.secondary,
		transparency = 1,
		parent = model,
	})

	local hullMotor = Instance.new("Motor6D")
	hullMotor.Name = "HullMotor"
	hullMotor.Part0 = chassis
	hullMotor.Part1 = hullPivot
	hullMotor.C0 = CFrame.Angles(0, initialYaw, 0)
	hullMotor.C1 = CFrame.new()
	hullMotor.Parent = chassis

	local hullType = loadout.hull
	local turretBaseY = 1.15

	-- CHARACTER MODE (DEFAULT): Grounded tactical character with real 3D firearms & team rig
	if mode == "Character" then
		turretBaseY = 2.0

		local turretCF = rootCF * CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
		local turretPivot = makePart({
			name = "TurretPivot",
			size = Vector3.new(1, 1, 1),
			cframe = turretCF,
			color = palette.primary,
			transparency = 1,
			parent = model,
		})

		local turretMotor = Instance.new("Motor6D")
		turretMotor.Name = "TurretMotor"
		turretMotor.Part0 = chassis
		turretMotor.Part1 = turretPivot
		turretMotor.C0 = CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
		turretMotor.C1 = CFrame.new()
		turretMotor.Parent = chassis

		model:SetAttribute("TurretYaw", initialYaw)
		model:SetAttribute("HullYaw", initialYaw)

		local seat = Instance.new("Seat")
		seat.Name = "CommanderSeat"
		seat.Size = Vector3.new(2, 0.4, 2)
		seat.CFrame = turretCF
		seat.Transparency = 1
		seat.CanCollide = false
		seat.Massless = true
		seat.Disabled = true
		seat.Parent = model
		weld(turretPivot, seat)

		-- Grounded tactical backpack / rig (no neon) with subtle team color identification
		local pack = makePart({
			name = "TacticalPack",
			size = Vector3.new(1.35, 1.45, 0.52),
			cframe = turretCF * CFrame.new(0, 0.55, 0.8),
			color = palette.secondary,
			material = Enum.Material.Fabric,
			parent = model,
		})
		weld(turretPivot, pack)

		local patch = makePart({
			name = "TeamPatch",
			size = Vector3.new(0.95, 0.28, 0.08),
			cframe = turretCF * CFrame.new(0, 0.92, 1.07),
			color = palette.primary,
			material = Enum.Material.SmoothPlastic,
			parent = model,
		})
		weld(turretPivot, patch)

		-- Build detailed 3D firearm
		local muzzles = buildFirearm(loadout.turret, turretPivot, turretCF, palette, model)

		return {
			model = model,
			chassis = chassis,
			hullPivot = hullPivot,
			hullMotor = hullMotor,
			turretPivot = turretPivot,
			turretMotor = turretMotor,
			turretBaseY = turretBaseY,
			seat = seat,
			muzzles = muzzles,
			entityMode = mode,
		}
	end

	-- TANK MODE (Optional via Admin toggle)
	if hullType == "Treads" then
		local body = makePart({
			name = "HullBody",
			size = Vector3.new(chassisW * 0.72, 1.5, chassisL * 0.88),
			cframe = hullCF * CFrame.new(0, 0.15, 0),
			color = palette.secondary,
			parent = model,
		})
		weld(hullPivot, body)

		for _, side in ipairs({ -1, 1 }) do
			local tread = makePart({
				name = "Tread",
				size = Vector3.new(1.35 * armorScale, 1.65, chassisL),
				cframe = hullCF * CFrame.new(side * chassisW * 0.43, -0.15, 0),
				color = GUNMETAL,
				parent = model,
			})
			weld(hullPivot, tread)
		end
	elseif hullType == "Wallclimber" then
		local body = makePart({
			name = "HullBody",
			size = Vector3.new(chassisW * 0.7, 1.5, chassisL * 0.82),
			cframe = hullCF * CFrame.new(0, 0.15, 0.25),
			color = palette.secondary,
			parent = model,
		})
		weld(hullPivot, body)

		for _, side in ipairs({ -1, 1 }) do
			local tx = side * chassisW * 0.44
			local tread = makePart({
				name = "MainTread",
				size = Vector3.new(1.35 * armorScale, 1.65, chassisL * 0.88),
				cframe = hullCF * CFrame.new(tx, -0.15, 0.25),
				color = GUNMETAL,
				parent = model,
			})
			weld(hullPivot, tread)

			local noseCF = hullCF * CFrame.new(tx, 0.3, -chassisL * 0.44) * CFrame.Angles(math.rad(38), 0, 0)
			local nose = makePart({
				name = "ClimberNose",
				size = Vector3.new(1.3 * armorScale, 1.25, 2.5),
				cframe = noseCF,
				color = DARK_STEEL,
				parent = model,
			})
			weld(hullPivot, nose)
		end
	elseif hullType == "Hover" then
		turretBaseY = 1.35
		local disc = makePart({
			name = "HoverBody",
			size = Vector3.new(1.3, chassisW * 1.05, chassisW * 1.05),
			cframe = hullCF * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.secondary,
			shape = Enum.PartType.Cylinder,
			parent = model,
		})
		weld(hullPivot, disc)
	elseif hullType == "Spring" then
		turretBaseY = 1.4
		local deck = makePart({
			name = "SpringDeck",
			size = Vector3.new(chassisW * 0.9, 1.15, chassisL * 0.85),
			cframe = hullCF * CFrame.new(0, 0.45, 0),
			color = palette.secondary,
			parent = model,
		})
		weld(hullPivot, deck)
	else
		turretBaseY = 1.2
		local core = makePart({
			name = "RubberCore",
			size = Vector3.new(1.65, chassisW * 1.1, chassisW * 1.1),
			cframe = hullCF * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.secondary,
			shape = Enum.PartType.Cylinder,
			parent = model,
		})
		weld(hullPivot, core)
	end

	local turretCF = rootCF * CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
	local turretPivot = makePart({
		name = "TurretPivot",
		size = Vector3.new(1, 1, 1),
		cframe = turretCF,
		color = palette.primary,
		transparency = 1,
		parent = model,
	})

	local turretMotor = Instance.new("Motor6D")
	turretMotor.Name = "TurretMotor"
	turretMotor.Part0 = chassis
	turretMotor.Part1 = turretPivot
	turretMotor.C0 = CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
	turretMotor.C1 = CFrame.new()
	turretMotor.Parent = chassis

	model:SetAttribute("TurretYaw", initialYaw)
	model:SetAttribute("HullYaw", initialYaw)

	local topHatchY = 1.85
	local turretBody = makePart({
		name = "TurretBody",
		size = Vector3.new(4.6, 2.2, 4.8),
		cframe = turretCF * CFrame.new(0, 0.85, 0.15),
		color = palette.primary,
		parent = model,
	})
	weld(turretPivot, turretBody)

	local seat = Instance.new("Seat")
	seat.Name = "CommanderSeat"
	seat.Size = Vector3.new(2, 0.4, 2)
	seat.CFrame = turretCF * CFrame.new(0, topHatchY - 1.35, 0.35)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Massless = true
	seat.Disabled = true
	seat.Parent = model
	weld(turretPivot, seat)

	local muzzles: { Attachment } = {}
	local barrelLen = if loadout.turret == "GigaSniper" then 8.5 else 4.6
	local barrel = makePart({
		name = "Barrel",
		size = Vector3.new(barrelLen, barrelRadius * 2, barrelRadius * 2),
		cframe = turretCF * CFrame.new(0, 0.85, -1.6 - barrelLen * 0.5) * CFrame.Angles(0, math.rad(90), 0),
		color = BARREL_STEEL,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})
	weld(turretPivot, barrel)

	local ring = makePart({
		name = "MuzzleRing",
		size = Vector3.new(0.5, barrelRadius * muzzleRingScale * 2, barrelRadius * muzzleRingScale * 2),
		cframe = turretCF * CFrame.new(0, 0.85, -1.6 - barrelLen - 0.1) * CFrame.Angles(0, math.rad(90), 0),
		color = DARK_STEEL,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})
	weld(turretPivot, ring)

	local att = Instance.new("Attachment")
	att.Name = "Muzzle"
	att.Parent = turretPivot
	att.WorldCFrame = turretCF * CFrame.new(0, 0.85, -1.6 - barrelLen - 0.6)
	table.insert(muzzles, att)

	return {
		model = model,
		chassis = chassis,
		hullPivot = hullPivot,
		hullMotor = hullMotor,
		turretPivot = turretPivot,
		turretMotor = turretMotor,
		turretBaseY = turretBaseY,
		seat = seat,
		muzzles = muzzles,
		entityMode = mode,
	}
end

return TankBuilder
