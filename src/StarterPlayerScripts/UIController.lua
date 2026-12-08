-- All game UI, built in code so it syncs through Rojo without .rbxm files.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)
local Skills = require(ReplicatedStorage.Config:WaitForChild("Skills"))
local Assets = require(ReplicatedStorage.Config:WaitForChild("Assets"))
local BattlePass = require(ReplicatedStorage.Config:WaitForChild("BattlePass"))
local MarketplaceService = game:GetService("MarketplaceService")
local GoalCelebration = require(script.Parent.GoalCelebration)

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
	if refs.renderSkills then
		refs.renderSkills()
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
		{ "POSITION", "" },
		{ "SKILLS", "" },
		{ "BATTLE PASS", "" },
		{ "SHOP", "" },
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
			elseif def[1] == "TRAINING" then
				showScreen("Training")
			elseif def[1] == "POSITION" then
				showScreen("Position")
			elseif def[1] == "SKILLS" then
				showScreen("Skills")
			elseif def[1] == "BATTLE PASS" then
				if refs.renderPass then refs.renderPass() end
				showScreen("Pass")
			elseif def[1] == "SHOP" then
				if refs.renderShop then refs.renderShop() end
				showScreen("Shop")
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
	local rematch = button(res, "REMATCH", C.Accent)
	rematch.Size = UDim2.new(0, 160, 0, 46)
	rematch.Position = UDim2.new(0.5, -170, 1, -64)
	rematch.MouseButton1Click:Connect(function()
		res.Visible = false
		task.spawn(function()
			local ok, r = pcall(function()
				return Remotes.Get("StartMatch"):InvokeServer(refs.lastMode or "11v11", refs.aiDiff or "Medium")
			end)
			if not (ok and r and r.ok) then
				toast((r and r.reason) or "Could not rematch")
			end
		end)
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
	buildTraining()
	buildPosition()
	buildSkills()
	buildPass()
	buildShop()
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
				GoalCelebration.Play(state.Scorer or "", 4)
			elseif state.Phase == "GoldenGoal" then
				refs.matchStatus.Text = "GOLDEN GOAL"
			elseif state.Phase == "Restart" then
				refs.matchStatus.Text = ""
			elseif state.Phase == "FullTime" then
				refs.matchStatus.Text = "FULL TIME  " .. state.Home .. " - " .. state.Away
				if refs.resultPanel then
					refs.resultTitle.Text = "FULL TIME"
					refs.resultScore.Text = state.Home .. " - " .. state.Away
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
