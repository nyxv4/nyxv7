-- AI-controlled footballers. Bots are anchored part-models moved by CFrame
-- each frame; the ball collides with them physically.
-- Every bot carries a `field` descriptor {cx, halfL, halfW, goalW, goalH} so
-- the same brain works on the main pitch, the duel arena and training areas.
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local BallService = require(script.Parent.BallService)

local AIService = {}

local bots = {}
local pitchFolder
local heartbeatConn

function AIService.Init(folder)
	pitchFolder = folder
end
local decisionTimer = 0

local P = Config.Pitch

-- Default field = the main pitch centred at the origin.
local MAIN_FIELD = { cx = 0, halfL = P.Length / 2, halfW = P.Width / 2, goalW = P.GoalWidth, goalH = P.GoalHeight }

-- Pitch surface top is y = 0; root part is 4.5 tall so centre sits at ~2.4.
local GROUND_Y = 2.4

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

local function flatDist(a, b)
	local d = a - b
	return Vector2.new(d.X, d.Z).Magnitude
end

local function makeBot(team, role, slot, idxWithinRole, field, diff, home)
	local model = Instance.new("Model")
	model.Name = team .. "_" .. role .. "_" .. slot

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 4.5, 1.2)
	root.Color = Config.TeamColors[team]
	root.Material = Enum.Material.SmoothPlastic
	root.Anchored = true
	root.CanCollide = true
	root.CanQuery = false
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.5, 1.5, 1.5)
	head.Color = Color3.fromRGB(238, 198, 160)
	head.Material = Enum.Material.SmoothPlastic
	head.Anchored = true
	head.CanCollide = false
	head.CanQuery = false
	head.TopSurface = Enum.SurfaceType.Smooth
	head.BottomSurface = Enum.SurfaceType.Smooth

	home = home or Config.FormationWorld(role, idxWithinRole, team)
	local rootCF = CFrame.new(home + Vector3.new(0, GROUND_Y, 0))
	root.CFrame = rootCF
	head.CFrame = rootCF * CFrame.new(0, 2.9, 0)
	head.Parent = model
	root.Parent = model

	-- Role letter on the head
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 60, 0, 30)
	gui.StudsOffset = Vector3.new(0, 1.4, 0)
	gui.AlwaysOnTop = false
	gui.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = role
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextStrokeTransparency = 0.4
	label.Parent = gui

	model.PrimaryPart = root
	model.WorldPivot = root.CFrame

	local bot = {
		model = model,
		root = root,
		head = head,
		team = team,
		role = role,
		slot = slot,
		home = home,
		field = field or MAIN_FIELD,
		diff = diff, -- { Speed, KickCooldown, Reaction, Error } or nil
		cooldown = 0,
		reactUntil = 0, -- don't kick before this clock (reaction delay)
		lunge = 0,
		lungeDir = Vector3.zero,
		chaser = false,
	}

	model.Parent = pitchFolder
	return bot
end

-- team: "Home" | "Away". isHomeAttackers? Home attacks +X.
function AIService.SpawnTeam(team, diff)
	local roleCounters = { GK = 0, DEF = 0, MID = 0, ATT = 0 }
	local playerSlot = Config.PlayerSlotIndex

	for i = 1, 11 do
		if not (team == "Home" and i == playerSlot) then
			local role = Config.RoleForIndex(i)
			roleCounters[role] += 1
			local bot = makeBot(team, role, i, roleCounters[role], MAIN_FIELD, diff)
			table.insert(bots, bot)
		end
	end
end

function AIService.SpawnAll(diff)
	bots = {}
	AIService.SpawnTeam("Home", diff)
	AIService.SpawnTeam("Away", diff)
	AIService.SetActive(true)
end

-- Small-sided squad on a custom field. roles e.g. { "GK","DEF","MID","MID","ATT" }.
-- homes: array of {x,z} offsets in -1..1 field space (own goal = -x).
function AIService.SpawnSquad(team, roles, homes, field, diff)
	local side = (team == "Home") and 1 or -1
	for i, role in ipairs(roles) do
		local off = homes[i]
		local home = Vector3.new(
			field.cx + off.x * side * field.halfL,
			0,
			off.z * field.halfW
		)
		local bot = makeBot(team, role, i, i, field, diff, home)
		table.insert(bots, bot)
	end
end

-- A single goalkeeper on its line for a field (used by 1v1 modes).
function AIService.SpawnKeeper(team, field, diff)
	local side = (team == "Home") and 1 or -1
	local home = Vector3.new(field.cx - side * (field.halfL - 4), 0, 0)
	local bot = makeBot(team, "GK", 1, 1, field, diff, home)
	table.insert(bots, bot)
	return bot
end

function AIService.SpawnDuelBot(team, diffKey, field)
	-- One field player for 1v1. Reuses the standard bot brain.
	local diff = Config.DuelDifficulty[diffKey] or Config.DuelDifficulty.Medium
	local f = field or { cx = 1000, halfL = Config.Duel.ArenaLength / 2, halfW = Config.Duel.ArenaWidth / 2, goalW = Config.Duel.GoalWidth, goalH = Config.Duel.GoalHeight }
	local side = (team == "Home") and 1 or -1
	local bot = makeBot(team, "ATT", 1, 1, f, diff, Vector3.new(f.cx - side * f.halfL * 0.5, 0, 0))
	bot.model:PivotTo(CFrame.new(bot.home + Vector3.new(0, GROUND_Y, 0)))
	table.insert(bots, bot)
	return bot
end

function AIService.Clear()
	for _, b in ipairs(bots) do
		b.model:Destroy()
	end
	bots = {}
	AIService.SetActive(false)
end

function AIService.ResetPositions()
	for _, b in ipairs(bots) do
		b.model:PivotTo(CFrame.new(b.home + Vector3.new(0, GROUND_Y, 0)))
		b.lunge = 0
	end
end

function AIService.SetActive(active)
	if active and not heartbeatConn then
		heartbeatConn = RunService.Heartbeat:Connect(function(dt)
			AIService.Update(dt)
		end)
	elseif not active and heartbeatConn then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
end

function AIService.IsActive()
	return heartbeatConn ~= nil
end

function AIService.GetBots()
	return bots
end

local function assignChasers(ballPos)
	-- Nearest N non-GK bots per team chase the ball.
	local perTeam = { Home = {}, Away = {} }
	for _, b in ipairs(bots) do
		b.chaser = false
		if b.role ~= "GK" then
			local d = flatDist(b.root.Position, ballPos)
			if d < Config.Bot.ChaseRange and ballPos.Y < 10 then
				table.insert(perTeam[b.team], { bot = b, d = d })
			end
		end
	end
	for _, list in pairs(perTeam) do
		table.sort(list, function(a, c) return a.d < c.d end)
		for i = 1, math.min(Config.Bot.MaxChasersPerTeam, #list) do
			list[i].bot.chaser = true
		end
	end
end

-- Aim error from difficulty: radians of horizontal noise on every kick.
local function errJitter(dir, bot)
	local e = bot.diff and bot.diff.Error or 0.15
	return (dir + Vector3.new((math.random() - 0.5) * 2 * e, 0, (math.random() - 0.5) * 2 * e)).Unit
end

local function decideKick(bot, ballPos, ballVel, attackDir, oppGoalX)
	local ball = BallService.GetBall()
	if not ball then return end
	local f = bot.field
	local possession = ball:GetAttribute("PossessionTeam")
	local enemyHas = possession ~= "" and possession ~= bot.team

	if enemyHas and (bot.role == "DEF" or bot.role == "MID") and math.random() < 0.6 then
		-- Tackle: poke the ball away from our goal
		local dir = Vector3.new(-attackDir * 0.5, 0.7, (math.random() - 0.5) * 1.4).Unit
		BallService.Kick(errJitter(dir, bot), 52 + math.random() * 10, { Team = bot.team, IsBot = true })
	elseif not enemyHas then
		local distGoal = math.abs(oppGoalX - ballPos.X)
		local shoot = distGoal < 55 or (bot.role == "ATT" and distGoal < 80) or math.random() < 0.2

		if shoot then
			-- Aim at the corner the keeper isn't covering
			local cornerZ = (math.random() < 0.5) and -1 or 1
			local target = Vector3.new(oppGoalX, f.goalH * 0.55, cornerZ * (f.goalW / 2 - 3))
			local dir = (target - ballPos)
			if dir.Magnitude < 0.1 then dir = Vector3.new(attackDir, 0.3, 0) else dir = dir.Unit end
			local power = (bot.role == "ATT") and (72 + math.random() * 14) or (60 + math.random() * 14)
			BallService.Kick(errJitter(dir, bot), power, { Team = bot.team, IsBot = true })
		else
			-- Pass to the most advanced open teammate
			local best, bestScore = nil, -math.huge
			for _, mate in ipairs(bots) do
				if mate ~= bot and mate.team == bot.team and mate.role ~= "GK" then
					local mp = mate.root.Position
					local forward = (mp.X - ballPos.X) * attackDir
					local distMate = flatDist(mp, ballPos)
					if forward > 5 and distMate < 75 then
						-- openness: distance to nearest opponent
						local nearestOpp = math.huge
						for _, opp in ipairs(bots) do
							if opp.team ~= bot.team then
								nearestOpp = math.min(nearestOpp, flatDist(mp, opp.root.Position))
							end
						end
						local score = forward + nearestOpp * 0.8 - distMate * 0.3
						if score > bestScore then
							bestScore = score
							best = mp
						end
					end
				end
			end
			if best then
				local dir = (best + Vector3.new(0, 1, 0) - ballPos)
				dir = dir.Magnitude < 0.1 and Vector3.new(attackDir, 0, 0) or dir.Unit
				BallService.Kick(errJitter(dir, bot), 46 + math.random() * 8, { Team = bot.team, IsBot = true })
			else
				-- No option: hoof it forward
				BallService.Kick(errJitter(Vector3.new(attackDir, 0.35, (math.random() - 0.5)), bot), 62, { Team = bot.team, IsBot = true })
			end
		end
	end
	bot.cooldown = (bot.diff and bot.diff.KickCooldown or Config.Bot.KickCooldown) + math.random() * 0.5
end

local function keeperThink(bot, ball, ballPos, ballVel, dt)
	local f = bot.field
	local attackDir = (bot.team == "Home") and 1 or -1
	local myGoalX = f.cx - attackDir * f.halfL
	local distToBall = flatDist(bot.root.Position, ballPos)

	-- How close is the ball to my goal mouth?
	local ballDistGoal = math.abs(ballPos.X - myGoalX)
	local shotThreat = ballDistGoal < 30
		and (ballVel.X * -attackDir) > 10 -- moving toward my goal
		and math.abs(ballPos.Z) < f.goalW

	local target
	if shotThreat and distToBall < 22 then
		-- Rush to intercept: aim where the ball will be
		local t = math.min(distToBall / Config.Bot.KeeperDiveSpeed, 0.6)
		target = ballPos + ballVel * t
		target = Vector3.new(clamp(target.X, myGoalX - attackDir * 2, myGoalX + attackDir * 16), 0, clamp(target.Z, -f.goalW / 2 + 1, f.goalW / 2 - 1))
	elseif distToBall < 10 then
		target = ballPos -- smother a loose ball in the box
	else
		-- Stay on the line, shadow the ball laterally
		target = Vector3.new(
			myGoalX + attackDir * 4,
			0,
			clamp(ballPos.Z * 0.4, -f.goalW / 2 + 2, f.goalW / 2 - 2)
		)
	end

	-- Save / punch
	if distToBall < Config.Bot.KickRange and bot.cooldown <= 0 and ballPos.Y < 8 then
		local dir
		if shotThreat then
			-- parry away from goal
			dir = Vector3.new(-attackDir * 0.4, 0.9, (math.random() - 0.5) * 1.6).Unit
			BallService.Kick(errJitter(dir, bot), 58 + math.random() * 12, { Team = bot.team, IsBot = true })
		else
			-- distribute upfield
			dir = Vector3.new(attackDir * 0.8, 0.5, (math.random() - 0.5)).Unit
			BallService.Kick(errJitter(dir, bot), 55 + math.random() * 10, { Team = bot.team, IsBot = true })
		end
		bot.cooldown = Config.Bot.KickCooldown + 0.4
	end

	return target
end

local function fieldThink(bot, ball, ballPos, ballVel, dt)
	local f = bot.field
	local attackDir = (bot.team == "Home") and 1 or -1
	local oppGoalX = f.cx + attackDir * f.halfL
	local distToBall = flatDist(bot.root.Position, ballPos)
	local possession = ball:GetAttribute("PossessionTeam")
	local teamHasBall = possession == bot.team
	local enemyHasBall = possession ~= "" and possession ~= bot.team
	_ = enemyHasBall

	local target
	if bot.chaser then
		-- Run at the ball's future position
		local lead = math.min(distToBall / Config.Bot.SprintSpeed, 0.5)
		target = ballPos + ballVel * lead
	elseif teamHasBall and (bot.role == "ATT" or bot.role == "MID") then
		-- Push up in support
		target = bot.home + Vector3.new(attackDir * f.halfL * 0.32, 0, (ballPos.Z - bot.home.Z) * 0.25)
		if bot.role == "ATT" and (ballPos.X - f.cx) * attackDir > 10 then
			target += Vector3.new(attackDir * 12, 0, (math.random() - 0.5) * 10)
		end
	else
		-- Hold shape, shift toward the ball
		target = bot.home + (ballPos - bot.home) * 0.22
		-- Defenders drop deeper when ball is near their goal
		if bot.role == "DEF" and ((ballPos.X - f.cx) * attackDir) < -30 then
			target += Vector3.new(-attackDir * 10, 0, 0)
		end
	end

	target = Vector3.new(
		clamp(target.X, f.cx - f.halfL + 4, f.cx + f.halfL - 4),
		0,
		clamp(target.Z, -f.halfW + 4, f.halfW - 4)
	)

	-- Shoot / pass / tackle decisions, gated by reaction delay
	if distToBall < Config.Bot.KickRange and bot.cooldown <= 0 and ballPos.Y < 8 then
		if bot.reactUntil == 0 then
			bot.reactUntil = os.clock() + (bot.diff and bot.diff.Reaction or 0.3)
		elseif os.clock() >= bot.reactUntil then
			bot.reactUntil = 0
			decideKick(bot, ballPos, ballVel, attackDir, oppGoalX)
		end
	else
		bot.reactUntil = 0
	end

	return target
end

local function moveBot(bot, target, dt, sprint)
	local f = bot.field
	local pos = bot.root.Position
	local toTarget = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	local dist = toTarget.Magnitude

	local speed = sprint and Config.Bot.SprintSpeed or Config.Bot.Speed
	if bot.diff then
		speed = bot.diff.Speed + (sprint and 4 or 0)
	end
	if bot.role == "GK" then
		speed = Config.Bot.KeeperSpeed
	end

	if bot.lunge > 0 then
		bot.lunge -= dt
		local step = bot.lungeDir * Config.Bot.KeeperDiveSpeed * dt
		local newPos = pos + step
		bot.model:PivotTo(CFrame.lookAt(
			Vector3.new(newPos.X, GROUND_Y, newPos.Z),
			Vector3.new(newPos.X + bot.lungeDir.X, GROUND_Y, newPos.Z + bot.lungeDir.Z)
		))
		return
	end

	if dist > 0.6 then
		local dir = toTarget.Unit
		local stepLen = math.min(speed * dt, dist)
		local newPos = pos + dir * stepLen
		newPos = Vector3.new(
			clamp(newPos.X, f.cx - f.halfL + 2, f.cx + f.halfL - 2),
			GROUND_Y,
			clamp(newPos.Z, -f.halfW + 2, f.halfW - 2)
		)
		bot.model:PivotTo(CFrame.lookAt(newPos, newPos + dir))
	else
		-- Idle: face the ball
		local ball = BallService.GetBall()
		if ball then
			local bp = ball.Position
			local face = Vector3.new(bp.X - pos.X, 0, bp.Z - pos.Z)
			if face.Magnitude > 0.1 then
				bot.model:PivotTo(CFrame.lookAt(pos, pos + face.Unit))
			end
		end
	end
end

function AIService.Update(dt)
	local ball = BallService.GetBall()
	if not ball or #bots == 0 then
		return
	end
	local ballPos = ball.Position
	local ballVel = ball.AssemblyLinearVelocity

	decisionTimer -= dt
	if decisionTimer <= 0 then
		decisionTimer = Config.Bot.DecisionInterval
		assignChasers(ballPos)
	end

	for _, b in ipairs(bots) do
		b.cooldown = math.max(0, b.cooldown - dt)
		local f = b.field
		local distToBall = flatDist(b.root.Position, ballPos)
		local sprint = b.chaser or (b.role == "GK" and distToBall < 20)

		local target
		if b.role == "GK" then
			-- Dive trigger
			local attackDir = (b.team == "Home") and 1 or -1
			local myGoalX = f.cx - attackDir * f.halfL
			local ballDistGoal = math.abs(ballPos.X - myGoalX)
			local threat = ballDistGoal < 28 and (ballVel.X * -attackDir) > 12 and math.abs(ballPos.Z) < f.goalW + 4
			if threat and distToBall < 24 and b.lunge <= 0 then
				-- Reaction delay before the dive triggers.
				local react = b.diff and b.diff.Reaction or 0.3
				if b.diveAt == nil then
					b.diveAt = os.clock() + react
				end
				if os.clock() >= b.diveAt then
					b.diveAt = nil
					local t = math.min(distToBall / Config.Bot.KeeperDiveSpeed, 0.5)
					local intercept = ballPos + ballVel * t
					b.lungeDir = Vector3.new(intercept.X - b.root.Position.X, 0, intercept.Z - b.root.Position.Z)
					if b.lungeDir.Magnitude > 0.1 then
						b.lungeDir = b.lungeDir.Unit
						b.lunge = 0.45
					end
				end
			elseif not threat then
				b.diveAt = nil
			end
			target = keeperThink(b, ball, ballPos, ballVel, dt)
		else
			target = fieldThink(b, ball, ballPos, ballVel, dt)
		end

		if target then
			moveBot(b, target, dt, sprint)
		end
	end
end

return AIService
