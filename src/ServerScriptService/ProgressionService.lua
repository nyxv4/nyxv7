-- XP, levels, diamonds and the player data snapshot sent to clients.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)
local PlayerDataService = require(script.Parent.PlayerDataService)

local ProgressionService = {}

local function leaderstat(player, name)
	local folder = player:FindFirstChild("leaderstats")
	return folder and folder:FindFirstChild(name)
end

local function syncLeaderstats(player, data)
	local level = leaderstat(player, "Level")
	local xp = leaderstat(player, "XP")
	local diamonds = leaderstat(player, "Diamonds")
	local goals = leaderstat(player, "Goals")
	if level then level.Value = data.Level end
	if xp then xp.Value = data.XP end
	if diamonds then diamonds.Value = data.Diamonds end
	if goals then goals.Value = data.Stats.Goals end
end

function ProgressionService.AddXP(player, amount)
	local data = PlayerDataService.Get(player)
	if not data or data.Level >= Config.MaxLevel then
		return 0
	end

	data.XP += amount
	local levelsGained = 0
	while data.Level < Config.MaxLevel do
		local needed = Config.XPToNext(data.Level)
		if data.XP < needed then
			break
		end
		data.XP -= needed
		data.Level += 1
		levelsGained += 1
	end

	syncLeaderstats(player, data)

	if levelsGained > 0 then
		Remotes.Get("Notify"):FireClient(player, "LEVEL UP! You are now level " .. data.Level)
		Remotes.Get("Notify"):FireClient(player, "Keep playing to unlock skills and Battle Pass rewards.")
	end

	return amount
end

function ProgressionService.AddDiamonds(player, amount)
	local data = PlayerDataService.Get(player)
	if not data or amount == 0 then
		return
	end
	data.Diamonds = math.max(0, data.Diamonds + amount)
	syncLeaderstats(player, data)
end

function ProgressionService.GetSnapshot(player)
	local data = PlayerDataService.Get(player)
	if not data then
		return nil
	end
	return {
		Level = data.Level,
		XP = data.XP,
		XPToNext = data.Level >= Config.MaxLevel and 0 or Config.XPToNext(data.Level),
		MaxLevel = Config.MaxLevel,
		Diamonds = data.Diamonds,
		TutorialChoice = data.TutorialChoice,
		TutorialDone = data.TutorialDone,
		Keybinds = data.Keybinds,
		Position = data.Position,
		Stats6 = data.Stats6,
		OVR = data.OVR,
		Stats = data.Stats,
		Skills = data.Skills,
		PremiumPass = data.PremiumPass,
		ClaimedBP = data.ClaimedBP,
		Owned = data.Owned,
		Equipped = data.Equipped,
	}
end

function ProgressionService.SetTutorialChoice(player, choice)
	local data = PlayerDataService.Get(player)
	if data and (choice == "yes" or choice == "no") then
		data.TutorialChoice = choice
	end
end

function ProgressionService.SetTutorialDone(player)
	local data = PlayerDataService.Get(player)
	if data then
		data.TutorialDone = true
	end
end

function ProgressionService.RefreshLeaderstats(player)
	local data = PlayerDataService.Get(player)
	if data then
		syncLeaderstats(player, data)
	end
end

return ProgressionService
