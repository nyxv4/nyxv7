--!strict
-- Shop + MarketplaceService receipts.
-- Product ids live in Config/Assets.luau (0 = unset: that item is simply not
-- purchasable yet — see ASSETS_NEEDED.md). No paid random items: every
-- product grants exactly one deterministic reward. Receipts are idempotent:
-- a PurchaseId is only ever granted once.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Assets = require(ReplicatedStorage.Config:WaitForChild("Assets"))
local Skills = require(ReplicatedStorage.Config:WaitForChild("Skills"))

local PlayerDataService = require(script.Parent.PlayerDataService)
local SkillService = require(script.Parent.SkillService)
local ProgressionService = require(script.Parent.ProgressionService)

local ShopService = {}

-- name -> grant(player) -> ok. Extend as products are added to Assets.
local PRODUCTS: { [string]: (player: Player) -> boolean } = {
	PremiumPass = function(player)
		local data = PlayerDataService.Get(player)
		if not data then
			return false
		end
		data.PremiumPass = true
		return true
	end,
}

-- Every premium skill is sellable as its own product (key "Skill_<id>") and
-- is also earnable free through battle-pass tiers — paid ≠ strictly stronger.
for _, s in Skills.List do
	if s.unlock == "premium" then
		PRODUCTS["Skill_" .. s.id] = function(player)
			return SkillService.Unlock(player, s.id)
		end
	end
end

-- productId -> product name (unset ids never match a real receipt).
local function productName(productId: number): string?
	for name, id in (Assets :: any).Product do
		if id ~= 0 and id == productId then
			return name
		end
	end
	return nil
end

-- Product key the client needs for PromptProductPurchase; 0 = unavailable.
function ShopService.ProductId(name: string): number
	local id = (Assets :: any).Product[name]
	return typeof(id) == "number" and id or 0
end

local function onReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = PlayerDataService.Get(player)
	if not data then
		-- Data still loading: Roblox will retry the receipt.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	data.Receipts = data.Receipts or {}
	if data.Receipts[receiptInfo.PurchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- already granted
	end
	local name = productName(receiptInfo.ProductId)
	local grantFn = name and PRODUCTS[name]
	if not grantFn then
		warn("[Shop] Unknown product id " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local ok = pcall(grantFn, player)
	if not ok then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	data.Receipts[receiptInfo.PurchaseId] = true
	PlayerDataService.Save(player)
	ProgressionService.RefreshLeaderstats(player)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function ShopService.Init()
	MarketplaceService.ProcessReceipt = onReceipt
end

return ShopService
