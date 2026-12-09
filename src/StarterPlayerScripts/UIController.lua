-- All game UI, built in code so it syncs through Rojo without .rbxm files.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)
local Skills = require(ReplicatedStorage.Config:WaitForChild("Skills"))
local Assets = require(ReplicatedStorage.Config:WaitForChild("Assets"))
local BattlePass = require(ReplicatedStorage.Config:WaitForChild("BattlePass"))
local MarketplaceService = game:GetService("MarketplaceService")
-- Sibling modules live in PlayerScripts; search direct children, then
-- nested descendants, then wait — with a clear error if truly missing.
local function needSibling(name)
	local parent = script.Parent
	local m = parent:FindFirstChild(name)
	if not m then
		for _, d in ipairs(parent:GetDescendants()) do
			if d.Name == name and d:IsA("ModuleScript") then
				m = d
				break
			end
		end
	end
	m = m or parent:WaitForChild(name, 10)
	assert(m, "[CONTROLLER MISSING] " .. name)
	return m
end
local GoalCelebration = require(needSibling("GoalCelebration"))
local PreMatchLoading = require(needSibling("PreMatchLoadingController"))

local UIController = {}

local C = {
	Bg = Color3.fromRGB(10, 14, 20),
	Panel = Color3.fromRGB(20, 26, 36),
	PanelLight = Color3.fromRGB(30, 38, 52),
	Accent = Color3.fromRGB(46, 170, 95),
	AccentDark = Color3.fromRGB(30, 120, 66),
	Blue = Color3.fromRGB(60, 130, 246),
	Text = Color3.fromRGB(235, 240, 248),
	TextDim = Color3.fromRGB(150, 160, 175),
	Gold = Color3.fromRGB(240, 190, 60),
	Cyan = Color3.fromRGB(90, 200, 255),
}

local gui
local data = nil
local state = "Loading"
local tutorialCtl = nil

-- Six-attribute keys differ for keepers.
local OUTFIELD_STATS = { "PAC", "SHO", "PAS", "DRI", "DEF", "PHY" }
local KEEPER_STATS = { "DIV", "HAN", "KIC", "REF", "SPD", "POS" }

local function statKeys()
	local pos = data and data.Position
	local info = pos and Config.Positions[pos]
	return (info and info.keeper) and KEEPER_STATS or OUTFIELD_STATS
end

local refs = {}
local showNotice -- forward declaration (used by menu buttons)
local refreshProfilePage -- forward declaration (used by showScreen/refreshProfile)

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
		Color = color or C.PanelLight,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function label(parent, text, size, color, font, props)
	local l = inst("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color or C.Text,
		TextSize = size or 18,
		Font = font or Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	return l
end

local function button(parent, text, color)
	local b = inst("TextButton", {
		BackgroundColor3 = color or C.Accent,
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		AutoButtonColor = true,
	}, parent)
	corner(b, 8)
	stroke(b, Color3.new(0, 0, 0), 1)
	b.MouseEnter:Connect(function()
		b.BackgroundColor3 = b.BackgroundColor3:Lerp(Color3.new(1, 1, 1), 0.15)
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = color or C.Accent
	end)
	return b
end

local function showScreen(name)
	state = name
	for k, frame in pairs(refs.screens) do
		frame.Visible = (k == name)
	end
	-- The hub backdrop owns the whole viewport; the 3D world must show
	-- through only while an actual match is on screen.
	if refs.backdrop then
		refs.backdrop.Enabled = (name ~= "Match")
	end
	if name == "Settings" and refs.refreshSettings then
		refs.refreshSettings()
	end
	if name == "Profile" and refreshProfilePage then
		refreshProfilePage()
	end
end

local function toast(text)
	refs.toast.Text = text
	refs.toast.TextTransparency = 0
	task.delay(3, function()
		refs.toast.TextTransparency = 1
	end)
end

local function refreshStatTiles(tiles)
	if not (data and tiles) then
		return
	end
	local keys = statKeys()
	local s6 = data.Stats6 or {}
	for i, tile in ipairs(tiles) do
		local k = keys[i]
		if k then
			tile.k.Text = k
			tile.v.Text = tostring(s6[k] or "—")
		else
			tile.k.Text = ""
			tile.v.Text = ""
		end
	end
end

local function refreshProfile()
	if not data then
		return
	end
	refs.profileLevel.Text = "LEVEL " .. tostring(data.Level)
	refs.profileName.Text = player.DisplayName
	if refs.profileOvr then refs.profileOvr.Text = tostring(data.OVR or "?") end
	if refs.profilePos then refs.profilePos.Text = tostring(data.Position or "—") end
	refreshStatTiles(refs.statTiles)
	local d = tonumber(data.Diamonds) or 0
	if refs.diamondsText then
		if refs.lastDiamonds and d ~= refs.lastDiamonds and refs.diamondChip then
			-- brief pulse on real balance changes only
			local chip = refs.diamondChip
			local base = chip.Size
			chip.Size = UDim2.new(base.X.Scale, base.X.Offset + 8, base.Y.Scale, base.Y.Offset + 4)
			task.delay(0.15, function()
				if chip.Parent then chip.Size = base end
			end)
		end
		refs.lastDiamonds = d
		refs.diamondsText.Text = tostring(d)
	end
	local need = math.max(1, data.XPToNext or 1)
	refs.xpFill.Size = UDim2.new(math.clamp((data.XP or 0) / need, 0, 1), 0, 1, 0)
	refs.xpText.Text = data.Level >= data.MaxLevel and "MAX LEVEL" or ((data.XP or 0) .. " / " .. need .. " XP")
	for _, fn in ipairs(refs.miniCards or {}) do
		fn()
	end
	refreshProfilePage()
	if refs.renderSkills then
		refs.renderSkills()
	end
end

refreshProfilePage = function()
	if not (data and refs.pfOvr) then
		return
	end
	refs.pfName.Text = player.DisplayName
	refs.pfLevel.Text = "LEVEL " .. tostring(data.Level)
	refs.pfOvr.Text = tostring(data.OVR or "?")
	refs.pfPos.Text = tostring(data.Position or "—")
	refreshStatTiles(refs.pfStatTiles)
	local s = data.Stats or {}
	if refs.pfCareer then
		for key, tile in pairs(refs.pfCareer) do
			local field = ({ MATCHES = "Matches", WINS = "Wins", LOSSES = "Losses", GOALS = "Goals", ASSISTS = "Assists", SAVES = "Saves" })[key]
			tile.Text = tostring(s[field] or 0)
		end
	end
end

local function fetchData()
	local ok, result = pcall(function()
		return Remotes.Get("GetPlayerData"):InvokeServer()
	end)
	if ok and result then
		data = result
	else
		data = { Level = 1, XP = 0, XPToNext = 90, MaxLevel = 100, Diamonds = 0, TutorialChoice = "no", TutorialDone = true }
	end
end

-- ===== Screen builders =====

local function buildWelcome()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Visible = false,
	}, gui)
	refs.screens.Welcome = f

	local card = inst("Frame", {
		Size = UDim2.new(0, 460, 0, 300),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(card, 14)
	stroke(card, C.Accent, 2)

	label(card, "WELCOME", 34, C.Accent, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 50),
		Position = UDim2.new(0, 0, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	label(card, "Would you like a tutorial explaining how to play?", 18, C.Text, Enum.Font.Gotham, {
		Size = UDim2.new(1, -40, 0, 60),
		Position = UDim2.new(0, 20, 0, 84),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
})

	local function afterOnboarding()
		-- First join: pick a position after finishing or skipping the tutorial.
		if data and data.Position == nil then
			showScreen("Position")
		else
			showScreen("Menu")
		end
	end

	local yes = button(card, "YES", C.Accent)
	yes.Size = UDim2.new(0, 160, 0, 52)
	yes.Position = UDim2.new(0.5, -176, 1, -80)
	yes.MouseButton1Click:Connect(function()
		Remotes.Get("SetTutorial"):FireServer("choice", "yes")
		f.Visible = false
		tutorialCtl.Start(function()
			Remotes.Get("SetTutorial"):FireServer("complete")
			afterOnboarding()
		end)
	end)

	local no = button(card, "NO", C.Blue)
	no.Size = UDim2.new(0, 160, 0, 52)
	no.Position = UDim2.new(0.5, 16, 1, -80)
	no.MouseButton1Click:Connect(function()
		Remotes.Get("SetTutorial"):FireServer("choice", "no")
		afterOnboarding()
	end)
end

-- Original 2D football graphic: white sphere, dark panel patches.
local function makeBallIcon(parent, diameter)
	local ball = inst("Frame", {
		Size = UDim2.fromOffset(diameter, diameter),
		BackgroundColor3 = Color3.fromRGB(245, 247, 252),
		BorderSizePixel = 0,
	}, parent)
	corner(ball, diameter // 2)
	inst("UIGradient", {
		Rotation = 45,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(228, 233, 244)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 205, 224)),
		}),
	}, ball)
	local patchColor = Color3.fromRGB(28, 32, 42)
	local patchSize = diameter * 0.16
	-- centre pentagon (rotated square reads as a panel at this size)
	local centre = inst("Frame", {
		Size = UDim2.fromOffset(patchSize * 1.35, patchSize * 1.35),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = patchColor,
		BorderSizePixel = 0,
		Rotation = 45,
	}, ball)
	corner(centre, 4)
	-- ring of six patches
	for i = 0, 5 do
		local a = math.rad(i * 60 - 90)
		local p = inst("Frame", {
			Size = UDim2.fromOffset(patchSize, patchSize),
			Position = UDim2.fromScale(0.5 + math.cos(a) * 0.34, 0.5 + math.sin(a) * 0.34),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = patchColor,
			BorderSizePixel = 0,
			Rotation = a * 57.3,
		}, ball)
		corner(p, patchSize // 2)
	end
	return ball
end

-- Diamond currency icon: a rotated square with a facet line, original art.
local function makeDiamondIcon(parent, size)
	local d = inst("Frame", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = C.Cyan,
		BorderSizePixel = 0,
		Rotation = 45,
	}, parent)
	inst("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(140, 230, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 140, 230)),
		}),
	}, d)
	inst("Frame", {
		Size = UDim2.new(1, 0, 0, 2),
		Position = UDim2.fromScale(0, 0.5),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Color3.fromRGB(220, 250, 255),
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Rotation = 45,
	}, d)
	return d
end

local function navItem(parent, x, y, w, h, labelText, color, onClick)
	local b = button(parent, "", color)
	b.Size = UDim2.new(0, w, 0, h)
	b.Position = UDim2.new(0, x, 0, y)
	b.Text = ""
	local bar = inst("Frame", {
		Size = UDim2.new(0, 4, 0.62, 0),
		Position = UDim2.new(0, 8, 0.19, 0),
		BackgroundColor3 = C.Gold,
		BorderSizePixel = 0,
	}, b)
	corner(bar, 2)
	label(b, labelText, 15, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, -26, 1, 0),
		Position = UDim2.new(0, 20, 0, 0),
	})
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function buildMenu()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1, -- HubBackdrop supplies the background
		Visible = false,
	}, gui)
	refs.screens.Menu = f

	-- ===== Top header =====
	local header = inst("Frame", {
		Size = UDim2.new(1, 0, 0, 64),
		BackgroundColor3 = Color3.fromRGB(10, 16, 34),
		BackgroundTransparency = 0.15,
	}, f)
	inst("Frame", {
		Size = UDim2.new(1, 0, 0, 2),
		Position = UDim2.new(0, 0, 1, -2),
		BackgroundColor3 = C.Blue,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
	}, header)
	label(header, "AIRJUGGLERS FC", 26, C.Accent, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 320, 1, 0),
		Position = UDim2.new(0, 28, 0, 0),
	})
	label(header, "TRAIN. COMPETE. DOMINATE.", 12, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(0, 320, 0, 18),
		Position = UDim2.new(0, 30, 0, 44),
	})

	-- Diamond balance chip, top centre.
	local chip = inst("Frame", {
		Size = UDim2.new(0, 170, 0, 44),
		Position = UDim2.new(0.5, -85, 0, 10),
		BackgroundColor3 = Color3.fromRGB(14, 24, 48),
	}, header)
	refs.diamondChip = chip
	corner(chip, 22)
	stroke(chip, Color3.fromRGB(70, 160, 255), 1.5)
	local icon = makeDiamondIcon(chip, 22)
	icon.Position = UDim2.new(0, 12, 0.5, -11)
	refs.diamondsText = label(chip, "0", 20, Color3.fromRGB(150, 230, 255), Enum.Font.GothamBlack, {
		Size = UDim2.new(1, -46, 1, 0),
		Position = UDim2.new(0, 38, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	-- ===== Left column: profile card + nav =====
	local col = inst("Frame", {
		Size = UDim2.new(0, 400, 1, -88),
		Position = UDim2.new(0, 24, 0, 80),
		BackgroundTransparency = 1,
	}, f)

	local card = inst("Frame", {
		Size = UDim2.new(1, 0, 0, 330),
		BackgroundColor3 = C.Panel,
	}, col)
	corner(card, 14)
	stroke(card, C.Blue, 1.5)

	local avatar = inst("ImageLabel", {
		Size = UDim2.new(0, 96, 0, 96),
		Position = UDim2.new(0, 16, 0, 16),
		BackgroundColor3 = C.Bg,
		Image = "",
	}, card)
	corner(avatar, 48)
	inst("UICorner", { CornerRadius = UDim.new(1, 0) }, avatar)
	pcall(function()
		avatar.Image = Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size420x420)
	end)

	refs.profileName = label(card, player.DisplayName, 20, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, -130, 0, 26),
		Position = UDim2.new(0, 124, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	refs.profileLevel = label(card, "LEVEL 1", 16, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, -130, 0, 22),
		Position = UDim2.new(0, 124, 0, 40),
	})

	-- OVR anchor + position chip
	refs.profileOvr = label(card, "?", 44, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 84, 0, 52),
		Position = UDim2.new(0, 14, 0, 118),
	})
	label(card, "OVR", 13, C.TextDim, Enum.Font.GothamBold, {
		Size = UDim2.new(0, 84, 0, 16),
		Position = UDim2.new(0, 14, 0, 170),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local posChip = inst("Frame", {
		Size = UDim2.new(0, 92, 0, 30),
		Position = UDim2.new(0, 110, 0, 126),
		BackgroundColor3 = Color3.fromRGB(24, 36, 64),
	}, card)
	corner(posChip, 15)
	refs.profilePos = label(posChip, "—", 16, C.Cyan or Color3.fromRGB(90, 200, 255), Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- Six-attribute grid (3 x 2); labels are re-keyed on refresh because
	-- keepers use a different stat set.
	refs.statTiles = {}
	for i = 1, 6 do
		local tile = inst("Frame", {
			Size = UDim2.new(0.31, 0, 0, 40),
			Position = UDim2.new(0.03 + (i - 1) % 3 * 0.325, 0, 0, 196 + math.floor((i - 1) / 3) * 48),
			BackgroundColor3 = Color3.fromRGB(18, 26, 46),
		}, card)
		corner(tile, 8)
		refs.statTiles[i] = {
			k = label(tile, "", 13, C.TextDim, Enum.Font.GothamBold, {
				Size = UDim2.new(0.45, 0, 1, 0),
				Position = UDim2.new(0, 8, 0, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			v = label(tile, "—", 17, C.Text, Enum.Font.GothamBlack, {
				Size = UDim2.new(0.5, 0, 1, 0),
				Position = UDim2.new(0.5, 0, 0, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
			}),
		}
	end

	-- XP bar pinned to card bottom
	local xpBg = inst("Frame", {
		Size = UDim2.new(1, -32, 0, 16),
		Position = UDim2.new(0, 16, 1, -34),
		BackgroundColor3 = C.Bg,
	}, card)
	corner(xpBg, 8)
	refs.xpFill = inst("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = C.Accent,
	}, xpBg)
	corner(refs.xpFill, 8)
	refs.xpText = label(xpBg, "", 11, Color3.new(1, 1, 1), Enum.Font.GothamBold, {
		Size = UDim2.new(1, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- Nav rail: full-width PLAY CTA, then a 2-column grid of destinations
	-- so short screens don't clip the bottom entries.
	local navY = 348
	local go = function(dest)
		if dest == "Pass" and refs.renderPass then refs.renderPass() end
		if dest == "Shop" and refs.renderShop then refs.renderShop() end
		if dest == "Quests" and refs.renderQuests then refs.renderQuests() end
		showScreen(dest)
	end
	local railW = 376 -- column width (400) minus side margins
	navItem(col, 12, navY, railW, 50, "PLAY MATCH", C.Panel, function() go("Modes") end)
	local items = {
		{ "TRAINING", "Training" },
		{ "PROFILE", "Profile" },
		{ "POSITION", "Position" },
		{ "SKILLS", "Skills" },
		{ "BATTLE PASS", "Pass" },
		{ "SHOP", "Shop" },
		{ "QUESTS", "Quests" },
		{ "SETTINGS", "Settings" },
	}
	local halfW = math.floor((railW - 8) / 2)
	for i, def in ipairs(items) do
		local c = (i - 1) % 2
		local r = math.floor((i - 1) / 2)
		navItem(col, 12 + c * (halfW + 8), navY + 62 + r * 46, halfW, 40, def[1], C.PanelLight, function() go(def[2]) end)
	end

	-- ===== Centre: hero + supporting cards =====
	local cx = 440
	local hero = inst("Frame", {
		Size = UDim2.new(1, -(cx + 28), 0, 470),
		Position = UDim2.new(0, cx, 0, 80),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(hero, 16)
	stroke(hero, C.Blue, 1.5)
	inst("UIGradient", {
		Rotation = 0,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 30, 60)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 20, 44)),
		}),
	}, hero)
	-- pitch-line motif inside hero
	for i = 0, 4 do
		inst("Frame", {
			Size = UDim2.new(0.002, 0, 1, 0),
			Position = UDim2.new(0.18 + i * 0.16, 0, 0, 0),
			BackgroundColor3 = C.Blue,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
		}, hero)
	end

	label(hero, "READY TO PLAY?", 42, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(0.55, 0, 0, 56),
		Position = UDim2.new(0, 36, 0, 56),
	})
	label(hero, "Pick a mode, train your stats,\nand compete for the top.", 17, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(0.55, 0, 0, 52),
		Position = UDim2.new(0, 38, 0, 122),
		TextWrapped = true,
	})
	local playBig = button(hero, "PLAY MATCH", C.Accent)
	playBig.Size = UDim2.new(0, 240, 0, 60)
	playBig.Position = UDim2.new(0, 36, 0, 210)
	playBig.TextSize = 22
	playBig.MouseButton1Click:Connect(function() go("Modes") end)
	local trainBtn = button(hero, "TRAINING", C.Blue)
	trainBtn.Size = UDim2.new(0, 160, 0, 44)
	trainBtn.Position = UDim2.new(0, 292, 0, 218)
	trainBtn.MouseButton1Click:Connect(function() go("Training") end)

	-- Decorative ball, right side of hero
	local ballIcon = makeBallIcon(hero, 300)
	ballIcon.Position = UDim2.new(1, -330, 0.5, -150)
	ballIcon.AnchorPoint = Vector2.new(0.5, 0.5)

	-- Supporting cards row under hero; widths derive from the viewport so
	-- they reflow on narrow screens instead of overflowing.
	local cardsY = 570
	local viewportX = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X) or 1920
	local availW = math.max(600, viewportX - cx - 40)
	local cardW = math.floor((availW - 32) / 3)
	refs.miniCards = {}
	local function miniCard(idx, title, getText, dest)
		local c = inst("Frame", {
			Size = UDim2.new(0, cardW, 0, 120),
			Position = UDim2.new(0, cx + (idx - 1) * (cardW + 16), 0, cardsY),
			BackgroundColor3 = C.Panel,
		}, f)
		corner(c, 12)
		stroke(c, C.PanelLight)
		label(c, title, 13, C.TextDim, Enum.Font.GothamBold, {
			Size = UDim2.new(1, -20, 0, 20),
			Position = UDim2.new(0, 12, 0, 10),
		})
		local val = label(c, "", 20, C.Text, Enum.Font.GothamBlack, {
			Size = UDim2.new(1, -20, 0, 30),
			Position = UDim2.new(0, 12, 0, 34),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local sub = label(c, "", 12, C.TextDim, Enum.Font.Gotham, {
			Size = UDim2.new(1, -20, 0, 18),
			Position = UDim2.new(0, 12, 0, 66),
		})
		local goBtn = button(c, "OPEN", C.PanelLight)
		goBtn.Size = UDim2.new(0, 80, 0, 32)
		goBtn.Position = UDim2.new(1, -92, 0, 76)
		goBtn.TextSize = 13
		goBtn.MouseButton1Click:Connect(function() go(dest) end)
		table.insert(refs.miniCards, function()
			val.Text, sub.Text = getText()
		end)
		return c
	end
	miniCard(1, "YOUR POSITION", function()
		return tostring(data and data.Position or "—"), "Tap to change"
	end, "Position")
	miniCard(2, "BATTLE PASS", function()
		local lvl = data and data.Level or 1
		return "LVL " .. lvl, "View rewards"
	end, "Pass")
	miniCard(3, "CAREER", function()
		local s = data and data.Stats or {}
		return (s.Wins or 0) .. "W - " .. (s.Losses or 0) .. "L", (s.Goals or 0) .. " goals"
	end, "Profile")
end

local function buildProfile()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	refs.screens.Profile = f

	label(f, "PLAYER PROFILE", 34, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 56),
		Position = UDim2.new(0, 40, 0, 76),
	})

	-- Identity card
	local card = inst("Frame", {
		Size = UDim2.new(0, 460, 0, 360),
		Position = UDim2.new(0, 40, 0, 150),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(card, 14)
	stroke(card, C.Gold, 2)

	local avatar = inst("ImageLabel", {
		Size = UDim2.new(0, 120, 0, 120),
		Position = UDim2.new(0, 20, 0, 20),
		BackgroundColor3 = C.Bg,
		Image = "",
	}, card)
	corner(avatar, 60)
	inst("UICorner", { CornerRadius = UDim.new(1, 0) }, avatar)
	pcall(function()
		avatar.Image = Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size420x420)
	end)

	refs.pfName = label(card, player.DisplayName, 24, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, -160, 0, 30),
		Position = UDim2.new(0, 156, 0, 20),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	refs.pfLevel = label(card, "LEVEL 1", 18, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, -160, 0, 24),
		Position = UDim2.new(0, 156, 0, 52),
	})
	refs.pfOvr = label(card, "?", 56, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 110, 0, 64),
		Position = UDim2.new(0, 20, 0, 160),
	})
	label(card, "OVERALL", 14, C.TextDim, Enum.Font.GothamBold, {
		Size = UDim2.new(0, 110, 0, 18),
		Position = UDim2.new(0, 20, 0, 224),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.pfPos = label(card, "—", 20, C.Cyan or Color3.fromRGB(90, 200, 255), Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 140, 0, 34),
		Position = UDim2.new(0, 142, 0, 168),
	})
	label(card, "POSITION", 12, C.TextDim, Enum.Font.GothamBold, {
		Size = UDim2.new(0, 140, 0, 16),
		Position = UDim2.new(0, 142, 0, 202),
	})

	-- attribute grid (large)
	local grid = inst("Frame", {
		Size = UDim2.new(0, 460, 0, 250),
		Position = UDim2.new(0, 530, 0, 150),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(grid, 14)
	stroke(grid, C.PanelLight)
	label(grid, "ATTRIBUTES", 18, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.new(0, 0, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.pfStatTiles = {}
	for i = 1, 6 do
		local col = (i - 1) % 3
		local row = math.floor((i - 1) / 3)
		local tile = inst("Frame", {
			Size = UDim2.new(0, 130, 0, 84),
			Position = UDim2.new(0, 30 + col * 145, 0, 60 + row * 96),
			BackgroundColor3 = Color3.fromRGB(18, 26, 46),
		}, grid)
		corner(tile, 10)
		refs.pfStatTiles[i] = {
			k = label(tile, "", 16, C.TextDim, Enum.Font.GothamBold, {
				Size = UDim2.new(1, 0, 0, 22),
				Position = UDim2.new(0, 0, 0, 10),
				TextXAlignment = Enum.TextXAlignment.Center,
			}),
			v = label(tile, "—", 30, C.Text, Enum.Font.GothamBlack, {
				Size = UDim2.new(1, 0, 0, 40),
				Position = UDim2.new(0, 0, 0, 38),
				TextXAlignment = Enum.TextXAlignment.Center,
			}),
		}
	end

	-- career stats
	local career = inst("Frame", {
		Size = UDim2.new(0, 460, 0, 176),
		Position = UDim2.new(0, 40, 0, 540),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(career, 14)
	stroke(career, C.PanelLight)
	label(career, "CAREER", 18, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.new(0, 0, 0, 12),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.pfCareer = {}
	local careerDefs = {
		{ "MATCHES", "Matches" }, { "WINS", "Wins" }, { "LOSSES", "Losses" },
		{ "GOALS", "Goals" }, { "ASSISTS", "Assists" }, { "SAVES", "Saves" },
	}
	for i, d in ipairs(careerDefs) do
		local col = (i - 1) % 3
		local row = math.floor((i - 1) / 3)
		local tile = inst("Frame", {
			Size = UDim2.new(0, 130, 0, 56),
			Position = UDim2.new(0, 25 + col * 140, 0, 44 + row * 64),
			BackgroundColor3 = Color3.fromRGB(18, 26, 46),
		}, career)
		corner(tile, 10)
		refs.pfCareer[d[1]] = label(tile, "0", 24, C.Text, Enum.Font.GothamBlack, {
			Size = UDim2.new(1, 0, 0, 30),
			Position = UDim2.new(0, 0, 0, 4),
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		label(tile, d[1], 11, C.TextDim, Enum.Font.GothamBold, {
			Size = UDim2.new(1, 0, 0, 16),
			Position = UDim2.new(0, 0, 0, 34),
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	end

	local back = button(f, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 140, 0, 44)
	back.Position = UDim2.new(0, 40, 1, -70)
	back.MouseButton1Click:Connect(function() showScreen("Menu") end)
end

showNotice = function(title, stage)
	refs.noticeTitle.Text = title
	refs.noticeBody.Text = stage and ("This feature arrives in " .. stage .. ".") or "Coming soon."
	refs.screens.Notice.Visible = true
	refs.noticeReturn.Visible = true
end

local function buildNotice()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		Visible = false,
	}, gui)
	refs.screens.Notice = f

	local card = inst("Frame", {
		Size = UDim2.new(0, 420, 0, 240),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(card, 12)
	stroke(card, C.Blue, 2)

	refs.noticeTitle = label(card, "", 28, C.Blue, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.noticeBody = label(card, "", 17, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, -40, 0, 60),
		Position = UDim2.new(0, 20, 0, 80),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	refs.noticeReturn = button(card, "BACK", C.PanelLight)
	refs.noticeReturn.Size = UDim2.new(0, 140, 0, 44)
	refs.noticeReturn.Position = UDim2.new(0.5, -70, 1, -64)
	refs.noticeReturn.MouseButton1Click:Connect(function()
		f.Visible = false
		refs.screens.Menu.Visible = true
	end)
end

local function buildModes()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = C.Bg,
		Visible = false,
	}, gui)
	refs.screens.Modes = f

	label(f, "SELECT MODE", 34, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 60),
		Position = UDim2.new(0, 0, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- Shared AI difficulty for team modes (duel has its own picker).
	refs.aiDiff = "Medium"
	local diffs = { "Easy", "Medium", "Hard" }
	local diffBtn = button(f, "AI: MEDIUM", C.Blue)
	diffBtn.Size = UDim2.new(0, 190, 0, 44)
	diffBtn.Position = UDim2.new(0.5, -95, 0, 92)
	diffBtn.MouseButton1Click:Connect(function()
		local i = (table.find(diffs, refs.aiDiff) or 2) % #diffs + 1
		refs.aiDiff = diffs[i]
		diffBtn.Text = "AI: " .. string.upper(refs.aiDiff)
	end)

	local modes = {
		{ name = "11V11 MATCH", desc = "Full football match vs AI\n2 x 90 second halves", mode = "11v11", color = C.Accent },
		{ name = "5V5 ARENA", desc = "Small-sided arena,\nAI fills empty slots", mode = "5v5", color = Color3.fromRGB(0, 183, 255) },
		{ name = "1V1 + GK", desc = "You vs an AI striker,\nboth sides have keepers", mode = "1v1gk", color = Color3.fromRGB(255, 62, 140) },
		{ name = "1V1 DUEL", desc = "vs AI or find a\nreal opponent", mode = "duel", color = C.Blue },
		{ name = "PENALTIES", desc = "Taker or keeper\nbest of 5 kicks", mode = "penalty", color = C.Gold },
	}

	for i, m in ipairs(modes) do
		local card = inst("Frame", {
			Size = UDim2.new(0, 300, 0, 300),
			Position = UDim2.new(0.5, (i - 3) * 330, 0.5, -120),
			BackgroundColor3 = C.Panel,
		}, f)
		corner(card, 14)
		stroke(card, m.stage and C.PanelLight or m.color, 2)

		label(card, m.name, 22, m.stage and C.TextDim or m.color, Enum.Font.GothamBlack, {
			Size = UDim2.new(1, -20, 0, 40),
			Position = UDim2.new(0, 10, 0, 24),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		label(card, m.desc, 15, C.TextDim, Enum.Font.Gotham, {
			Size = UDim2.new(1, -30, 0, 80),
			Position = UDim2.new(0, 15, 0, 80),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
		})

		local badge = m.mode == "11v11" and "VS AI" or (m.mode == "duel" and "1V1" or "SHOOTOUT")
		label(card, badge, 13, C.TextDim, Enum.Font.GothamBold, {
			Size = UDim2.new(1, 0, 0, 20),
			Position = UDim2.new(0, 0, 1, -140),
			TextXAlignment = Enum.TextXAlignment.Center,
		})

		local play = button(card, "PLAY", m.color)
		play.Size = UDim2.new(0, 160, 0, 48)
		play.Position = UDim2.new(0.5, -80, 1, -110)
		play.MouseButton1Click:Connect(function()
			if m.mode == "duel" then showScreen("Duel") return end
			if m.mode == "penalty" then showScreen("Penalty") return end
			if not PreMatchLoading.Play(m.mode, m.name, function()
				play.Text = "ENTERING..."
				play.Active = false
				refs.lastMode = m.mode
				task.spawn(function()
					local ok, result = pcall(function()
						return Remotes.Get("StartMatch"):InvokeServer(m.mode, refs.aiDiff)
					end)
					if ok and result and result.ok then
						showScreen("Match")
						refs.matchStatus.Text = "KICK OFF!"
					else
						play.Text = "PLAY"
						play.Active = true
						toast((result and result.reason) or "Could not start match")
					end
				end)
			end) then return end
		end)
	end

	-- Private match corner: create a code or join one.
	local priv = inst("Frame", {
		Size = UDim2.new(0, 300, 0, 120), Position = UDim2.new(1, -340, 0, 20),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(priv, 12)
	stroke(priv, C.PanelLight)
	label(priv, "PRIVATE MATCH", 15, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 6),
	})
	local codeBox = inst("TextBox", {
		Size = UDim2.new(0, 130, 0, 34), Position = UDim2.new(0, 10, 0, 34),
		BackgroundColor3 = C.Bg, TextColor3 = C.Text, Text = "", PlaceholderText = "CODE",
		Font = Enum.Font.GothamBold, TextSize = 16,
	}, priv)
	corner(codeBox, 8)
	local create = button(priv, "CREATE", C.Accent)
	create.Size = UDim2.new(0, 130, 0, 30)
	create.Position = UDim2.new(0, 10, 0, 76)
	create.MouseButton1Click:Connect(function()
		task.spawn(function()
			local ok, r = pcall(function()
				return Remotes.Get("CreatePrivate"):InvokeServer()
			end)
			if ok and r and r.ok then
				codeBox.Text = r.code
				toast("Share code " .. r.code .. " — then start an arena mode")
			else
				toast((r and r.reason) or "Could not create")
			end
		end)
	end)
	local join = button(priv, "JOIN", C.Blue)
	join.Size = UDim2.new(0, 130, 0, 30)
	join.Position = UDim2.new(0, 150, 0, 76)
	join.MouseButton1Click:Connect(function()
		task.spawn(function()
			local ok, r = pcall(function()
				return Remotes.Get("JoinPrivate"):InvokeServer(codeBox.Text)
			end)
			if ok and r and r.ok then
				toast("Joined match " .. r.code)
			else
				toast((r and r.reason) or "Could not join")
			end
		end)
	end)

	local back = button(f, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 140, 0, 44)
	back.Position = UDim2.new(0, 40, 1, -70)
	back.MouseButton1Click:Connect(function()
		showScreen("Menu")
	end)
end

local function panelScreen(name, title)
	local f = inst("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = C.Bg, Visible = false }, gui)
	refs.screens[name] = f
	local card = inst("Frame", { Size = UDim2.new(0, 460, 0, 380), Position = UDim2.new(0.5, 0, 0.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.Panel }, f)
	corner(card, 14); stroke(card, C.Blue, 2)
	label(card, title, 28, C.Blue, Enum.Font.GothamBlack, { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.new(0, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center })
	local back = button(card, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 120, 0, 40); back.Position = UDim2.new(0, 20, 1, -56)
	back.MouseButton1Click:Connect(function() showScreen("Modes") end)
	return f, card
end

local function buildDuelPanel()
	local f, card = panelScreen("Duel", "1V1 DUEL")
	label(card, "PLAY VS AI", 16, C.TextDim, Enum.Font.GothamBold, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, 76), TextXAlignment = Enum.TextXAlignment.Center })
	local diffs = { { "EASY", "Easy" }, { "MEDIUM", "Medium" }, { "HARD", "Hard" } }
	for i, d in ipairs(diffs) do
		local b = button(card, d[1], i == 2 and C.Accent or C.PanelLight)
		b.Size = UDim2.new(0, 130, 0, 46); b.Position = UDim2.new(0, 20 + (i - 1) * 145, 0, 108)
		b.MouseButton1Click:Connect(function()
			if not PreMatchLoading.Play("duel", "1V1 DUEL", function()
				b.Text = "..."
				task.spawn(function()
					local ok, r = pcall(function() return Remotes.Get("StartDuelAI"):InvokeServer(d[2]) end)
					if ok and r and r.ok then showScreen("Match"); refs.matchStatus.Text = "DUEL!"
					else b.Text = d[1]; toast((r and r.reason) or "Could not start") end
				end)
			end) then return end
		end)
	end
	label(card, "FIND A REAL OPPONENT", 16, C.TextDim, Enum.Font.GothamBold, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, 180), TextXAlignment = Enum.TextXAlignment.Center })
	local find = button(card, "FIND MATCH", C.Blue)
	find.Size = UDim2.new(0, 200, 0, 50); find.Position = UDim2.new(0.5, -100, 0, 212)
	find.MouseButton1Click:Connect(function()
		if not PreMatchLoading.Play("duel", "1V1 DUEL", function()
			find.Text = "SEARCHING..."
			task.spawn(function()
				local ok, r = pcall(function() return Remotes.Get("RequestQueue"):InvokeServer() end)
				if ok and r and r.ok and r.matched then
					showScreen("Match"); refs.matchStatus.Text = "MATCH FOUND!"
				elseif not (ok and r and r.ok) then
					find.Text = "FIND MATCH"; toast((r and r.reason) or "Queue error")
				end
			end)
		end) then return end
	end)
	local cancel = button(card, "CANCEL SEARCH", C.PanelLight)
	cancel.Size = UDim2.new(0, 140, 0, 36); cancel.Position = UDim2.new(0.5, -70, 0, 272)
	cancel.MouseButton1Click:Connect(function()
		Remotes.Get("LeaveQueue"):FireServer(); find.Text = "FIND MATCH"
	end)
end

local function buildPenaltyPanel()
	local f, card = panelScreen("Penalty", "PENALTY SHOOTOUT")
	label(card, "CHOOSE YOUR ROLE (VS AI)", 16, C.TextDim, Enum.Font.GothamBold, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, 80), TextXAlignment = Enum.TextXAlignment.Center })
	local taker = button(card, "PENALTY TAKER", C.Accent)
	taker.Size = UDim2.new(0, 200, 0, 60); taker.Position = UDim2.new(0.5, -210, 0, 130)
	taker.MouseButton1Click:Connect(function()
		if not PreMatchLoading.Play("penalty", "PENALTY SHOOTOUT", function()
			taker.Text = "..."
			task.spawn(function()
				local ok, r = pcall(function() return Remotes.Get("PenaltyStart"):InvokeServer("taker") end)
				if ok and r and r.ok then showScreen("Match"); refs.matchStatus.Text = "PENALTIES!"
				else taker.Text = "PENALTY TAKER"; toast((r and r.reason) or "Could not start") end
			end)
		end) then return end
	end)
	local keeper = button(card, "GOALKEEPER", C.Blue)
	keeper.Size = UDim2.new(0, 200, 0, 60); keeper.Position = UDim2.new(0.5, 10, 0, 130)
	keeper.MouseButton1Click:Connect(function()
		if not PreMatchLoading.Play("penalty", "PENALTY SHOOTOUT", function()
			keeper.Text = "..."
			task.spawn(function()
				local ok, r = pcall(function() return Remotes.Get("PenaltyStart"):InvokeServer("keeper") end)
				if ok and r and r.ok then showScreen("Match"); refs.matchStatus.Text = "PENALTIES!"
				else keeper.Text = "GOALKEEPER"; toast((r and r.reason) or "Could not start") end
			end)
		end) then return end
	end)
	label(card, "Taker: aim with mouse, press R to shoot.\nKeeper: A = dive left, D = dive right, W = stay.", 15, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, -40, 0, 70), Position = UDim2.new(0, 20, 0, 220), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
	})
end

local function buildTraining()
	local f, card = panelScreen("Training", "TRAINING")
	label(card, "Pick a drill. The ball resets when it goes out.", 15, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, -40, 0, 40), Position = UDim2.new(0, 20, 0, 66), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
	})
	local drills = {
		{ "FREE PLAY", "freeplay", C.Accent },
		{ "SHOOTING TARGETS", "targets", C.Blue },
		{ "PASSING GATES", "gates", C.Blue },
		{ "DRIBBLE COURSE", "course", C.Blue },
		{ "PENALTY PRACTICE", "penalty", C.Gold },
		{ "KEEPER DRILL", "keeper", C.Gold },
	}
	for i, d in ipairs(drills) do
		local b = button(card, d[1], d[3])
		b.Size = UDim2.new(0, 200, 0, 44)
		b.Position = UDim2.new(0.5, i % 2 == 1 and -210 or 10, 0, 100 + math.floor((i - 1) / 2) * 54)
		b.MouseButton1Click:Connect(function()
			if not PreMatchLoading.Play("training", d[1], function()
				b.Text = "..."
				task.spawn(function()
					local ok, r = pcall(function() return Remotes.Get("Training"):InvokeServer(d[2]) end)
					if ok and r and r.ok then
						showScreen("Match")
						refs.matchStatus.Text = "TRAINING — " .. d[1]
					else
						b.Text = d[1]
						toast((r and r.reason) or "Could not start drill")
					end
				end)
			end) then return end
		end)
	end
	local stop = button(card, "STOP TRAINING", Color3.fromRGB(180, 60, 60))
	stop.Size = UDim2.new(0, 200, 0, 40)
	stop.Position = UDim2.new(0.5, -100, 0, 278)
	stop.MouseButton1Click:Connect(function()
		Remotes.Get("TrainingAction"):FireServer("Stop")
		showScreen("Menu")
	end)
end

local function buildPosition()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = C.Bg,
		Visible = false,
	}, gui)
	refs.screens.Position = f

	label(f, "PICK YOUR POSITION", 34, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 60),
		Position = UDim2.new(0, 0, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	label(f, "You can change it later from the menu.", 15, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 0, 84),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local grid = inst("Frame", {
		Size = UDim2.new(0, 640, 0, 340),
		Position = UDim2.new(0.5, 0, 0.5, 10),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
	}, f)
	inst("UIGridLayout", {
		CellSize = UDim2.new(0, 140, 0, 60),
		CellPadding = UDim2.new(0, 12, 0, 12),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, grid)

	for _, pos in ipairs(Config.PositionOrder) do
		local b = button(grid, pos, pos == "GK" and C.Gold or C.PanelLight)
		b.TextSize = 20
		b.MouseButton1Click:Connect(function()
			Remotes.Get("SetPosition"):FireServer(pos)
			toast("Position set to " .. pos)
			UIController.Refresh()
			showScreen("Menu")
		end)
	end

	local back = button(f, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 140, 0, 44)
	back.Position = UDim2.new(0, 40, 1, -70)
	back.MouseButton1Click:Connect(function()
		showScreen("Menu")
	end)
end

local function buildSkills()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = C.Bg,
		Visible = false,
	}, gui)
	refs.screens.Skills = f

	label(f, "SKILL LOADOUT", 32, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 50),
		Position = UDim2.new(0, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.skillHint = label(f, "Equip up to 4 per category. Q/Z/X + 1-4 in game, B for signature.", 14, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, -40, 0, 22),
		Position = UDim2.new(0, 20, 0, 64),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- Category tabs: two rows of four.
	local tabs = inst("Frame", {
		Size = UDim2.new(0, 660, 0, 84),
		Position = UDim2.new(0.5, 0, 0, 92),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
	}, f)
	inst("UIGridLayout", {
		CellSize = UDim2.new(0, 156, 0, 38),
		CellPadding = UDim2.new(0, 8, 0, 8),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, tabs)

	local list = inst("ScrollingFrame", {
		Size = UDim2.new(0, 660, 1, -260),
		Position = UDim2.new(0.5, 0, 0, 186),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, f)
	inst("UIGridLayout", {
		CellSize = UDim2.new(0, 210, 0, 72),
		CellPadding = UDim2.new(0, 10, 0, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, list)

	local currentCat = Skills and Skills.Categories[1] or "Dribbling"
	local tabButtons = {}

	local function equipped(cat): { string }
		local sk = data and data.Skills
		local eq = sk and sk.Equipped
		return (eq and eq[cat]) or {}
	end

	local function render()
		for _, t in pairs(tabButtons) do
			t.BackgroundColor3 = C.PanelLight
		end
		if tabButtons[currentCat] then
			tabButtons[currentCat].BackgroundColor3 = C.Blue
		end
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") and not child:IsA("UILayout") then
				child:Destroy()
			end
		end
		local owned = data and data.Skills and data.Skills.Unlocked or {}
		local eq = equipped(currentCat)
		for _, s in ipairs(Skills.ByCat[currentCat] or {}) do
			local slot = table.find(eq, s.id)
			local ownedFlag = owned[s.id] == true
			local card = inst("Frame", { BackgroundColor3 = C.Panel }, list)
			corner(card, 10)
			stroke(card, slot and C.Accent or C.PanelLight, slot and 2 or 1)
			label(card, (slot and (slot .. ". ") or "") .. s.name, 15, ownedFlag and C.Text or C.TextDim, Enum.Font.GothamBold, {
				Size = UDim2.new(1, -16, 0, 26),
				Position = UDim2.new(0, 8, 0, 6),
				TextWrapped = true,
			})
			local req = ""
			for stat, min in s.req do
				req ..= " " .. stat .. " " .. min
			end
			label(card, s.unlock ~= "starter" and not ownedFlag and ("LOCKED" .. req) or (s.kind == "Ctrl" or s.kind == "Phys" or s.kind == "Def" or s.kind == "Keep") and "PASSIVE" or ("CD " .. s.cd .. "s  ST " .. s.stam .. req), 12, C.TextDim, Enum.Font.Gotham, {
				Size = UDim2.new(1, -16, 0, 18),
				Position = UDim2.new(0, 8, 0, 34),
			})
			local b = button(card, slot and "REMOVE" or "EQUIP", slot and C.PanelLight or (ownedFlag and C.Accent or C.Dim or C.PanelLight))
			b.Size = UDim2.new(0, 76, 0, 26)
			b.Position = UDim2.new(1, -84, 1, -32)
			b.TextSize = 13
			b.MouseButton1Click:Connect(function()
				if not ownedFlag then
					toast(s.name .. " is locked")
					return
				end
				local newEq = table.clone(eq)
				local idx = table.find(newEq, s.id)
				if idx then
					table.remove(newEq, idx)
				elseif #newEq < 4 then
					table.insert(newEq, s.id)
				else
					toast("Only 4 per category")
					return
				end
				task.spawn(function()
					local ok, r = pcall(function()
						return Remotes.Get("EquipSkills"):InvokeServer(currentCat, newEq)
					end)
					if ok and r and r.ok then
						if data and data.Skills then
							data.Skills.Equipped[currentCat] = newEq
						end
						render()
					else
						toast((r and r.reason) or "Equip failed")
					end
				end)
			end)
		end
	end

	for _, cat in ipairs(Skills.Categories) do
		local t = button(tabs, string.upper(cat), C.PanelLight)
		t.TextSize = 13
		tabButtons[cat] = t
		t.MouseButton1Click:Connect(function()
			currentCat = cat
			render()
		end)
	end
	refs.renderSkills = render
end

local function rewardText(r)
	if not r then
		return "—"
	end
	if r.t == "skill" then
		return "SKILL: " .. r.id
	elseif r.t == "diamonds" then
		return "DIAMONDS x" .. r.n
	elseif r.t == "ovr" then
		return "OVR +1"
	end
	return string.upper(r.t) .. ": " .. tostring(r.id)
end

local function buildPass()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = C.Bg, Visible = false,
	}, gui)
	refs.screens.Pass = f

	label(f, "BATTLE PASS", 32, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 50), Position = UDim2.new(0, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.passStatus = label(f, "", 15, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, 62), TextXAlignment = Enum.TextXAlignment.Center,
	})

	local list = inst("ScrollingFrame", {
		Size = UDim2.new(0, 700, 1, -160), Position = UDim2.new(0.5, 0, 0, 92),
		AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 6,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, f)
	inst("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }, list)

	local function render()
		refs.passStatus.Text = ("LEVEL %d   PREMIUM: %s"):format(
			data and data.Level or 1,
			(data and data.PremiumPass) and "OWNED" or "not owned")
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for _, tier in ipairs(BattlePass.Tiers) do
			local unlocked = (data and data.Level or 1) >= tier.Level
			local row = inst("Frame", {
				Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = unlocked and C.Panel or C.PanelLight,
			}, list)
			corner(row, 8)
			label(row, "Lv " .. tier.Level, 16, unlocked and C.Gold or C.TextDim, Enum.Font.GothamBlack, {
				Size = UDim2.new(0, 60, 0, 24), Position = UDim2.new(0, 12, 0, 16),
			})
			for i, track in ipairs({ "free", "premium" }) do
				local reward = track == "free" and tier.Free or tier.Premium
				local claimed = data and data.ClaimedBP and data.ClaimedBP["t" .. tier.Level .. "_" .. track]
				local x = 90 + (i - 1) * 310
				label(row, (track == "premium" and "PREM  " or "FREE  ") .. rewardText(reward), 13,
					track == "premium" and C.Gold or C.Text, Enum.Font.Gotham, {
						Size = UDim2.new(0, 200, 0, 20), Position = UDim2.new(0, x, 0, 8),
					})
				if reward then
					local b = button(row, claimed and "CLAIMED" or "CLAIM",
						claimed and C.PanelLight or (track == "premium" and C.Gold or C.Accent))
					b.Size = UDim2.new(0, 90, 0, 26)
					b.Position = UDim2.new(0, x + 205, 0, 26)
					b.TextSize = 12
					if not claimed then
						b.MouseButton1Click:Connect(function()
							task.spawn(function()
								local ok, r = pcall(function()
									return Remotes.Get("ClaimBPReward"):InvokeServer(tier.Level, track)
								end)
								if ok and r and r.ok then
									if data and data.ClaimedBP then
										data.ClaimedBP["t" .. tier.Level .. "_" .. track] = true
									end
									render()
								else
									toast((r and r.reason) or "Cannot claim")
								end
							end)
						end)
					else
						b.Active = false
					end
				end
			end
		end
	end
	refs.renderPass = render

	local back = button(f, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 140, 0, 44)
	back.Position = UDim2.new(0, 40, 1, -60)
	back.MouseButton1Click:Connect(function()
		showScreen("Menu")
	end)
end

local function buildShop()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = C.Bg, Visible = false,
	}, gui)
	refs.screens.Shop = f

	label(f, "SHOP", 32, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 50), Position = UDim2.new(0, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Center,
	})
	label(f, "Every paid skill is also earnable free on the pass.", 14, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, 62), TextXAlignment = Enum.TextXAlignment.Center,
	})

	local list = inst("ScrollingFrame", {
		Size = UDim2.new(0, 660, 1, -180), Position = UDim2.new(0.5, 0, 0, 96),
		AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 6,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, f)
	inst("UIGridLayout", {
		CellSize = UDim2.new(0, 200, 0, 64), CellPadding = UDim2.new(0, 10, 0, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, list)

	local function productButton(parent, name, productKey)
		local id = (Assets :: any).Product[productKey] or 0
		local b = button(parent, name, id > 0 and C.Accent or C.PanelLight)
		b.Size = UDim2.new(0, 180, 0, 34)
		b.Position = UDim2.new(0, 10, 0, 22)
		b.TextSize = 13
		if id > 0 then
			b.MouseButton1Click:Connect(function()
				MarketplaceService:PromptProductPurchase(player, id)
			end)
		else
			b.Text = name .. " (soon)"
			b.Active = false
		end
		return b
	end

	local function render()
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		-- Premium pass first.
		local row = inst("Frame", { BackgroundColor3 = C.Panel }, list)
		corner(row, 10)
		label(row, "PREMIUM PASS", 15, C.Gold, Enum.Font.GothamBold, {
			Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 0, 4),
		})
		productButton(row, (data and data.PremiumPass) and "OWNED" or "BUY PASS", "PremiumPass")

		for _, s in ipairs(Skills.List) do
			if s.unlock == "premium" then
				local owned = data and data.Skills and data.Skills.Unlocked and data.Skills.Unlocked[s.id]
				local card = inst("Frame", { BackgroundColor3 = C.Panel }, list)
				corner(card, 10)
				label(card, s.name, 14, C.Text, Enum.Font.GothamBold, {
					Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 0, 4),
				})
				productButton(card, owned and "OWNED" or "BUY", "Skill_" .. s.id)
			end
		end
	end
	refs.renderShop = render

	local back = button(f, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 140, 0, 44)
	back.Position = UDim2.new(0, 40, 1, -60)
	back.MouseButton1Click:Connect(function()
		showScreen("Menu")
	end)
end

local function buildQuests()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = C.Bg, Visible = false,
	}, gui)
	refs.screens.Quests = f

	label(f, "QUESTS", 32, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 50), Position = UDim2.new(0, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Center,
	})

	local list = inst("ScrollingFrame", {
		Size = UDim2.new(0, 560, 1, -170), Position = UDim2.new(0.5, 0, 0, 88),
		AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 6,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, f)
	inst("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }, list)

	local function section(title)
		label(list, title, 18, C.Gold, Enum.Font.GothamBlack, {
			Size = UDim2.new(1, 0, 0, 30),
		})
	end

	local function render()
		for _, child in list:GetChildren() do
			if child:IsA("Frame") or child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		task.spawn(function()
			local ok, state = pcall(function()
				return Remotes.Get("QuestState"):InvokeServer()
			end)
			if not (ok and state) then
				return
			end
			for _, group in ipairs({ { "DAILY", state.Daily }, { "WEEKLY", state.Weekly } }) do
				section(group[1])
				for _, q in ipairs(group[2] or {}) do
					local row = inst("Frame", { Size = UDim2.new(1, 0, 0, 50), BackgroundColor3 = C.Panel }, list)
					corner(row, 8)
					label(row, q.label .. "   " .. q.cur .. "/" .. q.goal, 15, C.Text, Enum.Font.Gotham, {
						Size = UDim2.new(1, -130, 0, 24), Position = UDim2.new(0, 14, 0, 13),
					})
					local done = q.cur >= q.goal
					local b = button(row, q.claimed and "CLAIMED" or (done and "CLAIM" or "IN PROGRESS"),
						q.claimed and C.PanelLight or done and C.Accent or C.PanelLight)
					b.Size = UDim2.new(0, 110, 0, 30)
					b.Position = UDim2.new(1, -122, 0, 10)
					b.TextSize = 12
					if q.claimed or not done then
						b.Active = false
					else
						b.MouseButton1Click:Connect(function()
							task.spawn(function()
								local ok2, r = pcall(function()
									return Remotes.Get("ClaimQuest"):InvokeServer(q.id)
								end)
								if ok2 and r and r.ok then
									toast("+" .. r.reward .. " diamonds")
									render()
								else
									toast((r and r.reason) or "Cannot claim")
								end
							end)
						end)
					end
				end
			end
		end)
	end
	refs.renderQuests = render

	local back = button(f, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 140, 0, 44)
	back.Position = UDim2.new(0, 40, 1, -60)
	back.MouseButton1Click:Connect(function()
		showScreen("Menu")
	end)
end

local function buildSettings()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		Visible = false,
	}, gui)
	refs.screens.Settings = f

	local card = inst("Frame", {
		Size = UDim2.new(0, 420, 0, 320),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(card, 12)
	stroke(card, C.Blue, 2)

	label(card, "SETTINGS", 26, C.Blue, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local musicOn = true
	local sfxOn = true
	local function toggle(labelText, y, get, set)
		label(card, labelText, 18, C.Text, Enum.Font.Gotham, {
			Size = UDim2.new(0, 180, 0, 36),
			Position = UDim2.new(0, 40, 0, y),
		})
		local b = button(card, "ON", C.Accent)
		b.Size = UDim2.new(0, 90, 0, 36)
		b.Position = UDim2.new(1, -140, 0, y)
		b.MouseButton1Click:Connect(function()
			local v = not get()
			set(v)
			b.Text = v and "ON" or "OFF"
			b.BackgroundColor3 = v and C.Accent or C.PanelLight
		end)
	end
	toggle("Music", 80, function() return musicOn end, function(v) musicOn = v end)
	toggle("Sound Effects", 140, function() return sfxOn end, function(v) sfxOn = v end)

	-- Celebration picker: cycles owned celebration cosmetics (BP rewards).
	local celOptions = { "default" }
	local celIndex = 1
	local celBtn = button(card, "", C.PanelLight)
	celBtn.Size = UDim2.new(0, 220, 0, 36)
	celBtn.Position = UDim2.new(1, -260, 0, 200)
	local function refreshCelOptions()
		table.clear(celOptions)
		celOptions[1] = "default"
		if data and data.Owned then
			for key in pairs(data.Owned) do
				if type(key) == "string" and key:sub(1, 12) == "celebration_" then
					table.insert(celOptions, key)
				end
			end
		end
		table.sort(celOptions)
		celIndex = 1
		local equippedCel = data and data.Equipped and data.Equipped.Celebration
		for i, id in ipairs(celOptions) do
			if id == equippedCel then
				celIndex = i
				break
			end
		end
		local id = celOptions[celIndex]
		celBtn.Text = "CEL: " .. (id == "default" and "DEFAULT" or string.upper(id:gsub("celebration_", ""):gsub("_", " ")))
	end
	refreshCelOptions()
	refs.refreshSettings = refreshCelOptions
	celBtn.MouseButton1Click:Connect(function()
		celIndex = celIndex % #celOptions + 1
		local id = celOptions[celIndex]
		Remotes.Get("EquipCosmetic"):FireServer("Celebration", id)
		if data then
			data.Equipped = data.Equipped or {}
			data.Equipped.Celebration = (id == "default") and nil or id
		end
		local cur = celOptions[celIndex]
		celBtn.Text = "CEL: " .. (cur == "default" and "DEFAULT" or string.upper(cur:gsub("celebration_", ""):gsub("_", " ")))
	end)

	local back = button(card, "BACK", C.PanelLight)
	back.Size = UDim2.new(0, 140, 0, 44)
	back.Position = UDim2.new(0.5, -70, 1, -64)
	back.MouseButton1Click:Connect(function()
		showScreen("Menu")
	end)
end

local function buildMatchHUD()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	refs.screens.Match = f

	local board = inst("Frame", {
		Size = UDim2.new(0, 460, 0, 90),
		Position = UDim2.new(0.5, 0, 0, 16),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
	}, f)
	corner(board, 12)
	stroke(board, C.Accent, 2)

	label(board, "HOME", 16, C.Blue, Enum.Font.GothamBold, {
		Size = UDim2.new(0, 90, 0, 24),
		Position = UDim2.new(0, 20, 0, 10),
	})
	label(board, "AWAY", 16, C.Accent, Enum.Font.GothamBold, {
		Size = UDim2.new(0, 90, 0, 24),
		Position = UDim2.new(1, -110, 0, 10),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	refs.scoreHome = label(board, "0", 34, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 80, 0, 44),
		Position = UDim2.new(0, 110, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.scoreAway = label(board, "0", 34, C.Text, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 80, 0, 44),
		Position = UDim2.new(1, -190, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	label(board, "-", 30, C.TextDim, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 30, 0, 44),
		Position = UDim2.new(0.5, -15, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.clock = label(board, "1:30", 20, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 80, 0, 30),
		Position = UDim2.new(0.5, -40, 0, 50),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.halfLabel = label(board, "1ST", 14, C.TextDim, Enum.Font.GothamBold, {
		Size = UDim2.new(0, 80, 0, 20),
		Position = UDim2.new(0.5, -40, 0, 66),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- Stamina bar under the scoreboard.
	local stamBg = inst("Frame", {
		Size = UDim2.new(0, 300, 0, 12),
		Position = UDim2.new(0.5, -150, 0, 112),
		BackgroundColor3 = C.Panel,
	}, f)
	corner(stamBg, 6)
	refs.stamFill = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = C.Accent,
	}, stamBg)
	corner(refs.stamFill, 6)

	-- Skill cooldown strip: one cell per equipped Dribbling slot.
	refs.skillCells = {}
	for i = 1, 4 do
		local cell = inst("Frame", {
			Size = UDim2.new(0, 72, 0, 44),
			Position = UDim2.new(0, 20 + (i - 1) * 80, 1, -60),
			BackgroundColor3 = C.Panel,
		}, f)
		corner(cell, 8)
		local name = label(cell, "", 11, C.Text, Enum.Font.GothamBold, {
			Size = UDim2.new(1, -8, 0, 20), Position = UDim2.new(0, 4, 0, 4), TextWrapped = true,
		})
		local cd = inst("Frame", {
			Size = UDim2.new(1, 0, 0, 0), Position = UDim2.new(0, 0, 0, 0),
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45,
			ZIndex = 2,
		}, cell)
		corner(cd, 8)
		refs.skillCells[i] = { Name = name, Cover = cd }
	end

	refs.matchStatus = label(f, "", 30, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 600, 0, 50),
		Position = UDim2.new(0.5, 0, 0.4, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.5,
	})

	-- Leave match button
	local leave = button(f, "LEAVE MATCH", Color3.fromRGB(180, 60, 60))
	leave.Size = UDim2.new(0, 150, 0, 40)
	leave.Position = UDim2.new(1, -170, 0, 20)
	leave.MouseButton1Click:Connect(function()
		Remotes.Get("LeaveMatch"):FireServer()
	end)

	-- Results panel shown at full time: rematch or back to menu.
	local res = inst("Frame", {
		Size = UDim2.new(0, 420, 0, 230),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Panel,
		Visible = false,
	}, f)
	corner(res, 14)
	stroke(res, C.Gold, 2)
	refs.resultPanel = res
	refs.resultTitle = label(res, "FULL TIME", 30, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 50),
		Position = UDim2.new(0, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.resultScore = label(res, "0 - 0", 26, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, 0, 0, 36),
		Position = UDim2.new(0, 0, 0, 72),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	refs.resultRating = label(res, "", 20, C.Blue, Enum.Font.GothamBold, {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 0, 112),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local rematch = button(res, "REMATCH", C.Accent)
	rematch.Size = UDim2.new(0, 160, 0, 46)
	rematch.Position = UDim2.new(0.5, -170, 1, -64)
	rematch.MouseButton1Click:Connect(function()
		res.Visible = false
		if not PreMatchLoading.Play("11v11", "REMATCH", function()
			task.spawn(function()
				local ok, r = pcall(function()
					return Remotes.Get("StartMatch"):InvokeServer(refs.lastMode or "11v11", refs.aiDiff or "Medium")
				end)
				if not (ok and r and r.ok) then
					toast((r and r.reason) or "Could not rematch")
				end
			end)
		end) then return end
	end)
	local toMenu = button(res, "MENU", C.PanelLight)
	toMenu.Size = UDim2.new(0, 160, 0, 46)
	toMenu.Position = UDim2.new(0.5, 10, 1, -64)
	toMenu.MouseButton1Click:Connect(function()
		res.Visible = false
		showScreen("Menu")
	end)
end

-- ===== Public API =====

function UIController.Init(tutorial)
	tutorialCtl = tutorial

	gui = inst("ScreenGui", {
		Name = "GameUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		DisplayOrder = 10,
	}, PlayerGui)

	-- Full-bleed hub backdrop: covers the Roblox topbar strip too
	-- (IgnoreGuiInset), so no sky/pitch leaks around the hub edges.
	-- Hidden only while a real match is on screen.
	local backdropGui = inst("ScreenGui", {
		Name = "HubBackdrop",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,
	}, PlayerGui)
	refs.backdrop = backdropGui
	local bd = inst("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(7, 12, 26),
	}, backdropGui)
	inst("UIGradient", {
		Rotation = 115,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(5, 9, 22)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(10, 20, 48)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 42, 86)),
		}),
	}, bd)
	-- faint pitch-stripe banding
	for i = 0, 5 do
		inst("Frame", {
			Size = UDim2.new(1, 0, 0.09, 0),
			Position = UDim2.new(0, 0, i / 5, 0),
			BackgroundColor3 = Color3.fromRGB(16, 60, 44),
			BackgroundTransparency = 0.86,
			BorderSizePixel = 0,
		}, bd)
	end
	-- two soft light beams for depth
	for i, cfg in ipairs({ { x = 0.18, rot = 16, w = 0.12 }, { x = 0.82, rot = -16, w = 0.12 } }) do
		local beam = inst("Frame", {
			Size = UDim2.new(cfg.w, 0, 1.2, 0),
			Position = UDim2.new(cfg.x, 0, -0.1, 0),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundColor3 = Color3.fromRGB(70, 140, 255),
			BackgroundTransparency = 0.9,
			BorderSizePixel = 0,
			Rotation = cfg.rot,
		}, bd)
		inst("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(0.7, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}, beam)
	end

	-- Phone/tablet scaling: shrink offset-based UI on small viewports.
	local uiScale = inst("UIScale", { Scale = 1 }, gui)
	local function fitViewport()
		local v = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
		uiScale.Scale = v and math.clamp(math.min(v.X / 1100, v.Y / 700), 0.55, 1) or 1
	end
	fitViewport()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitViewport)
	end

	refs.screens = {}

	-- Toast (shared, on top)
	refs.toast = label(gui, "", 18, C.Gold, Enum.Font.GothamBold, {
		Size = UDim2.new(0, 600, 0, 40),
		Position = UDim2.new(0.5, 0, 1, -140),
		AnchorPoint = Vector2.new(0.5, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.6,
		TextTransparency = 1,
	})

	buildWelcome()
	buildMenu()
	buildProfile()
	buildNotice()
	buildModes()
	buildDuelPanel()
	buildPenaltyPanel()
	buildTraining()
	buildPosition()
	buildSkills()
	buildPass()
	buildShop()
	buildQuests()
	buildSettings()
	buildMatchHUD()

	-- Remote listeners
	Remotes.Get("MatchState").OnClientEvent:Connect(function(state)
		if state.Active then
			refs.scoreHome.Text = tostring(state.Home)
			refs.scoreAway.Text = tostring(state.Away)
			refs.clock.Text = string.format("%d:%02d", math.floor(state.TimeLeft / 60), state.TimeLeft % 60)
			refs.halfLabel.Text = state.Half == 1 and "1ST" or "2ND"
			if refs.resultPanel then
				refs.resultPanel.Visible = false
			end
			if state.Phase == "Kickoff" then
				refs.matchStatus.Text = "KICK OFF!"
			elseif state.Phase == "Halftime" then
				refs.matchStatus.Text = "HALF TIME"
			elseif state.Phase == "GoalPause" then
				refs.matchStatus.Text = "GOAL!"
				GoalCelebration.Play(state.Scorer or "", 4, data and data.Equipped and data.Equipped.Celebration or nil)
			elseif state.Phase == "GoldenGoal" then
				refs.matchStatus.Text = "GOLDEN GOAL"
			elseif state.Phase == "Restart" then
				refs.matchStatus.Text = ""
			elseif state.Phase == "FullTime" then
				refs.matchStatus.Text = "FULL TIME  " .. state.Home .. " - " .. state.Away
				if refs.resultPanel then
					refs.resultTitle.Text = "FULL TIME"
					refs.resultScore.Text = state.Home .. " - " .. state.Away
						.. (state.Motm and state.Motm ~= "" and ("   MOTM: " .. state.Motm) or "")
					refs.resultRating.Text = state.Rating and string.format("MATCH RATING: %.1f", state.Rating) or ""
					refs.resultPanel.Visible = true
				end
			else
				refs.matchStatus.Text = ""
			end
			if UIController.GetState() == "Menu" or UIController.GetState() == "Modes" then
				showScreen("Match")
			end
		else
			refs.scoreHome.Text = "0"
			refs.scoreAway.Text = "0"
			refs.matchStatus.Text = ""
			if UIController.GetState() == "Match" then
				showScreen("Menu")
			end
		end
	end)

	Remotes.Get("Notify").OnClientEvent:Connect(function(text)
		toast(text)
	end)

	-- Goal replay: ghost ball retraces the last ~4 seconds of travel.
	Remotes.Get("GoalReplay").OnClientEvent:Connect(function(points)
		if typeof(points) ~= "table" or #points < 2 then
			return
		end
		task.delay(1.4, function()
			local ghost = inst("Part", {
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(2.6, 2.6, 2.6),
				Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
				Transparency = 0.35,
				Color = Color3.fromRGB(140, 220, 255),
				Material = Enum.Material.Neon,
			}, workspace)
			local tag = label(gui, "REPLAY", 20, Color3.fromRGB(140, 220, 255), Enum.Font.GothamBlack, {
				Size = UDim2.new(0, 200, 0, 30),
				Position = UDim2.new(0.5, -100, 0, 60),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
			for _, p in ipairs(points) do
				if typeof(p) == "Vector3" then
					ghost.Position = p
					task.wait(0.1)
				end
			end
			ghost:Destroy()
			tag:Destroy()
		end)
	end)

	-- HUD heartbeat: stamina fill + equipped-skill cooldown sweep.
	local skillUsedAt = {}
	player:GetAttributeChangedSignal("LastSkill"):Connect(function()
		local name = player:GetAttribute("LastSkill")
		if name and name ~= "" then
			skillUsedAt[name] = os.clock()
		end
	end)
	RunService.Heartbeat:Connect(function()
		local max = player:GetAttribute("MaxStamina") or 100
		local stam = math.clamp((player:GetAttribute("Stamina") or max) / max, 0, 1)
		refs.stamFill.Size = UDim2.new(stam, 0, 1, 0)
		refs.stamFill.BackgroundColor3 = stam < 0.25 and Color3.fromRGB(220, 60, 60) or C.Accent
		local eq = data and data.Skills and data.Skills.Equipped and data.Skills.Equipped.Dribbling or {}
		for i, cell in ipairs(refs.skillCells) do
			local s = eq[i] and Skills.ById[eq[i]]
			cell.Name.Text = s and (i .. " " .. s.name) or (i .. " —")
			local rem = s and (s.cd - (os.clock() - (skillUsedAt[s.name] or -1e9))) or 0
			cell.Cover.Size = UDim2.new(1, 0, s and math.clamp(rem / s.cd, 0, 1) or 0, 0)
		end
	end)

	-- Initial routing. Never leave the player on a blank screen: if the
	-- server data call doesn't answer in time (server script still starting
	-- or a remote handler missing), fall back to a local snapshot so the
	-- menu still appears.
	task.spawn(function()
		local done = false
		task.spawn(function()
			fetchData()
			done = true
		end)
		local waited = 0
		while not done and waited < 8 do
			task.wait(0.1)
			waited += 0.1
		end
		if not done then
			data = { Level = 1, XP = 0, XPToNext = 90, MaxLevel = 100, Diamonds = 0, TutorialChoice = "no", TutorialDone = true }
		end
		refreshProfile()
		if data.TutorialChoice == nil then
			showScreen("Welcome")
		else
			showScreen("Menu")
		end
	end)
end

function UIController.GetState()
	return state
end

function UIController.Refresh()
	fetchData()
	refreshProfile()
end

return UIController
