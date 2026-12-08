-- Client bootstrap.
local Controllers = script.Parent

local UIController = require(Controllers.UIController)
local ControlsController = require(Controllers.ControlsController)
local TutorialController = require(Controllers.TutorialController)
local PenaltyController = require(Controllers.PenaltyController)
local DribbleAnimator = require(Controllers.DribbleAnimator)

ControlsController.Init()
PenaltyController.Init()
DribbleAnimator.Init()
UIController.Init(TutorialController)

print("[FootballGame] Client ready")
