--!strict
-- Standalone-luau test suite. Run via tests/run.sh (or the same pipeline on
-- Windows): each tested module is embedded inside a function wrapper so the
-- suite has no Roblox dependencies.
-- Modules under test must be Roblox-free (Config init, Skills, BattlePass).

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

-- __MODULES__ is replaced by the runner with:
--   local Config = (function() <init.lua source> end)()
--   local Skills = (function() <Skills.luau source> end)()
--   local BattlePass = (function() <BattlePass.luau source> end)()

-- ===== stat curves =====
local C = Config.Curves
check("RunSpeed monotonic", C.RunSpeed(99) > C.RunSpeed(60) and C.RunSpeed(60) > C.RunSpeed(30))
check("Sprint > run", C.SprintSpeed(60) > C.RunSpeed(60))
check("60-rated playable", C.RunSpeed(60) >= 12 and C.SprintSpeed(60) >= 20)
check("ShotSpread decreases with SHO", C.ShotSpread(90) < C.ShotSpread(60))
check("ShotSpread floor >= 0", C.ShotSpread(99) >= 0)
check("PassLead rises", C.PassLead(99) > C.PassLead(60))
check("Tackle range rises with DEF", C.TackleRange(99) > C.TackleRange(60))
check("Keeper reach rises with DIV", C.KeeperReach(99) > C.KeeperReach(60))
check("SkillSuccess in (0,1)", C.SkillSuccess(60) > 0 and C.SkillSuccess(99) <= 1)
check("Stamina drains", C.StaminaDrain(60) > 0 and C.StaminaRegen(60) > 0)

-- ===== OVR model =====
for pos, info in Config.Positions do
	local wsum = 0
	for _, w in info.ovr do
		wsum += w
	end
	check("OVR weights sum 1.0 for " .. pos, math.abs(wsum - 1) < 0.001)
	for stat in info.ovr do
		check("OVR stat exists for " .. pos .. "." .. stat, info.base[stat] ~= nil)
	end
	for stat, v in info.base do
		check("base stat <= 99 " .. pos .. "." .. stat, v <= 99 and v >= 30)
	end
end
check("keeper set has 6 stats", #Config.KeeperStats == 6)
check("outfield set has 6 stats", #Config.OutfieldStats == 6)
check("GK uses keeper stats", Config.Positions.GK.keeper == true)

-- ===== skills registry =====
local ids = {}
for _, s in Skills.List do
	check("unique id " .. s.id, ids[s.id] == nil)
	ids[s.id] = true
	check("valid unlock " .. s.id, s.unlock == "starter" or s.unlock == "pass" or s.unlock == "premium")
	check("counter present " .. s.id, type(s.counter) == "string")
	check("effect params " .. s.id, type(s.fx) == "table" and next(s.fx) ~= nil)
	for _, c in s.cats do
		check("known cat " .. c, table.find(Skills.Categories, c) ~= nil)
	end
end
for _, c in ipairs(Skills.Categories) do
	local starters = 0
	for _, s in Skills.ByCat[c] do
		if s.unlock == "starter" then
			starters += 1
		end
	end
	check("starters in " .. c, starters >= 2)
end
check("shared ids stay single", #Skills.List < 120)
check("Elastico in two cats, one id", #Skills.ById["Elastico"].cats == 2)

-- ===== battle pass invariants =====
for _, t in BattlePass.Tiers do
	check("no premium OVR tier " .. t.Level, not (t.Premium and t.Premium.t == "ovr"))
end
check("free track has OVR-ups", (function()
	for _, t in BattlePass.Tiers do
		if t.Free and t.Free.t == "ovr" then
			return true
		end
	end
	return false
end)())
-- every premium skill must also be earnable free (on a free/pass track).
local passOrFreeSkills = {}
for _, t in BattlePass.Tiers do
	for _, r in { t.Free, t.Premium } do
		if r and r.t == "skill" then
			passOrFreeSkills[r.id] = true
		end
	end
end
for _, s in Skills.List do
	if s.unlock == "premium" then
		check("premium skill earnable via pass: " .. s.id, passOrFreeSkills[s.id] == true)
	end
end
for _, t in BattlePass.Tiers do
	for _, r in { t.Free, t.Premium } do
		if r and r.t == "skill" then
			check("pass skill exists: " .. r.id, Skills.ById[r.id] ~= nil)
		end
	end
end

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then
	error("suite failed")
end
