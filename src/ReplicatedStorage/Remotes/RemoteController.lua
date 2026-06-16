--!strict
-- RemoteController.lua
-- Creates all RemoteEvent instances at startup.
-- Both server and client call this module; Instance creation is idempotent
-- because ReplicatedStorage is shared.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RemoteNames = require(script.Parent.RemoteNames)

local RemotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if not RemotesFolder then
	RemotesFolder = Instance.new("Folder")
	RemotesFolder.Name = "Remotes"
	RemotesFolder.Parent = ReplicatedStorage
end

local RemoteFolder: Folder = RemotesFolder :: Folder

local cache: { [string]: RemoteEvent } = {}

local function getOrCreateRemote(name: string): RemoteEvent
	local existing = RemoteFolder:FindFirstChild(name)
	if existing then
		return existing :: RemoteEvent
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = RemoteFolder
	cache[name] = remote
	return remote
end

local RemoteController = {
	RemotesFolder = RemoteFolder,
	cache = cache,

	Get = getOrCreateRemote,

	Init = function(): ()
		for _, name: string in RemoteNames do
			getOrCreateRemote(name)
		end
	end,
}

return RemoteController
