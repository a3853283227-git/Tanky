--!strict
-- Main.client.luau: Boots client camera, tank controller, HUD/admin UI, tracers, and voxel debris FX.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local TankCamera = require(script.Parent.TankCamera)
local TankController = require(script.Parent.TankController)
local LoadoutUI = require(script.Parent.LoadoutUI)

local function spawnPopSphere(pos: Vector3, startSize: number, endSize: number, color: Color3, duration: number)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(startSize, startSize, startSize)
	p.CFrame = CFrame.new(pos)
	p.Color = color
	p.Material = Enum.Material.Neon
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
	beam.Name = "ShotTracer"
	beam.Size = Vector3.new(thickness, thickness, len)
	beam.CFrame = CFrame.lookAt(fromPos + diff * 0.5, toPos)
	beam.Color = color
	beam.Material = Enum.Material.Neon
	beam.Transparency = 0.25
	beam.Anchored = true
	beam.CanCollide = false
	beam.CastShadow = false
	beam.Parent = workspace

	TweenService:Create(beam, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thickness * 0.15, thickness * 0.15, len),
		Transparency = 1,
	}):Play()
	Debris:AddItem(beam, 0.12)
end

local function spawnDebrisBurst(pos: Vector3, color: Color3, count: number, speed: number)
	for _ = 1, count do
		local chunk = Instance.new("Part")
		local s = 0.8 + math.random() * 1.1
		chunk.Size = Vector3.new(s, s, s)
		chunk.CFrame = CFrame.new(pos + Vector3.new(math.random(-2, 2), math.random(-1, 2), math.random(-2, 2)))
		chunk.Color = color
		chunk.Material = Enum.Material.SmoothPlastic
		chunk.CanCollide = false
		chunk.Parent = workspace

		chunk.AssemblyLinearVelocity = Vector3.new(
			(math.random() - 0.5) * speed,
			math.random() * speed * 0.75 + 10,
			(math.random() - 0.5) * speed
		)
		chunk.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
		Debris:AddItem(chunk, 1.4)
	end
end

local function spawnCarvedChunks(chunks: { Vector3 }, color: Color3, impactDir: Vector3)
	local pushDir = if impactDir.Magnitude > 0.01 then impactDir.Unit else Vector3.new(0, 1, 0)
	for _, pos in ipairs(chunks) do
		local chunk = Instance.new("Part")
		local s = 1.35 + math.random() * 0.55
		chunk.Size = Vector3.new(s, s, s)
		chunk.CFrame = CFrame.new(pos)
		chunk.Color = color
		chunk.Material = Enum.Material.SmoothPlastic
		chunk.CanCollide = false
		chunk.Parent = workspace

		local jitter = Vector3.new((math.random() - 0.5) * 26, 12 + math.random() * 18, (math.random() - 0.5) * 26)
		chunk.AssemblyLinearVelocity = pushDir * (22 + math.random() * 16) + jitter
		chunk.AssemblyAngularVelocity = Vector3.new(math.random(-11, 11), math.random(-11, 11), math.random(-11, 11))
		Debris:AddItem(chunk, 1.35)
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
		spawnPopSphere(fx.position, 1.2, 3.2, fx.color or Color3.new(1, 0.9, 0.4), 0.12)
	elseif kind == "Tracer" then
		spawnTracer(fx.fromPos, fx.toPos, fx.color or Color3.new(1, 1, 1), fx.thickness or 0.4)
	elseif kind == "Impact" then
		spawnPopSphere(fx.position, 0.8, 3.2, fx.color or Color3.new(1, 1, 1), 0.14)
	elseif kind == "WallCarve" then
		spawnPopSphere(fx.position, 1.4, 5.2, fx.color or Color3.new(1, 1, 1), 0.16)
		if typeof(fx.chunks) == "table" then
			spawnCarvedChunks(fx.chunks, fx.color or Color3.new(0.85, 0.85, 0.9), fx.direction or Vector3.new(0, 1, 0))
		end
	elseif kind == "Explosion" then
		local r = (fx.radius or 12) * 2
		spawnPopSphere(fx.position, 2.5, r, fx.color or Color3.fromRGB(255, 160, 60), 0.35)
		spawnDebrisBurst(fx.position, fx.color or Color3.fromRGB(255, 190, 80), 10, 45)
	elseif kind == "TankExplode" then
		spawnPopSphere(fx.position, 3.0, 18.0, fx.color or Color3.fromRGB(255, 120, 60), 0.42)
		spawnDebrisBurst(fx.position, fx.color or Color3.fromRGB(255, 180, 60), 14, 52)
		TankCamera.AddShake(0.6)
	elseif kind == "HitMarker" then
		LoadoutUI.FlashHitMarker()
	elseif kind == "Knockback" then
		if typeof(fx.impulse) == "Vector3" then
			TankController.ApplyExternalImpulse(fx.impulse)
			TankCamera.AddShake(0.35)
		end
	elseif kind == "ArenaReset" then
		LoadoutUI.ShowToast("ARENA RESET — NEW WALLS!", Color3.fromRGB(110, 220, 255))
	elseif kind == "LevelUp" then
		LoadoutUI.ShowToast("LEVEL UP! LVL " .. tostring(fx.level), Color3.fromRGB(255, 218, 72))
	end
end)

RunService.RenderStepped:Connect(function(dt)
	TankController.Step(dt)
	LoadoutUI.UpdateHUD()
end)
