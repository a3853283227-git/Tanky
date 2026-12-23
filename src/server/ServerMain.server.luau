--!strict
-- ServerMain.server.luau: Boots all server systems in deterministic order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

-- Ensure RemoteEvents exist first
require(Shared.Remotes)

local ArenaManager = require(script.Parent.ArenaManager)
local TankManager = require(script.Parent.TankManager)
local CombatManager = require(script.Parent.CombatManager)
local BotManager = require(script.Parent.BotManager)

ArenaManager.Init()
TankManager.Init()
CombatManager.Init()
BotManager.Init()

print("[Trade-off] Server started: Arena, Fighters, Combat & Bots active.")
