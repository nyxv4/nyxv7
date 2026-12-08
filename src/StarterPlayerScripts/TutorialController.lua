-- Tutorial framework. Stages are registered here; content is added in a later stage.
-- Each stage: { Title = string, Text = string, Action = function(ctx) end (optional) }
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")
local Remotes = require(ReplicatedStorage.RemoteDefs)

local TutorialController = {}

local Stages = {}

-- Register a tutorial stage. Call before TutorialController.Start().
function TutorialController.RegisterStage(stage)
	table.insert(Stages, stage)
end

local gui
local panel
local titleLabel
local bodyLabel
local nextButton
local current = 0
local onDone = nil
local emptyMode = false

local C = {
	Bg = Color3.fromRGB(10, 14, 20),
	Panel = Color3.fromRGB(20, 26, 36),
	Accent = Color3.fromRGB(46, 170, 95),
	Blue = Color3.fromRGB(60, 130, 246),
	Text = Color3.fromRGB(235, 240, 248),
	TextDim = Color3.fromRGB(150, 160, 175),
}

local function inst(className, props, parent)
	local i = Instance.new(className)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			i[k] = v
		end
	end
	if parent then
		i.Parent = parent
	end
	return i
end

local function build()
	gui = inst("ScreenGui", {
		Name = "TutorialUI",
		ResetOnSpawn = false,
		DisplayOrder = 20,
	}, PlayerGui)

	panel = inst("Frame", {
		Size = UDim2.new(0, 560, 0, 340),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Panel,
		Visible = false,
	}, gui)
	inst("UICorner", { CornerRadius = UDim.new(0, 14) }, panel)
	local stroke = inst("UIStroke", { Color = C.Blue, Thickness = 2 }, panel)
	_ = stroke

	titleLabel = inst("TextLabel", {
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = C.Blue,
		TextSize = 28,
		Font = Enum.Font.GothamBlack,
		Size = UDim2.new(1, -40, 0, 44),
		Position = UDim2.new(0, 20, 0, 20),
	}, panel)

	bodyLabel = inst("TextLabel", {
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = C.Text,
		TextSize = 18,
		Font = Enum.Font.Gotham,
		Size = UDim2.new(1, -40, 0, 160),
		Position = UDim2.new(0, 20, 0, 80),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, panel)

	nextButton = inst("TextButton", {
		BackgroundColor3 = C.Accent,
		Text = "NEXT",
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		Size = UDim2.new(0, 140, 0, 48),
		Position = UDim2.new(0.5, -70, 1, -70),
	}, panel)
	inst("UICorner", { CornerRadius = UDim.new(0, 8) }, nextButton)

	nextButton.MouseButton1Click:Connect(function()
		if emptyMode then
			panel.Visible = false
			if onDone then
				onDone()
			end
		else
			TutorialController.Next()
		end
	end)
end

local function renderStage()
	local stage = Stages[current]
	if not stage then
		return
	end
	titleLabel.Text = stage.Title or ("Step " .. current .. " of " .. #Stages)
	bodyLabel.Text = stage.Text or ""
	nextButton.Text = (current >= #Stages) and "FINISH" or "NEXT"
	if stage.Action then
		task.spawn(stage.Action)
	end
end

function TutorialController.Next()
	current += 1
	Remotes.Get("TutorialProgress"):FireServer(current)
	if current > #Stages then
		panel.Visible = false
		if onDone then
			onDone()
		end
		return
	end
	renderStage()
end

function TutorialController.Start(doneCallback)
	build()
	onDone = doneCallback
	if #Stages == 0 then
		-- Framework ready; content arrives later.
		emptyMode = true
		panel.Visible = true
		titleLabel.Text = "TUTORIAL"
		bodyLabel.Text = "Tutorial steps will be added here in a future update.\n\nThe tutorial system is ready — stages, explanations and demonstrations can be registered in TutorialController."
		nextButton.Text = "SKIP"
	else
		current = 1
		panel.Visible = true
		renderStage()
	end
end

return TutorialController
