--!strict
-- Daily + weekly quests: progress is advanced by match results and goals,
-- rewards are diamonds. Progress resets on rollover (UTC day / ISO week).
local Players = game:GetService("Players")

local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)

local QuestService = {}

local DAILY = {
	{ id = "play1", goal = 1, reward = 20, label = "Play 1 match" },
	{ id = "goals2", goal = 2, reward = 25, label = "Score 2 goals" },
	{ id = "win1", goal = 1, reward = 30, label = "Win a match" },
}
local WEEKLY = {
	{ id = "play5", goal = 5, reward = 80, label = "Play 5 matches" },
	{ id = "goals10", goal = 10, reward = 100, label = "Score 10 goals" },
	{ id = "win3", goal = 3, reward = 120, label = "Win 3 matches" },
}
QuestService.Daily = DAILY
QuestService.Weekly = WEEKLY

local function dayStamp()
	return os.date("!%Y-%m-%d")
end
local function weekStamp()
	return os.date("!%Y-W%V")
end

local function questsData(player)
	local data = PlayerDataService.Get(player)
	if not data then
		return nil
	end
	if type(data.Quests) ~= "table" or data.Quests.Day ~= dayStamp() then
		data.Quests = data.Quests or {}
		data.Quests.Day = dayStamp()
		data.Quests.Daily = {}
	end
	if data.Quests.Week ~= weekStamp() then
		data.Quests.Week = weekStamp()
		data.Quests.Weekly = {}
	end
	return data.Quests
end

-- kind: "play" | "goals" | "win". Advances matching daily + weekly quests.
local KIND_INDEX = {
	play = { DAILY[1], WEEKLY[1] },
	goals = { DAILY[2], WEEKLY[2] },
	win = { DAILY[3], WEEKLY[3] },
}

function QuestService.Progress(player: Player, kind: string, n: number)
	local q = questsData(player)
	if not q then
		return
	end
	for i, quest in ipairs(KIND_INDEX[kind] or {}) do
		local store = i == 1 and q.Daily or q.Weekly
		local entry = store[quest.id] or { cur = 0, claimed = false }
		entry.cur = math.min(quest.goal, entry.cur + n)
		store[quest.id] = entry
	end
end

function QuestService.State(player)
	local q = questsData(player)
	if not q then
		return nil
	end
	local out = { Daily = {}, Weekly = {} }
	for _, quest in ipairs(DAILY) do
		local e = q.Daily[quest.id] or { cur = 0, claimed = false }
		table.insert(out.Daily, { id = quest.id, label = quest.label, cur = e.cur, goal = quest.goal, claimed = e.claimed })
	end
	for _, quest in ipairs(WEEKLY) do
		local e = q.Weekly[quest.id] or { cur = 0, claimed = false }
		table.insert(out.Weekly, { id = quest.id, label = quest.label, cur = e.cur, goal = quest.goal, claimed = e.claimed })
	end
	return out
end

function QuestService.Claim(player, id)
	local q = questsData(player)
	if not q then
		return { ok = false, reason = "Data not loaded" }
	end
	for i, quest in ipairs(DAILY) do
		if quest.id == id then
			local e = q.Daily[id] or { cur = 0, claimed = false }
			if e.claimed then
				return { ok = false, reason = "Already claimed" }
			end
			if e.cur < quest.goal then
				return { ok = false, reason = "Not finished yet" }
			end
			e.claimed = true
			q.Daily[id] = e
			ProgressionService.AddDiamonds(player, quest.reward)
			return { ok = true, reward = quest.reward }
		end
	end
	for _, quest in ipairs(WEEKLY) do
		if quest.id == id then
			local e = q.Weekly[id] or { cur = 0, claimed = false }
			if e.claimed then
				return { ok = false, reason = "Already claimed" }
			end
			if e.cur < quest.goal then
				return { ok = false, reason = "Not finished yet" }
			end
			e.claimed = true
			q.Weekly[id] = e
			ProgressionService.AddDiamonds(player, quest.reward)
			return { ok = true, reward = quest.reward }
		end
	end
	return { ok = false, reason = "Unknown quest" }
end

return QuestService
