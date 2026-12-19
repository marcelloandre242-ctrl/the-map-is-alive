--!strict
-- GiantStateService (RPG, 2026-11-09): corrupção do GIGANTE 0-100% e estado emocional, do lado do servidor.
-- DERIVADA do estado real já persistido no mundo da equipe (purificação das ilhas = santuários + núcleos/flags de
-- campanha, via GameState.Purify_<Ilha>), ponderada pela gravidade de cada ilha (BalanceConfig.Giant.Weights).
-- Nenhum dado novo no save => não há como divergir do mundo salvo. Publica GameState.GiantCorruption / GiantMood.
-- Reação à purificação: só em eventos REAIS (santuário/flag), nunca ao carregar o mundo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local B = require(ReplicatedStorage.Shared.BalanceConfig)
local Util = require(script.Parent.Parent.Util)

local Service = {}
local Purify: any, Campaign: any
-- stable = valor "assentado" (antes do evento atual). Mudanças sem evento (carregar o mundo) só assentam o valor.
local stable: number? = nil
local pendingEvent = 0

function Service.Compute(): number
	local gs = Util.State()
	local sum, wsum = 0, 0
	for id, w in B.Giant.Weights do
		local v = gs:GetAttribute("Purify_" .. id)
		local p = type(v) == "number" and math.clamp(v, 0, 100) or 0
		sum += w * (1 - p / 100)
		wsum += w
	end
	return wsum > 0 and math.floor(sum / wsum * 1000 + 0.5) / 10 or 0
end

local function publish(): number
	local gs = Util.State()
	local now = Service.Compute()
	gs:SetAttribute("GiantCorruption", now)
	gs:SetAttribute("GiantMood", B.GiantMood(now))
	return now
end
Service.Publish = publish

local function react()
	pendingEvent += 1
	-- espera o IslandPurificationService publicar a nova porcentagem
	task.wait(0.2)
	local now = publish()
	local before = stable or now
	stable = now
	pendingEvent -= 1
	local drop = before - now
	if drop >= 0.05 then
		local txt = (drop >= 1) and tostring(math.floor(drop + 0.5)) or string.format("%.1f", drop)
		Util.Notify(nil, "Corrupção do Gigante reduzida em " .. txt .. "%", "good", 5)
		Util.FX("GiantRelief", { Drop = drop, Value = now })
	end
end

function Service.Init(d: any)
	Purify = d.IslandPurificationService
	Campaign = d.CampaignService
end

function Service.Start()
	local gs = Util.State()
	stable = publish()
	-- carregamento do mundo / qualquer mudança de purificação: republica e, sem evento, só assenta o valor (sem aviso)
	for id in B.Giant.Weights do
		gs:GetAttributeChangedSignal("Purify_" .. id):Connect(function()
			publish()
			task.delay(1, function()
				if pendingEvent == 0 then stable = Service.Compute() end
			end)
		end)
	end
	if Purify and Purify.SectorPurified then Purify.SectorPurified:Connect(function() task.spawn(react) end) end
	if Campaign and Campaign.Completed then Campaign.Completed:Connect(function() task.spawn(react) end) end
end

return Service
