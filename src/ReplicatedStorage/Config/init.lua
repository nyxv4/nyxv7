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
	},
	-- Gamepad defaults (fixed; not rebindable).
	Gamepad = {
		Shoot = "ButtonX", Pass = "ButtonY", Through = "ButtonR1", Lob = "ButtonL1",
		Sprint = "ButtonR2", Jockey = "ButtonL2", Header = "ButtonA",
		Slide = "ButtonB", Camera = "ButtonL3",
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

return Config
