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
local ActionService = require(script.Parent.ActionService)
local StatsService = require(script.Parent.StatsService)
local QuestService = require(script.Parent.QuestService)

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
		Scorer = match.Scorer or "",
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
	local player = m.Player
	local rating = player and StatsService.EndMatch(player) or nil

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
		Motm = (m.PlayerGoals or 0) > 0 and (player.Name .. " (" .. m.PlayerGoals .. ")") or "—",
		Scorer = m.Scorer or "",
		Rating = rating,
	})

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
		end

		ProgressionService.AddXP(player, Config.XP.MatchParticipation + (result == "win" and Config.XP.MatchWin or result == "loss" and Config.XP.MatchLoss or 0))
		ProgressionService.AddXP(player, (m.PlayerGoals or 0) * Config.XP.Goal)
		ProgressionService.AddDiamonds(player, result == "win" and Config.Diamonds.MatchWin or result == "loss" and Config.Diamonds.MatchLoss or Config.Diamonds.MatchDraw)
		ProgressionService.RefreshLeaderstats(player)
		if result == "win" then
			StatsService.CheckWinMilestone(player)
		end
		StatsService.LogResult(player, m.Diff or "Medium", result == "win")
		QuestService.Progress(player, "play", 1)
		QuestService.Progress(player, "goals", m.PlayerGoals or 0)
		if result == "win" then
			QuestService.Progress(player, "win", 1)
		end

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
	if not match or (match.Phase ~= "Play" and match.Phase ~= "GoldenGoal") then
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
			match.Scorer = match.Player.Name
			match.PlayerGoals = (match.PlayerGoals or 0) + 1
			local data = PlayerDataService.Get(match.Player)
			if data then
				data.Stats.Goals += 1
			end
			ProgressionService.AddXP(match.Player, Config.XP.Goal)
		end
	end

	if match.Phase == "GoldenGoal" then
		notifyAll("GOLDEN GOAL! " .. match.Home .. " - " .. match.Away)
		match.Phase = "FullTime"
		broadcastState()
		endMatch()
		return
	end

	match.Phase = "GoalPause"
	match.PhaseTimer = P.GoalPause
	notifyAll("GOAL! " .. match.Home .. " - " .. match.Away)
	-- Send the last few seconds of ball travel for the client replay.
	Remotes.Get("GoalReplay"):FireAllClients(BallService.ReplayBuffer())
	broadcastState()
end

local function update(dt)
	if not match then
		return
	end
	local m = match
	local ball = BallService.GetBall()

	-- Out of bounds -> restart (throw-in / corner / goal kick)
	if ball and m.Phase == "Play" then
		local bp = ball.Position
		local lastTouch = ball:GetAttribute("LastKickerTeam") or ""
		if math.abs(bp.Z) > W / 2 + 6 then
			local x = math.clamp(bp.X, -L / 2 + 3, L / 2 - 3)
			local z = (bp.Z > 0 and 1 or -1) * (W / 2 - 1)
			BallService.ResetTo(Vector3.new(x, 3, z))
			m.Phase = "Restart"
			m.PhaseTimer = P.RestartFreeze or 1.2
			notifyAll("THROW-IN " .. (lastTouch == "Home" and "Away" or "Home"))
			broadcastState()
		elseif math.abs(bp.X) > L / 2 + P.GoalDepth + 4 then
			local behindSign = bp.X > 0 and 1 or -1
			local defending = behindSign == -1 and "Home" or "Away" -- Home defends -X
			if lastTouch == defending then
				local z = (bp.Z > 0 and 1 or -1) * (W / 2 - 1)
				BallService.ResetTo(Vector3.new(behindSign * (L / 2 - 2), 3, z))
				m.Phase = "Restart"
				m.PhaseTimer = P.RestartFreeze or 1.2
				notifyAll("CORNER " .. (defending == "Home" and "Away" or "Home"))
			else
				BallService.ResetTo(Vector3.new(behindSign * (L / 2 - 12), 3, 0))
				m.Phase = "Restart"
				m.PhaseTimer = P.RestartFreeze or 1.2
				notifyAll("GOAL KICK " .. defending)
			end
			broadcastState()
		elseif bp.Y < -15 then
			BallService.ResetTo(Vector3.new(0, 3, 0))
		end
	end

	-- Possession attribution is handled by BallService's control loop.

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
	elseif m.Phase == "Kickoff" or m.Phase == "Restart" then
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
	elseif m.Phase == "Play" or m.Phase == "GoldenGoal" then
		m.TimeLeft -= dt
		if m.TimeLeft <= 0 then
			if m.Phase == "GoldenGoal" then
				-- Golden-goal window expired: draw stands.
				m.Phase = "FullTime"
				broadcastState()
				endMatch()
				return
			end
			if m.Half < P.Halves then
				m.Phase = "Halftime"
				m.PhaseTimer = P.HalftimeBreak
				AIService.ResetPositions()
				notifyAll("HALF TIME")
				broadcastState()
			elseif m.Home == m.Away then
				m.Phase = "GoldenGoal"
				m.TimeLeft = P.GoldenGoalCap or 120
				notifyAll("GOLDEN GOAL — next goal wins!")
				broadcastState()
			else
				m.Phase = "FullTime"
				broadcastState()
				endMatch()
				return
			end
		end
	end
end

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

function MatchService.Start(player, mode, diff)
	if match then
		return { ok = false, reason = "A match is already in progress" }
	end
	if mode ~= "11v11" then
		return { ok = false, reason = "This mode is coming in a later stage" }
	end
	diff = Config.AIDifficulty[diff] and diff or "Medium"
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
	AIService.SpawnAll(Config.AIDifficulty[diff])
	StatsService.BeginMatch(player)

	match = {
		Mode = mode,
		Diff = diff,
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

-- Legacy KickBall remote: routed through the canonical validated action path.
function MatchService.HandleKick(player, direction)
	ActionService.Handle(player, { Type = "Shoot", Dir = direction, Charge = 1 })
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
	local winner = match.Home > match.Away and "Home" or "Away"
	notifyAll(player.Name .. " left the match. " .. winner .. " wins " .. match.Home .. "-" .. match.Away)
	endMatch()
end

function MatchService.GetActiveMatch()
	return match
end

return MatchService
