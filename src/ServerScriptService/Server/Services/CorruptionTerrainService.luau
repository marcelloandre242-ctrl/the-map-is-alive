--!strict
-- CorruptionTerrainService (servidor): purificação PROGRESSIVA do solo corrompido (workspace.World.CorruptionLayer,
-- criado em edit-time pelo CorruptionTerrainBuilder). Estado autoritativo = santuários/flags já persistidos pela equipe
-- (IslandPurificationService/CampaignService) — nenhum dado novo salvo.
-- Sequência animada (quando o jogador ativa o santuário), atributo Stage no Folder do setor (o cliente anima cada etapa):
--   1 Weakening (núcleo enfraquece) → 2 Dormant (raízes param) → 3 VeinsFading (veios somem) → 4 MistClearing (névoa
--   dissipa, zonas de atmosfera desligam) → 5 Restoring (terreno volta a ser grama, do centro para fora) →
--   6 Blooming (árvores e vegetação saudável voltam) → 7 música de purificação (MusicController via FX) → 8 Purified.
-- Ao carregar o mundo (ou sem ninguém por perto) aplica o estado final direto, sem animação.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Util = require(script.Parent.Parent.Util)

local Service = {}
local Campaign: any
local T = workspace.Terrain
local CORRUPT_MATS = { Enum.Material.CrackedLava, Enum.Material.Pavement, Enum.Material.Salt, Enum.Material.Sand }
-- o centro cura mais exuberante (grama alta/folhagem); a borda volta à grama comum
local RESTORE = { [5] = Enum.Material.Slate, [4] = Enum.Material.LeafyGrass, [3] = Enum.Material.LeafyGrass, [2] = Enum.Material.Grass, [1] = Enum.Material.Grass } -- 5 = veio no flanco do gigante: volta a ser PELE
local applied: { [Instance]: boolean } = {}

type Blob = { lvl: number, region: Region3, center: Vector3 }

local function folderFor(island: string, sector: number): Folder?
	local L = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("CorruptionLayer")
	local isl = L and L:FindFirstChild(island)
	local f = isl and isl:FindFirstChild(sector == 4 and "Heart" or ("S" .. sector))
	return f and f:IsA("Folder") and f or nil
end

local function blobs(f: Folder): { Blob }
	local out = {}
	for _, b in string.split((f:GetAttribute("Blobs") or "") :: string, ";") do
		local v = string.split(b, ",")
		if #v == 7 then
			local lvl, x, y, z, sx, sz, h = tonumber(v[1]), tonumber(v[2]), tonumber(v[3]), tonumber(v[4]), tonumber(v[5]), tonumber(v[6]), tonumber(v[7])
			if lvl and x and y and z and sx and sz and h then
				local reg = Region3.new(Vector3.new(x - sx / 2, y, z - sz / 2), Vector3.new(x + sx / 2, y + h, z + sz / 2)):ExpandToGrid(4)
				table.insert(out, { lvl = lvl, region = reg, center = Vector3.new(x, y, z) })
			end
		end
	end
	return out
end

local function restoreBlob(b: Blob)
	local to = RESTORE[b.lvl] or Enum.Material.Grass
	for _, m in CORRUPT_MATS do T:ReplaceMaterial(b.region, 4, m, to) end
end

local function zonesOff(f: Folder)
	local z = f:FindFirstChild("Zones")
	if z then for _, p in z:GetChildren() do p:SetAttribute("Purified", true) end end
end

local function geometryOff(f: Folder, emittersOnly: boolean?)
	local g = f:FindFirstChild("Geometry")
	if not g then return end
	for _, d in g:GetDescendants() do
		if d:IsA("ParticleEmitter") or d:IsA("Light") then
			d.Enabled = false
		elseif d:IsA("BasePart") and not emittersOnly then
			d.Transparency = 1
		end
	end
end

local function healTrees(island: string, sector: number)
	for _, t in CollectionService:GetTagged("InfectedTree") do
		if t:GetAttribute("Island") == island and t:GetAttribute("Sector") == sector and t:GetAttribute("Healed") ~= true then
			t:SetAttribute("Healed", true)
			-- malhas novas (VegetationBuilder): esconde a forma corrompida e mostra a saudável guardada.
			-- BaseT/BaseC também mudam, para o HarvestService respeitar a forma certa quando a árvore reaparecer.
			local hf = t:FindFirstChild("HealthyForm")
			if hf then
				for _, p in t:GetChildren() do
					if p:IsA("BasePart") then
						p.Transparency = 1
						p.CanCollide = false
						p:SetAttribute("BaseT", 1)
						p:SetAttribute("BaseC", false)
					end
				end
				local depleted = t:GetAttribute("Depleted") == true
				for _, p in hf:GetChildren() do
					if p:IsA("BasePart") then
						local col = p:GetAttribute("HealthyCollide") == true
						p:SetAttribute("BaseT", 0)
						p:SetAttribute("BaseC", col)
						p.Transparency = depleted and 1 or 0
						p.CanCollide = (not depleted) and col
					end
				end
			end
			for _, bp in t:GetDescendants() do
				if bp:IsA("BasePart") then
					local hc = bp:GetAttribute("HealthyColor")
					if typeof(hc) == "Color3" then bp.Color = hc end
				end
			end
			local inf = t:FindFirstChild("Infection")
			if inf then
				for _, p in inf:GetDescendants() do
					if p:IsA("BasePart") then p.Transparency = 1 end
				end
			end
		end
	end
end

local function stage(f: Folder, s: string)
	f:SetAttribute("Stage", s)
end

local function anyNear(pos: Vector3, r: number): boolean
	for _, p in Players:GetPlayers() do
		local root = Util.Root(p)
		if root and (root.Position - pos).Magnitude < r then return true end
	end
	return false
end

local function finalize(f: Folder, island: string, sector: number)
	for _, b in blobs(f) do restoreBlob(b) end
	geometryOff(f)
	zonesOff(f)
	healTrees(island, sector)
	stage(f, "Purified")
end

local function sequence(f: Folder, island: string, sector: number, hideCorrupt: () -> (), showHealed: () -> ())
	local center = (f:GetAttribute("Center") or Vector3.zero) :: Vector3
	stage(f, "Weakening") -- 1) o núcleo enfraquece (casulos encolhem, pulsação desacelera)
	task.wait(2.5)
	stage(f, "Dormant") -- 2) as raízes param de pulsar
	task.wait(2)
	stage(f, "VeinsFading") -- 3) os veios luminosos se apagam (cliente faz o fade)
	task.wait(3)
	geometryOff(f, true)
	stage(f, "MistClearing") -- 4) névoa/esporos param; a atmosfera local clareia
	zonesOff(f)
	task.wait(2)
	-- 5) o terreno recupera as cores: do coração para a borda, mancha por mancha
	stage(f, "Restoring")
	local list = blobs(f)
	local maxR = 10
	for _, b in list do maxR = math.max(maxR, (Vector3.new(b.center.X, 0, b.center.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude) end
	Util.FX("PurifyWave", { Position = center, Radius = maxR + 8, Duration = 7 })
	table.sort(list, function(a, b)
		local da = (Vector3.new(a.center.X, 0, a.center.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
		local db = (Vector3.new(b.center.X, 0, b.center.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
		return da < db
	end)
	local step = math.clamp(6.5 / math.max(1, #list), 0.03, 0.2)
	for _, b in list do
		restoreBlob(b)
		task.wait(step)
	end
	geometryOff(f)
	hideCorrupt()
	-- 6) árvores se curam e a vegetação saudável volta
	stage(f, "Blooming")
	healTrees(island, sector)
	showHealed()
	task.wait(3)
	stage(f, "Purified") -- 8) região estabilizada (7: música de purificação já tocou pelo FX SectorPurified)
end

-- chamado pelo IslandPurificationService (Sequencer). animated=false => estado final imediato.
function Service.Purify(island: string, sector: number, animated: boolean, hideCorrupt: (() -> ())?, showHealed: (() -> ())?)
	local hide = hideCorrupt or function() end
	local show = showHealed or function() end
	local f = folderFor(island, sector)
	if not f or applied[f] then
		hide()
		show()
		return
	end
	applied[f] = true
	if not animated then
		finalize(f, island, sector)
		hide()
		show()
		return
	end
	task.spawn(function()
		local ok, err = pcall(sequence, f, island, sector, hide, show)
		if not ok then
			warn("[CorruptionTerrain] sequência falhou, aplicando estado final: " .. tostring(err))
			finalize(f, island, sector)
			hide()
			show()
		end
	end)
end

function Service.IsPurified(island: string, sector: number): boolean
	local f = folderFor(island, sector)
	return f ~= nil and applied[f] == true
end

function Service.Init(d)
	Campaign = d.CampaignService
	local purif = d.IslandPurificationService
	if purif then purif.Sequencer = Service.Purify end
end

local started = false
function Service.Start()
	if started or Config.Mode ~= "Survival" then return end
	started = true
	-- corações das ilhas: purificados pelo objetivo final (flag de campanha, ex.: ForestCore)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, isl in Islands.List do
				if isl.FinalFlag and Campaign and Campaign.Has(isl.FinalFlag) then
					local f = folderFor(isl.Id, 4)
					if f and not applied[f] then
						local c = (f:GetAttribute("Center") or isl.Center) :: Vector3
						local near = anyNear(c, 220)
						if near then Util.FX("SectorPurified", { Island = isl.Id, Sector = 4, Position = c, Color = isl.Color }) end
						Service.Purify(isl.Id, 4, near)
					end
				end
			end
		end
	end)
end

return Service
