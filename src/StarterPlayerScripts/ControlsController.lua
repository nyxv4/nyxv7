--!strict
-- All gameplay input: rebindable keyboard map (saved per player), a fixed
-- gamepad map, on-screen touch buttons, shot charging and camera switching.
-- Sends typed actions to the Action remote; the server validates everything.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local Config = require(ReplicatedStorage.Config)
local Remotes = require(ReplicatedStorage.RemoteDefs)

local ControlsController = {}

local A = Config.Action
local P = Config.Pitch

local C = {
	Accent = Color3.fromRGB(46, 170, 95),
	Panel = Color3.fromRGB(20, 26, 36),
	Text = Color3.fromRGB(235, 240, 248),
	Gold = Color3.fromRGB(240, 190, 60),
}

local bindings: { [string]: string } = table.clone(Config.Controls.Keyboard)
local heldModifiers = { SkillDribble = false, SkillShoot = false, SkillPass = false, SkillSignature = false }
local sprintHeld = false
local jockeyHeld = false
local chargeStart: number? = nil
local cameraMode = 0 -- 0 default, 1 broadcast (high), 2 close (low behind)
local cameraConn: RBXScriptConnection? = nil

local gui: ScreenGui
local kickHint: TextLabel
local chargeBar: Frame
local chargeFill: Frame
local touchButtons: Frame

-- ---------- helpers ----------

local function inst(className: string, props: { [string]: any }, parent: Instance?): any
	local i: any = Instance.new(className)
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

local function getBall(): BasePart?
	local pitch = workspace:FindFirstChild("MatchPitch")
	local entities = pitch and pitch:FindFirstChild("Entities")
	local b = entities and entities:FindFirstChild("Ball")
	if b and b:IsA("BasePart") then
		return b
	end
	local found = workspace:FindFirstChild("Ball", true)
	if found and found:IsA("BasePart") then
		return found
	end
	return nil
end

local function hrp(): BasePart?
	local char = player.Character
	local h = char and char:FindFirstChild("HumanoidRootPart")
	if h and h:IsA("BasePart") then
		return h
	end
	return nil
end

local function hum(): Humanoid?
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function aimDir(): Vector3
	local cam = workspace.CurrentCamera
	local root = hrp()
	if cam then
		return cam.CFrame.LookVector
	end
	return root and root.CFrame.LookVector or Vector3.new(0, 0, 1)
end

local function penaltyActive(): boolean
	return player:GetAttribute("PenaltyActive") == true
end

local function inKeeperZone(): boolean
	local root = hrp()
	if not root then
		return false
	end
	local pos = root.Position
	return math.abs(pos.X) > (P.Length / 2 - P.BoxDepth)
		and math.abs(pos.X) < (P.Length / 2 + P.GoalDepth + 4)
		and math.abs(pos.Z) < (P.BoxWidth / 2 + 4)
end

local function fire(action: { [string]: any })
	if penaltyActive() then
		return
	end
	if ControlsController.ActionHook then
		ControlsController.ActionHook(action.Type)
	end
	Remotes.Get("Action"):FireServer(action)
end

local function nearBall(maxDist: number): boolean
	local ball = getBall()
	local root = hrp()
	if not (ball and root) then
		return false
	end
	if ball.Position.Y > 14 then
		return false
	end
	return (root.Position - ball.Position).Magnitude <= maxDist
end

-- Resolve a binding name to the input enum it matches.
local function inputMatches(input: InputObject, name: string): boolean
	if name == "MouseLeft" then
		return input.UserInputType == Enum.UserInputType.MouseButton1
	end
	if name == "MouseRight" then
		return input.UserInputType == Enum.UserInputType.MouseButton2
	end
	local ok, code = pcall(function()
		return Enum.KeyCode[name]
	end)
	return ok and input.KeyCode == code
end

local function actionFor(input: InputObject): string?
	for action, name in pairs(bindings) do
		if inputMatches(input, name) then
			return action
		end
	end
	for action, name in pairs(Config.Controls.Gamepad) do
		if inputMatches(input, name) then
			return action
		end
	end
	return nil
end

-- ---------- actions ----------

local applyCamera -- forward declaration (used by press)

local SKILL_CATEGORIES = {
	SkillDribble = "Dribbling",
	SkillShoot = "Shooting",
	SkillPass = "Passing",
	SkillSignature = "Signature",
}

local function predictWalkSpeed(speed: number)
	local h = hum()
	if h then
		h.WalkSpeed = speed -- cosmetic; the server re-decides authoritatively
	end
end

local function press(action: string)
	if action == "Shoot" then
		if inKeeperZone() then
			fire({ Type = "GoalKick", Dir = aimDir() })
		else
			chargeStart = os.clock()
			chargeBar.Visible = true
		end
	elseif action == "Pass" then
		fire({ Type = if inKeeperZone() then "Throw" else "Pass", Dir = aimDir() })
	elseif action == "Through" then
		fire({ Type = "Through", Dir = aimDir() })
	elseif action == "Lob" then
		fire({ Type = "Lob", Dir = aimDir() })
	elseif action == "Tackle" then
		fire({ Type = if inKeeperZone() then "Dive" else "Tackle", Dir = aimDir() })
	elseif action == "Slide" then
		fire({ Type = "Slide", Dir = aimDir() })
		-- Local lunge feel; the server decides the ball steal + move lock.
		local root = hrp()
		if root then
			root.AssemblyLinearVelocity = Vector3.new(aimDir().X, 0, aimDir().Z) * Config.Movement.Sprint
				+ Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end
	elseif action == "Jockey" then
		jockeyHeld = true
		predictWalkSpeed(Config.Movement.Jockey)
		fire({ Type = "Jockey", Held = true })
	elseif action == "Sprint" then
		sprintHeld = true
		predictWalkSpeed(Config.Movement.Sprint)
		fire({ Type = "Sprint", Held = true })
	elseif action == "Header" then
		fire({ Type = "Header", Dir = aimDir() })
	elseif action == "Camera" then
		cameraMode = (cameraMode + 1) % 3
		applyCamera()
	elseif heldModifiers[action] ~= nil then
		heldModifiers[action] = true
	end
end

local function release(action: string)
	if action == "Shoot" and chargeStart then
		local charge = math.clamp((os.clock() - chargeStart) / A.Shoot.ChargeTime, 0, 1)
		chargeStart = nil
		chargeBar.Visible = false
		chargeFill.Size = UDim2.fromScale(0, 1)
		if inKeeperZone() then
			fire({ Type = "GoalKick", Dir = aimDir() })
		else
			fire({ Type = "Shoot", Dir = aimDir(), Charge = charge })
		end
	elseif action == "Jockey" and jockeyHeld then
		jockeyHeld = false
		predictWalkSpeed(Config.Movement.Walk)
		fire({ Type = "Jockey", Held = false })
	elseif action == "Sprint" and sprintHeld then
		sprintHeld = false
		predictWalkSpeed(Config.Movement.Walk)
		fire({ Type = "Sprint", Held = false })
	elseif heldModifiers[action] ~= nil then
		heldModifiers[action] = false
	end
end

local function skillSlot(input: InputObject): number?
	local n = input.KeyCode.Value
	-- Enum.KeyCode.One..Ten are contiguous starting at 49.
	if n >= Enum.KeyCode.One.Value and n <= Enum.KeyCode.Four.Value then
		return n - Enum.KeyCode.One.Value + 1
	end
	return nil
end

-- ---------- camera ----------

applyCamera = function()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if cameraConn then
		cameraConn:Disconnect()
		cameraConn = nil
	end
	if cameraMode == 0 then
		cam.CameraType = Enum.CameraType.Custom
		local h = hum()
		if h then
			cam.CameraSubject = h
		end
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cameraConn = RunService.RenderStepped:Connect(function()
		local root = hrp()
		if not root then
			return
		end
		if cameraMode == 1 then
			-- Broadcast: high and wide, looking down at the play.
			local focus = root.Position + root.CFrame.LookVector * 12
			cam.CFrame = CFrame.lookAt(focus + Vector3.new(0, 46, 34), focus)
		else
			-- Close: low over-the-shoulder follow.
			local back = root.CFrame.LookVector
			cam.CFrame = CFrame.lookAt(root.Position - back * 9 + Vector3.new(0, 3.5, 0), root.Position + back * 6)
		end
	end)
end

-- ---------- UI ----------

local function buildUI()
	gui = inst("ScreenGui", {
		Name = "ControlsUI", ResetOnSpawn = false, DisplayOrder = 5,
	}, PlayerGui)

	kickHint = inst("TextLabel", {
		Size = UDim2.new(0, 460, 0, 30), Position = UDim2.new(0.5, 0, 1, -186),
		AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1,
		TextColor3 = C.Gold, TextSize = 17, Font = Enum.Font.GothamBold,
		TextStrokeTransparency = 0.5, Visible = false, Text = "",
	}, gui)

	-- Shot charge bar
	chargeBar = inst("Frame", {
		Size = UDim2.new(0, 220, 0, 14), Position = UDim2.new(0.5, 0, 1, -96),
		AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = C.Panel,
		Visible = false,
	}, gui)
	inst("UICorner", { CornerRadius = UDim.new(0, 7) }, chargeBar)
	inst("UIStroke", { Color = C.Text, Thickness = 1, Transparency = 0.6 }, chargeBar)
	chargeFill = inst("Frame", {
		Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Gold, BorderSizePixel = 0,
	}, chargeBar)
	inst("UICorner", { CornerRadius = UDim.new(0, 7) }, chargeFill)

	-- Touch buttons (mobile / tablet only)
	touchButtons = inst("Frame", {
		Size = UDim2.new(0, 210, 0, 220), Position = UDim2.new(1, -220, 1, -230),
		BackgroundTransparency = 1, Visible = UserInputService.TouchEnabled,
	}, gui)
	inst("UIGridLayout", {
		CellSize = UDim2.new(0, 64, 0, 64), CellPadding = UDim2.fromOffset(6, 6),
	}, touchButtons)

	local function touchButton(label: string, action: string)
		local b = inst("TextButton", {
			BackgroundColor3 = C.Panel, BackgroundTransparency = 0.25,
			Text = label, TextColor3 = C.Text, TextSize = 13,
			Font = Enum.Font.GothamBlack, AutoButtonColor = false,
		}, touchButtons)
		inst("UICorner", { CornerRadius = UDim.new(1, 0) }, b)
		b.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				press(action)
			end
		end)
		b.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				release(action)
			end
		end)
	end

	touchButton("SHOOT", "Shoot")
	touchButton("PASS", "Pass")
	touchButton("THRU", "Through")
	touchButton("LOB", "Lob")
	touchButton("TACKLE", "Tackle")
	touchButton("SLIDE", "Slide")
	touchButton("SPRINT", "Sprint")
	touchButton("JOCKEY", "Jockey")
	touchButton("CAM", "Camera")
end

local function refreshHint()
	local near = nearBall(Config.Kick.ClientRange)
	kickHint.Visible = near
	if not near then
		return
	end
	local b = bindings
	if inKeeperZone() then
		kickHint.Text = `{b.Shoot} goal kick · {b.Pass} throw · {b.Tackle} dive`
	else
		kickHint.Text = `{b.Shoot} shoot (hold) · {b.Pass} pass · {b.Through} through · {b.Lob} lob`
	end
end

-- ---------- keybinds ----------

local function loadKeybinds()
	local ok, snapshot = pcall(function()
		return Remotes.Get("GetPlayerData"):InvokeServer()
	end)
	if ok and snapshot and type(snapshot.Keybinds) == "table" then
		for action, key in pairs(snapshot.Keybinds) do
			if type(key) == "string" and bindings[action] ~= nil then
				bindings[action] = key
			end
		end
	end
end

-- Change a binding live and persist it. Called by the settings UI.
function ControlsController.Rebind(action: string, inputName: string)
	if bindings[action] == nil then
		return
	end
	bindings[action] = inputName
	Remotes.Get("SetKeybinds"):FireServer(table.clone(bindings))
end

function ControlsController.GetBindings(): { [string]: string }
	return table.clone(bindings)
end

function ControlsController.GetCameraMode(): number
	return cameraMode
end

-- ---------- init ----------

function ControlsController.Init()
	buildUI()
	task.spawn(loadKeybinds)

	UserInputService.InputBegan:Connect(function(input: InputObject, gpe: boolean)
		if gpe then
			return
		end
		local slot = skillSlot(input)
		if slot then
			for mod, held in heldModifiers do
				if held then
					fire({ Type = "Skill", Category = SKILL_CATEGORIES[mod], Slot = slot })
					return
				end
			end
		end
		local action = actionFor(input)
		if action then
			press(action)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject, _gpe: boolean)
		local action = actionFor(input)
		if action then
			release(action)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if chargeStart then
			local alpha = math.clamp((os.clock() - chargeStart) / A.Shoot.ChargeTime, 0, 1)
			chargeFill.Size = UDim2.fromScale(alpha, 1)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.15)
			refreshHint()
		end
	end)

	-- Respawn cleanup
	player.CharacterAdded:Connect(function()
		chargeStart = nil
		sprintHeld = false
		jockeyHeld = false
		chargeBar.Visible = false
		if cameraMode ~= 0 then
			cameraMode = 0
			applyCamera()
		end
	end)
end

return ControlsController
