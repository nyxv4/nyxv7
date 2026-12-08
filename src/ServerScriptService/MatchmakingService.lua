-- 1v1 real-player matchmaking queue (server-authoritative).
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.RemoteDefs)

local DuelService = require(script.Parent.DuelService)
local MatchmakingService = {}

local queue = {} -- array of players
local inQueue = {} -- [player] = true

local function removeFromQueue(player)
	inQueue[player] = nil
	for i, p in ipairs(queue) do
		if p == player then table.remove(queue, i) break end
	end
end

function MatchmakingService.Request(player)
	if inQueue[player] then
		return { ok = false, reason = "Already searching" }
	end
	if DuelService.IsActive() then
		return { ok = false, reason = "A duel is already in progress" }
	end
	inQueue[player] = true
	table.insert(queue, player)
	Remotes.Get("Notify"):FireClient(player, "Searching for an opponent...")

	if #queue >= 2 then
		local a, b = queue[1], queue[2]
		removeFromQueue(a); removeFromQueue(b)
		local res = DuelService.Start(a, b)
		if res.ok then
			Remotes.Get("Notify"):FireClient(a, "Match found! Duel vs " .. b.DisplayName)
			Remotes.Get("Notify"):FireClient(b, "Match found! Duel vs " .. a.DisplayName)
			return { ok = true, matched = true, opponent = b.DisplayName }
		end
	end
	return { ok = true, searching = true }
end

function MatchmakingService.Leave(player)
	removeFromQueue(player)
end

function MatchmakingService.Remove(player)
	removeFromQueue(player)
	DuelService.PlayerLeave(player)
end

Players.PlayerRemoving:Connect(MatchmakingService.Remove)

return MatchmakingService
