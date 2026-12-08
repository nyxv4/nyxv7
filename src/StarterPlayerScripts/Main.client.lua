-- Client bootstrap.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent

local UIController = require(Controllers.UIController)
local ControlsController = require(Controllers.ControlsController)
local TutorialController = require(Controllers.TutorialController)
local PenaltyController = require(Controllers.PenaltyController)
local DribbleAnimator = require(Controllers.DribbleAnimator)
local PlayerCard = require(Controllers.PlayerCard)
local Remotes = require(ReplicatedStorage.RemoteDefs)

ControlsController.ActionHook = TutorialController.NoteAction
ControlsController.Init()
PenaltyController.Init()
DribbleAnimator.Init()
UIController.Init(TutorialController)

Remotes.Get("CardReveal").OnClientEvent:Connect(function(data)
	if type(data) == "table" and data.OVR then
		PlayerCard.reveal(data)
	end
end)

print("[FootballGame] Client ready")
