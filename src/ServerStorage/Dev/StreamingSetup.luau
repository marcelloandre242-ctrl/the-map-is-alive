--!strict
-- StreamingSetup (EDIT-TIME, Fase 7): liga StreamingEnabled e marca como Persistent os modelos que têm lógica no
-- cliente (gigante, vila, floresta com wisps, coração, área da cabeça, santuários/ninhos, marcos, recursos, entradas,
-- respiradouros). Decoração pesada (CorruptionLayer, BackDetail, Undergrowth, BodyCorruption, árvores da Expansão)
-- e o Terrain passam a ser transmitidos por distância.
-- Uso: require(ServerStorage.Dev.StreamingSetup:Clone()).Apply()  |  .Off() desliga (os modos ficam guardados)
local CollectionService = game:GetService("CollectionService")

local M = {}

local WHOLE = { "Creature", "Village", "Forest", "HeartCave", "HeadArea" }
local FOLDERS = { "Survival", "Purification", "Landmarks" } -- todo Model filho/neto vira Persistent
local TAGS = { "CrystalDeposit", "DungeonEntrance", "CorruptionNest", "PurifyShrine", "BreathVent", "VitalBeacon", "GuideNPC", "SwayBridge", "POI", "Pulse", "Shelter" }

local function persist(m: Instance?, set: { [Instance]: boolean })
	if m and m:IsA("Model") and not set[m] then
		m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		set[m] = true
	end
end

function M.Apply(): string
	local world = workspace:FindFirstChild("World")
	if not world then return "sem World" end
	local set: { [Instance]: boolean } = {}
	for _, n in WHOLE do persist(world:FindFirstChild(n), set) end
	for _, n in FOLDERS do
		local f = world:FindFirstChild(n)
		if f then
			for _, d in f:GetDescendants() do
				if d:IsA("Model") and (d.Parent == f or (d.Parent and d.Parent.Parent == f)) then persist(d, set) end
			end
		end
	end
	for _, tag in TAGS do
		for _, i in CollectionService:GetTagged(tag) do
			if i:IsDescendantOf(world) then
				persist(i:IsA("Model") and i or i:FindFirstAncestorWhichIsA("Model"), set)
			end
		end
	end
	workspace.StreamingEnabled = true
	workspace.StreamingMinRadius = 160
	workspace.StreamingTargetRadius = 900
	workspace.StreamingIntegrityMode = Enum.StreamingIntegrityMode.PauseOutsideLoadedArea
	local n = 0
	for _ in set do n += 1 end
	local parts, persistParts = 0, 0
	for _, d in workspace:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			local m = d:FindFirstAncestorWhichIsA("Model")
			while m do
				if m.ModelStreamingMode == Enum.ModelStreamingMode.Persistent then persistParts += 1 break end
				m = m.Parent and m.Parent:FindFirstAncestorWhichIsA("Model") or nil
			end
		end
	end
	return string.format("streaming ON (min 160 / alvo 900); %d modelos Persistent = %d de %d peças (%.0f%% transmitidas por distância + Terrain)", n, persistParts, parts, (1 - persistParts / parts) * 100)
end

function M.Off(): string
	workspace.StreamingEnabled = false
	return "streaming OFF (modos dos modelos mantidos)"
end

return M
