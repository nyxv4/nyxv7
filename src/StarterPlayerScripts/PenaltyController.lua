-- Penalty shootout input: taker aims with mouse + R to shoot; keeper A/D/W dives.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")
local Remotes = require(ReplicatedStorage.RemoteDefs)
local Config = require(ReplicatedStorage.Config)

local PenaltyController = {}

local active = false
local role = nil
local gui, prompt, score

local C = { Gold = Color3.fromRGB(240, 190, 60), Text = Color3.fromRGB(235, 240, 248) }

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "PenaltyUI"; gui.ResetOnSpawn = false; gui.DisplayOrder = 8
	gui.Parent = PlayerGui
	score = Instance.new("TextLabel")
	score.Size = UDim2.new(0, 300, 0, 40); score.Position = UDim2.new(0.5, 0, 0, 110)
	score.AnchorPoint = Vector2.new(0.5, 0); score.BackgroundTransparency = 1
	score.TextColor3 = C.Gold; score.TextSize = 26; score.Font = Enum.Font.GothamBlack
	score.TextStrokeTransparency = 0.5; score.Visible = false; score.Parent = gui
	prompt = Instance.new("TextLabel")
	prompt.Size = UDim2.new(0, 500, 0, 40); prompt.Position = UDim2.new(0.5, 0, 1, -120)
	prompt.AnchorPoint = Vector2.new(0.5, 0); prompt.BackgroundTransparency = 1
	prompt.TextColor3 = C.Text; prompt.TextSize = 18; prompt.Font = Enum.Font.GothamBold
	prompt.TextStrokeTransparency = 0.5; prompt.Visible = false; prompt.Parent = gui
end

local function aimPoint()
	-- Raycast mouse onto the goal plane (x = OX + goalSign*40 handled server-side;
	-- we send mouse world position; server clamps it)
	local m = UserInputService:GetMouseLocation()
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(m.X, m.Y)
	-- intersect with plane x = 1040 (goal line area) or just return point along ray at distance
	local t = 60 / math.max(0.001, math.abs(ray.Direction.X))
	return ray.Origin + ray.Direction * t
end

function PenaltyController.Init()
	build()
	Remotes.Get("PenaltyState").OnClientEvent:Connect(function(s)
		active = s.Active == true
		role = s.Role
		-- Suppress the normal control map while the shootout is up.
		player:SetAttribute("PenaltyActive", active)
		if not active then
			score.Visible = false; prompt.Visible = false
			return
		end
		score.Visible = true; prompt.Visible = true
		score.Text = "YOU " .. s.You .. "  -  " .. s.CPU .. " CPU   (R" .. s.Round .. ")"
		if s.Message and s.Message ~= "" then
			prompt.Text = s.Message
		elseif s.Turn == "you" and role == "taker" then
			prompt.Text = "Aim with mouse — press R to shoot"
		elseif s.Turn == "cpu" then
			prompt.Text = "CPU is taking the penalty..."
		elseif role == "keeper" then
			prompt.Text = "A = dive left   D = dive right   W = stay"
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe or not active then return end
		if role == "taker" and input.KeyCode == Enum.KeyCode.R then
			Remotes.Get("PenaltyAction"):FireServer({ Type = "Shoot", Point = aimPoint() })
		elseif role == "keeper" then
			if input.KeyCode == Enum.KeyCode.A then Remotes.Get("PenaltyAction"):FireServer({ Type = "Dive", Dir = "L" })
			elseif input.KeyCode == Enum.KeyCode.D then Remotes.Get("PenaltyAction"):FireServer({ Type = "Dive", Dir = "R" })
			elseif input.KeyCode == Enum.KeyCode.W then Remotes.Get("PenaltyAction"):FireServer({ Type = "Dive", Dir = "C" }) end
		end
	end)
end

return PenaltyController
