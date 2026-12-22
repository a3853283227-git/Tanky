--!strict
-- Main.client.luau: Start client-camera, tankbesturing, loadout-UI en arcade visuele effecten.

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
		spawnPopSphere(fx.position, 1.2, 3.2, fx.color or Color3.new(1, 0.9, 0.4), 0.14)
	elseif kind == "Impact" then
		spawnPopSphere(fx.position, 0.8, 3.5, fx.color or Color3.new(1, 1, 1), 0.18)
	elseif kind == "BlockHit" then
		spawnDebrisBurst(fx.position, fx.color or Color3.new(0.8, 0.8, 0.8), 3, 22)
	elseif kind == "BlockBreak" then
		spawnPopSphere(fx.position, 2.0, 8.5, fx.color or Color3.new(1, 1, 1), 0.25)
		spawnDebrisBurst(fx.position, fx.color or Color3.new(0.85, 0.85, 0.9), 8, 36)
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
		LoadoutUI.ShowToast("ARENA RESET — NIEUWE MUREN!", Color3.fromRGB(110, 220, 255))
	elseif kind == "LevelUp" then
		LoadoutUI.ShowToast("LEVEL UP! LVL " .. tostring(fx.level), Color3.fromRGB(255, 218, 72))
	end
end)

RunService.RenderStepped:Connect(function(dt)
	TankController.Step(dt)
	LoadoutUI.UpdateHUD()
end)
