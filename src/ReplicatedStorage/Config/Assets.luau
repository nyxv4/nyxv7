--!strict
-- Asset registry: every asset ID used by the game lives here.
-- 0 = unset. An unset ID disables ONLY that item and warns once;
-- the rest of the game keeps working. See ASSETS_NEEDED.md.
local Assets = {}

Assets.Animation = {
	DribbleIdle = 0,
	DribbleJog = 0,
	DribbleSprint = 0,
	DribbleTurn = 0,
	KeeperDive = 0,
	SlideTackle = 0,
	Shot = 0,
	Celebration1 = 0,
	Celebration2 = 0,
	Celebration3 = 0,
}

Assets.Sound = {
	Kick = 0,
	GoalWhistle = 0,
	Crowd = 0,
	CrowdGoal = 0,
	WhistleShort = 0,
	UI = 0,
}

Assets.Image = {
	BallTexture = 0,
	Logo = 0,
}

-- Marketplace: product and game-pass IDs (Phase 5).
Assets.Product = {
	PremiumPass = 0,
}
Assets.GamePass = {}

-- One sellable product per premium skill, key "Skill_<id>". All are 0 until
-- real Roblox product ids are filled in — an unset id means "not for sale",
-- never an invented id. (Skills.luau is a sibling under Config/.)
local SkillsModule = script.Parent:FindFirstChild("Skills")
if SkillsModule then
	local Skills = require(SkillsModule)
	for _, s in Skills.List do
		if s.unlock == "premium" then
			Assets.Product["Skill_" .. s.id] = 0
		end
	end
end

local warned: { [string]: boolean } = {}

-- Returns the configured asset id for `section.key`, or nil when unset.
-- An unset asset warns exactly once and disables only that item.
function Assets.Get(section: string, key: string): number?
	local group = (Assets :: any)[section]
	local id = group and group[key]
	if typeof(id) == "number" and id > 0 then
		return id
	end
	local tag = section .. "." .. key
	if not warned[tag] then
		warned[tag] = true
		warn(("[Assets] %s is unset (0) — that item is disabled"):format(tag))
	end
	return nil
end

return Assets
