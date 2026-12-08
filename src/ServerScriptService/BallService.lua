-- The match ball: physics, kicking and touch attribution.
local BallService = {}

local Config = require(game.ReplicatedStorage.Config)

local ball

function BallService.Init(parent)
	if ball then
		return ball
	end
	ball = Instance.new("Part")
	ball.Name = "Ball"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(2.2, 2.2, 2.2)
	ball.Color = Color3.fromRGB(245, 245, 245)
	ball.Material = Enum.Material.SmoothPlastic
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.72, 0.4, 0.25)
	ball.Parent = parent
	BallService.ResetTo(Vector3.new(0, 3, 0))
	return ball
end

function BallService.GetBall()
	return ball
end

function BallService.ResetTo(position)
	if not ball then
		return
	end
	ball.CFrame = CFrame.new(position)
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	ball:SetAttribute("PossessionTeam", "")
	ball:SetAttribute("LastKickerUserId", 0)
	ball:SetAttribute("LastKickTime", 0)
end

-- direction: Vector3 (normalized internally). info: { UserId, Team, IsBot }
function BallService.Kick(direction, power, info)
	if not ball then
		return
	end
	local dir = direction
	if typeof(dir) ~= "Vector3" or dir.Magnitude < 0.01 then
		dir = Vector3.new(0, 0, 1)
	else
		dir = dir.Unit
	end

	local vel = dir * power + Vector3.new(0, power * 0.1, 0)
	ball.AssemblyLinearVelocity = vel
	ball.AssemblyAngularVelocity = Vector3.new(
		math.random(-30, 30), math.random(-30, 30), math.random(-30, 30)
	)

	if info then
		ball:SetAttribute("LastKickerUserId", info.UserId or 0)
		ball:SetAttribute("LastKickerTeam", info.Team or "")
	end
	ball:SetAttribute("LastKickTime", os.clock())
end

return BallService
