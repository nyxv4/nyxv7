--!strict
-- Loading screen in ReplicatedFirst: real preload progress, spinning ball,
-- rotating tips, minimum dwell then fade.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TITLE = "FOOTBALL"
local LOAD_SECONDS = 10
local MAX_PRELOAD_SECONDS = 15
local TIPS = {
	"Hold the shoot key longer for a more powerful shot.",
	"Pass to a teammate or play a through ball behind the line.",
	"Sprinting drains stamina. Save it for the break.",
	"Training mode is the place to learn new skills.",
	"Hold a skill modifier (Q, Z, X or B) then press 1-4.",
}

local function make(className: string, props: { [string]: any }, parent: Instance): any
	local object: any = Instance.new(className)
	for key, value in props do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function round(target: Instance, scale: number)
	make("UICorner", { CornerRadius = UDim.new(scale, 0) }, target)
end

local player = Players.LocalPlayer
local gui = make("ScreenGui", {
	Name = "Loading", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 100,
}, player:WaitForChild("PlayerGui"))
local root = make("CanvasGroup", {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 70, 42), BorderSizePixel = 0,
}, gui)
ReplicatedFirst:RemoveDefaultLoadingScreen()

for i = 0, 9 do
	make("Frame", {
		Position = UDim2.fromScale(i / 10, 0), Size = UDim2.fromScale(0.1, 1), BorderSizePixel = 0,
		BackgroundColor3 = if i % 2 == 0 then Color3.fromRGB(20, 120, 62) else Color3.fromRGB(14, 98, 52),
	}, root)
end

local shade = make("Frame", {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
}, root)
make("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new(Color3.fromRGB(10, 14, 48), Color3.fromRGB(0, 20, 10)),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.6, 0.65),
		NumberSequenceKeypoint.new(1, 0.15),
	}),
}, shade)

local title = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.22),
	Size = UDim2.fromScale(0.8, 0.13), BackgroundTransparency = 1, Text = TITLE,
	Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = Color3.new(1, 1, 1),
}, root)
local titleGradient = make("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 214, 70)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 255, 200)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 160)),
	}),
}, title)

local ball = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.fromOffset(110, 110), BackgroundColor3 = Color3.new(1, 1, 1),
}, root)
round(ball, 0.5)
make("UIStroke", { Thickness = 4, Color = Color3.fromRGB(20, 20, 20) }, ball)

local function patch(x: number, y: number, size: number)
	local spot = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(size, size), BackgroundColor3 = Color3.fromRGB(20, 20, 20),
		BorderSizePixel = 0,
	}, ball)
	round(spot, 0.35)
end

patch(0.5, 0.5, 0.32)
for i = 0, 4 do
	local angle = math.rad(i * 72 - 90)
	patch(0.5 + math.cos(angle) * 0.38, 0.5 + math.sin(angle) * 0.38, 0.18)
end

local track = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.76),
	Size = UDim2.fromScale(0.5, 0.025), BackgroundColor3 = Color3.fromRGB(0, 0, 0),
	BackgroundTransparency = 0.4,
}, root)
round(track, 0.5)
local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1) }, track)
round(fill, 0.5)
local fillGradient = make("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(80, 255, 200)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 255, 220)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.65, Color3.fromRGB(150, 255, 220)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 255, 200)),
	}),
}, fill)

local function label(y: number, height: number): TextLabel
	return make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y),
		Size = UDim2.fromScale(0.8, height), BackgroundTransparency = 1, Text = "",
		Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = Color3.new(1, 1, 1),
	}, root)
end
local status = label(0.81, 0.035)
local tip = label(0.91, 0.04)

local started = os.clock()
local preloadDone = false
local shownProgress = 0

local function stageText(p: number): string
	if p < 0.3 then
		return "Preparing the pitch"
	elseif p < 0.6 then
		return "Loading players"
	elseif p < 0.9 then
		return "Warming up"
	end
	return "Almost there"
end

local animation = RunService.RenderStepped:Connect(function(dt)
	local t = os.clock() - started
	ball.Rotation = (t * 220) % 360
	ball.Position = UDim2.new(0.5, 0, 0.52, -math.abs(math.sin(t * 4)) * 45)
	titleGradient.Offset = Vector2.new(math.sin(t * 1.5) * 0.35, 0)
	tip.Text = TIPS[math.floor(t / 3) % #TIPS + 1]

	-- Smooth 0 -> 100 over LOAD_SECONDS; hold at 99% if preload is still running.
	local timed = math.clamp(t / LOAD_SECONDS, 0, 1)
	timed = 1 - (1 - timed) * (1 - timed) -- ease-out: quick start, gentle finish
	local goal = timed
	if not preloadDone and timed >= 1 then
		goal = 0.99
	end
	shownProgress += (goal - shownProgress) * math.min(1, dt * 5)
	if goal >= 1 and shownProgress > 0.995 then
		shownProgress = 1
	end
	fill.Size = UDim2.fromScale(shownProgress, 1)
	fillGradient.Offset = Vector2.new(math.sin(t * 2.2) * 0.35, 0)
	local pct = math.floor(shownProgress * 100 + 0.5)
	status.Text = string.format("%s  %d%%", stageText(shownProgress), pct)
end)

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local assets = ReplicatedStorage:GetDescendants()
for _, d in ipairs(workspace:GetDescendants()) do
	table.insert(assets, d)
end
local preloadStarted = os.clock()
for first = 1, #assets, 50 do
	if os.clock() - preloadStarted > MAX_PRELOAD_SECONDS then
		break
	end
	local batch = table.move(assets, first, math.min(first + 49, #assets), 1, {})
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(batch)
	end)
	if not ok then
		warn("Preload failed:", err)
	end
end
preloadDone = true

-- Hold until the full LOAD_SECONDS has elapsed, settle at 100%, then fade.
task.wait(math.max(0, LOAD_SECONDS - (os.clock() - started)))
shownProgress = 1
fill.Size = UDim2.fromScale(1, 1)
status.Text = "Ready  100%"
local fade = TweenService:Create(root, TweenInfo.new(0.7), { GroupTransparency = 1 })
fade:Play()
fade.Completed:Wait()
animation:Disconnect()
gui:Destroy()
