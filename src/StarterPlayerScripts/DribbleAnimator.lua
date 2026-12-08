--!strict
-- Plays the dribble animation matching the player's move state while they
-- have possession: idle, jog, sprint and turn. Animation IDs come from
-- Config/Assets.luau; an unset ID disables that state and warns once there.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local Config = require(ReplicatedStorage.Config)
local Assets = require(ReplicatedStorage.Config:WaitForChild("Assets"))

local DribbleAnimator = {}

local tracks: { [string]: AnimationTrack } = {}
local animations: { [string]: Animation } = {}
local current: string? = nil
local lastMoveDir = Vector3.zero
local turnUntil = 0

local function getBall(): BasePart?
	local found = workspace:FindFirstChild("Ball", true)
	if found and found:IsA("BasePart") then
		return found
	end
	return nil
end

local function hasPossession(): boolean
	local ball = getBall()
	if not ball then
		return false
	end
	return ball:GetAttribute("PossessionUserId") == player.UserId
end

local function trackFor(state: string): AnimationTrack?
	if tracks[state] then
		return tracks[state]
	end
	local char = player.Character
	local animator = char and char:FindFirstChildOfClass("Humanoid")
		and (char:FindFirstChildOfClass("Humanoid") :: Humanoid):FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local key = ({ idle = "DribbleIdle", jog = "DribbleJog", sprint = "DribbleSprint", turn = "DribbleTurn" })[state]
	if not key then
		return nil
	end
	local id = Assets.Get("Animation", key)
	if not id then
		return nil -- unset: disabled, warned once by Assets.Get
	end
	if not animations[state] then
		local anim = Instance.new("Animation")
		anim.AnimationId = "rbxassetid://" .. id
		animations[state] = anim
	end
	local track = animator:LoadAnimation(animations[state])
	track.Priority = Enum.AnimationPriority.Movement
	track.Looped = true
	tracks[state] = track
	return track
end

local function play(state: string?)
	if state == current then
		return
	end
	if current and tracks[current] then
		tracks[current]:Stop(0.15)
	end
	current = state
	if state then
		local t = trackFor(state)
		if t then
			t:Play(0.15)
		end
	end
end

local function desiredState(): string?
	if not hasPossession() then
		return nil
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return "idle"
	end
	local vel = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z)
	local speed = vel.Magnitude
	if speed > 2 then
		local dir = vel.Unit
		-- Sharp change of direction while running = a "turn" dribble.
		if lastMoveDir.Magnitude > 0 and dir:Dot(lastMoveDir) < 0.35 then
			turnUntil = os.clock() + 0.35
		end
		lastMoveDir = dir
	end
	if os.clock() < turnUntil then
		return "turn"
	end
	if speed <= 2 then
		return "idle"
	end
	if speed > Config.Movement.Walk + 2 then
		return "sprint"
	end
	return "jog"
end

function DribbleAnimator.Init()
	RunService.Heartbeat:Connect(function()
		play(desiredState())
	end)
	player.CharacterAdded:Connect(function()
		table.clear(tracks)
		current = nil
		lastMoveDir = Vector3.zero
		turnUntil = 0
	end)
end

return DribbleAnimator
