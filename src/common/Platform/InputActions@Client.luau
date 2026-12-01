--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Trove = require(ReplicatedStorage.Packages.Trove)

-- Keys for a directional action: a WASD-style composite of single keys
export type Composite = {
	Up: Enum.KeyCode?,
	Down: Enum.KeyCode?,
	Left: Enum.KeyCode?,
	Right: Enum.KeyCode?,
	Forward: Enum.KeyCode?,
	Backward: Enum.KeyCode?,
}

export type Action = {
	-- Enum.InputActionType.Bool (the default) for a button; Direction1D/2D/3D for axes and sticks
	Type: Enum.InputActionType?,
	-- One binding each: a KeyCode (keyboard, mouse or gamepad) or a Composite
	Keys: { Enum.KeyCode | Composite },
	-- Bool actions only
	Pressed: (() -> ())?,
	Released: (() -> ())?,
	-- Every type: the new state (a boolean, number, Vector2 or Vector3)
	Changed: ((state: any) -> ())?,
}

export type Options = {
	Priority: number?,
	-- Consume the bound keys for lower-priority contexts
	Sink: boolean?,
}

-- The context and each action by its name
export type Actions = { Context: InputContext, [string]: InputAction }

local compositeKeys = { "Up", "Down", "Left", "Right", "Forward", "Backward" }

local function bind(action: InputAction, key: Enum.KeyCode | Composite)
	local binding = Instance.new("InputBinding")
	if typeof(key) == "EnumItem" then
		binding.KeyCode = key :: Enum.KeyCode
	else
		local composite = key :: Composite
		for _, direction in compositeKeys do
			local keyCode = (composite :: any)[direction]
			if keyCode then
				(binding :: any)[direction] = keyCode
			end
		end
	end
	binding.Parent = action
end

local InputActions = {}

-- Creates the context `name` with `actions`, connects their handlers through `trove`, and makes it
-- live under PlayerScripts. Cleaning the trove removes all of it.
function InputActions.Context(
	trove: Trove.Trove,
	name: string,
	actions: { [string]: Action },
	options: Options?
): Actions
	local playerScripts = Players.LocalPlayer:FindFirstChildOfClass("PlayerScripts")
	assert(playerScripts, "InputActions: PlayerScripts not found")
	local context = Instance.new("InputContext")
	context.Name = name
	if options and options.Priority then
		context.Priority = options.Priority
	end
	if options and options.Sink then
		context.Sink = options.Sink
	end

	local result: Actions = { Context = context } :: any
	for actionName, spec in actions do
		assert(actionName ~= "Context", "InputActions: an action cannot be named Context")
		local action = Instance.new("InputAction")
		action.Name = actionName
		if spec.Type then
			action.Type = spec.Type
		end
		for _, key in spec.Keys do
			bind(action, key)
		end
		action.Parent = context
		local pressed, released, changed = spec.Pressed, spec.Released, spec.Changed
		if pressed then
			trove:Connect(action.Pressed, function()
				pressed()
			end)
		end
		if released then
			trove:Connect(action.Released, function()
				released()
			end)
		end
		if changed then
			trove:Connect(action.StateChanged, function(state: any)
				changed(state)
			end)
		end
		result[actionName] = action
	end

	-- actions receive input only inside the DataModel and outside the Starter containers
	context.Parent = playerScripts
	trove:Add(context)
	return result
end

-- Lets `button` (a touch button in a screen) drive `action`. Returns a function that unbinds it;
-- in a Vide screen, pass it to Vide.cleanup.
function InputActions.Button(action: InputAction, button: GuiButton): () -> ()
	local binding = Instance.new("InputBinding")
	binding.Name = button.Name
	binding.UIButton = button
	binding.Parent = action
	return function()
		binding:Destroy()
	end
end

local gamepadInputs: { [Enum.UserInputType]: boolean } = {
	[Enum.UserInputType.Gamepad1] = true,
	[Enum.UserInputType.Gamepad2] = true,
	[Enum.UserInputType.Gamepad3] = true,
	[Enum.UserInputType.Gamepad4] = true,
	[Enum.UserInputType.Gamepad5] = true,
	[Enum.UserInputType.Gamepad6] = true,
	[Enum.UserInputType.Gamepad7] = true,
	[Enum.UserInputType.Gamepad8] = true,
}

local pointerOrKeyboardInputs: { [Enum.UserInputType]: boolean } = {
	[Enum.UserInputType.Keyboard] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
	[Enum.UserInputType.MouseWheel] = true,
}

local function preferredForInputType(inputType: Enum.UserInputType): Enum.PreferredInput?
	if gamepadInputs[inputType] then
		return Enum.PreferredInput.Gamepad
	end
	if inputType == Enum.UserInputType.Touch then
		return Enum.PreferredInput.Touch
	end
	if pointerOrKeyboardInputs[inputType] then
		return Enum.PreferredInput.KeyboardAndMouse
	end
	return nil
end

-- Calls `callback` with the player's preferred device now and whenever it changes. Returns a
-- function that stops observing.
function InputActions.ObserveDevice(callback: (device: Enum.PreferredInput) -> ()): () -> ()
	local initial = UserInputService.PreferredInput
	local okLast, lastType = pcall(function()
		return UserInputService:GetLastInputType()
	end)
	if okLast and gamepadInputs[lastType] then
		initial = Enum.PreferredInput.Gamepad
	end
	local current: Enum.PreferredInput = initial
	local function report(nextDevice: Enum.PreferredInput)
		if nextDevice == current then
			return
		end
		current = nextDevice
		callback(nextDevice)
	end
	local preferredConnection = UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		report(UserInputService.PreferredInput)
	end)
	local lastInputConnection = UserInputService.LastInputTypeChanged:Connect(function(inputType)
		local mapped = preferredForInputType(inputType)
		if mapped ~= nil then
			report(mapped)
		end
	end)
	local beganConnection = UserInputService.InputBegan:Connect(function(input)
		if gamepadInputs[input.UserInputType] then
			report(Enum.PreferredInput.Gamepad)
		end
	end)
	callback(current)
	return function()
		preferredConnection:Disconnect()
		lastInputConnection:Disconnect()
		beganConnection:Disconnect()
	end
end

return InputActions
