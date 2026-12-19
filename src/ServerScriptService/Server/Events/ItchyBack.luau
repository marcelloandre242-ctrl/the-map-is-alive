--!nonstrict
-- EVENTO: ITCHY BACK
-- A criatura sente coceira nas costas: círculos vermelhos pulsam no chão (1 perto de cada jogador + extras
-- aleatórios), depois a pele naquele ponto treme e arremessa quem estiver DENTRO do círculo. Duas ondas.
-- Justiça (GameConfig.Balance):
--  * aviso ItchWarn (3,5s); só quem tinha o MESMO personagem no início do aviso pode ser atingido;
--  * proteção SpawnProtection após (re)spawn;
--  * raio de dano = raio desenhado - ItchRadiusSlack, confirmado de novo após ItchRecheck (latência);
--  * no máximo MaxDamagePerEvent por jogador no evento inteiro (a 2ª onda só empurra quem já levou dano);
--  * abrigos não protegem (é o chão que mexe) — basta sair do círculo.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)

local B = Config.Balance
local Event = {
	Id = "ItchyBack",
	Name = "ITCHY BACK",
	Weight = 6,
	Cooldown = 30, -- conta a partir do FIM do evento: evita dois ITCHY BACK seguidos (variedade)
	Duration = 2 * (B.ItchWarn + B.Latency.ItchRecheck + 2.5) + 2,
	Rewards = { "Courage" },
}

local function waitAlive(ctx, seconds: number): boolean
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if not ctx.alive() then return false end
		task.wait(0.1)
	end
	return ctx.alive()
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }

local function groundAt(x: number, z: number): Vector3?
	local r = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), rayParams)
	if r and r.Position.Y > 2 and r.Material ~= Enum.Material.Water then return r.Position end
	return nil
end

-- Exportado para testes: escolhe os centros dos círculos
function Event.PickSpots(): { Vector3 }
	local spots = {}
	local maxSpots = B.Players.ItchSpotsMax
	for _, p in Players:GetPlayers() do
		local r = Util.Root(p)
		if r and #spots < maxSpots - 1 then
			-- perto (o jogador precisa reagir), deslocado até 10 studs
			local off = Vector3.new(math.random(-10, 10), 0, math.random(-10, 10))
			local g = groundAt(r.Position.X + off.X, r.Position.Z + off.Z)
			if g then table.insert(spots, g) end
		end
	end
	local target = math.min(maxSpots, #spots + B.Players.ItchSpotsBase)
	local tries = 0
	while #spots < target and tries < 30 do
		tries += 1
		local g = groundAt(math.random(-180, 180), math.random(-200, 200))
		if g then table.insert(spots, g) end
	end
	return spots
end

-- Exportado para testes: posição dentro de algum círculo de DANO?
function Event.InsideAny(pos: Vector3, spots: { Vector3 }): Vector3?
	local hitR = B.ItchRadius - B.Latency.ItchRadiusSlack
	for _, s in spots do
		local flat = Vector3.new(pos.X - s.X, 0, pos.Z - s.Z)
		if flat.Magnitude <= hitR and math.abs(pos.Y - s.Y) < 14 then return s end
	end
	return nil
end

function Event.CanStart(ctx): boolean
	return ctx.alive()
end

function Event.Run(ctx, deps)
	local gs = Util.State()
	local Creature, Round, Personality = deps.CreatureService, deps.RoundService, deps.PersonalityService
	Creature.React("Itchy", 2.5)
	Util.Notify(nil, "ITCHY BACK!  GET OUT OF THE RED CIRCLES!", "danger", 4)
	local damaged: { [Player]: number } = {}
	for wave = 1, 2 do
		local spots = Event.PickSpots()
		local warned: { [Player]: Model } = {}
		for _, p in Players:GetPlayers() do
			if Util.Root(p) and p.Character then warned[p] = p.Character end
		end
		gs:SetAttribute("EventPhase", "ItchWarn")
		gs:SetAttribute("EventEndsAt", Util.Now() + B.ItchWarn)
		Util.FX("ItchWarn", { Spots = spots, Radius = B.ItchRadius, Duration = B.ItchWarn })
		if not waitAlive(ctx, B.ItchWarn) then return end
		gs:SetAttribute("EventPhase", "ItchShake")
		Creature.React(wave == 1 and "Giggle" or Personality.Current().SneezeRecover, 2)
		Util.FX("ItchShake", { Spots = spots, Radius = B.ItchRadius })
		local suspects = {}
		for _, player in Players:GetPlayers() do
			local r = Util.Root(player)
			if r and warned[player] == player.Character and not Util.SpawnedWithin(player, B.SpawnProtection) and Event.InsideAny(r.Position, spots) then
				table.insert(suspects, player)
			end
		end
		if #suspects > 0 then
			task.wait(B.Latency.ItchRecheck)
			for _, player in suspects do
				local r = Util.Root(player)
				local s = r and ctx.alive() and warned[player] == player.Character and Event.InsideAny(r.Position, spots)
				if r and s then
					local already = damaged[player] or 0
					local dmg = math.min(B.ItchDamage, B.MaxDamagePerEvent - already)
					if dmg > 0 then
						damaged[player] = already + dmg
						Round.Damage(player, dmg)
					end
					local flat = Vector3.new(r.Position.X - s.X, 0, r.Position.Z - s.Z)
					local dir = flat.Magnitude > 0.5 and flat.Unit or Vector3.new(1, 0, 0)
					Remotes.Get("SneezeHit"):FireClient(player, dir, 0.55 * Round.StrengthScale())
				elseif r then
					Util.Notify(player, "Phew! Just made it out!", "good", 1.5)
				end
			end
		end
		if not waitAlive(ctx, 2.5) then return end
	end
	gs:SetAttribute("EventPhase", "Recover")
	waitAlive(ctx, 1.5)
end

function Event.Cleanup()
	Util.State():SetAttribute("EventPhase", "")
end

return Event
