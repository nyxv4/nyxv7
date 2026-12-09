-- Shared remote definitions. The server creates the folder; the client waits for it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

Remotes.Definitions = {
	GetPlayerData = { Class = "RemoteFunction" },
	SetTutorial = { Class = "RemoteEvent" },
	TutorialProgress = { Class = "RemoteEvent" },
	StartMatch = { Class = "RemoteFunction" },
	LeaveMatch = { Class = "RemoteEvent" },
	KickBall = { Class = "RemoteEvent" },
	MatchState = { Class = "RemoteEvent" },
	Notify = { Class = "RemoteEvent" },
	RequestQueue = { Class = "RemoteFunction" },
	StartDuelAI = { Class = "RemoteFunction" },
	LeaveQueue = { Class = "RemoteEvent" },
	PenaltyStart = { Class = "RemoteFunction" },
	PenaltyAction = { Class = "RemoteEvent" },
	PenaltyState = { Class = "RemoteEvent" },
	-- Phase 1: unified gameplay input + saved keybinds
	Action = { Class = "RemoteEvent" },
	SetKeybinds = { Class = "RemoteEvent" },
	-- Phase 2: rating card reveal + position choice
	CardReveal = { Class = "RemoteEvent" },
	SetPosition = { Class = "RemoteEvent" },
	-- Phase 3: training drills
	Training = { Class = "RemoteFunction" },
	TrainingAction = { Class = "RemoteEvent" },
	-- Phase 4: skill loadout
	EquipSkills = { Class = "RemoteFunction" },
	-- Phase 5: cosmetics equip
	EquipCosmetic = { Class = "RemoteEvent" },
	-- Phase 5: battle pass claims
	ClaimBPReward = { Class = "RemoteFunction" },
	-- Phase 6: quests, replays, private matches
	ClaimQuest = { Class = "RemoteFunction" },
	GoalReplay = { Class = "RemoteEvent" },
	CreatePrivate = { Class = "RemoteFunction" },
	JoinPrivate = { Class = "RemoteFunction" },
	QuestState = { Class = "RemoteFunction" },
}

local folder
if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for name, def in pairs(Remotes.Definitions) do
		local remote = Instance.new(def.Class)
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes", 20)
	if not folder then
		-- No server (e.g. Studio client-only test): build local stand-ins so
		-- the menu can still run on fallback data instead of hanging forever.
		warn("[Remotes] Server folder missing; using local stand-ins")
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		for name, def in pairs(Remotes.Definitions) do
			local remote = Instance.new(def.Class)
			remote.Name = name
			remote.Parent = folder
		end
		folder.Parent = ReplicatedStorage
	end
end

Remotes.Folder = folder

function Remotes.Get(name)
	return Remotes.Folder:WaitForChild(name)
end

return Remotes
