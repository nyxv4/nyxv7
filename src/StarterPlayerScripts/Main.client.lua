-- Client bootstrap.
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

-- Boot status overlay: stays up until every controller has initialised.
-- If anything fails it shows the error instead of a blank screen.
local bootGui = Instance.new("ScreenGui")
bootGui.Name = "BootStatus"
bootGui.ResetOnSpawn = false
bootGui.DisplayOrder = 100
local bootLabel = Instance.new("TextLabel")
bootLabel.Size = UDim2.fromScale(1, 1)
bootLabel.BackgroundColor3 = Color3.fromRGB(8, 14, 34)
bootLabel.TextColor3 = Color3.new(1, 1, 1)
bootLabel.Font = Enum.Font.GothamBold
bootLabel.TextSize = 22
bootLabel.Text = "LOADING..."
bootLabel.Parent = bootGui
bootGui.Parent = PlayerGui

local bootDone = false
task.delay(15, function()
	if not bootDone then
		bootLabel.Text = "WAITING FOR SERVER...\n(start a local server in Studio: Test > Start Server and Players)"
	end
end)

local ok, err = pcall(function()
	local Controllers = script.Parent
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	-- Controllers are sibling ModuleScripts in PlayerScripts. WaitForChild
	-- with a timeout gives a clear error if a stale place file is missing one.
	local function checkController(name)
		assert(Controllers:WaitForChild(name, 10), name .. " ModuleScript is missing from PlayerScripts")
	end
	checkController("UIController")
	checkController("ControlsController")
	checkController("TutorialController")
	checkController("PenaltyController")
	checkController("DribbleAnimator")
	checkController("PlayerCard")

	local UIController = require(Controllers.UIController)
	local ControlsController = require(Controllers.ControlsController)
	local TutorialController = require(Controllers.TutorialController)
	local PenaltyController = require(Controllers.PenaltyController)
	local DribbleAnimator = require(Controllers.DribbleAnimator)
	local PlayerCard = require(Controllers.PlayerCard)
	local Remotes = require(ReplicatedStorage.RemoteDefs)

	ControlsController.ActionHook = TutorialController.NoteAction
	ControlsController.Init()
	PenaltyController.Init()
	DribbleAnimator.Init()
	UIController.Init(TutorialController)

	Remotes.Get("CardReveal").OnClientEvent:Connect(function(data)
		if type(data) == "table" and data.OVR then
			PlayerCard.reveal(data)
		end
	end)
end)
bootDone = true
if ok then
	bootGui:Destroy()
	print("[FootballGame] Client ready")
else
	bootLabel.Text = "BOOT ERROR:\n" .. tostring(err)
	warn("[FootballGame] Client boot failed: " .. tostring(err))
end
