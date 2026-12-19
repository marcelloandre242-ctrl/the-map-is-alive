--!strict
-- QuestService (servidor, autoritativo): missões de Shared.QuestDefinitions.
-- • Progresso individual salvo no perfil (Data.Quests) — sem perfil (ex.: Studio sem API), estado temporário não salvo.
-- • Objetivos de equipe (santuários, flags da campanha) leem o estado do MUNDO da equipe => compartilhados.
-- • Eventos reais: conversa (InteractionService.Talked), inimigos (EnemyService.Died), coleta (HarvestService.Harvested),
--   construção (BuildingService.Placed); posição/caverna/flags/santuários checados a 1 Hz.
-- • Recompensa uma única vez por missão (marca d = true ANTES de entregar).
-- • Cliente recebe tudo pelo atributo "Quests" (JSON) e "QuestTarget" (Vector3 do objetivo atual da principal).
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Quests = require(ReplicatedStorage.Shared.QuestDefinitions)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Util = require(script.Parent.Parent.Util)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Service = {}
local Data: any, Inventory: any, Interaction: any, Enemy: any, Harvest: any, Building: any, Campaign: any, Purif: any

type QState = { s: number, c: number, d: boolean? }
type PState = { quests: { [string]: QState }, temp: boolean }
local states: { [Player]: PState } = {}

local function resolve(path: string): Instance?
	local cur: Instance? = workspace
	for _, n in string.split(path, ".") do
		cur = cur and cur:FindFirstChild(n)
	end
	return cur
end
local function posOf(i: Instance?): Vector3?
	if not i then return nil end
	if i:IsA("Model") then return i:GetPivot().Position end
	if i:IsA("BasePart") then return i.Position end
	return nil
end

local function available(ps: PState, q): boolean
	if q.Requires then
		local r = ps.quests[q.Requires]
		return r ~= nil and r.d == true
	end
	return true
end

local function qs(ps: PState, id: string): QState
	local s = ps.quests[id]
	if not s then
		s = { s = 1, c = 0, d = false }
		ps.quests[id] = s
	end
	return s
end

local function markDirty(p: Player, ps: PState)
	if not ps.temp and Data then Data.MarkDirty(p) end
end

-- alvo físico do passo (para o marcador do HUD)
local function targetFor(p: Player, step): Vector3?
	if step.kind == "talk" then
		local npc = CollectionService:GetTagged("GuideNPC")[1]
		return posOf(npc)
	elseif step.kind == "visit" then
		local isl = Islands.Get(step.island)
		return isl and isl.Center or nil
	elseif step.kind == "near" or step.kind == "above" then
		return posOf(resolve(step.path))
	elseif step.kind == "dungeon" or step.kind == "flag" then
		for _, e in CollectionService:GetTagged("DungeonEntrance") do
			if e:GetAttribute("DungeonId") == "InfectedRoots" and e:IsA("Model") and e.PrimaryPart then return e.PrimaryPart.Position end
		end
	elseif step.kind == "shrines" then
		local r = Util.Root(p)
		local best, bd = nil, math.huge
		for _, s in CollectionService:GetTagged("PurifyShrine") do
			if s:IsDescendantOf(workspace) and s:GetAttribute("Island") == step.island and s:GetAttribute("Active") ~= true then
				local sp = posOf(s)
				if sp then
					local d = r and (sp - r.Position).Magnitude or 0
					if d < bd then best, bd = sp, d end
				end
			end
		end
		return best
	end
	return nil
end

local function publish(p: Player)
	local ps = states[p]
	if not ps then return end
	local view = {}
	local mainStep, mainId = nil, nil
	for _, q in Quests.List do
		if available(ps, q) then
			local s = qs(ps, q.Id)
			table.insert(view, { id = q.Id, s = s.s, c = s.c, d = s.d == true })
			if q.Type == "Principal" and not s.d and not mainStep then
				mainStep, mainId = q.Steps[s.s], q.Id
			end
		end
	end
	p:SetAttribute("Quests", HttpService:JSONEncode(view))
	p:SetAttribute("QuestMain", mainId)
	p:SetAttribute("QuestTarget", mainStep and targetFor(p, mainStep) or nil)
end

local function giveReward(p: Player, q)
	local r = q.Reward or {}
	local got = {}
	if r.Shards and Data and Data.IsLoaded(p) and Data.AddShards(p, r.Shards, "quest") then table.insert(got, "+" .. r.Shards .. " fragmentos") end
	for item, n in (r.Items or {}) do
		if Inventory and Inventory.Add(p, item, n) > 0 then table.insert(got, "+" .. n .. " " .. item) end
	end
	-- RPG: XP de missão (principal/secundária) na classe ativa + conta; ação única porque s.d já foi marcado
	local B = require(game:GetService("ReplicatedStorage").Shared.BalanceConfig)
	local xp = (r :: any).XP or ((q.Type == "Principal") and B.XP.Quest.Main or B.XP.Quest.Side)
	local okP, Prog = pcall(require, script.Parent.ProgressionService)
	if okP and Prog and Prog.Award then
		local gx = Prog.Award(p, xp, "Quest")
		if gx > 0 then table.insert(got, "+" .. gx .. " XP") end
	end
	Util.Notify(p, "MISSÃO CONCLUÍDA: " .. q.Name .. (#got > 0 and ("  (" .. table.concat(got, ", ") .. ")") or ""), "good", 6)
	Util.FX("QuestDone", { Id = q.Id }, p)
end

-- avança o passo; conclui a missão (recompensa única) no último
local function advance(p: Player, ps: PState, q, s: QState)
	local step = q.Steps[s.s]
	s.s += 1
	s.c = 0
	if s.s > #q.Steps then
		s.s = #q.Steps
		s.d = true -- marca antes de entregar: nunca duas recompensas
		giveReward(p, q)
	else
		Util.Notify(p, "Objetivo concluído: " .. step.text, "info", 3.5)
	end
	markDirty(p, ps)
	publish(p)
end

local function forActive(p: Player, kind: string, fn: (q: any, s: QState, step: any) -> boolean)
	local ps = states[p]
	if not ps then return end
	for _, q in Quests.List do
		if available(ps, q) then
			local s = qs(ps, q.Id)
			local step = q.Steps[s.s]
			if not s.d and step and step.kind == kind and fn(q, s, step) then
				advance(p, ps, q, s)
			end
		end
	end
end

local function counter(p: Player, kind: string, match: (step: any) -> boolean, amount: number)
	local ps = states[p]
	forActive(p, kind, function(_q, s, step)
		if not match(step) then return false end
		s.c = math.min(step.n, s.c + amount)
		if ps then markDirty(p, ps) end
		publish(p)
		return s.c >= step.n
	end)
end

-- checagens de estado (1 Hz)
local function check(p: Player)
	local r = Util.Root(p)
	local dun = p:GetAttribute("InDungeon")
	forActive(p, "visit", function(_q, _s, step)
		local isl = r and Islands.At(r.Position)
		return isl ~= nil and isl.Id == step.island and (type(dun) ~= "string" or dun == "")
	end)
	forActive(p, "near", function(_q, _s, step)
		local tp = posOf(resolve(step.path))
		return r ~= nil and tp ~= nil and (Vector3.new(r.Position.X - tp.X, 0, r.Position.Z - tp.Z)).Magnitude <= (step.r or 25)
	end)
	forActive(p, "above", function(_q, _s, step)
		local tp = posOf(resolve(step.path))
		return r ~= nil and tp ~= nil and r.Position.Y >= tp.Y + step.dy and (Vector3.new(r.Position.X - tp.X, 0, r.Position.Z - tp.Z)).Magnitude <= (step.r or 10)
	end)
	forActive(p, "dungeon", function(_q, _s, step) return dun == step.id end)
	forActive(p, "flag", function(_q, _s, step) return Campaign ~= nil and Campaign.Has(step.flag) == true end)
	forActive(p, "shrines", function(_q, s, step)
		local n = Purif and Purif.ShrineCount(step.island) or 0
		if n ~= s.c then
			s.c = math.min(n, step.n)
			publish(p)
		end
		return n >= step.n
	end)
end

local function onTalk(p: Player, npc: string)
	local ps = states[p]
	if not ps then return end
	local advanced = false
	forActive(p, "talk", function(q, _s, step)
		if step.npc ~= npc then return false end
		local lines = q.Id == "MQ1" and Quests.ChiefLines.Intro or Quests.ChiefLines.AfterForest
		Util.FX("Dialogue", { Speaker = "Velho Musgo, chefe da vila", Lines = lines }, p)
		advanced = true
		return true
	end)
	if not advanced then
		-- sem conversa pendente: dica do objetivo atual
		local mainId = p:GetAttribute("QuestMain")
		local q = type(mainId) == "string" and Quests.Get(mainId) or nil
		local s = q and ps.quests[q.Id]
		local step = q and s and q.Steps[s.s]
		Util.FX("Dialogue", { Speaker = "Velho Musgo, chefe da vila", Lines = { step and ("Próximo passo: " .. step.text .. ".") or "Vocês já fizeram muito por nós.", Quests.ChiefLines.Hint } }, p)
	end
end

local function setup(p: Player)
	-- espera o perfil; sem perfil (falha de DataStore / Studio sem API) usa estado temporário
	local loaded = Data and Data.WaitForProfile and Data.WaitForProfile(p, 12)
	if not p.Parent then return end
	local data = loaded and Data.Get(p)
	p:SetAttribute("IntroSeen", data ~= nil and data.IntroSeen == true)
	if data and type(data.Quests) == "table" then
		-- saneia o que veio do save
		for id, s in data.Quests do
			local q = Quests.Get(id)
			if not q or type(s) ~= "table" or type(s.s) ~= "number" then
				data.Quests[id] = nil
			else
				s.s = math.clamp(math.floor(s.s), 1, #q.Steps)
				s.c = (type(s.c) == "number" and s.c == s.c) and math.max(0, math.floor(s.c)) or 0
				s.d = s.d == true
			end
		end
		states[p] = { quests = data.Quests, temp = false }
	else
		states[p] = { quests = {}, temp = true }
	end
	publish(p)
end

function Service.State(p: Player) return states[p] end
-- QA (DevQA, só Studio): mesma lógica da conversa pelo prompt
function Service.QATalk(p: Player, npc: string) onTalk(p, npc or "Chief") end
function Service.QASummary(p: Player): string
	local ps = states[p]
	if not ps then return "sem estado" end
	local out = { ps.temp and "(temporário)" or "(perfil)" }
	for _, q in Quests.List do
		local s = ps.quests[q.Id]
		if s then table.insert(out, string.format("%s passo %d/%d c=%d%s", q.Id, s.s, #q.Steps, s.c, s.d and " CONCLUÍDA" or "")) end
	end
	return table.concat(out, " | ")
end

function Service.Init(d)
	Data = d.PlayerDataService
	Inventory = d.InventoryService
	Interaction = d.InteractionService
	Enemy = d.EnemyService
	Harvest = d.HarvestService
	Building = d.BuildingService
	Campaign = d.CampaignService
	Purif = d.IslandPurificationService
end

local started = false
function Service.Start()
	if started or Config.Mode ~= "Survival" then return end
	started = true
	if Interaction then
		Interaction.TalkHandledByQuests = true
		Interaction.Talked:Connect(onTalk)
	end
	if Enemy and Enemy.Died then
		Enemy.Died:Connect(function(model: Instance, _kind, killer: Player?)
			if not (killer and killer:IsA("Player")) then return end
			local pos = posOf(model)
			local isl = pos and Islands.At(pos)
			counter(killer, "kill", function(step) return step.island == nil or (isl ~= nil and isl.Id == step.island) end, 1)
		end)
	end
	if Harvest and Harvest.Harvested then
		Harvest.Harvested:Connect(function(p: Player, item: string, got: number)
			counter(p, "gather", function(step) return step.item == item end, got)
		end)
	end
	if Building and Building.Placed then
		Building.Placed:Connect(function(p: Player) counter(p, "build", function() return true end, 1) end)
	end
	-- abertura cinematográfica: só na 1ª entrada (perfil); o cliente avisa quando terminou/pulou
	Remotes.Get("Intro").OnServerEvent:Connect(function(p: Player, action: any)
		if action ~= "Done" or not Util.RateLimit(p, "Intro", 1, 2) then return end
		p:SetAttribute("IntroSeen", true)
		local data = Data and Data.IsLoaded(p) and Data.Get(p)
		if data and data.IntroSeen ~= true then
			data.IntroSeen = true
			Data.MarkDirty(p)
		end
	end)
	for _, p in Players:GetPlayers() do task.spawn(setup, p) end
	Players.PlayerAdded:Connect(function(p) task.spawn(setup, p) end)
	Players.PlayerRemoving:Connect(function(p) states[p] = nil end)
	task.spawn(function()
		while true do
			task.wait(1)
			for p in states do
				local ok, err = pcall(check, p)
				if not ok then warn("[Quest] " .. tostring(err)) end
			end
			-- marcador da principal acompanha alvos que mudam (ex.: santuário mais próximo)
			for p in states do pcall(publish, p) end
		end
	end)
end

return Service
