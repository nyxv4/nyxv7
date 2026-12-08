--!strict
-- Battle pass: claim tier rewards for the free and premium tracks.
-- Pass level == player level; a tier is claimable once Level >= tier level.
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local BattlePass = require(ReplicatedStorage.Config:WaitForChild("BattlePass"))

local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local StatsService = require(script.Parent.StatsService)
local SkillService = require(script.Parent.SkillService)

local BattlePassService = {}
BattlePassService.BattlePass = BattlePass

local function ownedCosmeticKey(reward)
	return reward.t .. "_" .. tostring(reward.id)
end

-- Grants one reward entry server-side. Returns true on success.
local function grant(player, reward): boolean
	if reward.t == "diamonds" then
		ProgressionService.AddDiamonds(player, reward.n or 0)
		return true
	elseif reward.t == "skill" then
		return SkillService.Unlock(player, reward.id)
	elseif reward.t == "ovr" then
		StatsService.OvrUp(player, "battle pass")
		return true
	else
		-- Cosmetic unlock: stored on the player's owned set. Rendering is
		-- picked up by the UI/celebration systems.
		local data = PlayerDataService.Get(player)
		if not data then
			return false
		end
		data.Owned[ownedCosmeticKey(reward)] = true
		return true
	end
end

local function claimKey(level, track)
	return "t" .. level .. "_" .. track
end

function BattlePassService.Claim(player, level, track)
	local data = PlayerDataService.Get(player)
	if not data then
		return { ok = false, reason = "Data not loaded" }
	end
	if track ~= "free" and track ~= "premium" then
		return { ok = false, reason = "Invalid track" }
	end
	local tier = type(level) == "number" and BattlePass.ByLevel[math.floor(level)]
	if not tier then
		return { ok = false, reason = "Unknown tier" }
	end
	if (data.Level or 1) < tier.Level then
		return { ok = false, reason = "Reach level " .. tier.Level .. " first" }
	end
	if track == "premium" and data.PremiumPass ~= true then
		return { ok = false, reason = "Premium pass required" }
	end
	local reward = track == "free" and tier.Free or tier.Premium
	if not reward then
		return { ok = false, reason = "Nothing to claim" }
	end
	data.ClaimedBP = data.ClaimedBP or {}
	local key = claimKey(tier.Level, track)
	if data.ClaimedBP[key] then
		return { ok = false, reason = "Already claimed" }
	end
	if not grant(player, reward) then
		return { ok = false, reason = "Could not grant reward" }
	end
	data.ClaimedBP[key] = true
	ProgressionService.RefreshLeaderstats(player)
	return { ok = true, reward = reward }
end

-- Snapshot for the pass screen.
function BattlePassService.State(player)
	local data = PlayerDataService.Get(player)
	if not data then
		return nil
	end
	return {
		Level = data.Level,
		Premium = data.PremiumPass == true,
		Claimed = data.ClaimedBP or {},
	}
end

return BattlePassService
