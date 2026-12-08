-- Persistent player data via DataStoreService, with in-memory fallback.
-- Hardened: session locking, retrying reads/writes, versioned schema with
-- migrations, and a write guard so a stale session cannot clobber a newer one.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

local Config = require(game.ReplicatedStorage.Config)

local PlayerDataService = {}

local SCHEMA_VERSION = 2
local LOCK_TTL = 60 -- seconds a lock stays valid without a heartbeat
local LOAD_RETRIES = 4
local SAVE_RETRIES = 3

local store
local okStore, storeErr = pcall(function()
	store = DataStoreService:GetDataStore(Config.DataStoreName)
end)
if not okStore then
	warn("[PlayerData] DataStore unavailable, progress will not persist this session: " .. tostring(storeErr))
	store = nil
end

local cache = {}
local sessionId = HttpService:GenerateGUID(false)
local sessions = {} -- [player] = session id that loaded the data

local function defaultData()
	return {
		Version = SCHEMA_VERSION,
		Level = 1,
		XP = 0,
		Diamonds = 0,
		TutorialChoice = nil, -- nil = hasn't answered welcome screen
		TutorialDone = false,
		PremiumPass = false,
		ClaimedBP = {},
		Receipts = {},       -- [purchaseId] = true (receipt idempotency)
		Owned = {},
		Equipped = {},
		Keybinds = {}, -- [actionName] = input name, overrides Config.Controls.Keyboard
		Position = nil,        -- set by onboarding / SetPosition
		Stats6 = nil,          -- generated from the position template
		OVR = nil,             -- weighted overall, 1-99
		Skills = nil,          -- { Unlocked = {id=true}, Equipped = {cat={ids}} }
		Quests = nil,          -- daily/weekly quest progress (rolled over on read)
		WinMilestonesHit = {}, -- [milestone] = true once the OVR-up is paid
		Stats = { Goals = 0, Assists = 0, Saves = 0, Matches = 0, Wins = 0, Losses = 0 },
		Lock = nil,            -- { Session = guid, At = os.time() } while loaded
	}
end

local function dataKey(player)
	return "p_" .. player.UserId
end

-- Migrations run in order: MIGRATIONS[n] upgrades version n -> n+1.
local MIGRATIONS = {
	[1] = function(data)
		-- v1 -> v2: receipts/premium pass fields added in Phase 5.
		data.PremiumPass = data.PremiumPass or false
		data.Receipts = data.Receipts or {}
		return data
	end,
}

local function migrate(data)
	local v = data.Version or 1
	while v < SCHEMA_VERSION do
		local step = MIGRATIONS[v]
		if step then
			data = step(data)
		end
		v += 1
		data.Version = v
	end
	return data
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

local function lockHeldByOther(lock)
	if type(lock) ~= "table" then
		return false
	end
	if lock.Session == sessionId then
		return false
	end
	return os.time() - (lock.At or 0) < LOCK_TTL
end

function PlayerDataService.Load(player)
	if cache[player] then
		return cache[player]
	end

	local data
	if store then
		local loaded, lockedErr
		for attempt = 1, LOAD_RETRIES do
			local ok, result = pcall(function()
				return store:UpdateAsync(dataKey(player), function(old)
					if old == nil then
						return defaultData()
					end
					if lockHeldByOther(old.Lock) then
						return nil -- abort: another live session owns this data
					end
					return old
				end)
			end)
			if ok and result then
				loaded = result
				break
			elseif ok and result == nil then
				lockedErr = "locked by another session"
			else
				lockedErr = tostring(result)
			end
			warn(("[PlayerData] Load attempt %d/%d for %s failed: %s"):format(attempt, LOAD_RETRIES, player.Name, lockedErr))
			task.wait(1.5)
		end
		if loaded then
			data = loaded
		else
			warn("[PlayerData] Load failed for " .. player.Name .. " (" .. lockedErr .. ") — starting with defaults this session")
			data = defaultData()
		end
	else
		data = defaultData()
	end

	data = migrate(mergeDefaults(data))
	data.Lock = { Session = sessionId, At = os.time() }
	cache[player] = data
	sessions[player] = sessionId
	PlayerDataService.SetupLeaderstats(player, data)
	PlayerDataService.Save(player) -- persist the session lock immediately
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
	local ok, err
	for attempt = 1, SAVE_RETRIES do
		ok, err = pcall(function()
			store:UpdateAsync(dataKey(player), function(old)
				-- Refuse to overwrite data owned by a different live session.
				if old and lockHeldByOther(old.Lock) then
					return nil
				end
				return data
			end)
		end)
		if ok then
			return
		end
		task.wait(1)
	end
	warn("[PlayerData] Save failed for " .. player.Name .. " after retries: " .. tostring(err))
end

function PlayerDataService.SaveAll()
	for player in pairs(cache) do
		PlayerDataService.Save(player)
	end
end

function PlayerDataService.Release(player)
	local data = cache[player]
	if data then
		data.Lock = nil -- free the session lock on leave
	end
	PlayerDataService.Save(player)
	cache[player] = nil
	sessions[player] = nil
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
