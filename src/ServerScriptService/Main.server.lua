-- Server bootstrap: builds the world, loads data, wires remotes.
local Players = game:GetService("Players")

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.RemoteDefs)

local PlayerDataService = require(ServerScriptService.PlayerDataService)
local ProgressionService = require(ServerScriptService.ProgressionService)
local StadiumService = require(ServerScriptService.StadiumService)
local BallService = require(ServerScriptService.BallService)
local MatchService = require(ServerScriptService.MatchService)
local DuelService = require(ServerScriptService.DuelService)
local MatchmakingService = require(ServerScriptService.MatchmakingService)
local PenaltyService = require(ServerScriptService.PenaltyService)

-- Build the pitch once so it exists even outside matches.
local pitch = StadiumService.Build()
local entities = pitch:FindFirstChild("Entities")
BallService.Init(entities or pitch)

PlayerDataService.Init()

local function onPlayerAdded(player)
	task.spawn(function()
		PlayerDataService.Load(player)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

-- Autosave loop
task.spawn(function()
	while true do
		task.wait(120)
		PlayerDataService.SaveAll()
	end
end)

-- ===== Remote handlers =====

Remotes.Get("GetPlayerData").OnServerInvoke = function(player)
	if not PlayerDataService.Get(player) then
		PlayerDataService.Load(player)
	end
	return ProgressionService.GetSnapshot(player)
end

Remotes.Get("SetTutorial").OnServerEvent:Connect(function(player, action, value)
	if action == "choice" then
		ProgressionService.SetTutorialChoice(player, value)
	elseif action == "complete" then
		ProgressionService.SetTutorialDone(player)
	end
end)

Remotes.Get("TutorialProgress").OnServerEvent:Connect(function(player, step)
	-- Framework for tutorial step tracking / rewards (Stage content TBD).
	-- Validate step numbers here when real tutorial content is added.
end)

Remotes.Get("StartMatch").OnServerInvoke = function(player, mode)
	return MatchService.Start(player, tostring(mode))
end

Remotes.Get("LeaveMatch").OnServerEvent:Connect(function(player)
	MatchService.PlayerLeave(player)
end)

Remotes.Get("KickBall").OnServerEvent:Connect(function(player, direction)
	MatchService.HandleKick(player, direction)
end)

-- ===== Stage 2 remotes =====
Remotes.Get("StartDuelAI").OnServerInvoke = function(player, diff)
	return DuelService.Start(player, nil, tostring(diff))
end

Remotes.Get("RequestQueue").OnServerInvoke = function(player)
	return MatchmakingService.Request(player)
end

Remotes.Get("LeaveQueue").OnServerEvent:Connect(function(player)
	MatchmakingService.Leave(player)
end)

Remotes.Get("PenaltyStart").OnServerInvoke = function(player, role)
	return PenaltyService.Start(player, tostring(role))
end

Players.PlayerRemoving:Connect(function(player)
	MatchService.PlayerLeave(player)
	DuelService.PlayerLeave(player)
	PenaltyService.PlayerLeave(player)
end)

print("[FootballGame] Server ready")
