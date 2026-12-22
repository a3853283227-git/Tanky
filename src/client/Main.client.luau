--!strict
-- Main.client.luau: Boots client camera, controller, tactical HUD, grounded ballistic tracers, Giga Sniper shockwave, and concrete debris FX.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local TankCamera = require(script.Parent.TankCamera)
local TankController = require(script.Parent.TankController)
local LoadoutUI = require(script.Parent.LoadoutUI)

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
	p.CastShadow = false
	p.Parent = workspace

	TweenService:Create(p, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(endSize, endSize, endSize),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, duration + 0.05)
end

local function spawnTracer(fromPos: Vector3, toPos: Vector3, color: Color3, thickness: number)
	local diff = toPos - fromPos
	local len = diff.Magnitude
	if len < 0.5 then
		return
	end
	local beam = Instance.new("Part")
	beam.Name = "BulletStreak"
	beam.Size = Vector3.new(thickness, thickness, len)
	beam.CFrame = CFrame.lookAt(fromPos + diff * 0.5, toPos)
	beam.Color = color
	beam.Material = Enum.Material.Neon
	beam.Transparency = 0.35
	beam.Anchored = true
	beam.CanCollide = false
	beam.CastShadow = false
	beam.Parent = workspace

	TweenService:Create(beam, TweenInfo.new(0.075, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thickness * 0.12, thickness * 0.12, len),
		Transparency = 1,
	}):Play()
	Debris:AddItem(beam, 0.1)
end

local function spawnGigaBeam(fromPos: Vector3, toPos: Vector3)
	local diff = toPos - fromPos
	local len = diff.Magnitude
	if len < 1 then
		return
	end
	local midCF = CFrame.lookAt(fromPos + diff * 0.5, toPos)

	-- High-energy bright core
	local core = Instance.new("Part")
	core.Name = "GigaCore"
	core.Size = Vector3.new(0.95, 0.95, len)
	core.CFrame = midCF
	core.Color = Color3.fromRGB(255, 238, 198)
	core.Material = Enum.Material.Neon
	core.Transparency = 0.05
	core.Anchored = true
	core.CanCollide = false
	core.CastShadow = false
	core.Parent = workspace
	TweenService:Create(core, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.1, 0.1, len),
		Transparency = 1,
	}):Play()
	Debris:AddItem(core, 0.36)

	-- Lingering smoke vapor trail
	local vapor = Instance.new("Part")
	vapor.Name = "GigaVapor"
	vapor.Size = Vector3.new(1.8, 1.8, len)
	vapor.CFrame = midCF
	vapor.Color = Color3.fromRGB(190, 186, 178)
	vapor.Material = Enum.Material.SmoothPlastic
	vapor.Transparency = 0.45
	vapor.Anchored = true
	vapor.CanCollide = false
	vapor.CastShadow = false
	vapor.Parent = workspace
	TweenService:Create(vapor, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(3.6, 3.6, len),
		Transparency = 1,
	}):Play()
	Debris:AddItem(vapor, 0.8)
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
		chunk.Parent = workspace

		local jitter = Vector3.new((math.random() - 0.5) * 22, 10 + math.random() * 14, (math.random() - 0.5) * 22)
		chunk.AssemblyLinearVelocity = pushDir * (18 + math.random() * 14) + jitter
		chunk.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
		Debris:AddItem(chunk, 1.3)
	end
end

TankCamera.Init()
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
	if kind == "MuzzleFlash" then
		spawnSparkFlash(fx.position, 0.5, 1.65, fx.color or Color3.fromRGB(255, 206, 128), 0.065)
	elseif kind == "Tracer" then
		spawnTracer(fx.fromPos, fx.toPos, fx.color or Color3.fromRGB(255, 232, 185), fx.thickness or 0.22)
	elseif kind == "GigaBeam" then
		spawnGigaBeam(fx.fromPos, fx.toPos)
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
