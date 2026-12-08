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
