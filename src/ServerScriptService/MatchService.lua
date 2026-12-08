-- Match orchestration: kickoff, halves, goals, timer, scoreboard, rewards.
-- Currently supports a single shared 11v11 pitch (Stage 1).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local StadiumService = require(script.Parent.StadiumService)
local BallService = require(script.Parent.BallService)
local AIService = require(script.Parent.AIService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)

local MatchService = {}

local P = Config.Pitch
local L, W = P.Length, P.Width

local match = nil -- { Mode, Phase, PhaseTimer, Home, Away, TimeLeft, Half, Player, PlayerGoals, LoopConn }

local function pitchFolder()
	return workspace:FindFirstChild("MatchPitch")
end

local function broadcastState()
	if not match then
		Remotes.Get("MatchState"):FireAllClients({ Active = false })
		return
	end
	Remotes.Get("MatchState"):FireAllClients({
		Active = true,
		Mode = match.Mode,
		Phase = match.Phase,
		Home = match.Home,
		Away = match.Away,
		TimeLeft = math.max(0, math.ceil(match.TimeLeft)),
		Half = match.Half,
	})
end

local function notifyAll(text)
	Remotes.Get("Notify"):FireAllClients(text)
end

local function teleportCharacter(player, position)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then
		hrp.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end

local function resetToKickoff()
	-- Everyone returns to their formation spot, ball to the centre.
	AIService.ResetPositions()
	if match and match.Player then
		local spot = Config.FormationWorld("ATT", 2, "Home")
		teleportCharacter(match.Player, spot + Vector3.new(-6, 0, 0))
	end
	BallService.ResetTo(Vector3.new(0, 3, 0))
end

local function endMatch()
	if not match then
		return
	end
	local m = match
	match = nil

	AIService.Clear()
	BallService.ResetTo(Vector3.new(0, 3, 0))

	-- Final state so clients can show the result, then deactivate.
	Remotes.Get("MatchState"):FireAllClients({
		Active = true,
		Mode = m.Mode,
		Phase = "FullTime",
		Home = m.Home,
		Away = m.Away,
		TimeLeft = 0,
		Half = m.Half,
	})

	local player = m.Player
	if player and player.Parent then
		local result = "draw"
		if m.Home > m.Away then result = "win"
		elseif m.Home < m.Away then result = "loss" end

		local data = PlayerDataService.Get(player)
		if data then
			data.Stats.Matches += 1
			if result == "win" then
				data.Stats.Wins += 1
			elseif result == "loss" then
				data.Stats.Losses += 1
			end
			data.Stats.Goals += m.PlayerGoals or 0
		end

		ProgressionService.AddXP(player, Config.XP.MatchParticipation + (result == "win" and Config.XP.MatchWin or result == "loss" and Config.XP.MatchLoss or 0))
		ProgressionService.AddXP(player, (m.PlayerGoals or 0) * Config.XP.Goal)
		ProgressionService.AddDiamonds(player, result == "win" and Config.Diamonds.MatchWin or result == "loss" and Config.Diamonds.MatchLoss or Config.Diamonds.MatchDraw)
		ProgressionService.RefreshLeaderstats(player)

		notifyAll(player.Name .. " finished the match " .. m.Home .. "-" .. m.Away .. " (" .. result .. ")")

		task.delay(P.FullTimePause, function()
			if match == nil then
				broadcastState()
			end
			-- Return the player to the spawn area
			local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
			if spawn then
				teleportCharacter(player, spawn.Position + Vector3.new(0, 4, 0))
			end
		end)
	end
end

function MatchService.OnGoal(team)
	if not match or match.Phase ~= "Play" then
		return
	end
	if team == "Home" then
		match.Home += 1
	else
		match.Away += 1
	end

	-- Credit the last kicker if it was the human player
	local ball = BallService.GetBall()
	if ball and match.Player then
		local kickerId = ball:GetAttribute("LastKickerUserId") or 0
		if kickerId == match.Player.UserId then
			match.PlayerGoals = (match.PlayerGoals or 0) + 1
			local data = PlayerDataService.Get(match.Player)
			if data then
				data.Stats.Goals += 1
			end
			ProgressionService.AddXP(match.Player, Config.XP.Goal)
		end
	end

	match.Phase = "GoalPause"
	match.PhaseTimer = P.GoalPause
	notifyAll("GOAL! " .. match.Home .. " - " .. match.Away)
	broadcastState()
end

local function update(dt)
	if not match then
		return
	end
	local m = match
	local ball = BallService.GetBall()

	-- Ball out of bounds -> reset to centre (simple; corner kicks come later)
	if ball and m.Phase == "Play" then
		local bp = ball.Position
		if math.abs(bp.X) > L / 2 + P.GoalDepth + 8
			or math.abs(bp.Z) > W / 2 + 10
			or bp.Y < -15
		then
			BallService.ResetTo(Vector3.new(0, 3, 0))
		end
	end

	-- Possession attribution (nearest entity within range)
	possessionTimer -= dt
	if possessionTimer <= 0 and ball then
		possessionTimer = 0.2
		local bp = ball.Position
		if bp.Y < 12 then
			local bestTeam, bestDist, bestUserId = "", math.huge, 0
			for _, b in ipairs(AIService.GetBots()) do
				local d = (b.root.Position - bp).Magnitude
				if d < bestDist then
					bestDist = d
					bestTeam = b.team
					bestUserId = 0
				end
			end
			if m.Player and m.Player.Character then
				local hrp = m.Player.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					local d = (hrp.Position - bp).Magnitude
					if d < bestDist then
						bestDist = d
						bestTeam = "Home"
						bestUserId = m.Player.UserId
					end
				end
			end
			if bestDist < 7 then
				ball:SetAttribute("PossessionTeam", bestTeam)
				ball:SetAttribute("PossessionUserId", bestUserId)
			end
		end
	end

	-- Phase timers
	if m.Phase == "Halftime" then
		m.PhaseTimer -= dt
		if m.PhaseTimer <= 0 then
			m.Half += 1
			m.TimeLeft = P.HalfLengthSeconds
			resetToKickoff()
			m.Phase = "Kickoff"
			m.PhaseTimer = P.KickoffFreeze
			broadcastState()
		end
	elseif m.Phase == "Kickoff" then
		m.PhaseTimer -= dt
		if m.PhaseTimer <= 0 then
			m.Phase = "Play"
			broadcastState()
		end
	elseif m.Phase == "GoalPause" then
		m.PhaseTimer -= dt
		if m.PhaseTimer <= 0 then
			resetToKickoff()
			m.Phase = "Kickoff"
			m.PhaseTimer = P.KickoffFreeze
			broadcastState()
		end
	elseif m.Phase == "Play" then
		m.TimeLeft -= dt
		if m.TimeLeft <= 0 then
			if m.Half < P.Halves then
				m.Phase = "Halftime"
				m.PhaseTimer = P.HalftimeBreak
				AIService.ResetPositions()
				notifyAll("HALF TIME")
				broadcastState()
			else
				m.Phase = "FullTime"
				broadcastState()
				endMatch()
				return
			end
		end
		-- Kickoff freeze counts down inside Play? No: Kickoff is its own phase.
	end
end

local possessionTimer = 0
local loopConn = nil

local function ensureLoop()
	if not loopConn then
		loopConn = RunService.Heartbeat:Connect(update)
	end
end

local function stopLoop()
	if loopConn then
		loopConn:Disconnect()
		loopConn = nil
	end
end

-- Called by goal sensors in StadiumService.
StadiumService.OnGoal = function(team)
	MatchService.OnGoal(team)
end

function MatchService.Start(player, mode)
	if match then
		return { ok = false, reason = "A match is already in progress" }
	end
	if mode ~= "11v11" then
		return { ok = false, reason = "This mode is coming in a later stage" }
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return { ok = false, reason = "Your character is not ready yet" }
	end

	-- World should already exist (Main builds it), but be safe.
	if not pitchFolder() then
		StadiumService.Build()
	end
	if not BallService.GetBall() then
		BallService.Init(pitchFolder())
	end

	AIService.Init(pitchFolder())
	AIService.SpawnAll()

	match = {
		Mode = mode,
		Phase = "Kickoff",
		PhaseTimer = P.KickoffFreeze,
		Home = 0,
		Away = 0,
		TimeLeft = P.HalfLengthSeconds,
		Half = 1,
		Player = player,
		PlayerGoals = 0,
	}

	-- Player takes the Home striker slot
	teleportCharacter(player, Config.FormationWorld("ATT", 2, "Home") + Vector3.new(-8, 0, 0))
	resetToKickoff()

	ensureLoop()
	broadcastState()
	notifyAll(player.Name .. " kicked off an 11v11 match!")
	return { ok = true }
end

-- Server-authoritative kick handling (also used outside matches for free kicks).
local lastPlayerKick = {}
function MatchService.HandleKick(player, direction)
	local ball = BallService.GetBall()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (ball and hrp) then
		return
	end
	if ball.Position.Y > 14 then
		return
	end
	if (hrp.Position - ball.Position).Magnitude > Config.Kick.Range + 4 then
		return
	end
	local now = os.clock()
	if lastPlayerKick[player] and now - lastPlayerKick[player] < Config.Kick.Cooldown then
		return
	end
	lastPlayerKick[player] = now

	local team = (match and match.Player == player) and "Home" or ""
	BallService.Kick(direction, Config.Kick.Power, { UserId = player.UserId, Team = team })
end

function MatchService.PlayerLeave(player)
	if not match or match.Player ~= player then
		return
	end
	-- Forfeit: other team wins
	if match.Home >= match.Away then
		match.Away += 1
	else
		match.Home += 1
	end
	notifyAll(player.Name .. " left the match. Away wins " .. match.Home .. "-" .. match.Away)
	endMatch()
end

function MatchService.GetActiveMatch()
	return match
end

return MatchService
