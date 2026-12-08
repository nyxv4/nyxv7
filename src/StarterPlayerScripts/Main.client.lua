-- Client bootstrap.
local Controllers = script.Parent

local UIController = require(Controllers.UIController)
local KickController = require(Controllers.KickController)
local TutorialController = require(Controllers.TutorialController)
local PenaltyController = require(Controllers.PenaltyController)

KickController.Init()
PenaltyController.Init()
UIController.Init(TutorialController)

print("[FootballGame] Client ready")
