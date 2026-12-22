--!strict
-- Remotes.luau: Central RemoteEvents between client and server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "TankyRemotes"
local REMOTE_NAMES = {
	"Fire",
	"UpdateAim",
	"UpdateLoadout",
	"MeleeAction",
	"EffectFX",
	"PlayerState",
	"AdminAction",
}

local Remotes = {}

local function getOrCreateFolder(): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			return existing
		end
		local folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
		for _, name in ipairs(REMOTE_NAMES) do
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
		end
		return folder
	else
		return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	end
end

local folder = getOrCreateFolder()

function Remotes.Get(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
