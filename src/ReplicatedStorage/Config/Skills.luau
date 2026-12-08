--!strict
-- Skill registry: data-driven, one row per skill.
--   id:     unique id. A name that exists in two categories is ONE id.
--   name:   display name (skills named after real players keep their name).
--   cats:   categories it can be equipped under (spec order).
--   kind:   how the server runs it. Move/Shot/Pass are triggered skills;
--           Ctrl/Phys/Def/Keep are passives applied while equipped.
--   anim:   animation key looked up in Config/Assets.luau (0 = unset).
--   cd:     cooldown seconds (triggered skills).
--   stam:   stamina cost (triggered skills).
--   req:    { STAT = min } gate to equip.
--   fx:     effect parameters, interpreted per kind.
--   unlock: "starter" (free) | "pass" (battle pass) | "premium" (shop; every
--           premium skill must also be earnable via the pass — see Phase 5).
--   counter: what beats it, enforced by the matching mechanic.
local Skills = {}

Skills.Categories = {
	"Dribbling", "Shooting", "Passing", "Control",
	"Physical", "Defending", "Goalkeeping", "Signature",
}
Skills.EquipSlots = 4

local function S(id, cats, kind, cd, stam, req, fx, unlock, counter)
	return { id = id, name = id, cats = cats, kind = kind, anim = id,
		cd = cd, stam = stam, req = req, fx = fx, unlock = unlock, counter = counter }
end

-- Move fx: Push ball speed, Side lateral studs (+right), Back behind the
-- player, Lift, Immune seconds of tackle immunity (the flair window).
-- Shot fx: Power mult, Lift, Spread mult, Curl lateral studs/s^2, Knuckle,
--          Behind (backheel), Volley (ball must be airborne).
-- Pass fx: Power mult, Lift, Spread mult, Lead mult, Behind, Fast (short cd).
-- Passive fx keys: CtrlRadius, CtrlDamp, ClaimH, Speed, DribbleSpeed,
--   RecoverySpeed, PressSpeed, Jump, Shield, Drain, TackleR, SlideR,
--   SlideRec, Jockey, InterceptR, BlockR, GoalLineR, KeepReach, SweepR,
--   PunchR, ThrowP, PenaltyReach.

Skills.List = {
	-- ===== Dribbling =====
	S("Elastico", {"Dribbling", "Signature"}, "Move", 5, 10, { DRI = 72 }, { Push = 10, Side = 8, Immune = 0.5 }, "pass", "standing tackle during the wide touch"),
	S("Reverse Elastico", {"Dribbling"}, "Move", 5, 10, { DRI = 72 }, { Push = 10, Side = -8, Immune = 0.5 }, "pass", "tackle the inside touch"),
	S("Stepover", {"Dribbling"}, "Move", 4, 8, {}, { Push = 7, Side = 4, Immune = 0.35 }, "starter", "tackle once the feet finish the circle"),
	S("Double Stepover", {"Dribbling"}, "Move", 5, 10, { DRI = 68 }, { Push = 8, Side = 5, Immune = 0.45 }, "pass", "tackle once the feet finish the circles"),
	S("Rainbow Flick", {"Dribbling", "Signature"}, "Move", 7, 12, { DRI = 80 }, { Push = 9, Lift = 14, Immune = 0.5 }, "premium", "jockey — the flick lifts over a lunging tackle only"),
	S("Roulette", {"Dribbling"}, "Move", 5, 10, { DRI = 66 }, { Push = 8, Side = 6, Immune = 0.5 }, "pass", "time a slide for the end of the turn"),
	S("La Croqueta", {"Dribbling"}, "Move", 4, 9, { DRI = 64 }, { Push = 7, Side = 9, Immune = 0.35 }, "pass", "jockey the lane the feet move to"),
	S("Nutmeg", {"Dribbling"}, "Move", 6, 9, { DRI = 65 }, { Push = 8, Immune = 0.4 }, "pass", "hold jockey so the push has no legs to go through"),
	S("Body Feint", {"Dribbling"}, "Move", 4, 7, {}, { Push = 6, Side = 5, Immune = 0.3 }, "starter", "stay on feet; the ball only moves once"),
	S("Fake Shot", {"Dribbling"}, "Move", 4, 7, {}, { Push = 4, Immune = 0.6 }, "pass", "don't bite — the ball stays put"),
	S("Drag Back", {"Dribbling"}, "Move", 4, 8, {}, { Push = 6, Back = true, Immune = 0.35 }, "starter", "press before the pull-back lands"),
	S("V-Cut", {"Dribbling"}, "Move", 4, 8, {}, { Push = 5, Side = 6 }, "starter", "cover the inside angle"),
	S("L-Cut", {"Dribbling"}, "Move", 4, 8, {}, { Push = 5, Side = -6 }, "pass", "cover the inside angle"),
	S("Heel-to-Heel Flick", {"Dribbling"}, "Move", 5, 10, { DRI = 70 }, { Push = 11, Immune = 0.4 }, "pass", "tackle between the two touches"),
	S("McGeady Spin", {"Dribbling"}, "Move", 5, 10, { DRI = 70 }, { Push = 7, Side = -7, Immune = 0.4 }, "pass", "jockey; the spin only buys a half step"),
	S("Berba Spin", {"Dribbling"}, "Move", 5, 10, { DRI = 70 }, { Push = 7, Side = 7, Immune = 0.4 }, "pass", "jockey; the spin only buys a half step"),
	S("Cruyff Turn", {"Dribbling"}, "Move", 5, 9, { DRI = 62 }, { Push = 5, Back = true, Side = 5, Immune = 0.4 }, "pass", "tackle the planted foot"),
	S("Hocus Pocus", {"Dribbling"}, "Move", 6, 11, { DRI = 78 }, { Push = 9, Side = 8, Immune = 0.5 }, "premium", "standing tackle during the wrap"),
	S("Sombrero Flick", {"Dribbling", "Signature"}, "Move", 7, 12, { DRI = 82 }, { Push = 8, Lift = 16, Immune = 0.45 }, "premium", "shoulder challenge before the lift"),
	S("Akka 3000", {"Dribbling"}, "Move", 6, 11, { DRI = 80 }, { Push = 10, Side = -8, Immune = 0.5 }, "premium", "tackle the gather touch"),

	-- ===== Shooting =====
	S("Power Shot", {"Shooting"}, "Shot", 4, 12, {}, { Power = 1.35, Spread = 1.1, Lift = 0.1 }, "starter", "keeper reach still covers it"),
	S("Finesse Shot", {"Shooting"}, "Shot", 4, 10, { SHO = 62 }, { Power = 0.9, Spread = 0.55, Curl = 6, Lift = 0.12 }, "pass", "block the far-post lane"),
	S("Knuckleball", {"Shooting"}, "Shot", 6, 14, { SHO = 75 }, { Power = 1.15, Knuckle = true, Lift = 0.08 }, "premium", "keeper reflex — no curl to read"),
	S("Chip Shot", {"Shooting"}, "Shot", 4, 10, {}, { Power = 0.8, Lift = 0.55 }, "starter", "only works if the keeper is off his line"),
	S("Volley", {"Shooting"}, "Shot", 5, 12, { SHO = 60 }, { Power = 1.1, Volley = true, Spread = 0.9, Lift = 0.06 }, "pass", "intercept the cross first"),
	S("Half-Volley", {"Shooting"}, "Shot", 5, 12, { SHO = 60 }, { Power = 1.05, Volley = true, Spread = 0.8, Lift = 0.05 }, "pass", "intercept the cross first"),
	S("Bicycle Kick", {"Shooting"}, "Shot", 8, 16, { SHO = 80 }, { Power = 1.2, Volley = true, Lift = 0.3 }, "premium", "mark the receiver so the cross never lands"),
	S("Scorpion Kick", {"Shooting"}, "Shot", 8, 16, { SHO = 85 }, { Power = 1.15, Volley = true, Lift = 0.25 }, "premium", "cut the service"),
	S("Rabona Shot", {"Shooting"}, "Shot", 6, 12, { SHO = 70 }, { Power = 1.1, Spread = 0.8, Lift = 0.1 }, "pass", "the windup is long — close down"),
	S("Trivela", {"Shooting"}, "Shot", 5, 11, { SHO = 72 }, { Power = 1.0, Curl = -7, Lift = 0.1 }, "premium", "outside-of-foot curve bends away from the keeper"),
	S("Toe Poke", {"Shooting"}, "Shot", 2, 8, {}, { Power = 0.85, Spread = 0.8, Lift = 0.04 }, "starter", "short and quick — body block it"),
	S("Long-Range Shot", {"Shooting"}, "Shot", 5, 13, { SHO = 65 }, { Power = 1.25, Spread = 1.2, Lift = 0.14 }, "pass", "keeper reach and time cover the distance"),
	S("Curling Shot", {"Shooting"}, "Shot", 5, 11, { SHO = 66 }, { Power = 0.95, Curl = 8, Lift = 0.1 }, "pass", "goalkeeper reads the bend"),
	S("Low Driven Shot", {"Shooting"}, "Shot", 4, 11, {}, { Power = 1.2, Lift = 0.02, Spread = 0.9 }, "starter", "keeper low dive"),
	S("Backheel Shot", {"Shooting"}, "Shot", 5, 10, { SHO = 58 }, { Power = 0.9, Behind = true, Spread = 0.85, Lift = 0.05 }, "pass", "defend the six-yard cut"),

	-- ===== Passing =====
	S("Through Ball", {"Passing"}, "Pass", 4, 8, {}, { Power = 1.1, Lead = 1.5, Lift = 0.06 }, "starter", "interception cuts the lane"),
	S("Lobbed Through Ball", {"Passing"}, "Pass", 5, 9, { PAS = 62 }, { Power = 1.0, Lead = 1.5, Lift = 0.4 }, "pass", "aerial claim or a tracked run"),
	S("Lofted Pass", {"Passing"}, "Pass", 4, 8, {}, { Lift = 0.35 }, "starter", "aerial claim"),
	S("Driven Pass", {"Passing"}, "Pass", 4, 8, {}, { Power = 1.25, Lift = 0.02 }, "starter", "blocking stance"),
	S("One-Touch Pass", {"Passing"}, "Pass", 1.5, 6, { PAS = 55 }, { Spread = 0.7 }, "starter", "press before the touch lands"),
	S("Backheel Pass", {"Passing"}, "Pass", 4, 8, { PAS = 58 }, { Behind = true }, "pass", "mark the runner behind"),
	S("Rabona Pass", {"Passing"}, "Pass", 5, 10, { PAS = 70 }, { Power = 1.05, Spread = 0.8 }, "premium", "the wrap is slow — press it"),
	S("Outside-Foot Pass", {"Passing"}, "Pass", 4, 8, { PAS = 64 }, { Curl = 5 }, "pass", "the bend is readable"),
	S("Switch of Play", {"Passing"}, "Pass", 5, 9, { PAS = 60 }, { Power = 1.3, Lift = 0.3, Lead = 1.2 }, "pass", "aerial interception"),
	S("No-Look Pass", {"Passing"}, "Pass", 4, 8, { PAS = 66 }, { Spread = 0.6 }, "pass", "watch the ball, not the eyes"),
	S("Flick Pass", {"Passing"}, "Pass", 3, 7, { PAS = 60 }, { Power = 0.8, Lift = 0.25 }, "pass", "short range only"),
	S("Cross-field Pass", {"Passing"}, "Pass", 5, 9, { PAS = 60 }, { Power = 1.3, Lift = 0.35, Lead = 1.1 }, "pass", "aerial interception"),
	S("Cutback Pass", {"Passing"}, "Pass", 4, 8, { PAS = 58 }, { Behind = true, Power = 0.7 }, "pass", "block the trailing run"),

	-- ===== Control (passive while equipped) =====
	S("First-Touch Control", {"Control"}, "Ctrl", 0, 0, {}, { CtrlRadius = 1.15 }, "starter", "press the receiver early"),
	S("Cushion", {"Control"}, "Ctrl", 0, 0, {}, { CtrlDamp = 0.5 }, "starter", "the touch kills pace but not direction"),
	S("Chest", {"Control"}, "Ctrl", 0, 0, {}, { CtrlRadius = 1.1, ClaimH = 1.5 }, "pass", "aerial pressure on the receiver"),
	S("Thigh", {"Control"}, "Ctrl", 0, 0, {}, { CtrlRadius = 1.1, ClaimH = 1 }, "pass", "press before the ball drops"),
	S("Sole", {"Control"}, "Ctrl", 0, 0, {}, { CtrlRadius = 1.05, CtrlDamp = 0.6 }, "starter", "tackle as the sole rolls it"),
	S("Aerial", {"Control"}, "Ctrl", 0, 0, {}, { ClaimH = 2 }, "pass", "win the header instead"),
	S("Juggling", {"Control"}, "Ctrl", 0, 0, { DRI = 60 }, { CtrlRadius = 1.08, DribbleSpeed = 1.04 }, "pass", "body challenge juggles loose"),
	S("Ball Trapping", {"Control"}, "Ctrl", 0, 0, {}, { CtrlDamp = 0.4 }, "starter", "the dead stop invites a poke"),
	S("Heel", {"Control"}, "Ctrl", 0, 0, {}, { CtrlRadius = 1.08, BackCatch = true }, "pass", "the catch still needs control"),
	S("Outside-Foot", {"Control"}, "Ctrl", 0, 0, {}, { CtrlRadius = 1.1 }, "pass", "standard pressure"),

	-- ===== Physical (passive while equipped) =====
	S("Explosive Acceleration", {"Physical"}, "Phys", 0, 0, {}, { Speed = 1.05 }, "starter", "jockey so the burst gains nothing"),
	S("Sprint Burst", {"Physical"}, "Phys", 0, 0, { PAC = 70 }, { Speed = 1.08 }, "pass", "recovery run and positioning"),
	S("Rapid Direction Change", {"Physical"}, "Phys", 0, 0, {}, { DribbleSpeed = 1.08 }, "pass", "don't lunge on the cut"),
	S("Agility", {"Physical"}, "Phys", 0, 0, {}, { DribbleSpeed = 1.05 }, "starter", "contain, don't dive in"),
	S("Balance", {"Physical"}, "Phys", 0, 0, {}, { Shield = 1.1 }, "starter", "slide tackles still take the ball"),
	S("Jumping Ability", {"Physical"}, "Phys", 0, 0, {}, { Jump = 1.15 }, "pass", "box out the run-up"),
	S("Aerial Dominance", {"Physical"}, "Phys", 0, 0, { PHY = 70 }, { Jump = 1.1, ClaimH = 1 }, "pass", "crowd the landing spot"),
	S("Shielding", {"Physical"}, "Phys", 0, 0, { PHY = 65 }, { Shield = 1.25 }, "pass", "double-team or slide"),
	S("Shoulder Strength", {"Physical"}, "Phys", 0, 0, {}, { Shield = 1.15 }, "pass", "go for the ball not the body"),
	S("Stamina", {"Physical"}, "Phys", 0, 0, {}, { Drain = 0.7 }, "starter", "make them sprint more"),
	S("Explosive Power", {"Physical"}, "Phys", 0, 0, { PAC = 75 }, { Speed = 1.04, Jump = 1.08 }, "premium", "no single counter — pressure early"),

	-- ===== Defending (passive while equipped) =====
	S("Standing Tackle", {"Defending"}, "Def", 0, 0, {}, { TackleR = 1.15 }, "starter", "quick touches beat a lunge"),
	S("Sliding Tackle", {"Defending"}, "Def", 0, 0, {}, { SlideR = 1.15 }, "starter", "chip over the slide"),
	S("Jockeying", {"Defending"}, "Def", 0, 0, {}, { Jockey = 1.2 }, "starter", "skills beat a patient defender"),
	S("Interception", {"Defending"}, "Def", 0, 0, { DEF = 65 }, { InterceptR = 4 }, "pass", "driven passes beat the window"),
	S("Blocking", {"Defending"}, "Def", 0, 0, {}, { BlockR = 3 }, "pass", "curl around the block"),
	S("Shoulder Challenge", {"Defending"}, "Def", 0, 0, { PHY = 62 }, { TackleR = 1.1, Shield = 1.1 }, "pass", "pass before contact"),
	S("Defensive Positioning", {"Defending"}, "Def", 0, 0, {}, { InterceptR = 2.5 }, "pass", "through balls behind the line"),
	S("Pressing", {"Defending"}, "Def", 0, 0, {}, { PressSpeed = 1.1 }, "starter", "one-two passes beat the press"),
	S("Recovery Run", {"Defending"}, "Def", 0, 0, {}, { RecoverySpeed = 1.06 }, "pass", "release the pass before the cover arrives"),
	S("Goal-Line Clearance", {"Defending"}, "Def", 0, 0, { DEF = 70 }, { GoalLineR = 5 }, "pass", "aim away from the covering defender"),

	-- ===== Goalkeeping (passive while equipped) =====
	S("Diving Save", {"Goalkeeping"}, "Keep", 0, 0, {}, { KeepReach = 1.1 }, "starter", "corner shots beyond the reach"),
	S("Reflex Save", {"Goalkeeping"}, "Keep", 0, 0, { REF = 65 }, { KeepReach = 1.15 }, "pass", "first-time finishes"),
	S("One-on-One Save", {"Goalkeeping"}, "Keep", 0, 0, { DIV = 65 }, { KeepReach = 1.2 }, "pass", "a square pass beats the rush"),
	S("Penalty Save", {"Goalkeeping"}, "Keep", 0, 0, {}, { PenaltyReach = 1.15 }, "pass", "place it beyond the guess"),
	S("Sweeper Keeper", {"Goalkeeping"}, "Keep", 0, 0, {}, { SweepR = 8 }, "pass", "first-time shots before he arrives"),
	S("Punch Clearance", {"Goalkeeping"}, "Keep", 0, 0, {}, { PunchR = 6 }, "pass", "second balls drop loose"),
	S("Catching", {"Goalkeeping"}, "Keep", 0, 0, {}, { CtrlRadius = 1.15 }, "starter", "power shots spill free"),
	S("Aerial Claim", {"Goalkeeping"}, "Keep", 0, 0, {}, { ClaimH = 2 }, "pass", "low crosses stay low"),
	S("Quick Throw", {"Goalkeeping"}, "Keep", 0, 0, {}, { ThrowP = 1.3 }, "starter", "press the receiver"),
	S("Distribution", {"Goalkeeping"}, "Keep", 0, 0, {}, { ThrowP = 1.15, Lead = 1.3 }, "starter", "press the receiver"),

	-- ===== Signature (equip 4, trigger with the signature modifier) =====
	-- Shared names are one id: Elastico / Rainbow Flick / Sombrero Flick /
	-- Rabona are listed under their base category above.
	S("Panna", {"Signature"}, "Move", 6, 10, { DRI = 70 }, { Push = 8, Immune = 0.55 }, "premium", "jockey — no legs, no panna"),
	S("Rabona", {"Signature"}, "Shot", 6, 12, { SHO = 72 }, { Power = 1.12, Spread = 0.8, Lift = 0.1 }, "pass", "long wrap — close down"),
	S("Tornado Flick", {"Signature"}, "Move", 7, 12, { DRI = 82 }, { Push = 9, Side = 6, Lift = 12, Immune = 0.5 }, "premium", "body check before the spin completes"),
	S("Around the World", {"Signature"}, "Move", 7, 12, { DRI = 84 }, { Push = 7, Side = 8, Immune = 0.5 }, "premium", "the gather is slow — poke it"),
	S("Double Touch", {"Signature"}, "Move", 4, 8, {}, { Push = 6, Side = 5 }, "starter", "tackle between the taps"),
	S("Heel Flick", {"Signature"}, "Move", 5, 9, {}, { Push = 7, Lift = 6 }, "starter", "the lifted ball can be headed away"),
	S("Zidane Roulette", {"Signature"}, "Move", 6, 11, { DRI = 78 }, { Push = 8, Side = 6, Immune = 0.55 }, "premium", "slide at the end of the turn"),
	S("Neymar Flick", {"Signature"}, "Move", 7, 12, { DRI = 84 }, { Push = 9, Lift = 10, Immune = 0.5 }, "premium", "press before the lift"),
	S("Ronaldinho Elastico", {"Signature"}, "Move", 6, 11, { DRI = 80 }, { Push = 10, Side = 8, Immune = 0.5 }, "premium", "tackle the wide touch"),
	S("Ronaldo Chop", {"Signature"}, "Move", 5, 10, { DRI = 74 }, { Push = 8, Side = -7, Immune = 0.4 }, "premium", "hold the inside line"),
	S("Okocha Flick", {"Signature"}, "Move", 6, 11, { DRI = 78 }, { Push = 8, Side = 5, Lift = 8, Immune = 0.45 }, "premium", "the flick reads long — jockey it"),
	S("Puskás Feint", {"Signature"}, "Move", 6, 10, { DRI = 76 }, { Push = 6, Back = true, Side = 6, Immune = 0.5 }, "premium", "don't bite on the fake shot"),
}

-- ===== indexes =====
Skills.ById = {}
Skills.ByCat = {}
for _, cat in Skills.Categories do
	Skills.ByCat[cat] = {}
end
for _, s in Skills.List do
	Skills.ById[s.id] = s
	for _, c in s.cats do
		if Skills.ByCat[c] then
			table.insert(Skills.ByCat[c], s)
		end
	end
end

-- Starter set every player unlocks free.
Skills.StarterIds = {}
for _, s in Skills.List do
	if s.unlock == "starter" then
		table.insert(Skills.StarterIds, s.id)
	end
end

return Skills
