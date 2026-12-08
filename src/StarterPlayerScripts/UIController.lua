-- All game UI, built in code so it syncs through Rojo without .rbxm files.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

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
}

local gui
local data = nil
local state = "Loading"
local tutorialCtl = nil

local refs = {}
local showNotice -- forward declaration (used by menu buttons)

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
end

local function toast(text)
	refs.toast.Text = text
	refs.toast.TextTransparency = 0
	task.delay(3, function()
		refs.toast.TextTransparency = 1
	end)
end

local function refreshProfile()
	if not data then
		return
	end
	refs.profileLevel.Text = "LEVEL " .. data.Level
	refs.profileName.Text = player.DisplayName
	refs.profileDiamonds.Text = "DIAMONDS: " .. data.Diamonds
	local need = math.max(1, data.XPToNext)
	refs.xpFill.Size = UDim2.new(math.clamp(data.XP / need, 0, 1), 0, 1, 0)
	refs.xpText.Text = data.Level >= data.MaxLevel and "MAX LEVEL" or (data.XP .. " / " .. need .. " XP")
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

	local yes = button(card, "YES", C.Accent)
	yes.Size = UDim2.new(0, 160, 0, 52)
	yes.Position = UDim2.new(0.5, -176, 1, -80)
	yes.MouseButton1Click:Connect(function()
		Remotes.Get("SetTutorial"):FireServer("choice", "yes")
		f.Visible = false
		tutorialCtl.Start(function()
			Remotes.Get("SetTutorial"):FireServer("complete")
			showScreen("Menu")
		end)
	end)

	local no = button(card, "NO", C.Blue)
	no.Size = UDim2.new(0, 160, 0, 52)
	no.Position = UDim2.new(0.5, 16, 1, -80)
	no.MouseButton1Click:Connect(function()
		Remotes.Get("SetTutorial"):FireServer("choice", "no")
		showScreen("Menu")
	end)
end

local function buildMenu()
	local f = inst("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = C.Bg,
		Visible = false,
	}, gui)
	refs.screens.Menu = f

	-- Left panel
	local panel = inst("Frame", {
		Size = UDim2.new(0, 360, 1, 0),
		BackgroundColor3 = C.Panel,
	}, f)
	stroke(panel, C.PanelLight)

	label(panel, "AIRJUGGLERS FC", 30, C.Accent, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, 0, 0, 56),
		Position = UDim2.new(0, 0, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- Profile card
	local card = inst("Frame", {
		Size = UDim2.new(1, -48, 0, 170),
		Position = UDim2.new(0, 24, 0, 100),
		BackgroundColor3 = C.PanelLight,
	}, panel)
	corner(card, 10)

	local avatar = inst("ImageLabel", {
		Size = UDim2.new(0, 64, 0, 64),
		Position = UDim2.new(0, 16, 0, 16),
		BackgroundColor3 = C.Bg,
		Image = "",
	}, card)
	corner(avatar, 32)
	inst("UICorner", { CornerRadius = UDim.new(1, 0) }, avatar)
	pcall(function()
		avatar.Image = Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
	end)

	refs.profileName = label(card, player.DisplayName, 20, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, -110, 0, 26),
		Position = UDim2.new(0, 96, 0, 14),
	})
	refs.profileLevel = label(card, "LEVEL 1", 22, C.Gold, Enum.Font.GothamBlack, {
		Size = UDim2.new(1, -110, 0, 28),
		Position = UDim2.new(0, 96, 0, 40),
	})

	-- XP bar
	local xpBg = inst("Frame", {
		Size = UDim2.new(1, -32, 0, 18),
		Position = UDim2.new(0, 16, 0, 92),
		BackgroundColor3 = C.Bg,
	}, card)
	corner(xpBg, 9)
	refs.xpFill = inst("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = C.Accent,
	}, xpBg)
	corner(refs.xpFill, 9)
	refs.xpText = label(xpBg, "", 12, C.Text, Enum.Font.GothamBold, {
		Size = UDim2.new(1, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.new(1, 1, 1),
	})

	refs.profileDiamonds = label(card, "DIAMONDS: 0", 16, C.Blue, Enum.Font.GothamBold, {
		Size = UDim2.new(1, -32, 0, 22),
		Position = UDim2.new(0, 16, 0, 122),
	})

	-- Menu buttons
	local menuDefs = {
		{ "TRAINING", "Stage 3" },
		{ "PLAY MATCH", "Stage 1" },
		{ "BATTLE PASS", "Stage 4" },
		{ "CUSTOMIZE", "Stage 5" },
		{ "SETTINGS", "" },
	}
	local y = 290
	for _, def in ipairs(menuDefs) do
		local b = button(panel, def[1], def[1] == "PLAY MATCH" and C.Accent or C.PanelLight)
		b.Size = UDim2.new(1, -48, 0, 52)
		b.Position = UDim2.new(0, 24, 0, y)
		b.TextSize = 20
		b.MouseButton1Click:Connect(function()
			if def[1] == "PLAY MATCH" then
				showScreen("Modes")
			elseif def[1] == "SETTINGS" then
				showScreen("Settings")
			else
				showNotice(def[1], def[2])
			end
		end)
		y += 62
	end

	-- Decorative right side
	label(f, "TRAIN. COMPETE. \nDOMINATE.", 44, Color3.new(1, 1, 1), Enum.Font.GothamBlack, {
		Size = UDim2.new(0, 520, 0, 140),
		Position = UDim2.new(0.72, 0, 0.3, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 0.25,
		TextWrapped = true,
	})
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
		Position = UDim2.new(0, 0, 0, 50),
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local modes = {
		{ name = "11V11 MATCH", desc = "Full football match vs AI\n2 x 90 second halves", mode = "11v11", color = C.Accent },
		{ name = "1V1 DUEL", desc = "vs AI or find a\nreal opponent", mode = "duel", color = C.Blue },
		{ name = "PENALTY SHOOTOUT", desc = "Taker or keeper\nbest of 5 kicks", mode = "penalty", color = C.Gold },
	}

	for i, m in ipairs(modes) do
		local card = inst("Frame", {
			Size = UDim2.new(0, 300, 0, 300),
			Position = UDim2.new(0.5, (i - 2) * 340, 0.5, -150),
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
			play.Text = "ENTERING..."
			play.Active = false
			task.spawn(function()
				local ok, result = pcall(function()
					return Remotes.Get("StartMatch"):InvokeServer("11v11")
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
		end)
	end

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
			b.Text = "..."
			task.spawn(function()
				local ok, r = pcall(function() return Remotes.Get("StartDuelAI"):InvokeServer(d[2]) end)
				if ok and r and r.ok then showScreen("Match"); refs.matchStatus.Text = "DUEL!"
				else b.Text = d[1]; toast((r and r.reason) or "Could not start") end
			end)
		end)
	end
	label(card, "FIND A REAL OPPONENT", 16, C.TextDim, Enum.Font.GothamBold, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, 180), TextXAlignment = Enum.TextXAlignment.Center })
	local find = button(card, "FIND MATCH", C.Blue)
	find.Size = UDim2.new(0, 200, 0, 50); find.Position = UDim2.new(0.5, -100, 0, 212)
	find.MouseButton1Click:Connect(function()
		find.Text = "SEARCHING..."
		task.spawn(function()
			local ok, r = pcall(function() return Remotes.Get("RequestQueue"):InvokeServer() end)
			if ok and r and r.ok and r.matched then
				showScreen("Match"); refs.matchStatus.Text = "MATCH FOUND!"
			elseif not (ok and r and r.ok) then
				find.Text = "FIND MATCH"; toast((r and r.reason) or "Queue error")
			end
		end)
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
		taker.Text = "..."
		task.spawn(function()
			local ok, r = pcall(function() return Remotes.Get("PenaltyStart"):InvokeServer("taker") end)
			if ok and r and r.ok then showScreen("Match"); refs.matchStatus.Text = "PENALTIES!"
			else taker.Text = "PENALTY TAKER"; toast((r and r.reason) or "Could not start") end
		end)
	end)
	local keeper = button(card, "GOALKEEPER", C.Blue)
	keeper.Size = UDim2.new(0, 200, 0, 60); keeper.Position = UDim2.new(0.5, 10, 0, 130)
	keeper.MouseButton1Click:Connect(function()
		keeper.Text = "..."
		task.spawn(function()
			local ok, r = pcall(function() return Remotes.Get("PenaltyStart"):InvokeServer("keeper") end)
			if ok and r and r.ok then showScreen("Match"); refs.matchStatus.Text = "PENALTIES!"
			else keeper.Text = "GOALKEEPER"; toast((r and r.reason) or "Could not start") end
		end)
	end)
	label(card, "Taker: aim with mouse, press R to shoot.\nKeeper: A = dive left, D = dive right, W = stay.", 15, C.TextDim, Enum.Font.Gotham, {
		Size = UDim2.new(1, -40, 0, 70), Position = UDim2.new(0, 20, 0, 220), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
	})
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
		Size = UDim2.new(0, 420, 0, 280),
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
	buildNotice()
	buildModes()
	buildDuelPanel()
	buildPenaltyPanel()
	buildSettings()
	buildMatchHUD()

	-- Remote listeners
	Remotes.Get("MatchState").OnClientEvent:Connect(function(state)
		if state.Active then
			refs.scoreHome.Text = tostring(state.Home)
			refs.scoreAway.Text = tostring(state.Away)
			refs.clock.Text = string.format("%d:%02d", math.floor(state.TimeLeft / 60), state.TimeLeft % 60)
			refs.halfLabel.Text = state.Half == 1 and "1ST" or "2ND"
			if state.Phase == "Kickoff" then
				refs.matchStatus.Text = "KICK OFF!"
			elseif state.Phase == "Halftime" then
				refs.matchStatus.Text = "HALF TIME"
			elseif state.Phase == "GoalPause" then
				refs.matchStatus.Text = "GOAL!"
			elseif state.Phase == "FullTime" then
				refs.matchStatus.Text = "FULL TIME  " .. state.Home .. " - " .. state.Away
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

	-- Initial routing
	task.spawn(function()
		fetchData()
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
