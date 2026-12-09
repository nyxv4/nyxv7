--!strict
-- Arena modes on the open pitch at X=2000: "1v1gk" (each side has an AI
-- goalkeeper) and "5v5" (AI fills every empty slot). Kickoff, timer, score,
-- out-of-bounds restarts, golden goal on a draw, results + rematch.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local BallService = require(script.Parent.BallService)
local AIService = require(script.Parent.AIService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local StatsService = require(script.Parent.StatsService)
local QuestService = require(script.Parent.QuestService)

local ArenaMatchService = {}

local A = Config.Arena
local FIELD = { cx = A.CenterX, halfL = A.Length / 2, halfW = A.Width / 2, goalW = A.GoalWidth, goalH = A.GoalHeight }
local GD = A.GoalDepth

local arena: Folder? = nil
local match: any = nil
local loopConn: RBXScriptConnection? = nil

local function part(size: Vector3, cf: CFrame, color: Color3, name: string, parent: Instance, props: any?): Part
	local p = Instance.new("Part")
	p.Size = size; p.CFrame = cf; p.Color = color; p.Name = name
	p.Anchored = true; p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if props then for k, v in props do p[k] = v end end
	p.Parent = parent
	return p :: Part
end

local function line(size: Vector3, cf: CFrame, parent: Instance)
	return part(size, cf, Color3.fromRGB(240, 240, 240), "Marking", parent, { CanCollide = false })
end

local function buildArena(): Folder
	if arena then
		return arena
	end
	local f = Instance.new("Folder")
	f.Name = "ArenaPitch"
	f.Parent = workspace

	local cx = FIELD.cx
	part(Vector3.new(A.Length, 1, A.Width), CFrame.new(cx, -0.45, 0), Color3.fromRGB(50, 140, 72), "Pitch", f)
	part(Vector3.new(A.Length + 260, 1, A.Width + 260), CFrame.new(cx, -1.05, 0), Color3.fromRGB(32, 35, 42), "Apron", f)

	local y = 0.08
	line(Vector3.new(0.5, 0.05, A.Width), CFrame.new(cx - A.Length / 2 + 0.5, y, 0), f)
	line(Vector3.new(0.5, 0.05, A.Width), CFrame.new(cx + A.Length / 2 - 0.5, y, 0), f)
	line(Vector3.new(A.Length, 0.05, 0.5), CFrame.new(cx, y, -A.Width / 2 + 0.5), f)
	line(Vector3.new(A.Length, 0.05, 0.5), CFrame.new(cx, y, A.Width / 2 - 0.5), f)
	line(Vector3.new(0.5, 0.05, A.Width), CFrame.new(cx, y, 0), f)

	-- Goals (same pattern as StadiumService; sensors wire to this service)
	for _, side in ipairs({ -1, 1 }) do
		local goalX = cx + side * (A.Length / 2 + GD / 2)
		local post = Color3.fromRGB(250, 250, 250)
		for _, z in ipairs({ -A.GoalWidth / 2, A.GoalWidth / 2 }) do
			part(Vector3.new(GD, A.GoalHeight, 1), CFrame.new(goalX, A.GoalHeight / 2, z), post, "GoalPost", f)
		end
		part(Vector3.new(GD, 1, A.GoalWidth + 1), CFrame.new(goalX, A.GoalHeight, 0), post, "GoalBar", f)
		local sensor = part(
			Vector3.new(GD + 4, A.GoalHeight + 1, A.GoalWidth),
			CFrame.new(cx + side * (A.Length / 2 + (GD + 4) / 2 - 2), (A.GoalHeight + 1) / 2, 0),
			post, "GoalSensor", f, { Transparency = 1, CanCollide = false, CanQuery = true })
		sensor:SetAttribute("ArenaGoal", side)
	end
	return f
end

local function wireSensors()
	for _, d in ipairs((arena :: Folder):GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "GoalSensor" and not d:GetAttribute("Wired") then
			d:SetAttribute("Wired", true)
			local side = d:GetAttribute("ArenaGoal") :: number
			d.Touched:Connect(function(hit)
				if BallService.GetBall() == hit then
					ArenaMatchService.OnGoal(side)
				end
			end)
		end
	end
end

local function broadcast()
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
		Half = 1,
		Scorer = match.Scorer,
	})
end

local function notifyAll(text: string)
	Remotes.Get("Notify"):FireAllClients(text)
end

local function tpChar(player: Player, x: number, z: number)
	local c = player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	if h and h:IsA("BasePart") then
		h.CFrame = CFrame.new(FIELD.cx + x, 3, z)
		h.AssemblyLinearVelocity = Vector3.zero
	end
end

local function resetPositions()
	AIService.ResetPositions()
	if match and match.Player then
		-- Player occupies the last squad slot (attacker).
		local homes = Config.Squads[match.Mode].homes
		local home = homes[#homes]
		tpChar(match.Player, home.x * (FIELD.halfL - 6) - 2, home.z * FIELD.halfW)
	end
	BallService.ResetTo(Vector3.new(FIELD.cx, 3, 0))
end

local function endMatch()
	if not match then
		return
	end
	local m = match
	match = nil
	if loopConn then
		loopConn:Disconnect()
		loopConn = nil
	end
	AIService.Clear()
	BallService.ResetTo(Vector3.new(FIELD.cx, 3, 0))

	local rating = m.Player and StatsService.EndMatch(m.Player) or nil
	Remotes.Get("MatchState"):FireAllClients({
		Active = true, Mode = m.Mode, Phase = "FullTime",
		Home = m.Home, Away = m.Away, TimeLeft = 0, Half = 1,
		Winner = (m.Home > m.Away and "Home") or (m.Away > m.Home and "Away") or "Draw",
		Rating = rating,
	})

	local player = m.Player
	if player and player.Parent then
		local won = m.Home > m.Away
		local draw = m.Home == m.Away
		local data = PlayerDataService.Get(player)
		if data then
			data.Stats.Matches += 1
			if won then data.Stats.Wins += 1 elseif not draw then data.Stats.Losses += 1 end
		end
		ProgressionService.AddXP(player, Config.XP.MatchParticipation + (won and Config.XP.MatchWin or Config.XP.MatchLoss))
		ProgressionService.AddXP(player, (m.PlayerGoals or 0) * Config.XP.Goal)
		ProgressionService.AddDiamonds(player, won and Config.Diamonds.MatchWin or (draw and Config.Diamonds.MatchDraw or Config.Diamonds.MatchLoss))
		ProgressionService.RefreshLeaderstats(player)
		if won then
			StatsService.CheckWinMilestone(player)
		end
		StatsService.LogResult(player, m.Diff, won)
		QuestService.Progress(player, "play", 1)
		QuestService.Progress(player, "goals", m.PlayerGoals or 0)
		if won then
			QuestService.Progress(player, "win", 1)
		end

		notifyAll(`{player.Name} finished {m.Mode} {m.Home}-{m.Away} ({won and "win" or draw and "draw" or "loss"})`)

		task.delay(8, function()
			if not match then
				broadcast()
			end
			if player.Parent then
				local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
				if spawn then
					local c = player.Character
					local h = c and c:FindFirstChild("HumanoidRootPart")
					if h and h:IsA("BasePart") then
						h.CFrame = CFrame.new(spawn.Position + Vector3.new(0, 4, 0))
						h.AssemblyLinearVelocity = Vector3.zero
					end
				end
			end
		end)
	end
end

function ArenaMatchService.OnGoal(side: number)
	if not match or (match.Phase ~= "Play" and match.Phase ~= "GoldenGoal") then
		return
	end
	-- +X goal is defended by Away: Home scores there.
	if side == 1 then
		match.Home += 1
	else
		match.Away += 1
	end
	local ball = BallService.GetBall()
	local kickerId = ball and ball:GetAttribute("LastKickerUserId") or 0
	match.Scorer = ""
	if ball then
		local kid = kickerId :: number
		if kid ~= 0 then
			local pl = Players:GetPlayerByUserId(kid)
			match.Scorer = pl and pl.Name or ""
			if match.Player and kid == match.Player.UserId then
				match.PlayerGoals += 1
				local data = PlayerDataService.Get(match.Player)
				if data then
					data.Stats.Goals += 1
				end
				ProgressionService.AddXP(match.Player, Config.XP.Goal)
			end
		end
	end

	if match.Phase == "GoldenGoal" then
		notifyAll(`GOLDEN GOAL! {match.Home} - {match.Away}`)
		match.Phase = "FullTime"
		broadcast()
		endMatch()
		return
	end

	match.Phase = "GoalPause"
	match.PhaseTimer = A.GoalPause
	notifyAll(`GOAL! {match.Home} - {match.Away}`)
	broadcast()
end

-- Out of bounds: sideline -> throw-in, behind the line -> corner / goal kick.
local function checkBounds(m: any)
	local ball = BallService.GetBall()
	if not ball then
		return
	end
	local bp = ball.Position
	local lastTouch = ball:GetAttribute("LastKickerTeam") or ""
	local homeAttacks = 1 -- Home attacks +X

	if math.abs(bp.Z) > FIELD.halfW then
		-- Throw-in for the team that did NOT touch it last.
		local x = math.clamp(bp.X, FIELD.cx - FIELD.halfL + 3, FIELD.cx + FIELD.halfL - 3)
		local z = (bp.Z > 0 and 1 or -1) * (FIELD.halfW - 1)
		BallService.ResetTo(Vector3.new(x, 3, z))
		m.Phase = "Restart"; m.PhaseTimer = A.RestartFreeze
		notifyAll("THROW-IN " .. ((lastTouch == "Home") and "Away" or "Home"))
		broadcast()
	elseif math.abs(bp.X - FIELD.cx) > FIELD.halfL then
		local behindSign = (bp.X > FIELD.cx) and 1 or -1
		local defending = behindSign == -homeAttacks and "Home" or "Away"
		if lastTouch == defending then
			-- Defender put it behind: corner for the attackers.
			local z = (bp.Z > 0 and 1 or -1) * (FIELD.halfW - 1)
			BallService.ResetTo(Vector3.new(FIELD.cx + behindSign * (FIELD.halfL - 2), 3, z))
			m.Phase = "Restart"; m.PhaseTimer = A.RestartFreeze
			notifyAll("CORNER " .. (defending == "Home" and "Away" or "Home"))
		else
			-- Goal kick for the defending team.
			BallService.ResetTo(Vector3.new(FIELD.cx + behindSign * (FIELD.halfL - 12), 3, 0))
			m.Phase = "Restart"; m.PhaseTimer = A.RestartFreeze
			notifyAll("GOAL KICK " .. defending)
		end
		broadcast()
	elseif bp.Y < -15 then
		BallService.ResetTo(Vector3.new(FIELD.cx, 3, 0))
	end
end

local function update(dt: number)
	if not match then
		return
	end
	local m = match

	if m.Phase == "Kickoff" or m.Phase == "GoalPause" or m.Phase == "Restart" then
		m.PhaseTimer -= dt
		if m.PhaseTimer <= 0 then
			if m.Phase ~= "Restart" then
				resetPositions()
			end
			m.Phase = "Play"
			broadcast()
		end
		return
	end

	if m.Phase == "Play" or m.Phase == "GoldenGoal" then
		m.TimeLeft -= dt
		checkBounds(m)
		if not match then
			return
		end
		if m.TimeLeft <= 0 then
			if m.Phase == "Play" and m.Home == m.Away then
				m.Phase = "GoldenGoal"
				m.TimeLeft = A.GoldenGoalCap
				notifyAll("GOLDEN GOAL — next goal wins!")
				broadcast()
			else
				m.Phase = "FullTime"
				broadcast()
				endMatch()
			end
		end
	end
end

-- mode: "1v1gk" | "5v5". diff: "Easy" | "Medium" | "Hard".
function ArenaMatchService.Start(player: Player, mode: string, diff: string): any
	if match then
		return { ok = false, reason = "A match is already in progress" }
	end
	local squad = Config.Squads[mode]
	if not squad then
		return { ok = false, reason = "Unknown mode" }
	end
	diff = Config.AIDifficulty[diff] and diff or "Medium"
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return { ok = false, reason = "Your character is not ready yet" }
	end

	buildArena()
	wireSensors()

	local diffCfg = Config.AIDifficulty[diff]

	match = {
		Mode = mode, Diff = diff, Phase = "Kickoff", PhaseTimer = A.KickoffFreeze,
		Home = 0, Away = 0, TimeLeft = A.MatchLength,
		Player = player, PlayerGoals = 0, Scorer = "",
	}

	AIService.Init(arena :: Folder)
	StatsService.BeginMatch(player)
	-- Home side: the player takes the last slot; bots fill the rest.
	local homes = squad.homes
	for i = 1, #squad.roles - 1 do
		local role = squad.roles[i]
		if role == "GK" then
			AIService.SpawnKeeper("Home", FIELD, diffCfg)
		else
			AIService.SpawnSquad("Home", { role }, { homes[i] }, FIELD, diffCfg)
		end
	end
	-- Away side: full AI squad.
	for i, role in ipairs(squad.roles) do
		if role == "GK" then
			AIService.SpawnKeeper("Away", FIELD, diffCfg)
		else
			AIService.SpawnSquad("Away", { role }, { homes[i] }, FIELD, diffCfg)
		end
	end
	if mode == "1v1gk" then
		AIService.SpawnKeeper("Home", FIELD, diffCfg)
		AIService.SpawnKeeper("Away", FIELD, diffCfg)
	end
	AIService.SetActive(true)

	resetPositions()
	loopConn = RunService.Heartbeat:Connect(update)
	broadcast()
	notifyAll(`{player.Name} kicked off {mode} vs {diff} AI`)
	return { ok = true }
end

function ArenaMatchService.IsActive(): boolean
	return match ~= nil
end

function ArenaMatchService.PlayerLeave(player: Player)
	if not match or match.Player ~= player then
		return
	end
	if match.Home >= match.Away then
		match.Away += 1
	else
		match.Home += 1
	end
	notifyAll(player.Name .. " left the match")
	endMatch()
end

return ArenaMatchService
