-- 1v1 duel mode: small walled arena, two goals, vs AI bot or vs a real player.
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

local DuelService = {}

local D = Config.Duel
local OX = 1000 -- arena centre offset, far from the main pitch
local AL = D.ArenaLength / 2 -- 40
local AW = D.ArenaWidth / 2  -- 25
local GW, GH, GD = D.GoalWidth, D.GoalHeight, D.GoalDepth

local arena, duel, loopConn

local function part(size, cf, color, name, parent, props)
	local p = Instance.new("Part")
	p.Size = size; p.CFrame = cf; p.Color = color; p.Name = name or "Part"
	p.Anchored = true; p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end

local function buildArena()
	if arena then return arena end
	arena = Instance.new("Folder")
	arena.Name = "DuelArena"
	arena.Parent = workspace

	part(Vector3.new(D.ArenaLength, 1, D.ArenaWidth), CFrame.new(OX, -0.5, 0), Color3.fromRGB(50, 140, 72), "Floor", arena)

	local wallColor = Color3.fromRGB(200, 200, 210)
	local function wall(sx, sy, sz, x, y, z)
		return part(Vector3.new(sx, sy, sz), CFrame.new(OX + x, y, z), wallColor, "Wall", arena)
	end
	-- Side walls
	wall(1, D.WallHeight, D.ArenaWidth + 2, -AL, D.WallHeight / 2, 0)
	wall(1, D.WallHeight, D.ArenaWidth + 2, AL, D.WallHeight / 2, 0)
	-- End walls with a goal-mouth gap (|z| < GW/2)
	for _, s in ipairs({ -1, 1 }) do
		local ex = s * AL
		local segW = (D.ArenaWidth - GW) / 2 -- 17 each side
		wall(1, D.WallHeight, segW, ex, D.WallHeight / 2, -(GW / 2 + segW / 2))
		wall(1, D.WallHeight, segW, ex, D.WallHeight / 2, (GW / 2 + segW / 2))
		wall(1, D.WallHeight - GH, GW, ex, GH + (D.WallHeight - GH) / 2, 0) -- above crossbar
		-- Goal frame
		for _, z in ipairs({ -GW / 2, GW / 2 }) do
			part(Vector3.new(GD, GH, 1), CFrame.new(OX + ex + s * (GD / 2), GH / 2, z), wallColor, "GoalPost", arena)
		end
		part(Vector3.new(GD, 1, GW + 1), CFrame.new(OX + ex + s * (GD / 2), GH, 0), wallColor, "GoalBar", arena)
		-- Sensor: goal mouth volume
		local sensor = part(Vector3.new(GD + 2, GH + 1, GW), CFrame.new(OX + ex + s * ((GD + 2) / 2 - 1), (GH + 1) / 2, 0), wallColor, "GoalSensor", arena, { Transparency = 1, CanCollide = false, CanQuery = true })
		sensor:SetAttribute("DuelGoal", s) -- +1 => +X goal
	end
	return arena
end

local function broadcast()
	if not duel then return end
	Remotes.Get("MatchState"):FireAllClients({
		Active = true, Mode = "1v1", Phase = duel.Phase,
		Home = duel.ScoreA, Away = duel.ScoreB,
		TimeLeft = math.max(0, math.ceil(duel.TimeLeft)),
		TeamA = duel.NameA, TeamB = duel.NameB,
	})
end

local function idle() Remotes.Get("MatchState"):FireAllClients({ Active = false }) end

local function tpChar(player, x, z)
	local c = player.Character; local h = c and c:FindFirstChild("HumanoidRootPart")
	if h then h.CFrame = CFrame.new(OX + x, 3, z); h.AssemblyLinearVelocity = Vector3.zero end
end

local function resetPositions()
	if not duel then return end
	tpChar(duel.A, -20, 0)
	if duel.B then tpChar(duel.B, 20, 0) end
	BallService.ResetTo(Vector3.new(OX, 3, 0))
end

local function endDuel()
	if not duel then return end
	local d = duel; duel = nil
	if loopConn then loopConn:Disconnect(); loopConn = nil end
	AIService.SetActive(false)
	for _, b in ipairs(AIService.GetBots()) do b.model:Destroy() end
	-- clear bots table without touching other matches
	table.clear(AIService.GetBots())
	BallService.ResetTo(Vector3.new(OX, 3, 0))

	Remotes.Get("MatchState"):FireAllClients({ Active = true, Mode = "1v1", Phase = "FullTime", Home = d.ScoreA, Away = d.ScoreB, TimeLeft = 0, TeamA = d.NameA, TeamB = d.NameB })

	local function award(player, won, opponentName)
		if not (player and player.Parent) then return end
		local data = PlayerDataService.Get(player)
		if data then
			data.Stats.Matches += 1
			if won then data.Stats.Wins += 1 else data.Stats.Losses += 1 end
		end
		ProgressionService.AddXP(player, Config.XP.MatchParticipation + (won and Config.XP.DuelWin or Config.XP.DuelLoss))
		ProgressionService.AddDiamonds(player, won and Config.Diamonds.DuelWin or Config.Diamonds.DuelLoss)
		ProgressionService.RefreshLeaderstats(player)
		if won then
			StatsService.CheckWinMilestone(player)
		end
		QuestService.Progress(player, "play", 1)
		if won then
			QuestService.Progress(player, "win", 1)
		end
		Remotes.Get("Notify"):FireClient(player, won and ("You beat " .. opponentName .. "!") or ("You lost to " .. opponentName))
		local rating = StatsService.EndMatch(player)
		if rating then
			Remotes.Get("MatchState"):FireClient(player, { Active = true, Mode = "1v1", Phase = "FullTime", Home = d.ScoreA, Away = d.ScoreB, TimeLeft = 0, Rating = rating })
		end
	end
	award(d.A, d.ScoreA > d.ScoreB, d.NameB)
	if d.B then award(d.B, d.ScoreB > d.ScoreA, d.NameA) end

	task.delay(6, function()
		if not duel then idle() end
		for _, pl in ipairs({ d.A, d.B }) do
			if pl and pl.Parent then
				local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
				if spawn then tpChar(pl, 0, -85) end
			end
		end
	end)
end

function DuelService.OnGoal(s)
	if not duel or duel.Phase ~= "Play" then return end
	if s == 1 then duel.ScoreA += 1 else duel.ScoreB += 1 end
	duel.Phase = "GoalPause"; duel.PhaseTimer = 2.5
	Remotes.Get("Notify"):FireAllClients("GOAL! " .. duel.ScoreA .. " - " .. duel.ScoreB)
	broadcast()
end

local function update(dt)
	if not duel then return end
	duel.TimeLeft -= dt
	if duel.TimeLeft <= 0 then endDuel(); return end
	if duel.Phase == "GoalPause" then
		duel.PhaseTimer -= dt
		if duel.PhaseTimer <= 0 then
			resetPositions(); duel.Phase = "Play"; broadcast()
		end
	end
	-- out of bounds -> reset
	local ball = BallService.GetBall()
	if ball then
		local bp = ball.Position
		if math.abs(bp.X - OX) > AL + GD + 4 or math.abs(bp.Z) > AW + 4 or bp.Y < -15 then
			BallService.ResetTo(Vector3.new(OX, 3, 0))
		end
	end
end

DuelService.EnsureArena = buildArena

-- s: +1 = goal at +X end (player A attacks it). diffKey optional for AI.
function DuelService.Start(playerA, playerB, diffKey)
	if duel then return { ok = false, reason = "A duel is already in progress" } end
	buildArena()
	-- wire sensors once
	for _, d in ipairs(arena:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "GoalSensor" and not d:GetAttribute("Wired") then
			d:SetAttribute("Wired", true)
			local s = d:GetAttribute("DuelGoal")
			d.Touched:Connect(function(hit)
				if BallService.GetBall() == hit then DuelService.OnGoal(s) end
			end)
		end
	end

	duel = {
		A = playerA, B = playerB,
		NameA = playerA.DisplayName, NameB = playerB and playerB.DisplayName or "CPU (" .. (diffKey or "Medium") .. ")",
		ScoreA = 0, ScoreB = 0, TimeLeft = D.MatchLength, Phase = "Play",
	}
	resetPositions()
	StatsService.BeginMatch(playerA)
	if playerB then
		StatsService.BeginMatch(playerB)
	end

	local duelField = { cx = OX, halfL = AL, halfW = AW, goalW = GW, goalH = GH }
	if not playerB then
		local diff = Config.DuelDifficulty[diffKey or "Medium"] or Config.DuelDifficulty.Medium
		AIService.Init(arena)
		AIService.SetActive(true)
		AIService.SpawnDuelBot("Away", diffKey or "Medium", duelField)
		-- Each side gets an AI goalkeeper.
		AIService.SpawnKeeper("Home", duelField, diff)
		AIService.SpawnKeeper("Away", duelField, diff)
	else
		AIService.Init(arena)
		AIService.SetActive(true)
		-- PvP duel still gets an AI keeper on each line.
		AIService.SpawnKeeper("Home", duelField, Config.DuelDifficulty.Medium)
		AIService.SpawnKeeper("Away", duelField, Config.DuelDifficulty.Medium)
	end

	loopConn = RunService.Heartbeat:Connect(update)
	broadcast()
	return { ok = true }
end

function DuelService.IsActive() return duel ~= nil end

-- BallService team provider hook: A attacks +X (Home side), B attacks -X.
function DuelService.TeamOf(player)
	if not duel then return "Home" end
	if player == duel.A then return "Home" end
	if player == duel.B then return "Away" end
	return ""
end

function DuelService.PlayerLeave(player)
	if not duel then return end
	if duel.A == player or duel.B == player then endDuel() end
end

-- expose goal hook for external use
function DuelService.Init() end

return DuelService
