--!strict
-- WorldDetailController (cliente): movimento decorativo + qualidade gráfica.
--  * WindBanner: bandeiras/roupas balançam presas pela borda de cima (vento mais forte nas Highlands).
--  * FloatingCrystal: flutua e gira.
--  Só anima o que está a menos de 180 studs da câmera, a 30 Hz; tudo local (nada replica).
--  * Qualidade (Settings.Graphics): Low = sem sombras globais, sem vegetação rasteira;
--    Medium = sombras, sem detalhes extras distantes; High/Auto conforme o aparelho.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Settings = require(script.Parent.ClientSettings)

local M = {}

type Item = { part: BasePart, base: CFrame, kind: string, seed: number }
local items: { [BasePart]: Item } = {}
local RANGE = 180

local function add(kind: string)
	return function(inst: Instance)
		if inst:IsA("BasePart") and not items[inst] and inst:IsDescendantOf(workspace) then
			items[inst] = { part = inst, base = inst.CFrame, kind = kind, seed = (inst.Position.X * 0.37 + inst.Position.Z * 0.19) % 6.28 }
		end
	end
end
local function remove(inst: Instance)
	if inst:IsA("BasePart") then items[inst] = nil end
end

----------------------------------------------------------------------------- qualidade
local hidden: { [Instance]: Instance } = {} -- pasta -> pai original
local stash = Instance.new("Folder")
stash.Name = "TMIA_LowQualityStash"

local function quality(): string
	local g = (Settings.Values :: any).Graphics
	if g == "Low" or g == "Medium" or g == "High" then return g end
	local ok, lvl = pcall(function() return (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel.Value end)
	local v = ok and tonumber(lvl) or 0
	if v == 0 then
		return game:GetService("UserInputService").TouchEnabled and "Low" or "Medium"
	end
	return v <= 3 and "Low" or (v <= 7 and "Medium" or "High")
end

local DETAIL = { "Undergrowth" } -- só decoração sem colisão (BackDetail tem rochas sólidas: não esconder)
local function applyQuality()
	local q = quality()
	M.Level = q
	Lighting.GlobalShadows = q ~= "Low"
	local world = workspace:FindFirstChild("World")
	for _, name in DETAIL do
		local f = (world and world:FindFirstChild(name)) or stash:FindFirstChild(name)
		if f then
			if q == "Low" and f.Parent ~= stash then
				hidden[f] = f.Parent :: Instance
				f.Parent = stash
			elseif q ~= "Low" and f.Parent == stash then
				f.Parent = hidden[f] or world
				hidden[f] = nil
			end
		end
	end
end

----------------------------------------------------------------------------- loop
function M.Start()
	for _, tag in { "WindBanner", "FloatingCrystal" } do
		for _, p in CollectionService:GetTagged(tag) do add(tag)(p) end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add(tag))
		CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
	end
	applyQuality()
	Settings.OnChanged(applyQuality)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / 30 then return end
		acc = 0
		local cam = workspace.CurrentCamera
		if not cam then return end
		local cp = cam.CFrame.Position
		local t = os.clock()
		local reduce = (Settings.Values :: any).ReduceFX == true
		for p, it in items do
			if not p.Parent then
				items[p] = nil
			elseif (it.base.Position - cp).Magnitude < RANGE then
				if it.kind == "WindBanner" then
					local strong = it.base.Position.Z > 380 and 1.6 or 1 -- Highlands ao sul: mais vento
					local amp = (reduce and 0.5 or 1) * strong
					local sway = math.sin(t * 2.1 + it.seed) * 0.22 * amp + math.sin(t * 5.3 + it.seed * 2) * 0.05 * amp
					local half = p.Size.Y / 2
					p.CFrame = it.base * CFrame.new(0, half, 0) * CFrame.Angles(sway, math.sin(t * 1.3 + it.seed) * 0.08 * amp, 0) * CFrame.new(0, -half, 0)
				else
					p.CFrame = it.base * CFrame.new(0, math.sin(t * 1.4 + it.seed) * 0.6, 0) * CFrame.Angles(0, t * 0.6, 0)
				end
			end
		end
	end)
end

return M
