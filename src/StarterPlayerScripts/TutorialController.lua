-- Tutorial framework + content. Each stage explains one mechanic and is
-- cleared by actually doing it (input detected via the controls hook).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")
local Remotes = require(ReplicatedStorage.RemoteDefs)

local TutorialController = {}

local Stages = {}
local lastAction = "" -- last action sent through the controls hook
local lastKickAt = 0

TutorialController.ActionHook = nil -- set by ControlsController

local function noteAction(t: string)
	lastAction = t
	if t == "Shoot" or t == "Pass" or t == "Through" or t == "Lob" then
		lastKickAt = os.clock()
	end
end

local function charSpeed()
	local c = player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	if h and h:IsA("BasePart") then
		return Vector3.new(h.AssemblyLinearVelocity.X, 0, h.AssemblyLinearVelocity.Z).Magnitude
	end
	return 0
end

local function humSpeed()
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	return hum and hum.WalkSpeed or 0
end

-- Stage detection functions.
local function moved() return charSpeed() > 4 end
local function sprinted() return humSpeed() > 18 or lastAction == "Sprint" end
local function kicked() return lastKickAt > 0 end
local function skilled() return lastAction == "Skill" end
local function tackled() return lastAction == "Tackle" or lastAction == "Slide" or lastAction == "Jockey" end
local function dived() return lastAction == "Dive" or lastAction == "Throw" or lastAction == "GoalKick" end

-- Register a tutorial stage. Call before TutorialController.Start().
function TutorialController.RegisterStage(stage)
	table.insert(Stages, stage)
end

-- Default curriculum: move, sprint, shoot, pass, skill, defend, keeper.
for _, s in ipairs({
	{ Title = "1. MOVEMENT", Text = "Move around with WASD, the left stick or the joystick.", Detect = moved },
	{ Title = "2. SPRINTING", Text = "Hold SPRINT (Left Shift / R2 / SPRINT button) to run faster. Watch your stamina bar.", Detect = sprinted },
	{ Title = "3. SHOOTING", Text = "Get near the ball, hold SHOOT (F / X / SHOOT) to charge, release to shoot.", Detect = kicked },
	{ Title = "4. PASSING", Text = "Press PASS (E / Y) to pass to a teammate. R = through ball, G = lob.", Detect = kicked },
	{ Title = "5. SKILLS", Text = "Hold a skill key (Q dribble, Z shot, X pass) then press 1-4 to perform a move.", Detect = skilled },
	{ Title = "6. DEFENDING", Text = "Without the ball: left click to tackle, C to slide, hold V to jockey.", Detect = tackled },
	{ Title = "7. GOALKEEPER", Text = "Inside your own box: left click dives, E throws short, F clears long.", Detect = dived },
}) do
	table.insert(Stages, s)
end

local gui
local panel
local titleLabel
local bodyLabel
local nextButton
local current = 0
local onDone = nil
local pollConn = nil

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
		Text = "SKIP STEP",
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		Size = UDim2.new(0, 140, 0, 48),
		Position = UDim2.new(0.5, -70, 1, -70),
	}, panel)
	inst("UICorner", { CornerRadius = UDim.new(0, 8) }, nextButton)

	nextButton.MouseButton1Click:Connect(function()
		TutorialController.Next()
	end)
end

local function stopPoll()
	if pollConn then
		pollConn:Disconnect()
		pollConn = nil
	end
end

local function renderStage()
	local stage = Stages[current]
	if not stage then
		return
	end
	titleLabel.Text = stage.Title or ("Step " .. current .. " of " .. #Stages)
	bodyLabel.Text = stage.Text or ""
	nextButton.Text = (current >= #Stages) and "FINISH" or "SKIP STEP"
	-- Interactive stages auto-advance when the player does the thing.
	if stage.Detect then
		stopPoll()
		pollConn = RunService.Heartbeat:Connect(function()
			local ok, done = pcall(stage.Detect)
			if ok and done then
				TutorialController.Next()
			end
		end)
	end
	if stage.Action then
		task.spawn(stage.Action)
	end
end

function TutorialController.Next()
	stopPoll()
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
	lastAction = ""
	lastKickAt = 0
	if #Stages == 0 then
		panel.Visible = true
		titleLabel.Text = "TUTORIAL"
		bodyLabel.Text = "No tutorial content."
		nextButton.Text = "SKIP"
	else
		current = 1
		panel.Visible = true
		renderStage()
	end
end

-- Called by ControlsController whenever an action is fired.
function TutorialController.NoteAction(t)
	noteAction(t)
end

return TutorialController
