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

	-- Boot diagnostics: dump what the client actually received in
	-- PlayerScripts so a missing module shows its real location.
	local function describe(m)
		local okN, n = pcall(function() return m.Name end)
		local okC, c = pcall(function() return m.ClassName end)
		return tostring(okN and n or "?") .. " (" .. tostring(okC and c or "?") .. ")"
	end
	local names = {}
	for _, c in ipairs(Controllers:GetChildren()) do
		names[#names + 1] = describe(c)
	end
	print("[BOOT DIAGNOSTIC] PlayerScripts children: " .. table.concat(names, ", "))

	-- Controllers are sibling ModuleScripts. Search direct children, then
	-- nested descendants, then wait — with the StarterPlayer service copy
	-- as a last resort for Studio play-test edge cases.
	local function needController(name)
		local m = Controllers:FindFirstChild(name)
		if not m then
			for _, d in ipairs(Controllers:GetDescendants()) do
				if d.Name == name and d:IsA("ModuleScript") then
					m = d
					break
				end
			end
		end
		if not m then
			m = Controllers:WaitForChild(name, 10)
		end
		if not m then
			local okSps, sps = pcall(function()
				return game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts", 5)
			end)
			if okSps and sps then
				m = sps:FindFirstChild(name) or sps:WaitForChild(name, 5)
			end
		end
		if m then
			print("[CONTROLLER FOUND] " .. name .. " -> " .. describe(m))
			return m
		end
		error("[CONTROLLER MISSING] " .. name, 0)
	end

	local UIController = require(needController("UIController"))
	local ControlsController = require(needController("ControlsController"))
	local TutorialController = require(needController("TutorialController"))
	local PenaltyController = require(needController("PenaltyController"))
	local DribbleAnimator = require(needController("DribbleAnimator"))
	local PlayerCard = require(needController("PlayerCard"))
	local Remotes = require(ReplicatedStorage.RemoteDefs)

	ControlsController.ActionHook = TutorialController.NoteAction
	ControlsController.Init()
	print("[CONTROLLER INITIALIZED] ControlsController")
	PenaltyController.Init()
	print("[CONTROLLER INITIALIZED] PenaltyController")
	DribbleAnimator.Init()
	print("[CONTROLLER INITIALIZED] DribbleAnimator")
	UIController.Init(TutorialController)
	print("[CONTROLLER INITIALIZED] UIController")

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
