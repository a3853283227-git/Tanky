--!strict
-- ServerMain.server.luau: Start alle server-systemen in vaste volgorde.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

-- Zorg eerst dat alle RemoteEvents bestaan
require(Shared.Remotes)

local ArenaManager = require(script.Parent.ArenaManager)
local TankManager = require(script.Parent.TankManager)
local CombatManager = require(script.Parent.CombatManager)

ArenaManager.Init()
TankManager.Init()
CombatManager.Init()

print("[Tanky] Server gestart: Arena, Tanks & Combat actief.")
