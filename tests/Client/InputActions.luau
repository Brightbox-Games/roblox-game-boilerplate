--!strict

-- Platform/InputActions: contexts built from a table, driven through scriptable bindings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local function check(label: string, passed: boolean)
	print(if passed then `PASS {label}` else `FAIL {label}`)
end

-- Fires `state` at `action` through a scriptable binding, as a key or stick would
local function drive(action: InputAction, state: any)
	local binding = Instance.new("InputBinding")
	binding.Type = Enum.InputBindingType.Scriptable
	binding.Parent = action
	binding:Fire(state)
	binding:Destroy()
	task.wait()
end

return function(_context: any)
	local Trove = require(ReplicatedStorage.Packages.Trove)
	local InputActions = require(StarterPlayer.StarterPlayerScripts.Platform.InputActions)
	local trove = Trove.new()

	local presses, releases = 0, 0
	local changes: { any } = {}
	local actions = InputActions.Context(trove, "Test", {
		Jump = {
			Keys = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA },
			Pressed = function()
				presses += 1
			end,
			Released = function()
				releases += 1
			end,
		},
		Move = {
			Type = Enum.InputActionType.Direction2D,
			Keys = {
				{ Up = Enum.KeyCode.W, Down = Enum.KeyCode.S, Left = Enum.KeyCode.A, Right = Enum.KeyCode.D },
				Enum.KeyCode.Thumbstick1,
			},
			Changed = function(direction: any)
				table.insert(changes, direction)
			end,
		},
	}, { Priority = 10, Sink = true })

	local playerScripts = Players.LocalPlayer:FindFirstChildOfClass("PlayerScripts")
	local context = actions.Context
	check("context lives under PlayerScripts", context.Parent == playerScripts and context.Name == "Test")
	check("context takes its options", context.Priority == 10 and context.Sink == true)
	local jumpBindings = actions.Jump:GetChildren()
	check(
		"one binding per key",
		#jumpBindings == 2
			and (jumpBindings[1] :: InputBinding).KeyCode == Enum.KeyCode.Space
			and (jumpBindings[2] :: InputBinding).KeyCode == Enum.KeyCode.ButtonA
	)
	local composite = actions.Move:GetChildren()[1] :: InputBinding
	check(
		"a composite binds its directions",
		actions.Move.Type == Enum.InputActionType.Direction2D
			and composite.Up == Enum.KeyCode.W
			and composite.Right == Enum.KeyCode.D
	)

	drive(actions.Jump, true)
	drive(actions.Jump, false)
	check("Pressed and Released run", presses == 1 and releases == 1)
	drive(actions.Move, Vector2.new(1, 0))
	check("Changed gets the direction", changes[1] == Vector2.new(1, 0))

	context.Enabled = false
	drive(actions.Jump, true)
	check("a disabled context fires nothing", presses == 1)
	context.Enabled = true

	local button = Instance.new("TextButton")
	local unbind = InputActions.Button(actions.Jump, button)
	local touch = actions.Jump:FindFirstChild(button.Name) :: InputBinding?
	check("Button binds a touch button", touch ~= nil and touch.UIButton == button)
	unbind()
	check("Button's stop unbinds it", touch ~= nil and touch.Parent == nil)

	local devices: { Enum.PreferredInput } = {}
	local stop = InputActions.ObserveDevice(function(device)
		table.insert(devices, device)
	end)
	check("ObserveDevice reports the device at once", #devices == 1 and typeof(devices[1]) == "EnumItem")
	stop()

	local named = pcall(InputActions.Context, trove, "Bad", { Context = { Keys = {} } }, nil)
	check("an action cannot be named Context", not named)

	trove:Clean()
	check("cleaning the trove removes the context", context.Parent == nil)
	drive(actions.Jump, true)
	check("handlers stop with the trove", presses == 1)
	print("@done")
end
