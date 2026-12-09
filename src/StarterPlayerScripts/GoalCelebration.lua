-- Goal celebration overlay: camera cut, GOAL banner with scorer name,
-- confetti, crowd sound, and a skip button. Fired on MatchState "GoalPause".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Assets = require(ReplicatedStorage.Config:WaitForChild("Assets"))

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local GoalCelebration = {}
local active = false
local restoreCamera = nil

local Colors = {
	Pitch = Color3.fromRGB(0, 214, 120),
	Sky = Color3.fromRGB(0, 183, 255),
	Gold = Color3.fromRGB(255, 205, 70),
	Pink = Color3.fromRGB(255, 62, 140),
	White = Color3.fromRGB(245, 248, 255),
	Night = Color3.fromRGB(9, 14, 32),
}

local function make(className, props, parent)
	local object = Instance.new(className)
	for key, value in pairs(props) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function tween(object, time, goal, style)
	local info = TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local t = TweenService:Create(object, info, goal)
	t:Play()
	return t
end

-- Cut the camera close to the scorer's character while celebrating.
local function cutCamera(scorer: Player?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local character = scorer and scorer.Character or player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return
	end
	local offset = CFrame.new(hrp.Position) * CFrame.new(0, 3, 11) * CFrame.Angles(math.rad(-8), math.rad(180), 0)
	restoreCamera = {
		Mode = camera.CameraType,
		CFrame = camera.CFrame,
	}
	camera.CameraType = Enum.CameraType.Scriptable
	local conn = RunService.RenderStepped:Connect(function()
		local now = character and character:FindFirstChild("HumanoidRootPart")
		if now and now:IsA("BasePart") then
			camera.CFrame = offset:ToObjectSpace(CFrame.new(now.Position)):Inverse()
		end
	end)
	restoreCamera.Conn = conn
end

local function releaseCamera()
	if not restoreCamera then
		return
	end
	if restoreCamera.Conn then
		restoreCamera.Conn:Disconnect()
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = restoreCamera.Mode
	end
	restoreCamera = nil
end

local CELEBRATION_PALETTES = {
	cel_spark = { Color3.fromRGB(255, 140, 0), Color3.fromRGB(255, 220, 60), Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 60, 0) },
	cel_dance = { Color3.fromRGB(200, 60, 255), Color3.fromRGB(60, 200, 255), Color3.fromRGB(255, 80, 160), Colors.Gold },
	cel_pyro = { Color3.fromRGB(255, 80, 0), Color3.fromRGB(255, 160, 0), Color3.fromRGB(120, 0, 0), Colors.Gold },
	cel_comet = { Color3.fromRGB(120, 200, 255), Colors.Sky, Colors.White, Color3.fromRGB(60, 120, 255) },
	cel_festival = { Colors.Pink, Colors.Gold, Colors.Sky, Colors.Pitch },
}

function GoalCelebration.Play(scorerName: string, duration: number, style: string?)
	if active then
		return
	end
	active = true
	duration = duration or 4

	local gui = make("ScreenGui", {
		Name = "GoalCelebration",
		ResetOnSpawn = false,
		DisplayOrder = 30,
	}, PlayerGui)

	local styleId = style and tostring(style):gsub("^celebration_", "") or ""
	local palette = CELEBRATION_PALETTES[styleId] or { Colors.Pitch, Colors.Sky, Colors.Gold, Colors.Pink }
	for _ = 1, 80 do
		local x = math.random()
		local piece = make("Frame", {
			Size = UDim2.fromOffset(8, 14),
			Position = UDim2.fromScale(x, -0.1),
			BackgroundColor3 = palette[math.random(#palette)],
			BorderSizePixel = 0,
		}, gui)
		tween(piece, 1.5 + math.random() * 1.5, {
			Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.2, 1.1),
			Rotation = math.random(-540, 540),
		}, Enum.EasingStyle.Linear).Completed:Connect(function()
			piece:Destroy()
		end)
	end

	local banner = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = Colors.Gold,
		TextStrokeTransparency = 0,
		Text = "GOAL!",
		Size = UDim2.fromScale(0.6, 0.22),
		Position = UDim2.fromScale(-0.7, 0.3),
		ZIndex = 5,
	}, gui)
	local scorer = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextColor3 = Colors.White,
		Text = scorerName,
		Size = UDim2.fromScale(0.6, 0.07),
		Position = UDim2.fromScale(-0.7, 0.52),
		ZIndex = 5,
	}, gui)

	local skip = make("TextButton", {
		BackgroundColor3 = Colors.Night,
		Text = "SKIP",
		TextColor3 = Colors.White,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		Size = UDim2.fromOffset(100, 36),
		Position = UDim2.new(1, -120, 1, -56),
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, skip)

	-- Crowd sound (0 = unset -> silent, warns once via Assets convention).
	local crowd
	local crowdId = Assets.Get("Sound", "CrowdGoal")
	if crowdId then
		crowd = make("Sound", {
			SoundId = "rbxassetid://" .. tostring(crowdId),
			Volume = 0.8,
			Looped = true,
		}, SoundService)
		crowd:Play()
	end

	local scorerPlayer = scorerName ~= "" and Players:FindFirstChild(scorerName) or player
	cutCamera(scorerPlayer)

	tween(banner, 0.5, { Position = UDim2.fromScale(0.2, 0.3) }, Enum.EasingStyle.Back)
	tween(scorer, 0.5, { Position = UDim2.fromScale(0.2, 0.52) }, Enum.EasingStyle.Back)

	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		releaseCamera()
		if crowd then
			crowd:Destroy()
		end
		gui:Destroy()
		active = false
	end

	skip.Activated:Connect(finish)
	task.delay(duration, finish)
end

function GoalCelebration.IsActive()
	return active
end

return GoalCelebration
