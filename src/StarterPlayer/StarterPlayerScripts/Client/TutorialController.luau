--!nonstrict
-- TutorialController: mostra os passos do tutorial contextual decididos pelo servidor (sem janelas bloqueantes).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local M = {}
local player = Players.LocalPlayer
local UI
local beacon: BillboardGui? = nil
local highlight: Highlight? = nil

local TURQ = Color3.fromRGB(70, 228, 215)
local GOLD = Color3.fromRGB(255, 210, 90)

local function tutorialCrystal(): Model?
	for _, m in CollectionService:GetTagged("CrystalDeposit") do
		if m:GetAttribute("Kind") == "Tutorial" then return m end
	end
	return nil
end

local function clearBeacon()
	if beacon then beacon:Destroy() beacon = nil end
	if highlight then highlight:Destroy() highlight = nil end
end

local function showBeacon()
	clearBeacon()
	local m = tutorialCrystal()
	if not m or not m.PrimaryPart then return end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(200, 60)
	bb.StudsOffset = Vector3.new(0, 7, 0)
	bb.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = GOLD
	t.Text = "GLOWING CRYSTAL\n▼"
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Parent = t
	t.Parent = bb
	bb.Adornee = m.PrimaryPart
	bb.Parent = player:WaitForChild("PlayerGui")
	beacon = bb
	local h = Instance.new("Highlight")
	h.FillColor = GOLD
	h.FillTransparency = 0.6
	h.OutlineColor = Color3.new(1, 1, 1)
	h.Adornee = m
	h.Parent = m
	highlight = h
end

local STEPS = {
	Welcome = function()
		UI.Banner("WELCOME BACK, EXPLORER!", TURQ, 3)
		UI.SetObjectiveOverride(nil)
	end,
	Explore = function()
		UI.Banner("EXPLORE THE ISLAND!", TURQ, 3)
		UI.SetObjectiveOverride("Walk around the Sleeping Village. Something feels... odd.")
		UI.ShowSkip(true)
	end,
	Crystal = function()
		UI.Banner("COLLECT THE GLOWING CRYSTAL!", Color3.fromRGB(255, 210, 90), 3)
		UI.SetObjectiveOverride("Mine the GLOWING CRYSTAL in the plaza (press E / tap the button).")
		showBeacon()
	end,
	Reacted = function()
		clearBeacon()
		UI.Banner("...DID THE GROUND JUST MOVE?", Color3.fromRGB(190, 150, 255), 2.5)
		UI.SetObjectiveOverride("Look at the mountain to the north...")
	end,
	Reveal = function()
		clearBeacon()
		UI.Banner("WAIT... THE ISLAND IS ALIVE?!", Color3.fromRGB(255, 120, 150), 4)
		UI.SetObjectiveOverride("The mountain opened its eye. It's watching YOU.")
	end,
	Choice = function()
		UI.SetObjectiveOverride("Choose: CALM the creature or WAKE IT UP!")
	end,
	Free = function()
		clearBeacon()
		UI.ShowSkip(false)
		UI.HideChoice()
		UI.SetObjectiveOverride(nil)
		UI.Notify("Tip: the higher the AWAKENING bar, the more it sneezes - and the bigger the rewards!", "info", 6)
	end,
}

function M.Start(uiController)
	UI = uiController
	Remotes.Get("Tutorial").OnClientEvent:Connect(function(step)
		local f = STEPS[step]
		if f then f() end
	end)
	-- o prompt do cristal do tutorial some localmente depois de usado
	local function refreshPrompt()
		local m = tutorialCrystal()
		local pr = m and m.PrimaryPart and m.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
		if pr then pr.Enabled = not player:GetAttribute("TutorialCrystalDone") end
	end
	player:GetAttributeChangedSignal("TutorialCrystalDone"):Connect(function()
		refreshPrompt()
		clearBeacon()
	end)
	task.delay(3, refreshPrompt)
end

return M
