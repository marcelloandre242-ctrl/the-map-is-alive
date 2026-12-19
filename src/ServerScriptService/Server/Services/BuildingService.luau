--!nonstrict
-- BuildingService (Survival): construção da fortaleza sobre a FortressPlate (placa do casco do gigante).
-- O cliente só envia (tipo, centro aproximado, rotação 0-3). O servidor: valida tipo/limites/taxa, encaixa na grade,
-- confere área, alcance, apoio e sobreposição, cobra o custo e só então cria a peça. Nenhum atributo vem do cliente.
-- Snapshot serializável (Serialize/Load) pronto para a persistência da fortaleza da equipe (Fase C).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Builds = require(ReplicatedStorage.Shared.BuildDefinitions)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Placed = Util.Signal() -- (player, model, typeId)
Service.Removed = Util.Signal() -- (player, typeId)

local Inventory, Campaign, TeamWorld
local plate: BasePart? = nil
local fortress: Folder? = nil
type Piece = { Id: number, TypeId: string, Owner: number, PlacedAt: number, Rot: number }
local pieces: { [Model]: Piece } = {}
local counts: { [string]: number } = {}
local total = 0
local nextId = 0
local revision = 0

local function finite(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and math.abs(v.X) < 1e5 and math.abs(v.Y) < 1e5 and math.abs(v.Z) < 1e5
end

function Service.PlateTop(): number
	assert(plate)
	return plate.Position.Y + plate.Size.Y / 2
end

-- encaixe compartilhado com o cliente (X/Z na grade relativa à placa, Y em 0,25)
function Service.Snap(pos: Vector3): Vector3
	assert(plate)
	return Builds.Snap(pos, plate, Config.Build.Grid)
end

local function setCount(typeId: string, n: number)
	counts[typeId] = n
	Util.State():SetAttribute("Built_" .. typeId, n)
end

local function overlapParams(): OverlapParams
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = {}
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ex, p.Character) end
	end
	op.FilterDescendantsInstances = ex
	return op
end

-- Validação geométrica (regras compartilhadas com a pré-visualização do cliente). Retorna (ok, motivo, cframe, size)
function Service.Check(typeId: string, center: Vector3, rot: number, ignore: Model?): (boolean, string?, CFrame?, Vector3?)
	if not plate or not fortress or not Builds.Get(typeId) then return false, "invalid" end
	local ex = {}
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ex, p.Character) end
	end
	return Builds.Validate(typeId, center, rot, plate, fortress, Config.Build.MaxHeight, ex, ignore)
end

local function spawnPiece(typeId: string, cf: CFrame, rot: number, owner: number, id: number?): Model
	local m = Builds.Make(typeId) :: Model
	m:PivotTo(cf)
	if not id then
		nextId += 1
		id = nextId
	else
		nextId = math.max(nextId, id)
	end
	m:SetAttribute("PieceId", id)
	m:SetAttribute("TypeId", typeId)
	m:SetAttribute("Owner", owner)
	m.Name = typeId .. "_" .. id
	m.Parent = fortress
	pieces[m] = { Id = id, TypeId = typeId, Owner = owner, PlacedAt = os.clock(), Rot = rot }
	setCount(typeId, (counts[typeId] or 0) + 1)
	total += 1
	revision += 1
	return m
end

function Service.Place(player: Player, typeId: any, pos: any, rot: any): (boolean, string?)
	if type(typeId) ~= "string" or typeof(pos) ~= "Vector3" or type(rot) ~= "number" then return false, "invalid" end
	local def = Builds.Get(typeId)
	if not def or not finite(pos) or rot ~= math.floor(rot) or rot < 0 or rot > 3 then return false, "invalid" end
	if not Util.RateLimit(player, "Build", 4, 6) then return false, "Too fast" end
	if TeamWorld and not TeamWorld.IsReady() then return false, "The team world is still loading..." end
	if TeamWorld and not TeamWorld.CanAct(player, "Build") then return false, "You are a guest here: only this fortress's team can build" end
	if total >= Config.Build.MaxPieces then return false, "The fortress is at its piece limit" end
	if (counts[typeId] or 0) >= def.Max then return false, "Limit reached for " .. def.Name end
	if def.Requires and not (Campaign and Campaign.Has(def.Requires)) then return false, def.Name .. " is locked (recover the Forest Vital Core)" end
	local center = Service.Snap(pos)
	if not Util.WithinRange(player, center, Config.Build.Range) then return false, "Too far away" end
	local ok, why, cf = Service.Check(typeId, center, rot)
	if not ok then return false, why end
	if not Inventory.Spend(player, def.Cost) then return false, "Not enough materials" end
	local m = spawnPiece(typeId, cf, rot, player.UserId)
	Util.FX("BuildPlace", { Position = center, TypeId = typeId })
	Util.FX("ClassAnim", { UserId = player.UserId, Kind = "Build" }) -- animação de construção (só visual, após validar)
	Analytics.Milestone(player, "FirstStructureBuilt")
	Service.Placed:Fire(player, m, typeId)
	return true
end

function Service.Deconstruct(player: Player, model: any): (boolean, string?)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then return false, "invalid" end
	local info = pieces[model]
	if not info then return false, "invalid" end
	if not Util.RateLimit(player, "Deconstruct", 3, 4) then return false, "Too fast" end
	local pp = model.PrimaryPart
	if not pp or not Util.WithinRange(player, pp.Position, Config.Build.Range) then return false, "Too far away" end
	-- permissão (Diretriz 8.0): quem construiu remove a própria peça; Líder/Oficial removem qualquer peça da equipe
	local canOthers = TeamWorld and TeamWorld.CanAct(player, "ManageBuild")
	if info.Owner ~= player.UserId and not canOthers then return false, "Only the builder (or a team officer) can remove this" end
	if TeamWorld and not TeamWorld.CanAct(player, "Build") then return false, "You are a guest here" end
	-- proteção: não remove peça que sustenta outra (evita derrubar o trabalho do grupo por baixo)
	local size = pp.Size
	local above = workspace:GetPartBoundsInBox(pp.CFrame * CFrame.new(0, size.Y / 2 + 0.25, 0), Vector3.new(size.X - 0.4, 0.3, size.Z - 0.4), overlapParams())
	for _, p in above do
		if p.Parent and p.Parent ~= model and pieces[p.Parent] then return false, "Something is built on top of it" end
	end
	local def = Builds.Get(info.TypeId)
	local rate = (os.clock() - info.PlacedAt <= Config.Build.RefundFull) and 1 or Config.Build.RefundRate
	pieces[model] = nil
	setCount(info.TypeId, math.max(0, (counts[info.TypeId] or 1) - 1))
	total -= 1
	revision += 1
	local pos = pp.Position
	model:Destroy()
	if def then Inventory.Refund(player, def.Cost, rate) end
	Util.FX("BuildRemove", { Position = pos })
	Service.Removed:Fire(player, info.TypeId)
	return true
end

-- estação de trabalho construída perto do jogador?
function Service.NearStation(player: Player, station: string): boolean
	local root = Util.Root(player)
	if not root then return false end
	if station == "VitalBeacon" then
		local surv = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Survival")
		local b = surv and surv:FindFirstChild("VitalBeacon")
		return b ~= nil and b.PrimaryPart ~= nil and (b.PrimaryPart.Position - root.Position).Magnitude <= 22
	end
	for m, info in pieces do
		local def = Builds.Get(info.TypeId)
		if def and def.Station == station and m.PrimaryPart and (m.PrimaryPart.Position - root.Position).Magnitude <= Config.Build.StationRange then
			return true
		end
	end
	return false
end

function Service.Count(typeId: string): number
	return counts[typeId] or 0
end

function Service.Total(): number
	return total
end

-- Snapshot serializável: posições relativas ao centro da placa, quantizadas (0,25 stud). Sem instâncias.
function Service.Serialize()
	assert(plate)
	local list = {}
	for m, info in pieces do
		local pp = m.PrimaryPart
		if pp then
			local rel = pp.Position - plate.Position
			table.insert(list, { i = info.Id, t = info.TypeId, x = math.round(rel.X * 4) / 4, y = math.round(rel.Y * 4) / 4, z = math.round(rel.Z * 4) / 4, r = info.Rot, o = info.Owner })
		end
	end
	table.sort(list, function(a, b) return a.i < b.i end)
	return { Rev = revision, Pieces = list }
end

-- Reconstrói a partir de um snapshot (valida tipo, rotação, área e sobreposição; sem cobrar). Retorna (criadas, rejeitadas)
function Service.Load(snapshot): (number, number)
	assert(plate)
	local okN, bad = 0, 0
	if type(snapshot) ~= "table" or type(snapshot.Pieces) ~= "table" then return 0, 0 end
	-- ordem por y garante que o que está embaixo seja criado antes (apoio)
	local list = table.clone(snapshot.Pieces)
	table.sort(list, function(a, b) return (a.y or 0) < (b.y or 0) end)
	for _, e in list do
		local def = type(e) == "table" and Builds.Get(e.t)
		local r = type(e) == "table" and e.r
		if def and type(r) == "number" and r >= 0 and r <= 3 and type(e.x) == "number" and type(e.y) == "number" and type(e.z) == "number"
			and total < Config.Build.MaxPieces and (counts[e.t] or 0) < def.Max then
			local center = plate.Position + Vector3.new(e.x, e.y, e.z)
			local ok, _, cf = Service.Check(e.t, center, r)
			if ok then
				spawnPiece(e.t, cf, r, type(e.o) == "number" and e.o or 0, type(e.i) == "number" and e.i or nil)
				okN += 1
			else
				bad += 1
			end
		else
			bad += 1
		end
	end
	if type(snapshot.Rev) == "number" then revision = math.max(revision, snapshot.Rev) end
	return okN, bad
end

-- só Studio/QA: limpa tudo (sem reembolso)
function Service.ClearAll()
	for m, info in pieces do
		pieces[m] = nil
		m:Destroy()
		setCount(info.TypeId, 0)
	end
	total = 0
	revision += 1
end

function Service.Init(d)
	Inventory = d.InventoryService
	Campaign = d.CampaignService
	TeamWorld = d.TeamWorldService
end

function Service.Start()
	if Config.Mode ~= "Survival" then return end
	local surv = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Survival")
	plate = surv and surv:FindFirstChild("FortressPlate") :: BasePart?
	if not plate then
		warn("[Building] FortressPlate não encontrada (rode o SurvivalBuilder). Construção desativada.")
		return
	end
	local f = surv:FindFirstChild("Fortress")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Fortress"
		f.Parent = surv
	end
	fortress = f
	for _, def in Builds.List() do setCount(def.Id, 0) end
	Remotes.Get("Build").OnServerEvent:Connect(function(player, typeId, pos, rot)
		local ok, why = Service.Place(player, typeId, pos, rot)
		if not ok and why and why ~= "invalid" then Util.Notify(player, why, "warn", 2) end
	end)
	Remotes.Get("Deconstruct").OnServerEvent:Connect(function(player, model)
		local ok, why = Service.Deconstruct(player, model)
		if not ok and why and why ~= "invalid" then Util.Notify(player, why, "warn", 2) end
	end)
	if RunService:IsStudio() then
		Service._Test = { pieces = pieces }
	end
end

return Service
