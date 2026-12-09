--!strict
-- Player ratings: position -> six stats -> OVR. Stats feed gameplay via
-- Config.Curves and are mirrored to player attributes for the client.
-- OVR-ups (+1 OVR, 1-6 stats up 1-2) come only from battle pass levels and
-- win milestones — never purchasable.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local PlayerDataService = require(script.Parent.PlayerDataService)

local StatsService = {}

local DEFAULT_POSITION = "ST"

local function posInfo(pos: string)
	return Config.Positions[pos] or Config.Positions[DEFAULT_POSITION]
end

local function isKeeper(pos: string): boolean
	return posInfo(pos).keeper == true
end

local function statKeys(pos: string): { string }
	return isKeeper(pos) and Config.KeeperStats or Config.OutfieldStats
end

local function weightedOverall(stats: { [string]: number }, pos: string): number
	local info = posInfo(pos)
	local sum = 0
	for stat, w in info.ovr do
		sum += (stats[stat] or 0) * w
	end
	return math.clamp(math.floor(sum + 0.5), 1, Config.MaxOVR)
end

local function staminaTick(player: Player, dt: number)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local max = player:GetAttribute("MaxStamina") or 100
	local stamina = player:GetAttribute("Stamina") or max
	local stance = player:GetAttribute("Stance")
	local exhausted = player:GetAttribute("Exhausted") == true
	local phy = StatsService.Stat(player, "PHY") or 60

	if stance == "Sprint" and not exhausted then
		stamina -= Config.Curves.StaminaDrain(phy) * (player:GetAttribute("StaminaDrainMult") or 1) * dt
	else
		stamina += Config.Curves.StaminaRegen(phy) * dt
	end
	stamina = math.clamp(stamina, 0, max)

	if stamina <= 0.5 and not exhausted then
		-- Sprint is cut off until the player recovers past the threshold.
		player:SetAttribute("Exhausted", true)
		player:SetAttribute("Stance", "")
		if hum then
			hum.WalkSpeed = Config.Movement.Walk
		end
	elseif exhausted and stamina > 15 then
		player:SetAttribute("Exhausted", false)
	end
	player:SetAttribute("Stamina", math.floor(stamina + 0.5))
end

-- ---------- public API ----------

function StatsService.Stat(player: Player, name: string): number?
	local data = PlayerDataService.Get(player)
	local s = data and data.Stats6
	if s then
		return s[name]
	end
	return nil
end

function StatsService.Position(player: Player): string
	local data = PlayerDataService.Get(player)
	return (data and data.Position) or DEFAULT_POSITION
end

function StatsService.Overall(player: Player): number
	local data = PlayerDataService.Get(player)
	return (data and data.OVR) or weightedOverall({}, DEFAULT_POSITION)
end

function StatsService.IsKeeper(player: Player): boolean
	return isKeeper(StatsService.Position(player))
end

-- Mirror the rating onto attributes so clients/kit can read it.
function StatsService.SyncAttributes(player: Player)
	local data = PlayerDataService.Get(player)
	if not data then
		return
	end
	player:SetAttribute("Position", data.Position)
	player:SetAttribute("OVR", data.OVR)
	for stat, v in data.Stats6 do
		player:SetAttribute(stat, v)
	end
	local max = Config.Curves.MaxStamina(data.Stats6.PHY or data.Stats6.SPD or 60)
	player:SetAttribute("MaxStamina", math.floor(max + 0.5))
	if player:GetAttribute("Stamina") == nil then
		player:SetAttribute("Stamina", math.floor(max + 0.5))
	end
end

function StatsService.SetPosition(player: Player, pos: string): boolean
	if not Config.Positions[pos] then
		return false
	end
	local data = PlayerDataService.Get(player)
	if not data then
		return false
	end
	if data.Position ~= pos then
		data.Position = pos
		-- Re-rate from the position template when the player had no stats
		-- yet; afterwards stats persist across position changes.
		if not data.Stats6 then
			data.Stats6 = table.clone(posInfo(pos).base)
		end
		data.OVR = weightedOverall(data.Stats6, pos)
		StatsService.SyncAttributes(player)
	end
	return true
end

-- Called after a player data load: ensure the rating exists.
function StatsService.InitPlayer(player: Player)
	local data = PlayerDataService.Get(player)
	if not data then
		return
	end
	if not Config.Positions[data.Position or ""] then
		data.Position = DEFAULT_POSITION
	end
	if type(data.Stats6) ~= "table" then
		data.Stats6 = table.clone(posInfo(data.Position).base)
	end
	if type(data.OVR) ~= "number" then
		data.OVR = weightedOverall(data.Stats6, data.Position)
	end
	player:SetAttribute("Stamina", nil)
	player:SetAttribute("Exhausted", false)
	StatsService.SyncAttributes(player)
end

local function pickCount(): number
	local roll = math.random() * 100
	local acc = 0
	for _, e in Config.Ovr.StatCounts do
		acc += e.w
		if roll <= acc then
			return e.n
		end
	end
	return 1
end

-- Raise OVR by exactly 1 and 1-6 stats by 1-2, weighted to the position.
-- Only reachable through battle-pass levels and win milestones.
function StatsService.OvrUp(player: Player, reason: string)
	local data = PlayerDataService.Get(player)
	if not data or (data.OVR or 0) >= Config.MaxOVR then
		return false
	end
	local keys = statKeys(data.Position)
	local info = posInfo(data.Position)

	-- Weighted sample without replacement, count = pickCount().
	local pool = {}
	for _, k in keys do
		table.insert(pool, { k = k, w = info.ovr[k] or 0.05 })
	end
	local raised = {}
	for _ = 1, math.min(pickCount(), #pool) do
		local total = 0
		for _, e in pool do
			total += e.w
		end
		local roll = math.random() * total
		local acc = 0
		local pick = 1
		for i, e in pool do
			acc += e.w
			if roll <= acc then
				pick = i
				break
			end
		end
		table.insert(raised, pool[pick].k)
		table.remove(pool, pick)
	end

	for _, k in raised do
		local gain = math.random() < Config.Ovr.PlusTwoChance and 2 or 1
		data.Stats6[k] = math.min(Config.MaxStat, (data.Stats6[k] or 0) + gain)
	end
	data.OVR = math.min(Config.MaxOVR, data.OVR + 1)

	StatsService.SyncAttributes(player)
	Remotes.Get("Notify"):FireClient(player, `OVR UP! {data.OVR - 1} → {data.OVR} ({reason})`)
	Remotes.Get("CardReveal"):FireClient(player, {
		OVR = data.OVR,
		Position = data.Position,
		Stats = data.Stats6,
		Raised = raised,
	})
	return true
end

-- Result logging per AI difficulty so tuning targets can be checked
-- against real matches (treated as unverified until real data exists).
function StatsService.LogResult(player: Player, difficulty: string, won: boolean)
	local data = PlayerDataService.Get(player)
	if not data then
		return
	end
	data.DifficultyLog = data.DifficultyLog or {}
	local entry = data.DifficultyLog[difficulty] or { Played = 0, Won = 0 }
	entry.Played += 1
	if won then
		entry.Won += 1
	end
	data.DifficultyLog[difficulty] = entry
	print(string.format("[AI] %s vs %s: %s (win rate %.0f%%, n=%d)",
		player.Name, difficulty, won and "WIN" or "LOSS",
		entry.Won / math.max(1, entry.Played) * 100, entry.Played))
end

-- Win milestones are the gameplay source of OVR-ups until the battle pass.
function StatsService.CheckWinMilestone(player: Player)
	local data = PlayerDataService.Get(player)
	if not data then
		return
	end
	data.WinMilestonesHit = data.WinMilestonesHit or {}
	local wins = data.Stats.Wins or 0
	for _, m in Config.Ovr.WinMilestones do
		if wins >= m and not data.WinMilestonesHit[m] then
			data.WinMilestonesHit[m] = true
			StatsService.OvrUp(player, `win milestone {m}`)
		end
	end
end

-- ---------- per-match event counters (post-match rating) ----------
local matchEvents = {} -- [player] = { Shots, Passes, Tackles, Saves, Skills, GoalsBase }

function StatsService.BeginMatch(player: Player)
	local data = PlayerDataService.Get(player)
	matchEvents[player] = {
		Shots = 0, Passes = 0, Tackles = 0, Saves = 0, Skills = 0,
		GoalsBase = data and data.Stats.Goals or 0,
	}
end

function StatsService.Record(player: Player, key: string)
	local m = matchEvents[player]
	if m then
		m[key] = (m[key] or 0) + 1
	end
end

function StatsService.MatchRating(player: Player): number?
	local m = matchEvents[player]
	local data = PlayerDataService.Get(player)
	if not (m and data) then
		return nil
	end
	local goals = math.max(0, (data.Stats.Goals or 0) - (m.GoalsBase or 0))
	local g = function(k) return m[k] or 0 end
	local score
	if StatsService.IsKeeper(player) then
		score = 6 + g("Saves") * 0.5 + g("Passes") * 0.05
	else
		score = 6 + goals * 1.2 + g("Shots") * 0.15 + g("Passes") * 0.06
			+ g("Tackles") * 0.1 + g("Skills") * 0.15
	end
	return math.clamp(math.floor(score * 10 + 0.5) / 10, 1, 10)
end

function StatsService.EndMatch(player: Player): number?
	local rating = StatsService.MatchRating(player)
	matchEvents[player] = nil
	return rating
end

Players.PlayerRemoving:Connect(function(player)
	matchEvents[player] = nil
end)

-- Stamina loop: sprint stance drains, everything else regens.
local staminaClock = 0
function StatsService.Init()
	RunService.Heartbeat:Connect(function(dt)
		staminaClock += dt
		if staminaClock < 0.15 then
			return
		end
		dt = staminaClock
		staminaClock = 0
		for _, player in Players:GetPlayers() do
			if PlayerDataService.Get(player) then
				staminaTick(player, dt)
			end
		end
	end)
end

return StatsService
