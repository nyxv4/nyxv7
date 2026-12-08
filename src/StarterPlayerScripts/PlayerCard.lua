--!strict
-- Original gold rating card: OVR, position, avatar thumbnail, username and
-- six stats. Reveal animation plays on every OVR-up milestone.
-- Data comes from the CardReveal remote (server) or player attributes.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local PlayerCard = {}

local INK = Color3.fromRGB(55, 38, 8)

local function text(parent: Instance, value: string, x: number, y: number, w: number, h: number): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(w, h)
	item.Font = Enum.Font.GothamBlack
	item.TextScaled = true
	item.TextColor3 = INK
	item.Text = value
	item.Parent = parent
	return item
end

type CardData = { OVR: number, Position: string, Stats: { [string]: number }, Raised: { string }? }

local STAT_ORDER = { "PAC", "SHO", "PAS", "DRI", "DEF", "PHY" }
local KEEPER_ORDER = { "DIV", "HAN", "KIC", "REF", "SPD", "POS" }

function PlayerCard.create(parent: Instance, data: CardData): Frame
	local card = Instance.new("Frame")
	card.Name = "PlayerCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(0.7, 0.7)
	card.BackgroundColor3 = Color3.new(1, 1, 1)

	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 0.7
	ratio.Parent = card
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.08, 0)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 5
	stroke.Color = Color3.fromRGB(150, 110, 30)
	stroke.Parent = card
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 55
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 150)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(218, 170, 55)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 220, 110)),
	})
	gradient.Parent = card

	text(card, tostring(data.OVR), 0.06, 0.07, 0.25, 0.13)
	text(card, data.Position, 0.06, 0.2, 0.25, 0.07)

	local avatar = Instance.new("ImageLabel")
	avatar.BackgroundTransparency = 1
	avatar.Position = UDim2.fromScale(0.3, 0.08)
	avatar.Size = UDim2.fromScale(0.66, 0.5)
	avatar.ScaleType = Enum.ScaleType.Fit
	avatar.Parent = card

	text(card, player.Name, 0.08, 0.6, 0.84, 0.09)

	local order = if data.Stats.PAC ~= nil then STAT_ORDER else KEEPER_ORDER
	local raised = data.Raised or {}
	for index, stat in order do
		local x = 0.05 + (index - 1) * 0.15
		local nameLabel = text(card, stat, x, 0.73, 0.15, 0.05)
		local valueLabel = text(card, tostring(data.Stats[stat] or 0), x, 0.79, 0.15, 0.09)
		if table.find(raised, stat) then
			nameLabel.TextColor3 = Color3.fromRGB(20, 90, 20)
			valueLabel.TextColor3 = Color3.fromRGB(20, 90, 20)
		end
	end

	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = card
	card.Parent = parent
	TweenService:Create(scale, TweenInfo.new(0.6, Enum.EasingStyle.Back), { Scale = 1 }):Play()

	-- Gold shine sweep on reveal.
	local shine = Instance.new("Frame")
	shine.Size = UDim2.fromScale(0.25, 1.6)
	shine.Position = UDim2.fromScale(-0.6, -0.3)
	shine.Rotation = 20
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.7
	shine.BorderSizePixel = 0
	shine.Parent = card
	TweenService:Create(shine, TweenInfo.new(1), { Position = UDim2.fromScale(1.4, -0.3) }):Play()

	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size420x420)
		end)
		if ok then
			avatar.Image = image
		else
			warn("Avatar thumbnail failed:", image)
		end
	end)

	return card
end

-- Full-screen reveal on each OVR-up milestone.
function PlayerCard.reveal(data: CardData)
	local gui = Instance.new("ScreenGui")
	gui.Name = "CardReveal"
	gui.DisplayOrder = 30
	gui.IgnoreGuiInset = true
	gui.Parent = PlayerGui

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.Parent = gui
	TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 0.45 }):Play()

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(0.36, 0.6)
	holder.Parent = gui

	PlayerCard.create(holder, data)

	task.delay(4.5, function()
		local fade = TweenService:Create(dim, TweenInfo.new(0.4), { BackgroundTransparency = 1 })
		fade:Play()
		TweenService:Create(holder, TweenInfo.new(0.4), { Position = UDim2.fromScale(0.5, -0.3) }):Play()
		fade.Completed:Wait()
		gui:Destroy()
	end)
end

return PlayerCard
