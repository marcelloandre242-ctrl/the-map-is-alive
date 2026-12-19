--!strict
-- CorruptionFXController (cliente): a corrupção parece VIVA, só perto da câmera e só visualmente (estado = servidor).
-- • Veios (CorruptVein): pulso que viaja do núcleo para fora.  • Raízes vivas (CorruptRoot): ondulação lenta.
-- • Casulos (CorruptPod): expandem/contraem.  • Fendas (CorruptFissure): energia pulsando.  • Árvores infectadas: tremores.
-- • Reage ao Stage do setor (Weakening/Dormant/VeinsFading/...) com transições suaves; onda dourada na purificação.
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local FX = require(script.Parent.FXController) :: any
local Settings = require(script.Parent.ClientSettings)

local M = {}
local RANGE = 150
local VEIN_A = Color3.fromRGB(110, 28, 160)
local VEIN_B = Color3.fromRGB(230, 90, 255)

type Item = { kind: string, inst: Instance, patch: Instance?, center: Vector3, pos: Vector3, base: CFrame?, size: Vector3?, seed: number, fade: number }
local items: { [Instance]: Item } = {}

local function patchOf(inst: Instance): Instance?
	local p = inst.Parent
	while p and p ~= workspace do
		if p:GetAttribute("Stage") ~= nil then return p end
		p = p.Parent
	end
	return nil
end

local function posOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	return nil
end

local function add(kind: string, inst: Instance)
	if items[inst] then return end
	local pos = posOf(inst)
	if not pos then return end
	local patch = patchOf(inst)
	local center = patch and patch:GetAttribute("Center") or pos
	local it: Item = { kind = kind, inst = inst, patch = patch, center = center :: Vector3, pos = pos, base = nil, size = nil, seed = math.random() * 100, fade = 1 }
	if inst:IsA("Model") then it.base = inst:GetPivot() end
	if kind == "pod" then
		local bulb = inst:FindFirstChild("Bulb")
		if bulb and bulb:IsA("BasePart") then it.size = bulb.Size end
	end
	items[inst] = it
end

local TAGS = { CorruptVein = "vein", CorruptRoot = "root", CorruptPod = "pod", CorruptFissure = "fissure", InfectedTree = "tree" }

-- intensidade de vida por etapa (1 = pulsando, 0 = parado)
local STAGE_LIFE = { Corrupted = 1, Weakening = 0.45, Dormant = 0.12, VeinsFading = 0, MistClearing = 0, Restoring = 0, Blooming = 0, Purified = 0 }

local function update(now: number, dt: number, cam: Vector3)
	local reduce = (Settings.Values :: any).ReduceFX == true
	for inst, it in items do
		if not inst.Parent then
			items[inst] = nil
		elseif (it.pos - cam).Magnitude < RANGE then
			local stage = it.patch and (it.patch:GetAttribute("Stage") :: string?) or "Corrupted"
			local life = STAGE_LIFE[stage or "Corrupted"] or 1
			if it.kind == "tree" and inst:GetAttribute("Healed") == true then life = 0 end
			if reduce then life *= 0.5 end
			if it.kind == "vein" then
				local p = inst :: BasePart
				if stage == "VeinsFading" or stage == "MistClearing" then
					it.fade = math.max(0, it.fade - dt / 2.5) -- 3) veios se apagam
					p.Transparency = 1 - it.fade * 0.85
				elseif life > 0 and p.Transparency < 1 then
					local d = (Vector3.new(it.pos.X, 0, it.pos.Z) - Vector3.new(it.center.X, 0, it.center.Z)).Magnitude
					local w = 0.5 + 0.5 * math.sin(now * 2.4 * (0.5 + life * 0.5) - d * 0.35)
					p.Color = VEIN_A:Lerp(VEIN_B, w * life)
					p.Transparency = 0.2 + (1 - w) * 0.5 * life + (1 - life) * 0.4
				end
			elseif it.kind == "root" and it.base and life > 0 then
				local a = math.sin(now * 0.9 + it.seed) * 0.035 * life
				local b = math.sin(now * 1.3 + it.seed * 2) * 0.025 * life
				;(inst :: Model):PivotTo(it.base * CFrame.Angles(a, 0, b))
			elseif it.kind == "pod" and it.size then
				local bulb = inst:FindFirstChild("Bulb") :: BasePart?
				if bulb and bulb.Transparency < 1 then
					local shrink = stage == "Corrupted" and 1 or 0.6 -- 1) o núcleo enfraquece
					local k = shrink * (1 + math.sin(now * 2 + it.seed) * 0.12 * life)
					bulb.Size = (it.size :: Vector3) * k
					bulb.Transparency = 0.25 + (1 - life) * 0.5
				end
			elseif it.kind == "fissure" then
				local e = inst:FindFirstChild("Energy") :: BasePart?
				if e and e.Transparency < 1 then
					local w = 0.5 + 0.5 * math.sin(now * 3 + it.seed)
					e.Transparency = (1 - life) * 0.8 + (1 - w) * 0.4 * life
					local l = e:FindFirstChildOfClass("PointLight")
					if l then l.Brightness = (0.4 + w) * life * 1.4 end
				end
			elseif it.kind == "tree" and it.base and life > 0 then
				-- tremor ocasional (uma vez a cada ~8 s, curto)
				local ph = (now + it.seed) % 8
				if ph < 0.6 then
					local s = math.sin(ph * 40) * 0.012 * (1 - ph / 0.6)
					;(inst :: Model):PivotTo(it.base * CFrame.Angles(s, 0, s))
				elseif ph < 0.7 then
					(inst :: Model):PivotTo(it.base)
				end
			end
		end
	end
end

local function purifyWave(d)
	local pos, r, dur = d.Position, d.Radius or 40, d.Duration or 7
	if typeof(pos) ~= "Vector3" then return end
	local gold = Color3.fromRGB(255, 226, 120)
	local green = Color3.fromRGB(150, 255, 160)
	-- anéis que se expandem do centro enquanto o terreno volta a ser grama
	for i = 0, 3 do
		task.delay(i * dur / 4, function()
			FX.Ring(pos, i % 2 == 0 and gold or green, r * (0.4 + i * 0.2), dur / 3)
			if not (Settings.Values :: any).ReduceFX then FX.Burst(pos + Vector3.new(0, 2, 0), green, 10, 12) end
		end)
	end
end

local started = false
function M.Start()
	if started then return end
	started = true
	for tag, kind in TAGS do
		for _, i in CollectionService:GetTagged(tag) do add(kind, i) end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(i) add(kind, i) end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(i) items[i] = nil end)
	end
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, d)
		if kind == "PurifyWave" and type(d) == "table" then pcall(purifyWave, d) end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / 20 then return end -- 20 Hz basta para pulsos lentos
		local step = acc
		acc = 0
		local ok, err = pcall(update, os.clock(), step, workspace.CurrentCamera.CFrame.Position)
		if not ok then warn("[CorruptionFX] " .. tostring(err)) end
	end)
end

return M
