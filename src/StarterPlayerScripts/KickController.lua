-- Player kicking: E key or on-screen button, aimed with the camera.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local KickController = {}

local gui
local kickButton
local hint
local hintRemote = nil

local C = {
	Accent = Color3.fromRGB(46, 170, 95),
	Text = Color3.fromRGB(235, 240, 248),
	Gold = Color3.fromRGB(240, 190, 60),
}

local function getBall()
	local pitch = workspace:FindFirstChild("MatchPitch")
	local entities = pitch and pitch:FindFirstChild("Entities")
	return entities and entities:FindFirstChild("Ball") or (pitch and pitch:FindFirstChild("Ball"))
end

local function tryKick()
	local ball = getBall()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (ball and hrp) then
		return
	end
	if ball.Position.Y > 14 then
		return
	end
	if (hrp.Position - ball.Position).Magnitude > Config.Kick.ClientRange then
		return
	end
	local cam = workspace.CurrentCamera
	local dir = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
	Remotes.Get("KickBall"):FireServer(dir)
end

local function buildUI()
	gui = Instance.new("ScreenGui")
	gui.Name = "KickUI"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = PlayerGui

	-- Hint label
	hint = Instance.new("TextLabel")
	hint.Size = UDim2.new(0, 400, 0, 36)
	hint.Position = UDim2.new(0.5, 0, 1, -190)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.BackgroundTransparency = 1
	hint.Text = ""
	hint.TextColor3 = C.Gold
	hint.TextSize = 18
	hint.Font = Enum.Font.GothamBold
	hint.TextStrokeTransparency = 0.5
	hint.Visible = false
	hint.Parent = gui

	-- Touch / click kick button
	kickButton = Instance.new("TextButton")
	kickButton.Size = UDim2.new(0, 110, 0, 110)
	kickButton.Position = UDim2.new(1, -140, 1, -160)
	kickButton.BackgroundColor3 = C.Accent
	kickButton.Text = "KICK"
	kickButton.TextColor3 = Color3.new(1, 1, 1)
	kickButton.Font = Enum.Font.GothamBlack
	kickButton.TextSize = 22
	kickButton.Visible = false
	kickButton.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = kickButton
	kickButton.MouseButton1Click:Connect(tryKick)
end

function KickController.Init()
	buildUI()

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.F then
			tryKick()
		end
	end)

	-- Proximity check for hint + button visibility
	task.spawn(function()
		while true do
			task.wait(0.15)
			local ball = getBall()
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local near = false
			if ball and hrp and ball.Position.Y < 14 then
				near = (hrp.Position - ball.Position).Magnitude <= Config.Kick.ClientRange
			end
			hint.Visible = near
			if near then
				hint.Text = "Press E (or KICK) to shoot"
			end
			kickButton.Visible = near and UserInputService.TouchEnabled
		end
	end)
end

return KickController
