--!strict
-- GiantStateController (RPG, 2026-11-09): painel pequeno com o estado do gigante (humor + corrupção 0-100%), intensidade
-- da corrupção no corpo (tumores pulsando, esporos) e reação à purificação. Só lê GameState (servidor manda).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local B = require(ReplicatedStorage.Shared.BalanceConfig)
local Settings = require(script.Parent.ClientSettings) :: any

local M = {}
local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local BODY = Enum.Font.GothamMedium
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local MOOD_COLOR = {
	Sereno = Color3.fromRGB(120, 220, 150), Preocupado = Color3.fromRGB(240, 210, 90),
	Irritado = Color3.fromRGB(245, 140, 60), Furioso = Color3.fromRGB(235, 60, 70),
}

local function new(class: string, props: { [string]: any }, children: { Instance }?): any
	local i = Instance.new(class)
	for k, v in props do if k ~= "Parent" then (i :: any)[k] = v end end
	for _, c in children or {} do c.Parent = i end
	if props.Parent then i.Parent = props.Parent end
	return i
end

function M.Start()
	local gs = Remotes.State()
	local gui = new("ScreenGui", { Name = "TMIA_Giant", ResetOnSpawn = false, DisplayOrder = 5, Parent = player:WaitForChild("PlayerGui") })
	local panel = new("Frame", { Name = "GiantPanel", Position = UDim2.fromOffset(10, IS_TOUCH and 290 or 272), Size = UDim2.fromOffset(210, 52), BackgroundColor3 = Color3.fromRGB(26, 22, 34), BackgroundTransparency = 0.2, Parent = gui }, {
		new("UICorner", { CornerRadius = UDim.new(0, 10) }), new("UIStroke", { Color = Color3.fromRGB(150, 110, 200), Thickness = 1.5 }),
	})
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 4), Size = UDim2.fromOffset(80, 20), Font = FONT, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(220, 200, 255), Text = "GIGANTE", Parent = panel })
	local moodText = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), Size = UDim2.fromOffset(110, 20), Font = FONT, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = MOOD_COLOR.Sereno, Text = "Sereno", Parent = panel })
	local track = new("Frame", { Position = UDim2.fromOffset(10, 28), Size = UDim2.new(1, -20, 0, 16), BackgroundColor3 = Color3.fromRGB(12, 10, 18), Parent = panel }, { new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
	local fill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = MOOD_COLOR.Furioso, Parent = track }, { new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
	local pctText = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = BODY, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), Text = "", ZIndex = 3, Parent = track })

	local function refresh()
		local c = gs:GetAttribute("GiantCorruption")
		if type(c) ~= "number" then return end
		local mood = gs:GetAttribute("GiantMood")
		if type(mood) ~= "string" then mood = B.GiantMood(c) end
		local col = MOOD_COLOR[mood] or MOOD_COLOR.Sereno
		moodText.Text = mood
		moodText.TextColor3 = col
		pctText.Text = "CORRUPÇÃO " .. math.floor(c + 0.5) .. "%"
		TweenService:Create(fill, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(math.clamp(c / 100, 0.02, 1), 1), BackgroundColor3 = col }):Play()
	end
	gs:GetAttributeChangedSignal("GiantCorruption"):Connect(refresh)
	gs:GetAttributeChangedSignal("GiantMood"):Connect(refresh)
	refresh()

	-- reação à purificação: painel brilha e mostra a queda
	Remotes.Get("FX").OnClientEvent:Connect(function(kind: string, d: any)
		if kind ~= "GiantRelief" or type(d) ~= "table" then return end
		local drop = type(d.Drop) == "number" and d.Drop or 0
		local f = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(1, 6, 0, 14), Size = UDim2.fromOffset(90, 24), Font = FONT, TextScaled = true, TextColor3 = MOOD_COLOR.Sereno, Text = "-" .. math.max(1, math.floor(drop + 0.5)) .. "%", Parent = panel })
		TweenService:Create(f, TweenInfo.new(2, Enum.EasingStyle.Quad), { Position = UDim2.new(1, 6, 0, -20), TextTransparency = 1 }):Play()
		task.delay(2.1, function() f:Destroy() end)
		local s = panel:FindFirstChildOfClass("UIStroke")
		if s then
			s.Color = MOOD_COLOR.Sereno
			s.Thickness = 3
			TweenService:Create(s, TweenInfo.new(2.5), { Color = Color3.fromRGB(150, 110, 200), Thickness = 1.5 }):Play()
		end
	end)

	-- corpo: tumores brilham/pulsam e soltam esporos conforme a corrupção (ilha ainda não curada)
	local world = workspace:WaitForChild("World", 30)
	local bc = world and world:WaitForChild("BodyCorruption", 30)
	if not bc then return end
	type Glow = { part: BasePart, island: string, base: number }
	local glows: { Glow } = {}
	local emitters: { { em: ParticleEmitter, island: string, part: BasePart } } = {}
	-- StreamingEnabled: peças chegam depois; registra na chegada e descarta as que saíram
	local seen: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local function register(p: Instance)
		local folder = p.Parent
		if seen[p] or not folder or folder.Parent ~= bc then return end
		seen[p] = true
		do
			if p:IsA("BasePart") and p.Name == "BodyTumorGlow" then
				table.insert(glows, { part = p, island = folder.Name, base = p.Transparency })
			elseif p:IsA("BasePart") and p.Name == "BodyTumor" then
				local em = new("ParticleEmitter", {
					Name = "GiantSpores", Rate = 0, Lifetime = NumberRange.new(3, 5), Speed = NumberRange.new(2, 5), SpreadAngle = Vector2.new(35, 35),
					Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) }),
					Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
					Color = ColorSequence.new(Color3.fromRGB(190, 80, 255)), LightEmission = 0.6, Acceleration = Vector3.new(0, 1.5, 0), Parent = p,
				})
				table.insert(emitters, { em = em, island = folder.Name, part = p })
			end
		end
	end
	for _, d in bc:GetDescendants() do register(d) end
	bc.DescendantAdded:Connect(register)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then return end -- 10 Hz basta
		acc = 0
		local c = gs:GetAttribute("GiantCorruption")
		local k = (type(c) == "number" and c or 100) / 100
		local reduce = Settings.Values and Settings.Values.ReduceFX
		local now = os.clock()
		local bpm = 0.6 + k * 1.6 -- mais rápido quando furioso
		local pulse = math.sin(now * bpm * math.pi * 2) * 0.5 + 0.5
		for i = #glows, 1, -1 do
			if not glows[i].part.Parent then seen[glows[i].part] = nil table.remove(glows, i) end
		end
		for i = #emitters, 1, -1 do
			if not emitters[i].part.Parent then
				seen[emitters[i].part] = nil
				emitters[i].em:Destroy()
				table.remove(emitters, i)
			end
		end
		for _, g in glows do
			local p = g.part
			if p.Parent and p.Transparency < 0.99 then
				local pct = gs:GetAttribute("Purify_" .. g.island)
				local active = not (type(pct) == "number" and pct >= 100)
				if active then p.Transparency = math.clamp(0.75 - k * 0.55 - pulse * 0.2 * k, 0, 0.95) end
			end
		end
		for _, e in emitters do
			local pct = gs:GetAttribute("Purify_" .. e.island)
			local active = e.part.Parent ~= nil and e.part.Transparency < 0.99 and not (type(pct) == "number" and pct >= 100)
			local rate = (active and not reduce) and (k * 6) or 0
			if e.em.Rate ~= rate then e.em.Rate = rate end
		end
	end)
end

return M
