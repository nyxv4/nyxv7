-- Builds the match pitch, markings, goals and goal sensors at runtime.
local StadiumService = {}

local Config = require(game.ReplicatedStorage.Config)
local BallService = require(script.Parent.BallService)

local P = Config.Pitch
local L, W = P.Length, P.Width
local GW, GH, GD = P.GoalWidth, P.GoalHeight, P.GoalDepth

local function part(size, cf, color, name, parent, props)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Name = name or "Part"
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function line(size, cf, parent)
	return part(size, cf, Color3.fromRGB(240, 240, 240), "Marking", parent, {
		CanCollide = false,
	})
end

local function buildPenaltyBox(folder, side)
	-- side = 1 means the box in front of the +X goal
	local lineX = side * (L / 2)
	local boxDepth = 18
	local boxWidth = 52
	local y = 0.09
	local white = Color3.fromRGB(240, 240, 240)

	-- box outline (4 lines)
	line(Vector3.new(0.4, 0.05, boxWidth), CFrame.new(lineX - side * boxDepth, y, 0), folder)
	line(Vector3.new(boxDepth, 0.05, 0.4), CFrame.new(lineX - side * boxDepth / 2, y, -boxWidth / 2), folder)
	line(Vector3.new(boxDepth, 0.05, 0.4), CFrame.new(lineX - side * boxDepth / 2, y, boxWidth / 2), folder)

	-- six-yard box
	local sixDepth = 6
	local sixWidth = 22
	line(Vector3.new(0.4, 0.05, sixWidth), CFrame.new(lineX - side * sixDepth, y + 0.001, 0), folder)
	line(Vector3.new(sixDepth, 0.05, 0.4), CFrame.new(lineX - side * sixDepth / 2, y + 0.001, -sixWidth / 2), folder)
	line(Vector3.new(sixDepth, 0.05, 0.4), CFrame.new(lineX - side * sixDepth / 2, y + 0.001, sixWidth / 2), folder)
	_ = white
end

local function buildGoal(folder, side)
	-- Goal sits just outside the pitch line at x = side * L/2, extending outward.
	local goalX = side * (L / 2 + GD / 2)
	local postColor = Color3.fromRGB(250, 250, 250)

	for _, z in ipairs({ -GW / 2, GW / 2 }) do
		part(Vector3.new(GD, GH, 1), CFrame.new(goalX, GH / 2, z), postColor, "GoalPost", folder)
	end
	part(Vector3.new(GD, 1, GW + 1), CFrame.new(goalX, GH, 0), postColor, "GoalBar", folder)

	-- Back frame so the goal reads as a box from behind
	part(Vector3.new(1, GH, 1), CFrame.new(side * (L / 2 + GD), GH / 2, -GW / 2), postColor, "GoalPost", folder)
	part(Vector3.new(1, GH, 1), CFrame.new(side * (L / 2 + GD), GH / 2, GW / 2), postColor, "GoalPost", folder)

	-- Invisible sensor covering the goal mouth. Scoring team is the team
	-- attacking this goal: +X goal is defended by Away (Home scores there).
	local sensor = part(
		Vector3.new(GD + 4, GH + 1, GW),
		CFrame.new(side * (L / 2 + (GD + 4) / 2 - 2), (GH + 1) / 2, 0),
		postColor,
		"GoalSensor",
		folder,
		{ Transparency = 1, CanCollide = false, CanQuery = true }
	)
end

-- Connect goal sensors (works for both runtime-built and Rojo-synced geometry).
local function wireGoalSensors(folder)
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "GoalSensor" and not d:GetAttribute("Wired") then
			d:SetAttribute("Wired", true)
			local side = d.Position.X >= 0 and 1 or -1 -- +X goal => Home scores
			d.Touched:Connect(function(hit)
				local b = BallService.GetBall()
				if b and hit == b and StadiumService.OnGoal then
					StadiumService.OnGoal(side == 1 and "Home" or "Away")
				end
			end)
		end
	end
	if not folder:FindFirstChild("Entities") then
		local e = Instance.new("Folder")
		e.Name = "Entities"
		e.Parent = folder
	end
end

function StadiumService.Build()
	local existing = workspace:FindFirstChild("MatchPitch")
	if existing then
		wireGoalSensors(existing)
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = "MatchPitch"
	folder.Parent = workspace

	-- Surrounding apron
	part(Vector3.new(1200, 1, 1200), CFrame.new(0, -1.05, 0), Color3.fromRGB(32, 35, 42), "Apron", folder)

	-- Pitch surface (top slightly above the baseplate to avoid z-fighting)
	part(Vector3.new(L, 1, W), CFrame.new(0, -0.45, 0), Color3.fromRGB(50, 140, 72), "Pitch", folder)

	local y = 0.08
	-- Sidelines and goal lines
	line(Vector3.new(0.5, 0.05, W), CFrame.new(-L / 2 + 0.5, y, 0), folder)
	line(Vector3.new(0.5, 0.05, W), CFrame.new(L / 2 - 0.5, y, 0), folder)
	line(Vector3.new(L, 0.05, 0.5), CFrame.new(0, y, -W / 2 + 0.5), folder)
	line(Vector3.new(L, 0.05, 0.5), CFrame.new(0, y, W / 2 - 0.5), folder)

	-- Halfway line + center circle (flat disc reads as the circle)
	line(Vector3.new(0.5, 0.05, W), CFrame.new(0, y, 0), folder)
	part(Vector3.new(0.06, 18, 18), CFrame.new(0, y, 0), Color3.fromRGB(240, 240, 240), "CenterCircle", folder, {
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
	})
	part(Vector3.new(0.08, 2, 2), CFrame.new(0, y, 0), Color3.fromRGB(240, 240, 240), "CenterSpot", folder, {
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
	})

	buildPenaltyBox(folder, 1)
	buildPenaltyBox(folder, -1)

	buildGoal(folder, 1)
	buildGoal(folder, -1)

	-- Container for bots and the ball
	local entities = Instance.new("Folder")
	entities.Name = "Entities"
	entities.Parent = folder

	wireGoalSensors(folder)
	return folder
end

return StadiumService
