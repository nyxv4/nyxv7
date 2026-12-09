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
local AIService = require(ServerScriptService.AIService)
local ActionService = require(ServerScriptService.ActionService)
local StatsService = require(ServerScriptService.StatsService)
local ArenaMatchService = require(ServerScriptService.ArenaMatchService)
local TrainingService = require(ServerScriptService.TrainingService)
local SkillService = require(ServerScriptService.SkillService)
local BattlePassService = require(ServerScriptService.BattlePassService)
local ShopService = require(ServerScriptService.ShopService)
local QuestService = require(ServerScriptService.QuestService)
local PrivateMatchService = require(ServerScriptService.PrivateMatchService)

local function modeBusy()
	return MatchService.GetActiveMatch() ~= nil
		or DuelService.IsActive()
		or PenaltyService.IsActive()
		or ArenaMatchService.IsActive()
		or TrainingService.IsActive()
end

-- Build the pitch once so it exists even outside matches.
local pitch = StadiumService.Build()
local entities = pitch:FindFirstChild("Entities")
BallService.Init(entities or pitch)
ActionService.Init()

-- The ball's control loop considers AI bots as contestants and asks the
-- active mode which team each player is on.
BallService.SetContestantSource(function()
	local list = {}
	for _, b in ipairs(AIService.GetBots()) do
		table.insert(list, { pos = b.root.Position, team = b.team, userId = 0 })
	end
	return list
end)
BallService.SetTeamProvider(function(player)
	if DuelService.IsActive() then
		return DuelService.TeamOf(player)
	end
	local privateTeam = PrivateMatchService.TeamOf(player)
	if privateTeam then
		return privateTeam
	end
	return "Home"
end)
BallService.SetStatsProvider(StatsService.Stat)

PlayerDataService.Init()
StatsService.Init()
SkillService.Init()
ShopService.Init()

local function onPlayerAdded(player)
	task.spawn(function()
		PlayerDataService.Load(player)
		StatsService.InitPlayer(player)
		SkillService.EnsurePlayer(player)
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

Remotes.Get("StartMatch").OnServerInvoke = function(player, mode, diff)
	-- One shared ball: never run two world modes at once.
	mode = tostring(mode)
	if ArenaMatchService.IsActive() then
		return { ok = false, reason = "Another game mode is already in progress" }
	end
	if mode == "5v5" or mode == "1v1gk" then
		if modeBusy() then
			return { ok = false, reason = "Another game mode is already in progress" }
		end
		return ArenaMatchService.Start(player, mode, tostring(diff or "Medium"))
	end
	if DuelService.IsActive() or PenaltyService.IsActive() or TrainingService.IsActive() then
		return { ok = false, reason = "Another game mode is already in progress" }
	end
	return MatchService.Start(player, mode, tostring(diff or "Medium"))
end

Remotes.Get("LeaveMatch").OnServerEvent:Connect(function(player)
	MatchService.PlayerLeave(player)
	ArenaMatchService.PlayerLeave(player)
	TrainingService.Stop(player)
end)

Remotes.Get("KickBall").OnServerEvent:Connect(function(player, direction)
	MatchService.HandleKick(player, direction)
end)

-- ===== Stage 2 remotes =====
Remotes.Get("StartDuelAI").OnServerInvoke = function(player, diff)
	if modeBusy() then
		return { ok = false, reason = "Another game mode is already in progress" }
	end
	return DuelService.Start(player, nil, tostring(diff))
end

Remotes.Get("RequestQueue").OnServerInvoke = function(player)
	if modeBusy() then
		return { ok = false, reason = "Another game mode is already in progress" }
	end
	return MatchmakingService.Request(player)
end

Remotes.Get("LeaveQueue").OnServerEvent:Connect(function(player)
	MatchmakingService.Leave(player)
end)

Remotes.Get("PenaltyStart").OnServerInvoke = function(player, role)
	if modeBusy() then
		return { ok = false, reason = "Another game mode is already in progress" }
	end
	return PenaltyService.Start(player, tostring(role))
end

-- ===== Phase 3: training =====
Remotes.Get("Training").OnServerInvoke = function(player, drill)
	if modeBusy() then
		return { ok = false, reason = "Another game mode is already in progress" }
	end
	return TrainingService.Start(player, tostring(drill))
end

Remotes.Get("TrainingAction").OnServerEvent:Connect(function(player, action)
	TrainingService.Action(player, tostring(action))
end)

-- Keybinds: validate against the known action list and real input names,
-- then persist with the rest of the player's data.
local VALID_ACTIONS = {}
for action in pairs(require(ReplicatedStorage.Config).Controls.Keyboard) do
	VALID_ACTIONS[action] = true
end
local function validInputName(name)
	if name == "MouseLeft" or name == "MouseRight" then
		return true
	end
	return typeof(name) == "string" and pcall(function()
		return Enum.KeyCode[name]
	end)
end

Remotes.Get("SetKeybinds").OnServerEvent:Connect(function(player, binds)
	local data = PlayerDataService.Get(player)
	if not (data and typeof(binds) == "table") then
		return
	end
	local clean = {}
	for action, key in pairs(binds) do
		if VALID_ACTIONS[action] and validInputName(key) then
			clean[action] = key
		end
	end
	data.Keybinds = clean
end)

Remotes.Get("SetPosition").OnServerEvent:Connect(function(player, pos)
	if typeof(pos) == "string" then
		StatsService.SetPosition(player, pos)
	end
end)

-- ===== Phase 4: skills =====
Remotes.Get("EquipSkills").OnServerInvoke = function(player, cat, ids)
	return SkillService.Equip(player, tostring(cat), ids)
end

Remotes.Get("EquipCosmetic").OnServerEvent:Connect(function(player, kind, id)
	kind = tostring(kind or "")
	id = tostring(id or "")
	if kind ~= "Celebration" then
		return
	end
	local data = PlayerDataService.Get(player)
	if not data then
		return
	end
	data.Equipped = data.Equipped or {}
	if id == "" or id == "default" then
		data.Equipped[kind] = nil
		return
	end
	if data.Owned and data.Owned[id] then
		data.Equipped[kind] = id
	end
end)

-- ===== Phase 5: battle pass =====
Remotes.Get("ClaimBPReward").OnServerInvoke = function(player, level, track)
	return BattlePassService.Claim(player, tonumber(level), tostring(track))
end

-- ===== Phase 6: quests + private matches =====
Remotes.Get("ClaimQuest").OnServerInvoke = function(player, id)
	return QuestService.Claim(player, tostring(id))
end
Remotes.Get("QuestState").OnServerInvoke = function(player)
	return QuestService.State(player)
end
Remotes.Get("CreatePrivate").OnServerInvoke = function(player)
	if modeBusy() then
		return { ok = false, reason = "A match is already running" }
	end
	return PrivateMatchService.Create(player)
end
Remotes.Get("JoinPrivate").OnServerInvoke = function(player, code)
	if modeBusy() then
		return { ok = false, reason = "A match is already running" }
	end
	return PrivateMatchService.Join(player, code)
end

-- AFK handling: players idle > 3 minutes are pulled out of active modes and
-- flagged so the UI/scoreboard can mark them.
task.spawn(function()
	while true do
		task.wait(30)
		for _, player in Players:GetPlayers() do
			local idle = os.clock() - ActionService.LastActivity(player)
			if idle > 180 then
				player:SetAttribute("AFK", true)
				MatchService.PlayerLeave(player)
				ArenaMatchService.PlayerLeave(player)
				TrainingService.Stop(player)
				DuelService.PlayerLeave(player)
				PrivateMatchService.Leave(player)
			else
				player:SetAttribute("AFK", false)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	MatchService.PlayerLeave(player)
	DuelService.PlayerLeave(player)
	PenaltyService.PlayerLeave(player)
	ArenaMatchService.PlayerLeave(player)
	TrainingService.Stop(player)
end)

print("[FootballGame] Server ready")
