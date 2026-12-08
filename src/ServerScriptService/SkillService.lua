--!strict
-- Skills: unlock/equip state plus server-validated execution.
-- Triggered skills (Move/Shot/Pass kinds) run through the Action remote's
-- "Skill" type. Passive categories (Control/Physical/Defending/Goalkeeping)
-- are aggregated into a mod table consulted by ActionService / BallService.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Skills = require(ReplicatedStorage.Config:WaitForChild("Skills"))

local BallService = require(script.Parent.BallService)
local StatsService = require(script.Parent.StatsService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local SkillService = {}

local ACTIVE = { Dribbling = true, Shooting = true, Passing = true, Signature = true }

-- Multiplicative keys start at 1; additive (studs) keys start at 0.
local MOD_KEYS = {
	Speed = 1, DribbleSpeed = 1, RecoverySpeed = 1, PressSpeed = 1, Jump = 1,
	Shield = 1, Drain = 1, CtrlRadius = 1, CtrlDamp = 1, TackleR = 1, SlideR = 1,
	SlideRec = 1, Jockey = 1, KeepReach = 1, ThrowP = 1, Lead = 1, PenaltyReach = 1,
	ClaimH = 0, InterceptR = 0, BlockR = 0, GoalLineR = 0, SweepR = 0, PunchR = 0,
	BackCatch = 0,
}
local ADDITIVE = { ClaimH = true, InterceptR = true, BlockR = true, GoalLineR = true, SweepR = true, PunchR = true, BackCatch = true }

local mods: { [Player]: { [string]: number } } = {}
local cooldowns: { [Player]: { [string]: number } } = {}
local immuneUntil: { [Player]: number } = {}
local passiveClock: { [Player]: number } = {}
local passiveTickAt = 0

local function stat(player: Player, name: string): number
	return StatsService.Stat(player, name) or 60
end

local function charRoot(player: Player): BasePart?
	local c = player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	return (h and h:IsA("BasePart")) and h or nil
end

local function skillsData(player: Player): any
	local data = PlayerDataService.Get(player)
	if not data then
		return nil
	end
	if type(data.Skills) ~= "table" then
		data.Skills = { Unlocked = {}, Equipped = {} }
		for _, id in Skills.StarterIds do
			data.Skills.Unlocked[id] = true
		end
	end
	local sk = data.Skills
	if type(sk.Unlocked) ~= "table" then
		sk.Unlocked = {}
	end
	if type(sk.Equipped) ~= "table" then
		sk.Equipped = {}
	end
	return sk
end

local function syncAttributes(player: Player)
	local sk = skillsData(player)
	if not sk then
		return
	end
	local names = {}
	for id in sk.Unlocked do
		local s = Skills.ById[id]
		if s then
			table.insert(names, s.name)
		end
	end
	table.sort(names)
	player:SetAttribute("UnlockedSkills", table.concat(names, ","))
	player:SetAttribute("StaminaDrainMult", SkillService.Mod(player, "Drain"))
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.JumpPower = 50 * SkillService.Mod(player, "Jump")
	end
end

local function refreshMods(player: Player)
	local agg = table.clone(MOD_KEYS)
	local sk = skillsData(player)
	if sk then
		for cat, list in sk.Equipped do
			if not ACTIVE[cat] and type(list) == "table" then
				for _, id in list do
					local s = Skills.ById[id]
					if s then
						for k, v in s.fx do
							if MOD_KEYS[k] ~= nil then
								if ADDITIVE[k] then
									agg[k] += v
								else
									agg[k] *= v
								end
							end
						end
					end
				end
			end
		end
	end
	mods[player] = agg
	syncAttributes(player)
end

-- Aggregated passive value for `key` (1 = neutral for mults, 0 for studs).
function SkillService.Mod(player: Player, key: string): number
	local m = mods[player]
	if not m then
		refreshMods(player)
		m = mods[player]
	end
	return (m and m[key]) or MOD_KEYS[key] or 1
end

function SkillService.IsImmune(player: Player): boolean
	return (immuneUntil[player] or 0) > os.clock()
end

function SkillService.EnsurePlayer(player: Player)
	skillsData(player)
	refreshMods(player)
end

function SkillService.Unlock(player: Player, id: string): boolean
	local sk = skillsData(player)
	if not (sk and Skills.ById[id]) then
		return false
	end
	sk.Unlocked[id] = true
	syncAttributes(player)
	return true
end

-- Validate + persist an equipped list for one category (max 4, must be owned).
function SkillService.Equip(player: Player, cat: string, ids: any): any
	local sk = skillsData(player)
	if not sk then
		return { ok = false, reason = "Data not loaded" }
	end
	if not table.find(Skills.Categories, cat) or typeof(ids) ~= "table" or #ids > Skills.EquipSlots then
		return { ok = false, reason = "Invalid skill selection" }
	end
	local clean = {}
	for _, id in ids do
		local s = typeof(id) == "string" and Skills.ById[id]
		if not s or not table.find(s.cats, cat) or not sk.Unlocked[id] then
			return { ok = false, reason = "You do not own " .. tostring(id) }
		end
		for stat, min in s.req do
			if stat(player, stat) < min then
				return { ok = false, reason = s.name .. " needs " .. stat .. " " .. min }
			end
		end
		table.insert(clean, id)
	end
	sk.Equipped[cat] = clean
	refreshMods(player)
	return { ok = true }
end

-- ---------- triggered skills ----------

local function flight(ball: BasePart, dir: Vector3, curl: number, knuckle: boolean, secs: number)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local t0 = os.clock()
	task.spawn(function()
		while ball.Parent and os.clock() - t0 < secs do
			local dt = task.wait()
			local v = ball.AssemblyLinearVelocity
			if v.Magnitude < 4 then
				return
			end
			local dv = Vector3.zero
			if curl ~= 0 then
				dv += side * curl * dt
			end
			if knuckle then
				dv += Vector3.new(
					(math.random() - 0.5) * 40 * dt,
					(math.random() - 0.5) * 25 * dt,
					(math.random() - 0.5) * 40 * dt)
			end
			ball.AssemblyLinearVelocity = v + dv
		end
	end)
end

local function ballFor(player: Player, hrp: BasePart, extra: number): BasePart?
	local ball = BallService.GetBall()
	if not ball or (hrp.Position - ball.Position).Magnitude > Config.Kick.Range + (extra or 0) then
		return nil
	end
	return ball
end

local function aimFlat(action: any, hrp: BasePart): Vector3
	local d = action and action.Dir
	if typeof(d) == "Vector3" and d.Magnitude > 0.01 then
		return Vector3.new(d.X, 0, d.Z).Unit
	end
	local look = hrp.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return flat.Magnitude < 0.01 and Vector3.new(0, 0, 1) or flat.Unit
end

local function spendStamina(player: Player, cost: number): boolean
	if cost <= 0 then
		return true
	end
	local cur = player:GetAttribute("Stamina") or player:GetAttribute("MaxStamina") or 100
	if cur < cost then
		return false
	end
	player:SetAttribute("Stamina", cur - cost)
	return true
end

local function runMove(player: Player, hrp: BasePart, s: any, action: any)
	local ball = ballFor(player, hrp, 1)
	if not ball or not BallService.IsPossessedBy(player) then
		return { ok = false, reason = "You need the ball" }
	end
	local e = s.fx
	local fwd = e.Back and -aimFlat(action, hrp) or aimFlat(action, hrp)
	local side = Vector3.new(-fwd.Z, 0, fwd.X) -- right of travel
	local push = (e.Push or 6)
	ball.AssemblyLinearVelocity = fwd * push * 3
		+ side * (e.Side or 0) * 2.2
		+ Vector3.new(0, e.Lift or 0, 0)
	BallService.ReleasePossession(player)
	ball:SetAttribute("LastKickerUserId", player.UserId)
	ball:SetAttribute("LastKickerTeam", BallService.TeamOf(player))
	if (e.Immune or 0) > 0 then
		immuneUntil[player] = os.clock() + e.Immune
	end
	return { ok = true }
end

local function runShot(player: Player, hrp: BasePart, s: any, action: any)
	local ball = ballFor(player, hrp, 2)
	if not ball then
		return { ok = false, reason = "No ball in range" }
	end
	local e = s.fx
	if e.Volley and (ball.Position.Y < 1.5 or ball.Position.Y > Config.Action.Header.ReachHeight) then
		return { ok = false, reason = "Ball must be in the air" }
	end
	local sho = stat(player, "SHO")
	local dir = aimFlat(action, hrp)
	if e.Behind then
		dir = -dir
	end
	local spread = Config.Curves.ShotSpread(sho) * (e.Spread or 1)
	local power = Config.Action.Shoot.MaxPower * Config.Curves.ShotPowerMult(sho) * (e.Power or 1)
	local n = dir + Vector3.new((math.random() - 0.5) * 2 * spread, 0, (math.random() - 0.5) * 2 * spread)
	BallService.Kick(n.Unit, power, {
		UserId = player.UserId, Team = BallService.TeamOf(player), Lift = e.Lift or 0.1,
	})
	if (e.Curl or 0) ~= 0 or e.Knuckle then
		flight(ball, dir, e.Curl or 0, e.Knuckle == true, 1.1)
	end
	return { ok = true }
end

local function runPass(player: Player, hrp: BasePart, s: any, action: any)
	local ball = ballFor(player, hrp, 1)
	if not ball then
		return { ok = false, reason = "No ball in range" }
	end
	local e = s.fx
	local pas = stat(player, "PAS")
	local dir = e.Behind and -aimFlat(action, hrp) or aimFlat(action, hrp)
	local spread = Config.Curves.PassSpread(pas) * (e.Spread or 1)
	local power = Config.Action.Pass.BasePower * Config.Curves.PassPowerMult(pas) * (e.Power or 1)
	local n = dir + Vector3.new((math.random() - 0.5) * 2 * spread, 0, (math.random() - 0.5) * 2 * spread)
	BallService.Kick(n.Unit, math.clamp(power, 20, Config.Action.Pass.MaxPower * 1.3), {
		UserId = player.UserId, Team = BallService.TeamOf(player), Lift = e.Lift or 0.08,
	})
	if (e.Curl or 0) ~= 0 then
		flight(ball, dir, e.Curl, false, 0.9)
	end
	return { ok = true }
end

local RUNNERS = { Move = runMove, Shot = runShot, Pass = runPass }

function SkillService.Use(player: Player, cat: string, slot: any, action: any): any
	if not ACTIVE[cat] or typeof(slot) ~= "number" then
		return { ok = false, reason = "Invalid skill slot" }
	end
	local sk = skillsData(player)
	if not sk then
		return { ok = false, reason = "Data not loaded" }
	end
	local list = sk.Equipped[cat]
	local id = list and list[slot]
	local s = id and Skills.ById[id]
	if not s or not table.find(s.cats, cat) then
		return { ok = false, reason = "No skill in that slot" }
	end
	local now = os.clock()
	local per = cooldowns[player] or {}
	cooldowns[player] = per
	if per[id] and now - per[id] < s.cd then
		return { ok = false, reason = s.name .. " is on cooldown" }
	end
	local hrp = charRoot(player)
	if not hrp then
		return { ok = false, reason = "No character" }
	end
	if not spendStamina(player, s.stam) then
		return { ok = false, reason = "Too tired" }
	end
	-- DRI gates dribble-flair success: the move can fumble on low ratings.
	if (s.kind == "Move") and math.random() > Config.Curves.SkillSuccess(stat(player, "DRI")) then
		per[id] = now
		return { ok = false, reason = s.name .. " fumbled" }
	end
	local r = RUNNERS[s.kind]
	local result = r and r(player, hrp, s, action) or { ok = false, reason = "Passive skill" }
	if result.ok then
		per[id] = now
		player:SetAttribute("LastSkill", s.name)
	end
	return result
end

-- ---------- passive effects (interception, blocks, keeper sweeps) ----------

local function passiveTick()
	local ball = BallService.GetBall()
	if not ball then
		return
	end
	local bv = ball.AssemblyLinearVelocity
	local bp = ball.Position
	local kickTeam = ball:GetAttribute("LastKickerTeam") or ""
	for _, player in Players:GetPlayers() do
		local m = mods[player]
		if not m then
			continue
		end
		if (passiveClock[player] or 0) > os.clock() then
			continue
		end
		local hrp = charRoot(player)
		if not hrp then
			continue
		end
		local team = BallService.TeamOf(player)
		if kickTeam ~= "" and kickTeam ~= team then
			local d = (hrp.Position - bp).Magnitude
			local speed = bv.Magnitude
			-- Interception: a fast pass crossing near a defender is cut down.
			if m.InterceptR > 0 and d < m.InterceptR and speed > 15 then
				ball.AssemblyLinearVelocity = bv * 0.25
				ball:SetAttribute("LastKickerTeam", "")
				passiveClock[player] = os.clock() + 0.8
				player:SetAttribute("LastSkill", "Interception")
				continue
			end
			-- Blocking: a shot slowed by a defender's body.
			if m.BlockR > 0 and d < m.BlockR and speed > 30 and bp.Y < 4 then
				ball.AssemblyLinearVelocity = bv * 0.35 + Vector3.new(0, 6, 0)
				ball:SetAttribute("LastKickerTeam", "")
				passiveClock[player] = os.clock() + 0.8
				player:SetAttribute("LastSkill", "Block")
				continue
			end
			-- Goal-line clearance: ball heading in near the line is booted.
			if m.GoalLineR > 0 and d < m.GoalLineR
				and math.abs(bp.X) > Config.Pitch.Length / 2 - 6
				and math.abs(bp.Z) < Config.Pitch.GoalWidth / 2
				and math.sign(bv.X) == math.sign(bp.X)
			then
				BallService.Kick(-Vector3.new(math.sign(bp.X), 0, 0), 60, {
					UserId = player.UserId, Team = team, Lift = 0.3,
				})
				passiveClock[player] = os.clock() + 1
				player:SetAttribute("LastSkill", "Goal-Line Clearance")
				continue
			end
			-- Sweeper keeper: a through ball near the box is cleared early.
			if m.SweepR > 0 and d < m.SweepR
				and math.abs(hrp.Position.X) > Config.Pitch.Length / 2 - Config.Pitch.BoxDepth - 6
				and speed > 10
			then
				BallService.Kick(Vector3.new(-math.sign(hrp.Position.X), 0, math.random(-2, 2) / 4).Unit, 55, {
					UserId = player.UserId, Team = team, Lift = 0.25,
				})
				passiveClock[player] = os.clock() + 1.2
				player:SetAttribute("LastSkill", "Sweeper Keeper")
				continue
			end
			-- Punch clearance: an airborne ball near the keeper is punched out.
			if m.PunchR > 0 and d < m.PunchR and bp.Y > 2.5
				and math.abs(hrp.Position.X) > Config.Pitch.Length / 2 - Config.Pitch.BoxDepth
			then
				local away = Vector3.new(-math.sign(hrp.Position.X), 0.6, (math.random() - 0.5))
				BallService.Kick(away.Unit, 45, {
					UserId = player.UserId, Team = team, Lift = 0.2,
				})
				passiveClock[player] = os.clock() + 1
				player:SetAttribute("LastSkill", "Punch Clearance")
			end
		end
	end
end

-- ---------- integration ----------

function SkillService.Init()
	-- BallService reads these through its own provider hook.
	BallService.SetSkillMods(function(player)
		return mods[player] or MOD_KEYS
	end)
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		if now - passiveTickAt < 0.2 then
			return
		end
		passiveTickAt = now
		passiveTick()
	end)
	Players.PlayerRemoving:Connect(function(player)
		mods[player] = nil
		cooldowns[player] = nil
		immuneUntil[player] = nil
		passiveClock[player] = nil
	end)
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		-- Re-apply physical passives (jump power) on respawn.
		if mods[player] then
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.JumpPower = 50 * SkillService.Mod(player, "Jump")
			end
		end
	end)
end)

return SkillService
