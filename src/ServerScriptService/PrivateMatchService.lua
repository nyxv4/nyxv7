--!strict
-- Private matches: a host creates a lobby code; friends join by code and are
-- placed on the Away side of the arena pitch. The host starts the arena
-- match normally — joined players count as real contestants.
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local PrivateMatchService = {}

local MAX_AWAY = 4
local lobbies: { [string]: { Host: Player, Away: { Player } } } = {}

local function lobbyOf(player: Player)
	for _, lobby in lobbies do
		if lobby.Host == player or table.find(lobby.Away, player) then
			return lobby
		end
	end
	return nil
end

local function arenaSpot(side: number, index: number): Vector3
	-- side: +1 = Away (+X goal side), -1 = Home
	local A = Config.Arena
	return Vector3.new(A.CenterX + side * A.Length * 0.35, 4, (index - 2.5) * 10)
end

local function tp(player: Player, pos: Vector3)
	local c = player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	if h then
		h.CFrame = CFrame.new(pos)
		h.AssemblyLinearVelocity = Vector3.zero
	end
end

function PrivateMatchService.TeamOf(player: Player): string?
	local lobby = lobbyOf(player)
	if not lobby then
		return nil
	end
	return lobby.Host == player and "Home" or "Away"
end

function PrivateMatchService.IsIn(player: Player): boolean
	return lobbyOf(player) ~= nil
end

local CHARS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
local function makeCode(): string
	local code = ""
	for _ = 1, 5 do
		local i = math.random(#CHARS)
		code ..= string.sub(CHARS, i, i)
	end
	return lobbies[code] and makeCode() or code
end

function PrivateMatchService.Create(player: Player)
	if lobbyOf(player) then
		return { ok = false, reason = "Leave your current lobby first" }
	end
	local code = makeCode()
	lobbies[code] = { Host = player, Away = {} }
	tp(player, arenaSpot(-1, 2))
	return { ok = true, code = code }
end

function PrivateMatchService.Join(player: Player, code: any)
	code = typeof(code) == "string" and string.upper(code) or ""
	local lobby = lobbies[code]
	if not lobby then
		return { ok = false, reason = "No match with that code" }
	end
	if lobby.Host == player or table.find(lobby.Away, player) then
		return { ok = false, reason = "Already in this match" }
	end
	if #lobby.Away >= MAX_AWAY then
		return { ok = false, reason = "Match is full" }
	end
	if lobbyOf(player) then
		return { ok = false, reason = "Leave your current lobby first" }
	end
	table.insert(lobby.Away, player)
	tp(player, arenaSpot(1, #lobby.Away))
	return { ok = true, code = code }
end

function PrivateMatchService.Leave(player: Player)
	for code, lobby in lobbies do
		if lobby.Host == player then
			lobbies[code] = nil
			return
		end
		local i = table.find(lobby.Away, player)
		if i then
			table.remove(lobby.Away, i)
			return
		end
	end
end

Players.PlayerRemoving:Connect(PrivateMatchService.Leave)

return PrivateMatchService
