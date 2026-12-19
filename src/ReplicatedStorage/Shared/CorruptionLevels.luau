--!strict
-- CorruptionLevels (compartilhado): nível de corrupção 0-4 de um ponto do mundo, derivado SOMENTE de estado autoritativo
-- replicado pelo servidor (GameState.Purify_<Ilha>, Corruption global, InDungeon) — nenhum estado novo a persistir.
--   0 Saudável • 1 Contaminação inicial • 2 Corrupção espalhada • 3 Região dominada • 4 Coração da corrupção
-- Zonas pontuais: BasePart com tag "CorruptionZone" e atributos Level (0-4), Radius (opcional: cilindro em vez de caixa)
-- e Purified (o servidor marca quando o setor é purificado). Fora das zonas, a ilha tem só uma contaminação difusa.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)

local M = {}

M.Names = { [0] = "Healthy", [1] = "Tainted", [2] = "Spreading", [3] = "Dominated", [4] = "Heart" }

-- nível máximo de cada ilha quando 0% purificada (história ambiental: a Scar é a origem)
M.BaseLevel = { Forest = 3, Highlands = 2, Ruins = 3, Scar = 4 } :: { [string]: number }

local function pct(gs: Instance, id: string): number
	local v = gs:GetAttribute("Purify_" .. id)
	return type(v) == "number" and math.clamp(v, 0, 100) or 0
end

-- intensidade contínua 0..1 (usada para mistura suave de atmosfera)
function M.IslandIntensity(gs: Instance, id: string): number
	local base = M.BaseLevel[id] or 0
	return base / 4 * (1 - pct(gs, id) / 100)
end

M.DiffuseShare = 0.45 -- fração da intensidade da ilha sentida fora das zonas

local function inPart(p: BasePart, pos: Vector3): boolean
	local l = p.CFrame:PointToObjectSpace(pos)
	local h = p.Size / 2
	local r = p:GetAttribute("Radius")
	if type(r) == "number" then
		return l.X * l.X + l.Z * l.Z <= r * r and math.abs(l.Y) <= h.Y
	end
	return math.abs(l.X) <= h.X and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z
end

-- intensidade 0..1 num ponto. inDungeon = true dentro das cavernas (coração).
function M.Intensity(gs: Instance, pos: Vector3, inDungeon: boolean?): number
	if inDungeon then return 1 end
	local v = 0
	local isl = Islands.At(pos)
	if isl then v = M.IslandIntensity(gs, isl.Id) * M.DiffuseShare end
	for _, z in CollectionService:GetTagged("CorruptionZone") do
		if z:IsA("BasePart") and z:GetAttribute("Purified") ~= true and inPart(z, pos) then
			local lvl = z:GetAttribute("Level")
			local zi = (type(lvl) == "number" and lvl or 0) / 4
			if zi > v then v = zi end
		end
	end
	-- vila: só sente a corrupção global quando ela está crítica
	if v == 0 and (gs:GetAttribute("CorruptionStage") or 0) :: number >= 3 then v = 0.15 end
	return math.clamp(v, 0, 1)
end

-- limiares: difuso da ilha (<=0.34) = nível 1; zonas L2/L3/L4 (0.5/0.75/1.0) = níveis 2/3/4
function M.Level(intensity: number): number
	if intensity < 0.12 then return 0 end
	if intensity < 0.42 then return 1 end
	if intensity < 0.68 then return 2 end
	if intensity < 0.92 then return 3 end
	return 4
end

return M
