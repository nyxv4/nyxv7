-- Penalty shootout vs AI. Player picks TAKER or KEEPER.
-- Reuses the duel arena goals at OX = 1000.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local BallService = require(script.Parent.BallService)
local DuelService = require(script.Parent.DuelService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local StatsService = require(script.Parent.StatsService)
local SkillService = require(script.Parent.SkillService)
local QuestService = require(script.Parent.QuestService)

local PenaltyService = {}

local P = Config.Penalty
local OX = 1000
local AW2 = Config.Duel.GoalWidth / 2 -- 8
local shootout = nil

local function state(extra)
	if not shootout then return end
	local s = {
		Active = true, You = shootout.You, CPU = shootout.CPU,
		Round = shootout.Round, Role = shootout.Role,
		Message = shootout.Message or "",
	}
	for k, v in pairs(extra or {}) do s[k] = v end
	Remotes.Get("PenaltyState"):FireClient(shootout.Player, s)
end

local function makeActor(color)
	local p = Instance.new("Part")
	p.Size = Vector3.new(2, 4, 1.2); p.Color = color; p.Anchored = true
	p.CanCollide = false; p.CanQuery = false; p.Name = "PenaltyActor"
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = workspace
	return p
end

local function tpPlayer(x, z)
	local c = shootout and shootout.Player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	if h then h.CFrame = CFrame.new(OX + x, 3, z); h.AssemblyLinearVelocity = Vector3.zero end
end

local function sendPenaltyStateTo(player)
	if shootout and shootout.Player == player then
		state({ Turn = shootout.Turn })
	end
end

-- positions: penalty spot 30 studs out from goal line at x=OX±40
local function spotsFor(goalSign)
	-- goalSign +1 => shooting at +X goal; spot at OX - 10? spot is 30 out: x = OX + goalSign*(40-30)=OX+goalSign*10... 
	-- actually spot between centre and goal: x = OX + goalSign * 10, keeper on line x=OX+goalSign*40
	return OX + goalSign * 10, OX + goalSign * 40
end

local function launchBall(fromPos, target, flightTime)
	local dir = (target - fromPos)
	dir = dir.Magnitude < 0.1 and Vector3.new(0, 0, 0) or dir.Unit
	BallService.Kick(dir, P.BallSpeed, { Team = "Home" })
end

local aiShoot, resolveShot, checkEnd, finish -- forward declarations (mutual recursion via timers)

local function nextRound()
	if not shootout then return end
	shootout.Round += 1
	local gs = (shootout.Round % 2 == 1) and 1 or -1
	shootout.GoalSign = gs
	local spotX, lineX = spotsFor(gs)
	shootout.Spot = Vector3.new(spotX, 3, 0)
	shootout.Line = Vector3.new(lineX, 3, 0)

	-- reset actors
	if shootout.Keeper then shootout.Keeper.CFrame = CFrame.new(lineX, 2.4, 0) end
	BallService.ResetTo(shootout.Spot + Vector3.new(0, 0.5, 0))
	tpPlayer(spotX - gs * 4, 0)

	shootout.Turn = (shootout.Role == "taker") and "you" or "cpu"
	shootout.Message = ""
	state({ Turn = shootout.Turn })

	if shootout.Turn == "cpu" then
		-- AI takes the penalty after a short run-up
		shootout.Message = "CPU is taking..."
		state({ Turn = "cpu" })
		task.delay(1.4 + math.random() * 0.6, function()
			if not shootout or shootout.Turn ~= "cpu" then return end
			aiShoot()
		end)
	else
		shootout.Message = "Press R to shoot — aim with your mouse"
		state({ Turn = "you" })
	end
end

aiShoot = function()
	if not shootout then return end
	local gs = shootout.GoalSign
	local spot = shootout.Spot
	-- pick a corner
	local z = (math.random() < 0.5 and -1 or 1) * (AW2 - math.random() * 2 - 1)
	local y = 2 + math.random() * (Config.Duel.GoalHeight - 4)
	local target = Vector3.new(OX + gs * 40, y, z)
	shootout.AiTarget = target
	-- keeper AI (player) must have already chosen dive via PenaltyAction
	local flight = (spot - target).Magnitude / P.BallSpeed
	task.delay(math.max(0.05, flight - 0.15), function()
		if not shootout then return end
		resolveShot(false) -- isPlayerShot=false => AI shot
	end)
end

-- resolveShot(isPlayerShot): decides goal/save using positions
resolveShot = function(isPlayerShot)
	if not shootout then return end
	local gs = shootout.GoalSign
	local target = isPlayerShot and shootout.PlayerTarget or shootout.AiTarget
	if not target then target = Vector3.new(OX + gs * 40, 4, 0) end
	local scored
	if shootout.Role == "taker" then
		-- player shot, AI keeper dives
		local keeperZ = shootout.KeeperZ or 0
		scored = math.abs(target.Z - keeperZ) > P.KeeperReach * 0.7
	else
		-- AI shot, player keeper dove to KeeperZ; Penalty Save widens reach.
		local keeperZ = shootout.KeeperZ or 0
		scored = math.abs(target.Z - keeperZ) > P.KeeperReach * 0.75 * SkillService.Mod(shootout.Player, "PenaltyReach")
	end
	if scored then
		shootout.You += isPlayerShot and 1 or 0
		if not isPlayerShot then shootout.CPU += 1 end
	else
		shootout.CPU += isPlayerShot and 1 or 0
		if not isPlayerShot then shootout.You += 1 end
	end
	shootout.Message = scored and (isPlayerShot and "GOAL!" or "CPU SCORES") or (isPlayerShot and "SAVED!" or "YOU SAVED IT!")
	state({})
	checkEnd()
end

checkEnd = function()
	if not shootout then return end
	local maxR = P.Rounds
	local you, cpu = shootout.You, shootout.CPU
	local remainingYou = math.max(0, maxR - (shootout.Round - 1)) -- rough
	-- simple: after Round >= maxR and not tied -> done; if tied continue (sudden death)
	if shootout.Round >= maxR then
		local kicksLeftYou = math.max(0, maxR - shootout.Round) -- both took same rounds
		if you ~= cpu or shootout.Round > maxR + 6 then
			finish()
			return
		end
	end
	-- dramatic early finish: impossible to catch up
	local played = shootout.Round
	if you > cpu + (maxR - played) or cpu > you + (maxR - played) then
		if played >= maxR or shootout.Round > maxR then finish() end
	end
	task.delay(2.2, nextRound)
end

finish = function()
	if not shootout then return end
	local s = shootout
	shootout = nil
	local won = s.You > s.CPU
	local data = PlayerDataService.Get(s.Player)
	if data then
		data.Stats.Matches += 1
		if won then data.Stats.Wins += 1 else data.Stats.Losses += 1 end
	end
	ProgressionService.AddXP(s.Player, Config.XP.MatchParticipation + (won and Config.XP.PenaltyWin or Config.XP.PenaltyLoss))
	ProgressionService.AddDiamonds(s.Player, won and Config.Diamonds.PenaltyWin or 0)
	ProgressionService.RefreshLeaderstats(s.Player)
	if won then
		StatsService.CheckWinMilestone(s.Player)
	end
	QuestService.Progress(s.Player, "play", 1)
	if won then
		QuestService.Progress(s.Player, "win", 1)
	end
	Remotes.Get("PenaltyState"):FireClient(s.Player, { Active = false, You = s.You, CPU = s.CPU, Won = won, Rating = StatsService.EndMatch(s.Player) })
	Remotes.Get("Notify"):FireClient(s.Player, won and ("Shootout won " .. s.You .. "-" .. s.CPU) or ("Shootout lost " .. s.You .. "-" .. s.CPU))
	if s.Keeper then s.Keeper:Destroy() end
	if s.Actor then s.Actor:Destroy() end
	BallService.ResetTo(Vector3.new(OX, 3, 0))
	-- back to spawn
	local c = s.Player.Character; local h = c and c:FindFirstChild("HumanoidRootPart")
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
	if h and spawn then h.CFrame = CFrame.new(spawn.Position + Vector3.new(0, 4, 0)) end
end

-- public API
function PenaltyService.Start(player, role)
	if shootout then return { ok = false, reason = "Shootout already in progress" } end
	if DuelService.IsActive() then return { ok = false, reason = "Finish your duel first" } end
	role = (role == "keeper") and "keeper" or "taker"
	DuelService.EnsureArena()

	local gs = 1
	local spotX, lineX = spotsFor(gs)
	shootout = {
		Player = player, Role = role,
		You = 0, CPU = 0, Round = 0, GoalSign = gs,
		KeeperZ = 0,
	}
	-- keeper actor (AI) stands on current goal line; moves on resolve
	shootout.Keeper = makeActor(Config.TeamColors.Away)
	shootout.Keeper.CFrame = CFrame.new(lineX, 2.4, 0)
	-- taker actor for CPU rounds (visual only)
	shootout.Actor = makeActor(Color3.fromRGB(240, 200, 80))
	shootout.Actor.CFrame = CFrame.new(spotX - gs * 4, 2.4, 0)
	shootout.Actor.Transparency = 0.35

	StatsService.BeginMatch(player)
	tpPlayer(spotX - gs * 4, 0)
	shootout.Round = 0
	nextRound()
	return { ok = true }
end

-- client actions
Remotes.Get("PenaltyAction").OnServerEvent:Connect(function(player, action)
	if not shootout or shootout.Player ~= player then return end
	if action.Type == "Shoot" and shootout.Turn == "you" and shootout.Role == "taker" then
		local pt = action.Point
		if typeof(pt) == "Vector3" then
			-- clamp aim into goal mouth
			local gs = shootout.GoalSign
			pt = Vector3.new(OX + gs * 40, math.clamp(pt.Y, 1, Config.Duel.GoalHeight - 0.5), math.clamp(pt.Z, -AW2 + 0.5, AW2 - 0.5))
			shootout.PlayerTarget = pt
			local flight = (shootout.Spot - pt).Magnitude / P.BallSpeed
			-- AI keeper reacts: pick dive side biased toward aim with error
			local react = P.AIReactionMin + math.random() * (P.AIReactionMax - P.AIReactionMin)
			task.delay(react, function()
				if not shootout then return end
				local err = (math.random() - 0.5) * P.KeeperReach
				shootout.KeeperZ = math.clamp(pt.Z + err, -AW2, AW2)
			end)
			task.delay(math.max(0.05, flight), function()
				if shootout and shootout.Turn == "you" then resolveShot(true) end
			end)
			shootout.Turn = "resolved"
			shootout.Message = ""
			state({})
		end
	elseif action.Type == "Dive" and shootout.Role == "keeper" then
		local map = { L = -P.KeeperReach, C = 0, R = P.KeeperReach }
		local z = map[action.Dir]
		if z then
			shootout.KeeperZ = z
			if shootout.Keeper then shootout.Keeper.CFrame = CFrame.new(shootout.Line.X, 2.4, z) end
		end
	end
end)

function PenaltyService.IsActive()
	return shootout ~= nil
end

function PenaltyService.PlayerLeave(player)
	if shootout and shootout.Player == player then
		local s = shootout; shootout = nil
		if s.Keeper then s.Keeper:Destroy() end
		if s.Actor then s.Actor:Destroy() end
		Remotes.Get("PenaltyState"):FireClient(player, { Active = false })
	end
end

Players.PlayerRemoving:Connect(PenaltyService.PlayerLeave)

return PenaltyService
