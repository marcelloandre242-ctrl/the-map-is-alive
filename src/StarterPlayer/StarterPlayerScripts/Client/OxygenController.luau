--!strict
-- OxygenController (Fase 7, cliente): barra de oxigênio (só aparece debaixo d'água / enchendo), tom azulado quando a
-- CÂMERA está submersa, e correnteza da borda (atributo "Current" vindo do servidor) empurrando o personagem de volta.
-- Valores autoritativos (Oxygen, Underwater) são do WaterService; aqui é só apresentação + empurrão local.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local M = {}
local player = Players.LocalPlayer

local function build(): (Frame, Frame)
	local pg = player:WaitForChild("PlayerGui")
	local sg = Instance.new("ScreenGui")
	sg.Name = "TMIA_Oxygen"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.Parent = pg
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.new(0.5, 0, 1, -150)
	holder.Size = UDim2.fromOffset(260, 40)
	holder.BackgroundColor3 = Color3.fromRGB(20, 40, 70)
	holder.BackgroundTransparency = 0.25
	holder.Visible = false
	holder.Parent = sg
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = holder
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(10, 2)
	label.Size = UDim2.new(1, -20, 0, 16)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(220, 245, 255)
	label.Text = "OXYGEN"
	label.Parent = holder
	local bg = Instance.new("Frame")
	bg.Position = UDim2.fromOffset(10, 21)
	bg.Size = UDim2.new(1, -20, 0, 12)
	bg.BackgroundColor3 = Color3.fromRGB(10, 20, 35)
	bg.Parent = holder
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 6)
	c2.Parent = bg
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(110, 210, 255)
	fill.Parent = bg
	local c3 = Instance.new("UICorner")
	c3.CornerRadius = UDim.new(0, 6)
	c3.Parent = fill
	return holder, fill
end

local function cameraUnderwater(cam: Camera): boolean
	local p = cam.CFrame.Position
	local min = Vector3.new(math.floor(p.X / 4) * 4, math.floor(p.Y / 4) * 4, math.floor(p.Z / 4) * 4)
	local ok, mats, occ = pcall(function()
		return workspace.Terrain:ReadVoxels(Region3.new(min, min + Vector3.new(4, 4, 4)), 4)
	end)
	if not ok then return false end
	return (mats :: any)[1][1][1] == Enum.Material.Water and p.Y < min.Y + 4 * (occ :: any)[1][1][1]
end

function M.Start()
	local holder, fill = build()
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "TMIA_Underwater"
	cc.Enabled = false
	cc.TintColor = Color3.fromRGB(150, 200, 255)
	cc.Saturation = -0.15
	cc.Contrast = 0.05
	local acc = 0
	local camUnder = false
	RunService.Heartbeat:Connect(function(dt)
		local oxy = (player:GetAttribute("Oxygen") or 100) :: number
		local under = player:GetAttribute("Underwater") == true
		holder.Visible = under or oxy < 99
		if holder.Visible then
			fill.Size = UDim2.fromScale(math.clamp(oxy / 100, 0, 1), 1)
			fill.BackgroundColor3 = oxy > 35 and Color3.fromRGB(110, 210, 255) or Color3.fromRGB(255, 90 + math.abs(math.sin(os.clock() * 6)) * 80, 90)
		end
		-- tom da câmera (checado a 5 Hz)
		acc += dt
		local cam = workspace.CurrentCamera
		if acc >= 0.2 and cam then
			acc = 0
			local now = cameraUnderwater(cam)
			if now ~= camUnder then
				camUnder = now
				if cc.Parent ~= cam then cc.Parent = cam end
				cc.Enabled = now
			end
		end
		-- correnteza da borda: empurra de volta (só enquanto o servidor indicar)
		local cur = player:GetAttribute("Current")
		if typeof(cur) == "Vector3" then
			local ch = player.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local v = root.AssemblyLinearVelocity
				local along = v:Dot(cur)
				if along < 14 then root.AssemblyLinearVelocity = v + cur * math.min(40 * dt, 14 - along) end
			end
		end
	end)
	_ = TweenService
end

return M
