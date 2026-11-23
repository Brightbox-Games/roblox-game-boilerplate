--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Iris = require(ReplicatedStorage.Packages.Iris)
local Trove = require(ReplicatedStorage.Packages.Trove)
local PlayerData = require(ReplicatedStorage.Core.Data.PlayerData)
local isAdmin = require(ReplicatedStorage.Core.Access.IsAdmin)
local InputActions = require(script.Parent.Parent.Parent.Platform.InputActions)

local DebugController = { Name = "DebugController" }

local trove = Trove.new()
local hasStarted = false

function DebugController.Start(_self: any)
	if not isAdmin(Players.LocalPlayer) then
		return
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		warn("[DebugController] PlayerGui not found; debug UI disabled")
		return
	end
	hasStarted = true
	Iris.Init(playerGui, nil, false)

	local isOpen = Iris.State(false)
	local showDemo = Iris.State(false)
	local frameTime = 0

	trove:Connect(RunService.RenderStepped, function(dt: number)
		frameTime = dt
	end)
	InputActions.Context(trove, "DebugInput", {
		Toggle = {
			Keys = { Enum.KeyCode.F3 },
			Pressed = function()
				isOpen:set(not isOpen:get())
			end,
		},
	})

	local stopIris = Iris:Connect(function()
		if isOpen:get() then
			Iris.Window({ "Debug" }, { isOpened = isOpen })
			Iris.Text({ `FPS: {if frameTime > 0 then math.round(1 / frameTime) else 0}` })
			Iris.Text({ `Cash: {PlayerData.Client.Cash.Get()}` })
			Iris.Checkbox({ "Show Iris demo" }, { isChecked = showDemo })
			Iris.End()
		end
		if showDemo:get() then
			Iris.ShowDemoWindow()
		end
	end)
	trove:Add(function()
		stopIris()
	end)
end

function DebugController.Destroy(_self: any)
	trove:Clean()
	if hasStarted then
		Iris.Shutdown()
		hasStarted = false
	end
end

return DebugController
