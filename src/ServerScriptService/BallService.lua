--!strict
-- The match ball: physics, kicking, possession and dribble control.
-- The server owns the ball's physics at all times (network owner = nil) and
-- re-pins ownership on a timer so clients cannot hijack it. All touches and
-- kicks are applied here, server-side.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Config = require(game.ReplicatedStorage.Config)

local BallService = {}

local ball: BasePart? = nil
local dribbler: Player? = nil -- player currently controlling the ball
local touchClock = 0 -- time since the last dribble touch
local ownerClock = 0 -- time since ownership was re-asserted
local scanClock = 0 -- time since the last possession scan
local loopConn: RBXScriptConnection? = nil

-- Extra non-player contestants (AI bots) supplied by another service.
type Contestant = { pos: Vector3, team: string, userId: number }
local contestantSource: (() -> { Contestant })? = nil
local teamProvider: ((player: Player) -> string)? = nil
local statsProvider: ((player: Player, stat: string) -> number?)? = nil
local skillMods: ((player: Player) -> { [string]: number })? = nil

function BallService.SetContestantSource(fn: () -> { Contestant })
	contestantSource = fn
end

-- Active modes register their own team mapping (duel A/B sides, match, etc.).
function BallService.SetTeamProvider(fn: ((player: Player) -> string)?)
	teamProvider = fn
end

-- Stat lookups for dribble feel (DRI drives touch distance/control radius).
function BallService.SetStatsProvider(fn: ((player: Player, stat: string) -> number?)?)
	statsProvider = fn
end

-- Equipped-skill modifiers (Control passives affect the catchment).
function BallService.SetSkillMods(fn: ((player: Player) -> { [string]: number })?)
	skillMods = fn
end

local function skillMod(player: Player, key: string, fallback: number): number
	if skillMods then
		local m = skillMods(player)
		local v = m and m[key]
		if typeof(v) == "number" then
			return v
		end
	end
	return fallback
end

local function statOf(player: Player, name: string): number
	if statsProvider then
		return statsProvider(player, name) or 60
	end
	return 60
end

local function playerTeam(player: Player): string
	if teamProvider then
		return teamProvider(player)
	end
	return "Home"
end

function BallService.TeamOf(player: Player): string
	return playerTeam(player)
end

local function contestants(): { Contestant }
	local list = {}
	for _, pl in Players:GetPlayers() do
		local char = pl.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			table.insert(list, { pos = hrp.Position, team = playerTeam(pl), userId = pl.UserId })
		end
	end
	if contestantSource then
		for _, c in contestantSource() do
			table.insert(list, c)
		end
	end
	return list
end

local function rootPart(player: Player): BasePart?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function setDribbler(player: Player?)
	dribbler = player
	touchClock = 0
end

local function scanPossession(b: BasePart)
	-- Nearest contestant within range claims the ball.
	local bp = b.Position
	if bp.Y > Config.Dribble.ClaimHeight + 4 then
		return -- nothing can claim a ball this high
	end
	local best: Contestant? = nil
	local bestDist = math.huge
	for _, c in contestants() do
		-- Higher DRI = a wider first-touch catchment; Control skills widen it
		-- and aerial skills extend the claim height for that contestant.
		local radius = Config.Dribble.ControlRadius
		local claimH = Config.Dribble.ClaimHeight
		if c.userId ~= 0 then
			local pl = Players:GetPlayerByUserId(c.userId)
			if pl then
				radius += Config.Curves.ControlBonus(statOf(pl, "DRI"))
				radius *= skillMod(pl, "CtrlRadius", 1)
				claimH += skillMod(pl, "ClaimH", 0)
			end
		end
		if bp.Y > claimH then
			continue
		end
		local d = (c.pos - bp).Magnitude
		if d < radius and d < bestDist then
			bestDist = d
			best = c
		end
	end
	if not best then
		return
	end
	b:SetAttribute("PossessionTeam", best.team)
	b:SetAttribute("PossessionUserId", best.userId)

	local pl = if best.userId ~= 0 then Players:GetPlayerByUserId(best.userId) else nil
	if pl ~= dribbler then
		if pl then
			-- First touch: kill most of the ball's pace so it sticks.
			-- Control skills (Cushion, Ball Trapping) dampen it further.
			local vel = b.AssemblyLinearVelocity
			local hrp = rootPart(pl)
			local runnerSpeed = hrp and Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z).Magnitude or 0
			if vel.Magnitude > runnerSpeed + 6 then
				b.AssemblyLinearVelocity = vel * Config.Dribble.FirstTouchDampen * skillMod(pl, "CtrlDamp", 1)
			end
		end
		setDribbler(pl)
	end
end

local function dribbleStep(b: BasePart, dt: number)
	local pl = dribbler
	local hrp = pl and rootPart(pl)
	if not (pl and hrp) then
		setDribbler(nil)
		return
	end

	local bp = b.Position
	local dist = (hrp.Position - bp).Magnitude
	local ballVel = b.AssemblyLinearVelocity

	-- Lost it: kicked away, too far, or too high to control.
	if dist > Config.Dribble.ControlRadius + 3 or ballVel.Magnitude > Config.Dribble.MaxBallSpeed * 0.5 or bp.Y > Config.Dribble.ClaimHeight + 1.5 then
		setDribbler(nil)
		return
	end

	local moveVel = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z)
	local speed = moveVel.Magnitude
	local sprinting = speed > Config.Movement.Walk + 2

	if speed > 2 and bp.Y < Config.Dribble.ClaimHeight then
		-- Touch the ball ahead in rhythm with the run.
		touchClock += dt
		local interval = if sprinting then Config.Dribble.SprintTouchInterval else Config.Dribble.TouchInterval
		if touchClock >= interval then
			touchClock = 0
			local dir = moveVel.Unit
			-- Aim the touch at a point ahead of the runner: better DRI touches
			-- the ball further, buying space at speed.
			local ahead = hrp.Position + dir * Config.Curves.TouchAhead(statOf(pl, "DRI"))
			local to = Vector3.new(ahead.X - bp.X, 0, ahead.Z - bp.Z)
			local push = math.max(to.Magnitude / interval * 0.9, speed * Config.Dribble.TouchBoost)
			b.AssemblyLinearVelocity = to.Magnitude < 0.1 and dir * push or to.Unit * push
			b.AssemblyAngularVelocity = Vector3.new(dir.Z, 0, -dir.X) * speed * 0.4
		end
	else
		touchClock = 0
		-- Idle: keep the ball parked at the player's feet.
		if dist > Config.Dribble.IdlePark and ballVel.Magnitude < 8 then
			local pull = (hrp.Position + hrp.CFrame.LookVector * 1.5 - bp)
			b.AssemblyLinearVelocity = Vector3.new(pull.X, 0, pull.Z).Unit * math.min(pull.Magnitude * 4, 10)
		end
	end
end

local function update(dt: number)
	local b = ball
	if not b then
		return
	end

	-- Anti-exploit: server always simulates the ball.
	ownerClock += dt
	if ownerClock >= Config.Dribble.ReassertOwnerSec then
		ownerClock = 0
		local ok, err = pcall(function()
			b:SetNetworkOwner(nil)
		end)
		if not ok then
			warn("[Ball] SetNetworkOwner failed:", err)
		end
	end

	-- Anti-exploit: clamp absurd velocities.
	local vel = b.AssemblyLinearVelocity
	if vel.Magnitude > Config.Dribble.MaxBallSpeed then
		b.AssemblyLinearVelocity = vel.Unit * Config.Dribble.MaxBallSpeed
	end

	scanClock += dt
	if scanClock >= 0.12 then
		scanClock = 0
		scanPossession(b)
	end

	-- Replay buffer: keep ~4s of ball positions for goal replays.
	replayClock += dt
	if replayClock >= 0.1 then
		replayClock = 0
		table.insert(replayBuffer, b.Position)
		if #replayBuffer > 40 then
			table.remove(replayBuffer, 1)
		end
	end

	dribbleStep(b, dt)
end

local replayClock = 0
local replayBuffer: { Vector3 } = {}

-- Last ~4s of ball positions (10 Hz), for client goal replays.
function BallService.ReplayBuffer(): { Vector3 }
	return table.clone(replayBuffer)
end

function BallService.ClearReplay()
	table.clear(replayBuffer)
end

function BallService.Init(parent: Instance): BasePart
	if ball then
		return ball :: BasePart
	end
	local b = Instance.new("Part")
	b.Name = "Ball"
	b.Shape = Enum.PartType.Ball
	b.Size = Vector3.new(2.2, 2.2, 2.2)
	b.Color = Color3.fromRGB(245, 245, 245)
	b.Material = Enum.Material.SmoothPlastic
	b.CustomPhysicalProperties = PhysicalProperties.new(0.72, 0.4, 0.25)
	ball = b
	pcall(function()
		b:SetNetworkOwner(nil)
	end)
	b.Parent = parent

	-- Visual upgrade: welded panel patches over the physics sphere. The
	-- patches are non-collide decorations locked to the ball's transform,
	-- so physics, sensors and trails are unaffected.
	local visual = Instance.new("Model")
	visual.Name = "BallPanels"
	local PATCHES = 26
	local golden = math.pi * (3 - math.sqrt(5))
	for i = 0, PATCHES - 1 do
		local y = 1 - (i + 0.5) / PATCHES * 2
		local r = math.sqrt(math.max(0, 1 - y * y))
		local theta = golden * i
		local dir = Vector3.new(math.cos(theta) * r, y, math.sin(theta) * r)
		local patch = Instance.new("Part")
		patch.Name = "Panel"
		patch.Shape = Enum.PartType.Ball
		patch.Size = Vector3.new(0.55, 0.55, 0.16)
		patch.Color = Color3.fromRGB(30, 32, 38)
		patch.Material = Enum.Material.SmoothPlastic
		patch.CanCollide = false
		patch.CanQuery = false
		patch.CanTouch = false
		patch.Massless = true
		patch.CFrame = b.CFrame * CFrame.new(dir * 1.04) * CFrame.lookAt(Vector3.zero, dir)
		patch.Parent = visual
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = b
		weld.Part1 = patch
		weld.Parent = patch
	end
	visual.Parent = parent

	BallService.ResetTo(Vector3.new(0, 3, 0))

	if not loopConn then
		loopConn = RunService.Heartbeat:Connect(update)
	end
	Players.PlayerRemoving:Connect(function(pl)
		if dribbler == pl then
			setDribbler(nil)
		end
	end)
	return b
end

function BallService.GetBall(): BasePart?
	return ball
end

function BallService.Dribbler(): Player?
	return dribbler
end

function BallService.IsPossessedBy(player: Player): boolean
	return dribbler == player
end

function BallService.ReleasePossession(player: Player?)
	if not player or dribbler == player then
		setDribbler(nil)
	end
end

function BallService.ResetTo(position: Vector3)
	if not ball then
		return
	end
	ball.CFrame = CFrame.new(position)
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	ball:SetAttribute("PossessionTeam", "")
	ball:SetAttribute("PossessionUserId", 0)
	ball:SetAttribute("LastKickerUserId", 0)
	ball:SetAttribute("LastKickerTeam", "")
	ball:SetAttribute("LastKickTime", 0)
	setDribbler(nil)
end

-- direction: Vector3 (normalized internally).
-- info: { UserId, Team, IsBot, Lift } — Lift is the upward power fraction.
function BallService.Kick(direction: Vector3, power: number, info: any?)
	if not ball then
		return
	end
	local dir = direction
	if typeof(dir) ~= "Vector3" or dir.Magnitude < 0.01 then
		dir = Vector3.new(0, 0, 1)
	else
		dir = dir.Unit
	end

	local lift = (info and info.Lift) or 0.1
	ball.AssemblyLinearVelocity = dir * power + Vector3.new(0, power * lift, 0)
	ball.AssemblyAngularVelocity = Vector3.new(
		math.random(-30, 30), math.random(-30, 30), math.random(-30, 30)
	)

	if info then
		ball:SetAttribute("LastKickerUserId", info.UserId or 0)
		ball:SetAttribute("LastKickerTeam", info.Team or "")
		if info.Team and info.Team ~= "" then
			ball:SetAttribute("PossessionTeam", info.Team)
		end
	end
	ball:SetAttribute("LastKickTime", os.clock())
	setDribbler(nil)
end

return BallService
