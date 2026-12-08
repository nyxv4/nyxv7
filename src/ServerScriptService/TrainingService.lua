--!strict
-- Training mode on the arena pitch: free play, shooting targets, passing
-- gates, dribble course, penalty practice, keeper drill + ball reset.
-- In-training players may also try any skill (checked by the skill system).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local BallService = require(script.Parent.BallService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)

local TrainingService = {}

local FIELD = { cx = Config.Arena.CenterX, halfL = Config.Arena.Length / 2, halfW = Config.Arena.Width / 2,
	goalW = Config.Arena.GoalWidth, goalH = Config.Arena.GoalHeight }

local session: any = nil -- { Player, Drill, Props, Score, Next }
local loopConn: RBXScriptConnection? = nil

local function tpPlayer(x: number, z: number)
	local c = session and session.Player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	if h and h:IsA("BasePart") then
		h.CFrame = CFrame.new(FIELD.cx + x, 3, z)
		h.AssemblyLinearVelocity = Vector3.zero
	end
end

local function marker(size: Vector3, cf: CFrame, color: Color3, name: string): Part
	local p = Instance.new("Part")
	p.Size = size; p.CFrame = cf; p.Color = color; p.Name = name
	p.Anchored = true; p.CanCollide = false; p.CanQuery = true
	p.Transparency = 0.25; p.Material = Enum.Material.Neon
	p.Parent = workspace
	return p
end

local function cleanup()
	if session then
		for _, p in session.Props do
			p:Destroy()
		end
	end
	if loopConn then
		loopConn:Disconnect()
		loopConn = nil
	end
	session = nil
end

local function notify(text: string)
	if session and session.Player.Parent then
		Remotes.Get("Notify"):FireClient(session.Player, text)
	end
end

local function setScore(n: number)
	session.Score = n
	session.Player:SetAttribute("TrainingScore", n)
end

local function ballAt(x: number, z: number)
	BallService.ResetTo(Vector3.new(FIELD.cx + x, 3, z))
end

-- ---------- drill setup ----------

local function setupFreeplay()
	ballAt(-10, 0)
	tpPlayer(-14, 0)
	notify("Free play — do anything. Ball reset is in the training panel.")
end

local function setupTargets()
	-- Four neon targets hanging in the +X goal mouth.
	local gx = FIELD.cx + FIELD.halfL
	local props = session.Props
	local idx = 0
	for _, z in ipairs({ -FIELD.goalW / 4, FIELD.goalW / 4 }) do
		for _, y in ipairs({ 2.5, FIELD.goalH - 2.5 }) do
			idx += 1
			local t = marker(Vector3.new(0.5, 3, 4), CFrame.new(gx - 1, y, z), Color3.fromRGB(255, 90, 90), "Target" .. idx)
			t.Touched:Connect(function(hit)
				if BallService.GetBall() == hit and session and session.Drill == "targets" then
					t.Transparency = 1
					setScore(session.Score + 1)
					notify(`Target {session.Score} down!`)
					task.delay(0.8, function()
						if session and session.Drill == "targets" then
							t.Transparency = 0.25
							ballAt(-10, 0)
						end
					end)
				end
			end)
			table.insert(props, t)
		end
	end
	ballAt(-10, 0)
	tpPlayer(-16, 0)
	notify("Hit the red targets in the goal!")
end

local function setupGates()
	-- Gates down the middle; pass the ball between the poles in order.
	local n = Config.Training.Gates
	local props = session.Props
	session.Next = 1
	for i = 1, n do
		local x = -FIELD.halfL * 0.6 + (i - 1) * (FIELD.halfL * 1.2 / (n - 1))
		local z = (i % 2 == 0 and 1 or -1) * FIELD.halfW * 0.3
		for _, dz in ipairs({ -3, 3 }) do
			table.insert(props, marker(Vector3.new(0.6, 6, 0.6), CFrame.new(FIELD.cx + x, 3, z + dz), Color3.fromRGB(90, 170, 255), "Gate"))
		end
	end
	ballAt(-FIELD.halfL * 0.75, 0)
	tpPlayer(-FIELD.halfL * 0.8, 0)
	notify("Pass the ball through the gates in order!")
end

local function setupCourse()
	-- Slalom poles; dribble past each marker in order with possession.
	local n = Config.Training.Course
	local props = session.Props
	session.Next = 1
	for i = 1, n do
		local x = -FIELD.halfL * 0.55 + (i - 1) * (FIELD.halfL * 1.05 / (n - 1))
		local z = math.sin(i * 1.1) * FIELD.halfW * 0.5
		table.insert(props, marker(Vector3.new(0.7, 7, 0.7), CFrame.new(FIELD.cx + x, 3.5, z), Color3.fromRGB(255, 200, 60), "Pole" .. i))
	end
	ballAt(-FIELD.halfL * 0.7, 0)
	tpPlayer(-FIELD.halfL * 0.75, 0)
	notify("Dribble around the yellow poles in order!")
end

local function setupPenalty()
	-- Reuse the duel-arena spot convention: ball 30 out, keeper on line.
	session.Spot = Vector3.new(FIELD.cx + FIELD.halfL - 30, 3, 0)
	ballAt(session.Spot.X - FIELD.cx, 0)
	tpPlayer(session.Spot.X - FIELD.cx - 6, 0)
	notify("Penalty practice — shoot past the keeper!")
end

local function setupKeeper()
	tpPlayer(FIELD.halfL - 6, 0)
	ballAt(0, 0)
	session.ShotTimer = 2
	notify("Keeper drill — save the shots! Dive with your tackle button in the box.")
end

local SETUPS = {
	freeplay = setupFreeplay,
	targets = setupTargets,
	gates = setupGates,
	course = setupCourse,
	penalty = setupPenalty,
	keeper = setupKeeper,
}

-- ---------- per-drill update ----------

local function updateGates()
	local ball = BallService.GetBall()
	if not ball or session.Next > Config.Training.Gates then
		return
	end
	local i = session.Next
	local x = -FIELD.halfL * 0.6 + (i - 1) * (FIELD.halfL * 1.2 / (Config.Training.Gates - 1))
	local z = (i % 2 == 0 and 1 or -1) * FIELD.halfW * 0.3
	local bp = ball.Position
	if math.abs(bp.X - (FIELD.cx + x)) < 1.2 and math.abs(bp.Z - z) < 2.8 and bp.Y < 6 then
		session.Next += 1
		setScore(session.Score + 1)
		notify(`Gate {i} clear!`)
		if session.Next > Config.Training.Gates then
			notify("All gates cleared! +60 XP")
			ProgressionService.AddXP(session.Player, Config.XP.TrainingDrill)
		end
	end
end

local function updateCourse(dt: number)
	local ball = BallService.GetBall()
	if not ball or session.Next > Config.Training.Course then
		return
	end
	local c = session.Player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	if not (h and h:IsA("BasePart")) then
		return
	end
	if ball:GetAttribute("PossessionUserId") ~= session.Player.UserId then
		return
	end
	local i = session.Next
	local x = -FIELD.halfL * 0.55 + (i - 1) * (FIELD.halfL * 1.05 / (Config.Training.Course - 1))
	local z = math.sin(i * 1.1) * FIELD.halfW * 0.5
	if (h.Position - Vector3.new(FIELD.cx + x, 0, z)).Magnitude < 5 then
		session.Next += 1
		setScore(session.Score + 1)
		notify(`Pole {i} done!`)
		if session.Next > Config.Training.Course then
			notify("Course complete! +60 XP")
			ProgressionService.AddXP(session.Player, Config.XP.TrainingDrill)
		end
	end
end

local function updatePenalty(dt: number)
	local ball = BallService.GetBall()
	if not ball then
		return
	end
	local bp = ball.Position
	-- Scored = crossed the +X line inside the mouth; missed = behind wide/over; reset.
	if bp.X > FIELD.cx + FIELD.halfL then
		local scored = math.abs(bp.Z) < FIELD.goalW / 2 and bp.Y < FIELD.goalH
		session.WaitFor = os.clock() + 1.2
		if scored then
			setScore(session.Score + 1)
			notify("GOAL! Nice penalty.")
			ProgressionService.AddXP(session.Player, 15)
		else
			notify("Missed — try again.")
		end
		task.delay(1, function()
			if session and session.Drill == "penalty" then
				ballAt(session.Spot.X - FIELD.cx, 0)
				tpPlayer(session.Spot.X - FIELD.cx - 6, 0)
			end
		end)
	end
end

local function updateKeeper(dt: number)
	session.ShotTimer -= dt
	if session.ShotTimer <= 0 then
		session.ShotTimer = 4 + math.random() * 2
		local ball = BallService.GetBall()
		if ball then
			ballAt(0, (math.random() - 0.5) * 20)
			local target = Vector3.new(FIELD.cx + FIELD.halfL, 2 + math.random() * 5, (math.random() - 0.5) * (FIELD.goalW - 4))
			local dir = (target - ball.Position)
			BallService.Kick(dir.Magnitude < 0.1 and Vector3.new(1, 0.3, 0) or dir.Unit, 70 + math.random() * 20, { Team = "Away", IsBot = true })
		end
	end
	local ball = BallService.GetBall()
	if ball then
		local bp = ball.Position
		if bp.X > FIELD.cx + FIELD.halfL - 2 and math.abs(bp.Z) < FIELD.goalW / 2 and bp.Y < FIELD.goalH then
			-- conceded
			notify("They scored! Reset...")
			task.delay(1.2, function()
				if session and session.Drill == "keeper" then
					tpPlayer(FIELD.halfL - 6, 0)
					ballAt(0, 0)
				end
			end)
			session.ShotTimer = 3
			session.WaitFor = os.clock() + 1.5
		elseif session.WaitFor == nil and bp.X > FIELD.cx + FIELD.halfL - 26 and bp.X < FIELD.cx + FIELD.halfL - 8 and math.abs(bp.Z) < FIELD.goalW then
			-- ball in the six-yard area moving slow or touched by player = save
			local vel = ball.AssemblyLinearVelocity
			if vel.Magnitude < 25 or ball:GetAttribute("LastKickerUserId") == session.Player.UserId then
				setScore(session.Score + 1)
				notify(`SAVE! ({session.Score})`)
				session.WaitFor = os.clock() + 1.5
				task.delay(1.2, function()
					if session and session.Drill == "keeper" then
						ballAt(0, 0)
					end
				end)
			end
		end
	end
end

local function update(dt: number)
	if not session then
		return
	end
	if session.WaitFor and os.clock() < session.WaitFor then
		return
	end
	session.WaitFor = nil
	if session.Drill == "gates" then
		updateGates()
	elseif session.Drill == "course" then
		updateCourse(dt)
	elseif session.Drill == "penalty" then
		updatePenalty(dt)
	elseif session.Drill == "keeper" then
		updateKeeper(dt)
	end
end

-- ---------- public ----------

function TrainingService.InTraining(player: Player): boolean
	return session ~= nil and session.Player == player
end

function TrainingService.Start(player: Player, drill: string): any
	if session then
		return { ok = false, reason = "A training session is already running" }
	end
	if not table.find(Config.Training.Drills, drill) then
		return { ok = false, reason = "Unknown drill" }
	end
	local char = player.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then
		return { ok = false, reason = "Your character is not ready yet" }
	end
	session = { Player = player, Drill = drill, Props = {}, Score = 0, Next = 1 }
	player:SetAttribute("TrainingScore", 0)
	SETUPS[drill]()
	loopConn = RunService.Heartbeat:Connect(update)
	return { ok = true }
end

function TrainingService.Action(player: Player, action: string)
	if not session or session.Player ~= player then
		return
	end
	if action == "ResetBall" then
		ballAt(session.Spot and (session.Spot.X - FIELD.cx) or -10, 0)
		notify("Ball reset.")
	elseif action == "Stop" then
		TrainingService.Stop(player)
	end
end

function TrainingService.Stop(player: Player?)
	if session and (not player or session.Player == player) then
		local p = session.Player
		p:SetAttribute("TrainingScore", nil)
		cleanup()
		if p.Parent then
			local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
			local c = p.Character
			local h = c and c:FindFirstChild("HumanoidRootPart")
			if spawn and h and h:IsA("BasePart") then
				h.CFrame = CFrame.new(spawn.Position + Vector3.new(0, 4, 0))
				h.AssemblyLinearVelocity = Vector3.zero
			end
		end
		Remotes.Get("Notify"):FireClient(p, "Training ended")
	end
end

function TrainingService.IsActive(): boolean
	return session ~= nil
end

Players.PlayerRemoving:Connect(function(player)
	if session and session.Player == player then
		cleanup()
	end
end)

return TrainingService
