--!strict
-- Server-authoritative gameplay actions. Every client input arrives through
-- the Action remote, is type-checked, rate-limited per action and validated
-- against ball distance / keeper zone before it touches the world.
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local BallService = require(script.Parent.BallService)
local StatsService = require(script.Parent.StatsService)
local SkillService = require(script.Parent.SkillService)

local ActionService = {}

local A = Config.Action
local P = Config.Pitch

-- [player] = { [actionType] = os.clock() of last accepted call }
local cooldowns: { [Player]: { [string]: number } } = {}
-- [player] = os.clock() of last accepted Action remote call of any kind
local lastAny: { [Player]: number } = {}
-- [player] = os.clock() until which movement is locked (slide / dive)
local moveLock: { [Player]: number } = {}

local function char(player: Player): (BasePart?, Humanoid?)
	local c = player.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart")
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if hrp and hrp:IsA("BasePart") then
		return hrp, hum
	end
	return nil, nil
end

local function unit3(v: any): Vector3?
	if typeof(v) ~= "Vector3" or v.Magnitude < 0.01 then
		return nil
	end
	return v.Unit
end

local function validDirection(v: any): Vector3
	-- Only the horizontal aim is trusted; height comes from the action type.
	local d = unit3(v)
	if not d then
		return Vector3.new(0, 0, 1)
	end
	return Vector3.new(d.X, 0, d.Z).Unit
end

local function ballNear(hrp: BasePart, range: number): BasePart?
	local ball = BallService.GetBall()
	if not ball then
		return nil
	end
	if (hrp.Position - ball.Position).Magnitude > range then
		return nil
	end
	return ball
end

-- Player rating with a playable default while data loads.
local function stat(player: Player, name: string): number
	return StatsService.Stat(player, name) or 60
end

-- Aim jitter: spread is in radians, applied as small horizontal noise.
local function jitter(dir: Vector3, spread: number): Vector3
	if spread <= 0 then
		return dir
	end
	local n = dir + Vector3.new((math.random() - 0.5) * 2 * spread, 0, (math.random() - 0.5) * 2 * spread)
	return n.Magnitude < 0.05 and dir or n.Unit
end

-- A goal's mouth centre. sign = +1 for the +X goal, -1 for -X.
local function goalCenter(sign: number): Vector3
	return Vector3.new(sign * (P.Length / 2), 0, 0)
end

local function nearestGoalSign(pos: Vector3): number
	return pos.X >= 0 and 1 or -1
end

-- Inside a penalty box = keeper actions allowed.
local function inKeeperZone(hrp: BasePart): boolean
	local pos = hrp.Position
	return math.abs(pos.X) > (P.Length / 2 - P.BoxDepth)
		and math.abs(pos.X) < (P.Length / 2 + P.GoalDepth + 4)
		and math.abs(pos.Z) < (P.BoxWidth / 2 + 4)
end

local function applyStance(player: Player, hum: Humanoid, stance: string?)
	if moveLock[player] and os.clock() < moveLock[player] then
		hum.WalkSpeed = 0
		return
	end
	local speed
	if stance == "Sprint" and player:GetAttribute("Exhausted") ~= true then
		speed = Config.Curves.SprintSpeed(stat(player, "PAC"))
	elseif stance == "Jockey" then
		speed = Config.Movement.Jockey * SkillService.Mod(player, "Jockey")
	else
		speed = Config.Curves.RunSpeed(stat(player, "PAC"))
	end
	-- Physical + contextual passives.
	speed *= SkillService.Mod(player, "Speed")
	local ball = BallService.GetBall()
	if BallService.IsPossessedBy(player) then
		speed *= SkillService.Mod(player, "DribbleSpeed")
	else
		speed *= SkillService.Mod(player, "RecoverySpeed")
		if ball then
			local ballTeam = ball:GetAttribute("PossessionTeam") or ""
			if ballTeam ~= "" and ballTeam ~= BallService.TeamOf(player) then
				speed *= SkillService.Mod(player, "PressSpeed")
			end
		end
	end
	hum.WalkSpeed = speed
end

-- -------- individual actions --------

local function doShoot(player: Player, hrp: BasePart, action: any)
	if not ballNear(hrp, Config.Kick.Range) then
		return
	end
	local charge = math.clamp(tonumber(action.Charge) or 0, 0, 1)
	local sho = stat(player, "SHO")
	local power = (A.Shoot.MinPower + (A.Shoot.MaxPower - A.Shoot.MinPower) * charge)
		* Config.Curves.ShotPowerMult(sho)
	BallService.Kick(jitter(validDirection(action.Dir), Config.Curves.ShotSpread(sho)), power, {
		UserId = player.UserId, Team = BallService.TeamOf(player), Lift = A.Shoot.Lift,
	})
end

local function bestPassTarget(player: Player, hrp: BasePart, dir: Vector3, lead: number): (Vector3?, number)
	-- Most aligned teammate (player or bot contestant) in the aim direction.
	local ball = BallService.GetBall()
	if not ball then
		return nil, 0
	end
	local best: Vector3? = nil
	local bestScore = -math.huge
	local bestDist = 0
	for _, pl in Players:GetPlayers() do
		if pl ~= player then
			local other = select(1, char(pl))
			if other then
				local to = other.Position - ball.Position
				local flat = Vector3.new(to.X, 0, to.Z)
				if flat.Magnitude > 4 then
					local align = flat.Unit:Dot(dir)
					local score = align * 2 - flat.Magnitude / 90
					if align > 0.25 and score > bestScore then
						bestScore = score
						best = other.Position + Vector3.new(other.AssemblyLinearVelocity.X, 0, other.AssemblyLinearVelocity.Z) * lead
						bestDist = flat.Magnitude
					end
				end
			end
		end
	end
	return best, bestDist
end

local function doPass(player: Player, hrp: BasePart, action: any)
	local ball = ballNear(hrp, Config.Kick.Range)
	if not ball then
		return
	end
	local pas = stat(player, "PAS")
	local dir = validDirection(action.Dir)
	local target, dist = bestPassTarget(player, hrp, dir, A.Pass.Lead * Config.Curves.PassLead(pas))
	local power, aim = A.Pass.BasePower, dir
	if target then
		aim = (target - ball.Position)
		aim = Vector3.new(aim.X, 0, aim.Z)
		aim = aim.Magnitude < 0.1 and dir or aim.Unit
		power = math.clamp(A.Pass.BasePower + dist * 0.55, A.Pass.BasePower, A.Pass.MaxPower)
	end
	power *= Config.Curves.PassPowerMult(pas)
	BallService.Kick(jitter(aim, Config.Curves.PassSpread(pas)), power, { UserId = player.UserId, Team = BallService.TeamOf(player), Lift = 0.04 })
end

local function doThrough(player: Player, hrp: BasePart, action: any)
	local ball = ballNear(hrp, Config.Kick.Range)
	if not ball then
		return
	end
	local pas = stat(player, "PAS")
	local dir = validDirection(action.Dir)
	local target, dist = bestPassTarget(player, hrp, dir, A.Through.Lead * Config.Curves.PassLead(pas))
	local power = A.Through.BasePower
	local aim = dir
	if target then
		aim = (target - ball.Position)
		aim = Vector3.new(aim.X, 0, aim.Z)
		aim = aim.Magnitude < 0.1 and dir or aim.Unit
		power = math.clamp(A.Through.BasePower + dist * 0.4, A.Through.BasePower, A.Through.MaxPower)
	end
	power *= Config.Curves.PassPowerMult(pas)
	BallService.Kick(jitter(aim, Config.Curves.PassSpread(pas)), power, { UserId = player.UserId, Team = BallService.TeamOf(player), Lift = 0.12 })
end

local function doLob(player: Player, hrp: BasePart, action: any)
	if not ballNear(hrp, Config.Kick.Range) then
		return
	end
	BallService.Kick(validDirection(action.Dir), A.Lob.Power, {
		UserId = player.UserId, Team = BallService.TeamOf(player), Lift = A.Lob.Lift,
	})
end

local function doHeader(player: Player, hrp: BasePart, action: any)
	local ball = ballNear(hrp, Config.Kick.Range + 2)
	if not ball then
		return
	end
	if ball.Position.Y < 2.2 or ball.Position.Y > A.Header.ReachHeight then
		return
	end
	BallService.Kick(validDirection(action.Dir), A.Header.Power, {
		UserId = player.UserId, Team = BallService.TeamOf(player), Lift = 0.05,
	})
end

local function doTackle(player: Player, hrp: BasePart, action: any)
	local ball = ballNear(hrp, Config.Curves.TackleRange(stat(player, "DEF")) * SkillService.Mod(player, "TackleR"))
	if not ball then
		return
	end
	local dribbler = BallService.Dribbler()
	if dribbler and dribbler ~= player then
		-- Skill immunity window: the flair carried them past the challenge.
		if SkillService.IsImmune(dribbler) then
			return
		end
		-- Shielding: a strong dribbler can shrug off a standing tackle.
		if math.random() < Config.Curves.ShieldResist(stat(dribbler, "PHY")) * SkillService.Mod(dribbler, "Shield") * 0.5 then
			return
		end
		BallService.ReleasePossession(dribbler)
	end
	-- Poke the ball in the tackler's facing direction.
	BallService.Kick(validDirection(action.Dir), A.Tackle.Power, {
		UserId = player.UserId, Team = BallService.TeamOf(player), Lift = 0.05,
	})
end

local function doSlide(player: Player, hrp: BasePart, hum: Humanoid, action: any)
	local ball = ballNear(hrp, Config.Curves.SlideRange(stat(player, "DEF")) * SkillService.Mod(player, "SlideR"))
	local recovery = Config.Movement.SlideRecovery * SkillService.Mod(player, "SlideRec")
	moveLock[player] = os.clock() + recovery
	hum.WalkSpeed = 0
	task.delay(recovery, function()
		moveLock[player] = nil
		local h = select(2, char(player))
		if h then
			applyStance(player, h, player:GetAttribute("Stance") :: any)
		end
	end)
	if not ball then
		return
	end
	local dribbler = BallService.Dribbler()
	if dribbler and dribbler ~= player and not SkillService.IsImmune(dribbler) then
		BallService.ReleasePossession(dribbler)
	end
	BallService.Kick(validDirection(action.Dir), A.Slide.Power, {
		UserId = player.UserId, Team = BallService.TeamOf(player), Lift = 0.08,
	})
end

local function doDive(player: Player, hrp: BasePart, hum: Humanoid, action: any)
	if not inKeeperZone(hrp) then
		return
	end
	local dir = validDirection(action.Dir)
	moveLock[player] = os.clock() + Config.Movement.DiveRecovery
	hum.WalkSpeed = 0
	task.delay(Config.Movement.DiveRecovery, function()
		moveLock[player] = nil
		local h = select(2, char(player))
		if h then
			applyStance(player, h, player:GetAttribute("Stance") :: any)
		end
	end)

	-- During the dive window the keeper covers a radius; a ball crossing it
	-- gets parried away from the goal the keeper is guarding.
	local sign = nearestGoalSign(hrp.Position)
	local goal = goalCenter(sign)
	local ball = BallService.GetBall()
	if not ball then
		return
	end
	local diveUntil = os.clock() + Config.Movement.DiveRecovery
	task.spawn(function()
		while os.clock() < diveUntil do
			task.wait(0.05)
			local b = BallService.GetBall()
			local h = select(1, char(player))
			if not (b and h) then
				return
			end
			if (b.Position - h.Position).Magnitude < Config.Curves.KeeperReach(stat(player, "DIV")) * SkillService.Mod(player, "KeepReach") * 0.55 then
				local away = b.Position - goal
				away = Vector3.new(away.X, 0, away.Z)
				if away.Magnitude < 0.1 then
					away = dir
				end
				BallService.Kick(away.Unit + Vector3.new(0, 0.35, 0), 46, {
					UserId = player.UserId, Team = BallService.TeamOf(player), Lift = 0.2,
				})
				return
			end
		end
	end)
end

local function doKeeperDistribute(player: Player, hrp: BasePart, action: any, goalKick: boolean)
	if not inKeeperZone(hrp) then
		return
	end
	local ball = BallService.GetBall()
	if not ball then
		return
	end
	local hasBall = BallService.IsPossessedBy(player)
		or (hrp.Position - ball.Position).Magnitude < A.KeeperReach * 0.4
	if not hasBall then
		return
	end
	if goalKick then
		BallService.Kick(validDirection(action.Dir), A.GoalKick.Power, {
			UserId = player.UserId, Team = BallService.TeamOf(player), Lift = A.GoalKick.Lift,
		})
	else
		BallService.Kick(validDirection(action.Dir), A.Throw.Power * SkillService.Mod(player, "ThrowP"), {
			UserId = player.UserId, Team = BallService.TeamOf(player), Lift = 0.18,
		})
	end
end

-- -------- dispatch --------

local HANDLERS = {
	Shoot = doShoot,
	Pass = doPass,
	Through = doThrough,
	Lob = doLob,
	Header = doHeader,
	Tackle = doTackle,
}

function ActionService.Handle(player: Player, action: any)
	if typeof(action) ~= "table" or typeof(action.Type) ~= "string" then
		return
	end
	local t = action.Type

	-- Hard rate limit on every call.
	local now = os.clock()
	if lastAny[player] and now - lastAny[player] < A.MinInterval then
		return
	end
	lastAny[player] = now

	local hrp, hum = char(player)
	if not (hrp and hum) or hum.Health <= 0 then
		return
	end

	-- Stance flags are cheap state, not world actions.
	if t == "Sprint" or t == "Jockey" then
		if action.Held == true then
			player:SetAttribute("Stance", t)
			applyStance(player, hum, t)
		else
			if player:GetAttribute("Stance") == t then
				player:SetAttribute("Stance", "")
			end
			applyStance(player, hum, player:GetAttribute("Stance") :: any)
		end
		return
	end

	-- Per-action cooldown.
	local cd = A.Cooldowns[t]
	if cd then
		local per = cooldowns[player]
		if per and per[t] and now - per[t] < cd then
			return
		end
		per = per or {}
		per[t] = now
		cooldowns[player] = per
	end

	-- Feed the post-match rating counters (attempts, not outcomes).
	local ratingKey = ({
		Shoot = "Shots", Header = "Shots", Pass = "Passes", Through = "Passes",
		Lob = "Passes", Tackle = "Tackles", Slide = "Tackles", Dive = "Saves",
	})[t]
	if ratingKey then
		StatsService.Record(player, ratingKey)
	elseif t == "Skill" then
		StatsService.Record(player, "Skills")
	end

	local handler = HANDLERS[t]
	if handler then
		handler(player, hrp, action)
	elseif t == "Slide" then
		doSlide(player, hrp, hum, action)
	elseif t == "Dive" then
		doDive(player, hrp, hum, action)
	elseif t == "Throw" then
		doKeeperDistribute(player, hrp, action, false)
	elseif t == "GoalKick" then
		doKeeperDistribute(player, hrp, action, true)
	elseif t == "Skill" then
		local result = SkillService.Use(player, tostring(action.Category), action.Slot, action)
		if not result.ok and result.reason then
			Remotes.Get("Notify"):FireClient(player, result.reason)
		end
	end
end

-- For AFK detection: time of the player's last accepted action (os.clock).
function ActionService.LastActivity(player: Player): number
	return lastAny[player] or os.clock()
end

Players.PlayerRemoving:Connect(function(player)
	cooldowns[player] = nil
	lastAny[player] = nil
	moveLock[player] = nil
end)

function ActionService.Init()
	Remotes.Get("Action").OnServerEvent:Connect(ActionService.Handle)
end

return ActionService
