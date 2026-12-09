-- ===== services, remotes, player =====
local function genericService(name)
	return newInstance(name)
end

local playerGui = newInstance("PlayerGui")
local player = newInstance("Player")
player._store.UserId = 1
player._store.Name = "TestPlayer"
player._store.DisplayName = "TestPlayer"
player._store.Character = nil
player._store.CharacterAdded = signal()
player._store.PlayerGui = playerGui
player._store.WaitForChild = function(_, name)
	if name == "PlayerGui" then return playerGui end
	return nil
end

local camera = newInstance("Camera")
camera._store.ViewportSize = { X = 1600, Y = 900 }
camera._store.CFrame = CFrame.new()

workspace = newInstance("Workspace")
workspace._store.CurrentCamera = camera

local services = {}
local function svc(name)
	if not services[name] then services[name] = genericService(name) end
	return services[name]
end

local players = svc("Players")
players._store.LocalPlayer = player
players._store.PlayerAdded = signal()
players._store.PlayerRemoving = signal()
players._store.GetPlayers = function() return { player } end

local runService = svc("RunService")
runService._store.Heartbeat = signal()
runService._store.RenderStepped = signal()
runService._store.Stepped = signal()
runService._store.PreSimulation = signal()
runService._store.BindToRenderStep = function() end
runService._store.UnbindFromRenderStep = function() end

local uis = svc("UserInputService")
uis._store.InputBegan = signal()
uis._store.InputEnded = signal()
uis._store.InputChanged = signal()
uis._store.TouchEnabled = false
uis._store.MouseEnabled = true
uis._store.GetMouseLocation = function() return Vector2.new(400, 300) end

local rs = svc("ReplicatedStorage")
local remotesFolder = newInstance("Folder")
remotesFolder._store.Name = "Remotes"

local invokeResults = {
	GetPlayerData = { Level = 1, XP = 0, XPToNext = 90, MaxLevel = 100, Diamonds = 0,
		TutorialChoice = "no", TutorialDone = true, Keybinds = {}, Position = "ST",
		Stats6 = {}, OVR = 60, Stats = {}, Skills = { Unlocked = {}, Equipped = {} },
		PremiumPass = false, ClaimedBP = {}, Owned = {} },
	StartMatch = { ok = true }, RequestQueue = { ok = true }, PenaltyStart = { ok = true },
	Training = { ok = true }, EquipSkills = { ok = true }, ClaimBPReward = { ok = true },
	ClaimQuest = { ok = true }, CreatePrivate = { ok = true, code = "TEST" },
	JoinPrivate = { ok = true }, QuestState = { quests = {} },
}
local remoteCache = {}
local function remoteFor(name)
	if not remoteCache[name] then
		local r = newInstance("Remote" .. name)
		r._store.Name = name
		r._store.OnClientEvent = signal()
		r._store.OnServerEvent = signal()
		r._store.FireServer = function() end
		r._store.FireClient = function() end
		r._store.FireAllClients = function() end
		r._store.InvokeServer = function() return invokeResults[name] end
		r._store.InvokeClient = function() end
		remoteCache[name] = r
	end
	return remoteCache[name]
end
remotesFolder._store.GetChildren = function() return {} end
rs._store.WaitForChild = function(_, name)
	if name == "Remotes" then return remotesFolder end
	return nil
end
rs._store.Remotes = remotesFolder

game = {
	GetService = function(_, name)
		if name == "Workspace" then return workspace end
		if name == "Players" then return players end
		if name == "RunService" then return runService end
		if name == "UserInputService" then return uis end
		if name == "ReplicatedStorage" then return rs end
		return svc(name)
	end,
	IsLoaded = function() return true end,
	Loaded = { Wait = function() end },
	BindToClose = function() end,
	PlaceId = 0, GameId = 0, JobId = "mock", Workspace = workspace, ReplicatedStorage = rs,
}

script = { Parent = newInstance("StarterPlayerScripts") }
