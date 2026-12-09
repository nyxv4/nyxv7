-- Pre-match cinematic loading screen. Plays AFTER the player presses PLAY
-- and BEFORE matchmaking / match start. Separate from the join loading
-- screen in ReplicatedFirst — that one is untouched.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local PreMatchLoading = {}

local C = {
	Navy = Color3.fromRGB(8, 14, 34),
	Blue = Color3.fromRGB(38, 110, 255),
	BlueBright = Color3.fromRGB(80, 160, 255),
	Purple = Color3.fromRGB(130, 70, 255),
	Cyan = Color3.fromRGB(90, 220, 255),
	Gold = Color3.fromRGB(240, 190, 60),
	Text = Color3.fromRGB(235, 240, 248),
	TextDim = Color3.fromRGB(150, 165, 195),
	Panel = Color3.fromRGB(16, 24, 48),
}

local DURATION = 5.0 -- total cinematic length in seconds
local FADE = 0.4 -- fade in/out time
local BAR_TIME = 4.4 -- loading bar fill time
local MSG_EVERY = 1.4 -- seconds per loading message

local MODE_MESSAGES = {
	duel = { "Finding your opponents...", "Getting your team ready...", "Preparing the duel..." },
	penalty = { "Setting up the shootout...", "Getting your keeper ready...", "Preparing your match..." },
	training = { "Preparing the training ground...", "Setting up the drill...", "Getting your boots ready..." },
}
local DEFAULT_MESSAGES = {
	"Preparing your match...",
	"Preparing the stadium...",
	"Finding your opponents...",
	"Getting your team ready...",
}

local active = false
local currentGui = nil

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

local function corner(parent, radius)
	return inst("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

local function stroke(parent, color, thickness)
	return inst("UIStroke", {
		Color = color or C.Blue,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function label(parent, text, size, color, font, props)
	local l = inst("TextLabel", {
		BackgroundTransparency = 1,
		Font = font or Enum.Font.GothamBold,
		Text = text,
		TextSize = size,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, parent)
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	return l
end

local function tween(obj, time, goal, style)
	local t = TweenService:Create(obj, TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- Builds a procedural football (white sphere + dark panel patches) for the
-- ViewportFrame. Pure code geometry — no mesh/texture asset IDs.
local function makeBallModel(): Model?
	local ok, model = pcall(function()
		local m = Instance.new("Model")
		m.Name = "CinematicBall"
		local core = Instance.new("Part")
		core.Name = "Core"
		core.Shape = Enum.PartType.Ball
		core.Size = Vector3.new(2.2, 2.2, 2.2)
		core.Color = Color3.fromRGB(245, 247, 252)
		core.Material = Enum.Material.SmoothPlastic
		core.Anchored = true
		core.CanCollide = false
		core.CanQuery = false
		core.CanTouch = false
		core.Parent = m
		local PATCHES = 14
		local golden = math.pi * (3 - math.sqrt(5))
		for i = 0, PATCHES - 1 do
			local y = 1 - (i + 0.5) / PATCHES * 2
			local r = math.sqrt(math.max(0, 1 - y * y))
			local theta = golden * i
			local dir = Vector3.new(math.cos(theta) * r, y, math.sin(theta) * r)
			local patch = Instance.new("Part")
			patch.Name = "Panel"
			patch.Shape = Enum.PartType.Ball
			patch.Size = Vector3.new(0.62, 0.62, 0.18)
			patch.Color = Color3.fromRGB(28, 32, 42)
			patch.Material = Enum.Material.SmoothPlastic
			patch.Anchored = true
			patch.CanCollide = false
			patch.CanQuery = false
			patch.CanTouch = false
			patch.CFrame = CFrame.new(dir * 1.04) * CFrame.lookAt(Vector3.zero, dir)
			patch.Parent = m
		end
		return m
	end)
	return ok and model or nil
end

-- Bust thumbnail for a player; falls back to a nil image (caller shows a
-- silhouette) if the fetch fails.
local function bustImage(imageLabel, userId)
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size420x420)
		end)
		if ok and image ~= "" and imageLabel.Parent then
			imageLabel.Image = image
		end
	end)
end

-- One player figure: bust render (or silhouette fallback) + name plate.
local function makeFigure(parent, xScale, who)
	local group = inst("CanvasGroup", {
		Size = UDim2.new(0, 190, 0, 300),
		Position = UDim2.new(xScale, -95, 0.52, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
	}, parent)

	-- silhouette body (visible under/behind the bust render)
	local body = inst("Frame", {
		Size = UDim2.new(0, 120, 0, 190),
		Position = UDim2.new(0.5, -60, 1, -30),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = Color3.fromRGB(30, 45, 90),
	}, group)
	corner(body, 60)
	inst("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.Blue),
			ColorSequenceKeypoint.new(1, C.Purple),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 0.85),
		}),
	}, body)
	local head = inst("Frame", {
		Size = UDim2.new(0, 56, 0, 56),
		Position = UDim2.new(0.5, -28, 0, 18),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromRGB(40, 60, 110),
	}, group)
	corner(head, 28)

	-- avatar bust render on top
	local bust = inst("ImageLabel", {
		Size = UDim2.new(0, 170, 0, 250),
		Position = UDim2.new(0.5, -85, 0, 10),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
	}, group)
	corner(bust, 18)
	if who and who.UserId then
		bustImage(bust, who.UserId)
	else
		bust.Visible = false
	end

	label(group, who and who.Name or "OPPONENT", 15, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 1, -22),
	})
	return group
end

-- Plays the cinematic. modeKey selects the loading messages; modeTitle is
-- shown as the headline. onDone runs after the fade-out (in its own thread,
-- so it may yield on remote invokes).
-- Returns false if a cinematic is already playing.
function PreMatchLoading.Play(modeKey: string, modeTitle: string, onDone: () -> ())
	if active then
		return false
	end
	active = true

	local msgs = MODE_MESSAGES[modeKey] or DEFAULT_MESSAGES

	local gui = inst("ScreenGui", {
		Name = "PreMatchCinematic",
		ResetOnSpawn = false,
		DisplayOrder = 40,
		IgnoreGuiInset = true,
	}, PlayerGui)
	currentGui = gui

	-- Root canvas: full-screen navy->blue gradient, fades as one unit.
	local root = inst("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Navy,
		GroupTransparency = 1,
	}, gui)
	inst("UIGradient", {
		Rotation = 115,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(6, 10, 26)),
			ColorSequenceKeypoint.new(0.55, C.Navy),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 40, 110)),
		}),
	}, root)

	-- Stadium light beams.
	for i, cfg in ipairs({
		{ x = 0.12, rot = 18, w = 0.10 },
		{ x = 0.5, rot = 0, w = 0.16 },
		{ x = 0.88, rot = -18, w = 0.10 },
	}) do
		local beam = inst("Frame", {
			Size = UDim2.new(cfg.w, 0, 1.4, 0),
			Position = UDim2.new(cfg.x, 0, -0.2, 0),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundColor3 = C.BlueBright,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			Rotation = cfg.rot,
		}, root)
		inst("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.4),
				NumberSequenceKeypoint.new(0.6, 0.9),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}, beam)
		-- slow sway
		tween(beam, 3 + i, { Rotation = cfg.rot + (i % 2 == 0 and 4 or -4) }, Enum.EasingStyle.Sine)
	end

	-- Floating particles drifting upward.
	local particleColors = { C.BlueBright, C.Purple, C.Cyan, Color3.new(1, 1, 1) }
	for _ = 1, 36 do
		local x0 = math.random()
		local x1 = math.clamp(x0 + (math.random() - 0.5) * 0.2, 0, 1)
		local p = inst("Frame", {
			Size = UDim2.fromOffset(math.random(5, 11), math.random(5, 11)),
			Position = UDim2.fromScale(x0, 1.05),
			BackgroundColor3 = particleColors[math.random(#particleColors)],
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Rotation = math.random(0, 360),
		}, root)
		corner(p, 6)
		tween(p, 4 + math.random() * 3, {
			Position = UDim2.fromScale(x1, -0.1),
			Rotation = math.random(-540, 540),
		}, Enum.EasingStyle.Linear)
	end

	-- Title block.
	label(root, "AIRJUGGLERS FC", 20, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 0, 40),
	})
	label(root, string.upper(modeTitle or "MATCH"), 44, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, -40, 0, 60),
		Position = UDim2.new(0, 20, 0, 74),
	})
	label(root, "GET READY", 16, C.TextDim, Enum.Font.GothamBold, {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 0, 140),
	})

	-- Hero football: a real 3D ball rendered in a ViewportFrame, slowly
	-- spinning on the same clock that drives the bar. Built once, cheap.
	local ballModel = makeBallModel()
	local ballSpin = nil
	if ballModel then
		local vp = inst("ViewportFrame", {
			Size = UDim2.fromOffset(190, 190),
			Position = UDim2.new(0.5, -95, 0, 168),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(90, 100, 130),
			LightColor = Color3.fromRGB(255, 240, 210),
			LightDirection = Vector3.new(-0.4, -1, -0.6),
		}, root)
		local cam = inst("Camera", {
			CFrame = CFrame.new(Vector3.new(4.2, 2.6, 4.2), Vector3.zero),
		}, vp)
		vp.CurrentCamera = cam
		ballModel:PivotTo(CFrame.new(0, 0, 0))
		ballModel.Parent = vp
		ballSpin = ballModel
	end

	-- Player figures: centre = local player, sides = other players or
	-- silhouettes when nobody else is in the server yet.
	local others = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= player then
			table.insert(others, pl)
		end
	end
	local figures = {
		makeFigure(root, 0.18, others[1] and { UserId = others[1].UserId, Name = others[1].DisplayName } or nil),
		makeFigure(root, 0.5, { UserId = player.UserId, Name = player.DisplayName }),
		makeFigure(root, 0.82, others[2] and { UserId = others[2].UserId, Name = others[2].DisplayName } or nil),
	}
	-- entrance: rise + fade in, staggered
	for i, fig in ipairs(figures) do
		fig.Position = UDim2.new(fig.Position.X.Scale, fig.Position.X.Offset, 0.72, 0)
		tween(fig, 0.7 + i * 0.15, {
			Position = UDim2.new(fig.Position.X.Scale, fig.Position.X.Offset, 0.52, 0),
			GroupTransparency = 0,
		}, Enum.EasingStyle.Back)
	end

	-- Loading message + bar + percent.
	local msg = label(root, msgs[1], 18, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, -80, 0, 26),
		Position = UDim2.new(0, 40, 1, -150),
	})
	local barBg = inst("Frame", {
		Size = UDim2.new(0.5, 0, 0, 10),
		Position = UDim2.new(0.25, 0, 1, -96),
		AnchorPoint = Vector2.new(0, 0),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
	}, root)
	corner(barBg, 5)
	local barFill = inst("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = C.BlueBright,
		BorderSizePixel = 0,
	}, barBg)
	corner(barFill, 5)
	inst("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.Blue),
			ColorSequenceKeypoint.new(1, C.Cyan),
		}),
	}, barFill)
	local percent = label(root, "0%", 15, C.TextDim, Enum.Font.GothamBold, {
		Size = UDim2.new(0.5, 0, 0, 20),
		Position = UDim2.new(0.25, 0, 1, -116),
	})

	-- Drive bar, percent and message cycling off one clock.
	local start = os.clock()
	local curMsg = 1
	local conn
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		if conn then
			conn:Disconnect()
			conn = nil
		end
		-- fade out, then hand off to matchmaking
		tween(root, FADE, { GroupTransparency = 1 }, Enum.EasingStyle.Quad):Wait()
		if gui and gui.Parent then
			gui:Destroy()
		end
		currentGui = nil
		active = false
		if onDone then
			task.spawn(onDone)
		end
	end
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if ballSpin then
			ballSpin:PivotTo(CFrame.Angles(0, t * 0.9, 0))
		end
		local pct = math.clamp(t / BAR_TIME, 0, 1)
		barFill.Size = UDim2.new(pct, 0, 1, 0)
		percent.Text = math.floor(pct * 100) .. "%"
		local idx = math.floor(t / MSG_EVERY) % #msgs + 1
		if idx ~= curMsg then
			curMsg = idx
			msg.Text = msgs[idx]
		end
		if t >= DURATION - FADE then
			finish()
		end
	end)

	-- fade in
	tween(root, FADE, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)

	return true
end

function PreMatchLoading.IsActive(): boolean
	return active
end

return PreMatchLoading
