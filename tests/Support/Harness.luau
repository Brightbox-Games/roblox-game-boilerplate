--!strict

local Harness = {}

export type Profile = { [string]: any }

local function bindable(name: string): BindableFunction
	local existing = script:FindFirstChild(name)
	if existing and existing:IsA("BindableFunction") then
		return existing
	end
	local created = Instance.new("BindableFunction")
	created.Name = name
	created.Parent = script
	return created
end

function Harness.Bind(context: any)
	bindable("Join").OnInvoke = function(profile: Profile?): Player
		return context.Join(profile)
	end
	bindable("Leave").OnInvoke = function(player: Player)
		context.Leave(player)
	end
	script:SetAttribute("Bound", true)
end

local function invoke(name: string, ...: any): any
	assert(
		script:GetAttribute("Bound"),
		`Harness.{name} needs a ree harness that called Harness.Bind(context)`
	)
	return bindable(name):Invoke(...)
end

function Harness.Join(profile: Profile?): Player
	return invoke("Join", profile)
end

function Harness.Leave(player: Player)
	invoke("Leave", player)
end

return Harness
