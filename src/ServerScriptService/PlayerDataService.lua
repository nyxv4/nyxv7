-- Persistent player data via DataStoreService, with in-memory fallback.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local Config = require(game.ReplicatedStorage.Config)

local PlayerDataService = {}

local store
local okStore, storeErr = pcall(function()
	store = DataStoreService:GetDataStore(Config.DataStoreName)
end)
if not okStore then
	warn("[PlayerData] DataStore unavailable, progress will not persist this session: " .. tostring(storeErr))
	store = nil
end

local cache = {}

local function defaultData()
	return {
		Version = 1,
		Level = 1,
		XP = 0,
		Diamonds = 0,
		TutorialChoice = nil, -- nil = hasn't answered welcome screen
		TutorialDone = false,
		ClaimedBP = {},
		Owned = {},
		Equipped = {},
		Keybinds = {}, -- [actionName] = input name, overrides Config.Controls.Keyboard
		Position = nil,        -- set by onboarding / SetPosition
		Stats6 = nil,          -- generated from the position template
		OVR = nil,             -- weighted overall, 1-99
		Skills = nil,          -- { Unlocked = {id=true}, Equipped = {cat={ids}} }
		WinMilestonesHit = {}, -- [milestone] = true once the OVR-up is paid
		Stats = { Goals = 0, Assists = 0, Saves = 0, Matches = 0, Wins = 0, Losses = 0 },
	}
end

local function dataKey(player)
	return "p_" .. player.UserId
end

local function mergeDefaults(data)
	local def = defaultData()
	for k, v in pairs(def) do
		if data[k] == nil then
			data[k] = v
		end
	end
	if type(data.Stats) ~= "table" then
		data.Stats = def.Stats
	end
	return data
end

function PlayerDataService.SetupLeaderstats(player, data)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local function stat(name, value)
		local v = Instance.new("IntValue")
		v.Name = name
		v.Value = value
		v.Parent = ls
		return v
	end

	stat("Level", data.Level)
	stat("XP", data.XP)
	stat("Diamonds", data.Diamonds)
	stat("Goals", data.Stats.Goals)
end

function PlayerDataService.Load(player)
	if cache[player] then
		return cache[player]
	end

	local data
	if store then
		local ok, result = pcall(function()
			return store:GetAsync(dataKey(player))
		end)
		if not ok then
			warn("[PlayerData] Load failed for " .. player.Name .. ": " .. tostring(result) .. " - retrying")
			task.wait(2)
			ok, result = pcall(function()
				return store:GetAsync(dataKey(player))
			end)
		end
		if ok and type(result) == "table" then
			data = result
		else
			data = defaultData()
		end
	else
		data = defaultData()
	end

	data = mergeDefaults(data)
	cache[player] = data
	PlayerDataService.SetupLeaderstats(player, data)
	return data
end

function PlayerDataService.Get(player)
	return cache[player]
end

function PlayerDataService.Save(player)
	local data = cache[player]
	if not (data and store) then
		return
	end
	local ok, err = pcall(function()
		store:SetAsync(dataKey(player), data)
	end)
	if not ok then
		warn("[PlayerData] Save failed for " .. player.Name .. ": " .. tostring(err))
	end
end

function PlayerDataService.SaveAll()
	for player in pairs(cache) do
		PlayerDataService.Save(player)
	end
end

function PlayerDataService.Release(player)
	PlayerDataService.Save(player)
	cache[player] = nil
end

function PlayerDataService.Init()
	Players.PlayerRemoving:Connect(function(player)
		PlayerDataService.Release(player)
	end)
	game:BindToClose(function()
		PlayerDataService.SaveAll()
	end)
end

return PlayerDataService
