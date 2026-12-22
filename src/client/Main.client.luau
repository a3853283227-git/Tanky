--!strict
-- Main.client.luau: Boots client camera, controller, HUD, Beam-based tracers (zero Part bullets), Giga Sniper Beam, and concrete debris FX.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local TankCamera = require(script.Parent.TankCamera)
local TankController = require(script.Parent.TankController)
local LoadoutUI = require(script.Parent.LoadoutUI)

local localPlayer = Players.LocalPlayer

local function spawnDustPuff(pos: Vector3, startSize: number, endSize: number, color: Color3, duration: number, startTrans: number?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(startSize, startSize, startSize)
	p.CFrame = CFrame.new(pos)
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = startTrans or 0.35
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = workspace

	TweenService:Create(p, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(endSize, endSize, endSize),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, duration + 0.05)
end

local function spawnSparkFlash(pos: Vector3, startSize: number, endSize: number, color: Color3, duration: number)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(startSize, startSize, startSize)
	p.CFrame = CFrame.new(pos)
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = 0.15
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = workspace

	TweenService:Create(p, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(endSize, endSize, endSize),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, duration + 0.05)
end

-- Beam-based bullet tracer (NOT a Part — lightweight, smooth tapering glow, zero collision/raycast interference)
local function spawnTracerBeam(fromPos: Vector3, toPos: Vector3, color: Color3, width: number, duration: number?)
	if (toPos - fromPos).Magnitude < 0.5 then
		return
	end
	local life = duration or 0.085
	local terrain = workspace.Terrain

	local a0 = Instance.new("Attachment")
	a0.WorldPosition = fromPos
	a0.Parent = terrain

	local a1 = Instance.new("Attachment")
	a1.WorldPosition = toPos
	a1.Parent = terrain

	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(color)
	beam.Width0 = width * 0.45
	beam.Width1 = width
	beam.LightEmission = 0.75
	beam.LightInfluence = 0.2
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.75),
		NumberSequenceKeypoint.new(0.25, 0.15),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	beam.Parent = a0

	task.delay(life * 0.5, function()
		if beam.Parent then
			beam.Transparency = NumberSequence.new(0.65)
		end
	end)

	Debris:AddItem(a0, life)
	Debris:AddItem(a1, life)
end

local function spawnGigaBeam(fromPos: Vector3, toPos: Vector3)
	if (toPos - fromPos).Magnitude < 1 then
		return
	end
	spawnTracerBeam(fromPos, toPos, Color3.fromRGB(255, 240, 200), 1.05, 0.35)
	spawnTracerBeam(fromPos, toPos, Color3.fromRGB(185, 180, 172), 2.4, 0.72)
end

local function spawnDebrisBurst(pos: Vector3, color: Color3, count: number, speed: number)
	for _ = 1, count do
		local chunk = Instance.new("Part")
		local s = 0.55 + math.random() * 0.85
		chunk.Size = Vector3.new(s, s, s)
		chunk.CFrame = CFrame.new(pos + Vector3.new(math.random(-2, 2), math.random(-1, 2), math.random(-2, 2)))
		chunk.Color = color
		chunk.Material = Enum.Material.Concrete
		chunk.CanCollide = false
		chunk.CanQuery = false
		chunk.Parent = workspace

		chunk.AssemblyLinearVelocity = Vector3.new(
			(math.random() - 0.5) * speed,
			math.random() * speed * 0.7 + 8,
			(math.random() - 0.5) * speed
		)
		chunk.AssemblyAngularVelocity = Vector3.new(math.random(-9, 9), math.random(-9, 9), math.random(-9, 9))
		Debris:AddItem(chunk, 1.35)
	end
end

local function spawnCarvedChunks(chunks: { Vector3 }, color: Color3, impactDir: Vector3)
	local pushDir = if impactDir.Magnitude > 0.01 then impactDir.Unit else Vector3.new(0, 1, 0)
	for _, pos in ipairs(chunks) do
		local chunk = Instance.new("Part")
		local s = 1.15 + math.random() * 0.55
		chunk.Size = Vector3.new(s, s, s)
		chunk.CFrame = CFrame.new(pos)
		chunk.Color = color
		chunk.Material = Enum.Material.Concrete
		chunk.CanCollide = false
		chunk.CanQuery = false
		chunk.Parent = workspace

		local jitter = Vector3.new((math.random() - 0.5) * 22, 10 + math.random() * 14, (math.random() - 0.5) * 22)
		chunk.AssemblyLinearVelocity = pushDir * (18 + math.random() * 14) + jitter
		chunk.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
		Debris:AddItem(chunk, 1.3)
	end
end

TankCamera.Init()
TankController.SetLocalBeamSpawner(spawnTracerBeam, spawnGigaBeam, spawnSparkFlash)
TankController.Init()
LoadoutUI.Init()

Remotes.Get("PlayerState").OnClientEvent:Connect(function(stateData)
	LoadoutUI.ApplyServerState(stateData)
end)

Remotes.Get("EffectFX").OnClientEvent:Connect(function(fx)
	if typeof(fx) ~= "table" then
		return
	end
	local kind = fx.kind
	local isOwnShot = (fx.shooterUserId ~= nil and fx.shooterUserId == localPlayer.UserId)

	if kind == "MuzzleFlash" then
		if not isOwnShot then
			spawnSparkFlash(fx.position, 0.5, 1.5, fx.color or Color3.fromRGB(255, 206, 128), 0.06)
		end
	elseif kind == "Tracer" then
		-- Own shots spawn instant zero-desync Beams locally from the client barrel
		if not isOwnShot then
			spawnTracerBeam(fx.fromPos, fx.toPos, fx.color or Color3.fromRGB(255, 232, 185), fx.thickness or 0.22, 0.085)
		end
	elseif kind == "GigaBeam" then
		if not isOwnShot then
			spawnGigaBeam(fx.fromPos, fx.toPos)
		end
		TankCamera.AddShake(0.45)
	elseif kind == "GigaLaunch" then
		if typeof(fx.velocity) == "Vector3" then
			TankController.TriggerGigaLaunch(fx.velocity)
		end
	elseif kind == "Impact" then
		spawnDustPuff(fx.position, 0.6, 2.4, Color3.fromRGB(168, 162, 152), 0.18, 0.4)
		spawnSparkFlash(fx.position, 0.35, 1.1, Color3.fromRGB(255, 212, 140), 0.08)
	elseif kind == "WallCarve" then
		spawnDustPuff(fx.position, 1.4, 4.8, Color3.fromRGB(160, 156, 148), 0.28, 0.35)
		if typeof(fx.chunks) == "table" then
			spawnCarvedChunks(fx.chunks, fx.color or Color3.fromRGB(152, 148, 142), fx.direction or Vector3.new(0, 1, 0))
		end
	elseif kind == "Explosion" then
		local r = (fx.radius or 12) * 1.85
		spawnSparkFlash(fx.position, 2.0, r * 0.65, Color3.fromRGB(255, 152, 64), 0.22)
		spawnDustPuff(fx.position, 3.0, r, Color3.fromRGB(82, 78, 74), 0.55, 0.25)
		spawnDebrisBurst(fx.position, Color3.fromRGB(128, 124, 118), 10, 42)
	elseif kind == "AirSlam" then
		local landPos: Vector3 = fx.position
		local r = (fx.radius or 15) * 2
		-- Expanding tactical ground shockwave disc
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.45, 3.0, 3.0)
		ring.CFrame = CFrame.new(landPos + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Color = fx.color or Color3.fromRGB(228, 184, 108)
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.25
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CastShadow = false
		ring.Parent = workspace
		TweenService:Create(ring, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.15, r, r),
			Transparency = 1,
		}):Play()
		Debris:AddItem(ring, 0.36)

		if typeof(fx.airOrigin) == "Vector3" then
			spawnTracerBeam(fx.airOrigin, landPos, Color3.fromRGB(230, 218, 190), 1.4, 0.22)
		end
		spawnDustPuff(landPos + Vector3.new(0, 0.8, 0), 3.0, r * 0.72, Color3.fromRGB(142, 138, 132), 0.42, 0.32)
		spawnDebrisBurst(landPos + Vector3.new(0, 0.6, 0), Color3.fromRGB(132, 128, 122), 12, 46)
		TankCamera.AddShake(0.45)
	elseif kind == "TankExplode" then
		spawnSparkFlash(fx.position, 2.2, 9.0, Color3.fromRGB(255, 140, 56), 0.25)
		spawnDustPuff(fx.position, 3.0, 14.0, Color3.fromRGB(76, 74, 72), 0.55, 0.25)
		spawnDebrisBurst(fx.position, Color3.fromRGB(96, 92, 88), 10, 42)
		TankCamera.AddShake(0.45)
	elseif kind == "HitMarker" then
		LoadoutUI.FlashHitMarker()
	elseif kind == "Knockback" then
		if typeof(fx.impulse) == "Vector3" then
			TankController.ApplyExternalImpulse(fx.impulse)
			TankCamera.AddShake(0.25)
		end
	elseif kind == "ArenaReset" then
		LoadoutUI.ShowToast("ARENA RESET — WALLS REBUILT", Color3.fromRGB(210, 216, 224))
	elseif kind == "LevelUp" then
		LoadoutUI.ShowToast("LEVEL UP · LVL " .. tostring(fx.level), Color3.fromRGB(224, 194, 116))
	end
end)

RunService.RenderStepped:Connect(function(dt)
	TankController.Step(dt)
	LoadoutUI.UpdateHUD()
end)
