--!strict
-- Battle pass definition: one row per tier. Player level IS the pass level —
-- every level earned by playing unlocks the matching tier to claim.
-- reward types: "skill" | "diamonds" | "ovr" | "jersey" | "celebration" |
--               "cardstyle" | "trail"
-- OVR-ups only ever appear on the free track. Premium-track skills are all
-- also earnable on the free track at higher tiers (paid ≠ strictly stronger).
local BattlePass = {}

BattlePass.MaxTier = 44

local function T(lvl, free, prem)
	return { Level = lvl, Free = free, Premium = prem }
end

BattlePass.Tiers = {
	T(2,  { t = "diamonds", n = 25 },                        { t = "trail", id = "trail_comet" }),
	T(3,  { t = "skill", id = "Fake Shot" },                 { t = "jersey", id = "jersey_aurora" }),
	T(4,  { t = "skill", id = "Nutmeg" },                    { t = "diamonds", n = 40 }),
	T(5,  { t = "ovr" },                                     { t = "cardstyle", id = "card_neon" }),
	T(6,  { t = "skill", id = "La Croqueta" },               { t = "celebration", id = "cel_spark" }),
	T(7,  { t = "diamonds", n = 30 },                        { t = "skill", id = "McGeady Spin" }),
	T(8,  { t = "skill", id = "One-Touch Pass" },            { t = "trail", id = "trail_shockwave" }),
	T(9,  { t = "skill", id = "Finesse Shot" },              { t = "jersey", id = "jersey_storm" }),
	T(10, { t = "ovr" },                                     { t = "skill", id = "Volley" }),
	T(11, { t = "skill", id = "Outside-Foot Pass" },         { t = "diamonds", n = 60 }),
	T(12, { t = "skill", id = "Cruyff Turn" },               { t = "cardstyle", id = "card_gold_edge" }),
	T(13, { t = "diamonds", n = 40 },                        { t = "skill", id = "Backheel Shot" }),
	T(14, { t = "skill", id = "Interception" },              { t = "celebration", id = "cel_dance" }),
	T(15, { t = "ovr" },                                     { t = "skill", id = "Roulette" }),
	T(16, { t = "skill", id = "Switch of Play" },            { t = "jersey", id = "jersey_ember" }),
	T(17, { t = "skill", id = "Sprint Burst" },              { t = "diamonds", n = 80 }),
	T(18, { t = "skill", id = "Curling Shot" },              { t = "trail", id = "trail_flame" }),
	T(19, { t = "skill", id = "Aerial" },                    { t = "skill", id = "Half-Volley" }),
	T(20, { t = "ovr" },                                     { t = "skill", id = "Panna" }),
	T(21, { t = "diamonds", n = 60 },                        { t = "cardstyle", id = "card_holo" }),
	T(22, { t = "skill", id = "Goal-Line Clearance" },       { t = "skill", id = "Berba Spin" }),
	T(23, { t = "skill", id = "Sweeper Keeper" },            { t = "celebration", id = "cel_pyro" }),
	T(24, { t = "skill", id = "No-Look Pass" },              { t = "diamonds", n = 100 }),
	T(25, { t = "ovr" },                                     { t = "skill", id = "Rainbow Flick" }),
	T(26, { t = "skill", id = "Shielding" },                 { t = "jersey", id = "jersey_void" }),
	T(27, { t = "skill", id = "Elastico" },                  { t = "skill", id = "Trivela" }),
	T(28, { t = "diamonds", n = 80 },                        { t = "skill", id = "Ronaldo Chop" }),
	T(29, { t = "skill", id = "Rabona" },                    { t = "skill", id = "Okocha Flick" }),
	T(30, { t = "ovr" },                                     { t = "cardstyle", id = "card_champion" }),
	-- Deep tiers: every premium skill is earnable here without paying.
	T(31, { t = "skill", id = "Hocus Pocus" },               { t = "diamonds", n = 120 }),
	T(32, { t = "skill", id = "Knuckleball" },               { t = "celebration", id = "cel_comet" }),
	T(33, { t = "skill", id = "Bicycle Kick" },              { t = "jersey", id = "jersey_night" }),
	T(34, { t = "skill", id = "Scorpion Kick" },             { t = "diamonds", n = 140 }),
	T(35, { t = "ovr" },                                     { t = "skill", id = "Sombrero Flick" }),
	T(36, { t = "skill", id = "Rabona Pass" },               { t = "trail", id = "trail_prism" }),
	T(37, { t = "skill", id = "Explosive Power" },           { t = "diamonds", n = 160 }),
	T(38, { t = "skill", id = "Tornado Flick" },             { t = "cardstyle", id = "card_legend" }),
	T(39, { t = "skill", id = "Zidane Roulette" },           { t = "celebration", id = "cel_festival" }),
	T(40, { t = "ovr" },                                     { t = "skill", id = "Neymar Flick" }),
	-- Remaining premium skills also claimable via these free slots:
	T(41, { t = "skill", id = "Akka 3000" },                 nil),
	T(42, { t = "skill", id = "Around the World" },          nil),
	T(43, { t = "skill", id = "Ronaldinho Elastico" },       nil),
	T(44, { t = "skill", id = "Puskás Feint" },              nil),
}

-- Cosmetics defined here live as ids only until art exists (ASSETS_NEEDED.md).

BattlePass.ByLevel = {}
for _, t in BattlePass.Tiers do
	BattlePass.ByLevel[t.Level] = t
end

return BattlePass
