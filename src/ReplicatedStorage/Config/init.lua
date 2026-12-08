-- Shared game configuration. Used by both server and client.
local Config = {}

Config.DataStoreName = "FootballGame_v1"
Config.MaxLevel = 100

-- XP curve: XP required to go from `level` to `level + 1`
function Config.XPToNext(level)
	if level >= Config.MaxLevel then
		return math.huge
	end
	return math.floor(60 * level ^ 1.35) + 40
end

Config.XP = {
	MatchParticipation = 50,
	MatchWin = 150,
	MatchLoss = 50,
	Goal = 80,
	Assist = 40,
	Save = 40,
	TrainingDrill = 60,
}

Config.Diamonds = {
	MatchWin = 25,
	MatchLoss = 10,
	MatchDraw = 15,
}

-- Pitch dimensions in studs. Play runs along the X axis.
-- Home attacks the +X goal, Away attacks the -X goal.
Config.Pitch = {
	Length = 220,
	Width = 140,
	GoalWidth = 30,
	GoalHeight = 14,
	GoalDepth = 8,
	BoxDepth = 18,        -- penalty box (keeper zone for keeper actions)
	BoxWidth = 52,
	SixYardDepth = 6,
	SixYardWidth = 22,
	HalfLengthSeconds = 90,
	Halves = 2,
	HalftimeBreak = 10,
	KickoffFreeze = 3,
	GoalPause = 3,
	FullTimePause = 8,
	RestartFreeze = 1.2,
	GoldenGoalCap = 120, -- seconds of golden-goal overtime before a draw
}

Config.Kick = {
	Range = 9,          -- server-side max distance from HRP to ball
	ClientRange = 14,   -- client-side hint distance
	Power = 78,
	Cooldown = 0.4,
}

-- ===== Phase 1: movement, dribbling and actions =====

Config.Movement = {
	Walk = 16,
	Sprint = 27,
	Jockey = 10,
	SlideRecovery = 0.8, -- seconds a slide tackle locks movement
	DiveRecovery = 0.7,  -- seconds a keeper dive locks movement
	DiveSpeed = 34,      -- keeper dive lunge speed
}

Config.Dribble = {
	ControlRadius = 7,     -- studs from ball a player must be to claim it
	ClaimHeight = 3.2,     -- ball must be below this Y to be controllable
	TouchAhead = 3.4,      -- how far ahead of the runner the ball is touched
	TouchInterval = 0.3,   -- seconds between dribble touches while jogging
	SprintTouchInterval = 0.22,
	TouchBoost = 1.18,     -- ball speed factor relative to runner speed
	FirstTouchDampen = 0.4,-- velocity kept when a new player traps the ball
	IdlePark = 4,          -- idle dribbler keeps ball within this radius
	ReassertOwnerSec = 1,  -- re-pin network ownership this often
	MaxBallSpeed = 140,    -- anti-exploit velocity clamp
}

Config.Action = {
	-- Server-side cooldown per action type (seconds).
	Cooldowns = {
		Shoot = 0.5, Pass = 0.35, Through = 0.5, Lob = 0.5,
		Header = 0.5, Tackle = 1.1, Slide = 2.2, Dive = 1.4,
		Throw = 1.2, GoalKick = 1.2,
	},
	MinInterval = 0.08,     -- hard rate limit for the Action remote
	Shoot = { MinPower = 42, MaxPower = 96, ChargeTime = 0.85, Lift = 0.1 },
	Pass = { BasePower = 40, MaxPower = 66, Lead = 1.35 },
	Through = { BasePower = 58, MaxPower = 78, Lead = 2.4 },
	Lob = { Power = 62, Lift = 0.75 },
	Header = { Power = 55, ReachHeight = 9 },
	Tackle = { Range = 7.5, Power = 34 },
	Slide = { Range = 11, Power = 46 },
	KeeperReach = 12,       -- dive coverage radius
	Throw = { Power = 46 },
	GoalKick = { Power = 85, Lift = 0.45 },
}

Config.Controls = {
	-- Keyboard defaults. Rebindable per-player (saved in player data).
	Keyboard = {
		Shoot = "F", Pass = "E", Through = "R", Lob = "G",
		Sprint = "LeftShift", Tackle = "MouseLeft", Slide = "C",
		Jockey = "V", Header = "Space", Camera = "T",
		SkillDribble = "Q", SkillShoot = "Z", SkillPass = "X",
		SkillSignature = "B",
	},
	-- Gamepad defaults (fixed; not rebindable).
	Gamepad = {
		Shoot = "ButtonX", Pass = "ButtonY", Through = "ButtonR1", Lob = "ButtonL1",
		Sprint = "ButtonR2", Jockey = "ButtonL2", Header = "ButtonA",
		Slide = "ButtonB", Camera = "ButtonL3", SkillSignature = "ButtonR3",
	},
}

Config.Bot = {
	Speed = 22,
	SprintSpeed = 30,
	KeeperSpeed = 26,
	KeeperDiveSpeed = 42,
	KickRange = 5.5,
	KickCooldown = 0.9,
	ChaseRange = 110,
	MaxChasersPerTeam = 3,
	DecisionInterval = 0.12,
}

-- Formation offsets. x: -1 own goal .. +1 opponent goal (Home perspective).
-- z: -1 .. +1 across the width.
Config.Formation = {
	GK  = { { x = -0.92, z = 0 } },
	DEF = { { x = -0.55, z = -0.42 }, { x = -0.55, z = -0.14 }, { x = -0.55, z = 0.14 }, { x = -0.55, z = 0.42 } },
	MID = { { x = -0.15, z = -0.5 }, { x = -0.15, z = -0.17 }, { x = -0.15, z = 0.17 }, { x = -0.15, z = 0.5 } },
	ATT = { { x = 0.3, z = -0.22 }, { x = 0.3, z = 0.22 } },
}

-- Player occupies Home slot 11 (second striker). Home bots fill slots 1-10.
Config.PlayerSlotIndex = 11

function Config.RoleForIndex(i)
	if i == 1 then return "GK" end
	if i <= 5 then return "DEF" end
	if i <= 9 then return "MID" end
	return "ATT"
end

-- World-space formation position for a role slot on a team.
function Config.FormationWorld(role, idxWithinRole, team)
	local list = Config.Formation[role]
	local off = list[((idxWithinRole - 1) % #list) + 1]
	local dir = (team == "Home") and 1 or -1
	local P = Config.Pitch
	return Vector3.new(
		off.x * dir * (P.Length / 2 - 10),
		0,
		off.z * (P.Width / 2 - 12)
	)
end

Config.TeamColors = {
	Home = Color3.fromRGB(45, 120, 255),
	Away = Color3.fromRGB(230, 60, 60),
}

-- ===== Stage 2: Duel arena & penalty shootout =====
Config.Duel = {
	ArenaLength = 80,   -- X
	ArenaWidth = 50,    -- Z
	GoalWidth = 16,
	GoalHeight = 8,
	GoalDepth = 6,
	MatchLength = 180,
	WallHeight = 14,
}

Config.DuelDifficulty = {
	Easy   = { Speed = 16, KickCooldown = 1.4, Reaction = 0.9, Error = 0.35 },
	Medium = { Speed = 21, KickCooldown = 0.9, Reaction = 0.55, Error = 0.18 },
	Hard   = { Speed = 26, KickCooldown = 0.55, Reaction = 0.3, Error = 0.07 },
}

Config.Penalty = {
	SpotDistance = 30,        -- studs from goal line
	BallSpeed = 95,
	Rounds = 5,               -- best of 5, then sudden death
	KeeperReach = 7,          -- lateral studs a keeper covers when diving
	AIReactionMin = 0.25,
	AIReactionMax = 0.6,
}

Config.XP.DuelWin = 100
Config.XP.DuelLoss = 40
Config.XP.PenaltyWin = 80
Config.XP.PenaltyLoss = 20
Config.Diamonds.DuelWin = 15
Config.Diamonds.DuelLoss = 5
Config.Diamonds.PenaltyWin = 12

-- ===== Phase 3: arena modes (5v5 / 1v1+GK), training, difficulty =====

-- Open small-sided pitch (no walls so out-of-bounds restarts apply).
Config.Arena = {
	CenterX = 2000,
	Length = 110,
	Width = 70,
	GoalWidth = 24,
	GoalHeight = 10,
	GoalDepth = 6,
	MatchLength = 240,     -- one period, golden goal on a draw
	GoldenGoalCap = 120,   -- seconds of golden-goal overtime before a draw
	KickoffFreeze = 2,
	GoalPause = 4,
	RestartFreeze = 1.2,
}

-- Squad shapes for arena modes (field-space offsets, own goal = -x).
Config.Squads = {
	["1v1gk"] = { roles = { "ATT" }, homes = { { x = -0.4, z = 0 } } },
	["5v5"] = {
		roles = { "GK", "DEF", "MID", "MID", "ATT" },
		homes = { { x = -0.9, z = 0 }, { x = -0.5, z = 0 }, { x = -0.12, z = -0.4 }, { x = -0.12, z = 0.4 }, { x = 0.35, z = 0 } },
	},
}

-- AI difficulty targets (avg player): Easy ~90% win, Medium ~50%, Hard ~30%.
-- Reaction: seconds before a bot acts on a new ball. Error: aim noise (rad).
-- KeeperReach scales dive coverage. Logged per difficulty for tuning.
Config.AIDifficulty = {
	Easy   = { Speed = 15, KickCooldown = 1.5, Reaction = 1.0,  Error = 0.5,  KeeperReach = 0.75 },
	Medium = { Speed = 21, KickCooldown = 0.9, Reaction = 0.55, Error = 0.22, KeeperReach = 1.0 },
	Hard   = { Speed = 26, KickCooldown = 0.5, Reaction = 0.25, Error = 0.08, KeeperReach = 1.2 },
}

Config.Training = {
	Drills = { "freeplay", "targets", "gates", "course", "penalty", "keeper" },
	Targets = 4,
	Gates = 6,
	Course = 8,
}

-- ===== Phase 2: positions, stats, overall =====

Config.OutfieldStats = { "PAC", "SHO", "PAS", "DRI", "DEF", "PHY" }
Config.KeeperStats = { "DIV", "HAN", "KIC", "REF", "SPD", "POS" }
Config.MaxStat = 99
Config.MaxOVR = 99

-- Positions in display order. base = starting stats, ovr = OVR weights
-- (must sum to 1.0), keeper = uses the keeper stat set.
Config.Positions = {
	GK  = { keeper = true,  base = { DIV = 64, HAN = 58, KIC = 55, REF = 66, SPD = 45, POS = 62 },
		ovr = { DIV = 0.24, REF = 0.24, HAN = 0.20, KIC = 0.10, SPD = 0.08, POS = 0.14 } },
	SW  = { base = { PAC = 50, SHO = 42, PAS = 62, DRI = 50, DEF = 72, PHY = 66 },
		ovr = { DEF = 0.28, PHY = 0.20, PAS = 0.18, PAC = 0.12, DRI = 0.12, SHO = 0.10 } },
	CB  = { base = { PAC = 58, SHO = 40, PAS = 55, DRI = 48, DEF = 70, PHY = 66 },
		ovr = { DEF = 0.28, PHY = 0.20, PAS = 0.18, PAC = 0.12, DRI = 0.12, SHO = 0.10 } },
	RB  = { base = { PAC = 68, SHO = 45, PAS = 58, DRI = 55, DEF = 63, PHY = 58 },
		ovr = { DEF = 0.24, PAC = 0.22, PAS = 0.16, DRI = 0.14, PHY = 0.14, SHO = 0.10 } },
	LB  = { base = { PAC = 68, SHO = 45, PAS = 58, DRI = 55, DEF = 63, PHY = 58 },
		ovr = { DEF = 0.24, PAC = 0.22, PAS = 0.16, DRI = 0.14, PHY = 0.14, SHO = 0.10 } },
	RWB = { base = { PAC = 72, SHO = 50, PAS = 60, DRI = 62, DEF = 58, PHY = 56 },
		ovr = { DEF = 0.24, PAC = 0.22, PAS = 0.16, DRI = 0.14, PHY = 0.14, SHO = 0.10 } },
	LWB = { base = { PAC = 72, SHO = 50, PAS = 60, DRI = 62, DEF = 58, PHY = 56 },
		ovr = { DEF = 0.24, PAC = 0.22, PAS = 0.16, DRI = 0.14, PHY = 0.14, SHO = 0.10 } },
	CDM = { base = { PAC = 55, SHO = 48, PAS = 66, DRI = 58, DEF = 68, PHY = 62 },
		ovr = { PAS = 0.24, DEF = 0.24, DRI = 0.16, PHY = 0.16, PAC = 0.12, SHO = 0.08 } },
	CM  = { base = { PAC = 58, SHO = 55, PAS = 68, DRI = 62, DEF = 55, PHY = 58 },
		ovr = { PAS = 0.30, DRI = 0.20, PAC = 0.14, DEF = 0.14, PHY = 0.12, SHO = 0.10 } },
	CAM = { base = { PAC = 62, SHO = 60, PAS = 68, DRI = 66, DEF = 38, PHY = 48 },
		ovr = { PAS = 0.30, DRI = 0.22, SHO = 0.20, PAC = 0.14, DEF = 0.07, PHY = 0.07 } },
	RM  = { base = { PAC = 72, SHO = 56, PAS = 62, DRI = 68, DEF = 38, PHY = 50 },
		ovr = { PAC = 0.24, DRI = 0.24, PAS = 0.20, SHO = 0.14, DEF = 0.08, PHY = 0.10 } },
	LM  = { base = { PAC = 72, SHO = 56, PAS = 62, DRI = 68, DEF = 38, PHY = 50 },
		ovr = { PAC = 0.24, DRI = 0.24, PAS = 0.20, SHO = 0.14, DEF = 0.08, PHY = 0.10 } },
	RW  = { base = { PAC = 74, SHO = 60, PAS = 56, DRI = 70, DEF = 30, PHY = 48 },
		ovr = { PAC = 0.24, DRI = 0.26, SHO = 0.20, PAS = 0.14, DEF = 0.06, PHY = 0.10 } },
	LW  = { base = { PAC = 74, SHO = 60, PAS = 56, DRI = 70, DEF = 30, PHY = 48 },
		ovr = { PAC = 0.24, DRI = 0.26, SHO = 0.20, PAS = 0.14, DEF = 0.06, PHY = 0.10 } },
	CF  = { base = { PAC = 68, SHO = 68, PAS = 56, DRI = 64, DEF = 38, PHY = 62 },
		ovr = { SHO = 0.28, PAC = 0.20, DRI = 0.18, PHY = 0.14, PAS = 0.12, DEF = 0.08 } },
	ST  = { base = { PAC = 70, SHO = 68, PAS = 50, DRI = 62, DEF = 32, PHY = 60 },
		ovr = { SHO = 0.32, PAC = 0.22, DRI = 0.16, PHY = 0.14, PAS = 0.10, DEF = 0.06 } },
}

Config.PositionOrder = { "GK", "SW", "CB", "RB", "LB", "RWB", "LWB", "CDM", "CM", "CAM", "RM", "LM", "RW", "LW", "CF", "ST" }

-- OVR-up rules: +1 OVR per up, 1-6 stats rise 1-2 points each.
-- Stat-count odds skew low; "all six" is rare.
Config.Ovr = {
	StatCounts = { { n = 1, w = 30 }, { n = 2, w = 30 }, { n = 3, w = 20 }, { n = 4, w = 12 }, { n = 5, w = 6 }, { n = 6, w = 2 } },
	PlusTwoChance = 0.3,
	WinMilestones = { 1, 3, 5, 8, 12, 16, 20, 25, 30, 40, 50, 65, 80, 100, 125, 150, 200, 250, 300, 400 },
}

-- One place for every stat -> gameplay curve. A 60-rated player stays
-- playable; a 99 feels meaningfully better but not unfair.
Config.Curves = {
	RunSpeed = function(pac) return 11 + pac * 0.055 end,      -- 60->14.3  99->16.4
	SprintSpeed = function(pac) return 15 + pac * 0.14 end,    -- 60->23.4  99->28.9
	ShotPowerMult = function(sho) return 0.82 + sho * 0.0028 end, -- 60->0.99 99->1.10
	ShotSpread = function(sho) return 0.16 * (99 - sho) / 39 end, -- radians, 60->0.16 99->0
	PassLead = function(pas) return 0.75 + pas * 0.005 end,    -- 60->1.05  99->1.25
	PassPowerMult = function(pas) return 0.85 + pas * 0.0025 end, -- 60->1.00 99->1.10
	PassSpread = function(pas) return 0.12 * (99 - pas) / 39 end, -- radians
	TouchAhead = function(dri) return 2.6 + dri * 0.013 end,   -- 60->3.4   99->3.9
	ControlBonus = function(dri) return dri * 0.02 end,        -- extra control radius
	SkillSuccess = function(dri) return 0.45 + dri * 0.0045 end, -- 60->0.72 99->0.9
	TackleRange = function(def) return 5 + def * 0.04 end,     -- 60->7.4   99->9.0
	SlideRange = function(def) return 7 + def * 0.05 end,      -- 60->10    99->12
	InterceptWindow = function(def) return 0.1 + def * 0.002 end,
	MaxStamina = function(phy) return 55 + phy * 0.45 end,     -- 60->82    99->99.6
	StaminaDrain = function(phy) return 16 - phy * 0.06 end,   -- per second sprinting
	StaminaRegen = function(phy) return 7 + phy * 0.05 end,    -- per second idle
	ShieldResist = function(phy) return 0.3 + phy * 0.004 end, -- tackle resist chance
	ShoulderForce = function(phy) return 0.7 + phy * 0.006 end,
	KeeperReach = function(div) return 8 + div * 0.055 end,    -- 60->11.3  99->13.4
	KeeperReact = function(ref) return math.max(0.1, 0.45 - ref * 0.0028) end,
}

return Config
