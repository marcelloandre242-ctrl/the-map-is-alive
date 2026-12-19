--!nonstrict
-- EVENTO: GIANT SNEEZE
-- 1) cabeça inspira (alerta)  2) espirro  3) onda de choque atravessa a ilha de norte a sul
-- 4) quem não estiver em um Shelter quando a onda passar é arremessado e perde 1 de Courage (recuperável).
-- Detecção e resultado 100% no servidor; o cliente só desenha a onda e aplica o empurrão no próprio personagem.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)

local S = Config.Sneeze
local Event = {
	Id = "GiantSneeze",
	Name = "GIANT SNEEZE",
	Weight = 10,
	Cooldown = 6,
	Duration = 1.6 + 6.5 + S.WaveLength / S.WaveSpeed + S.Recover + 1, -- pior caso (SLEEPY)
	Rewards = { "Courage", "FirstAwakening" },
}
Event.__index = Event

local threads: { thread } = {}

local function waitAlive(ctx, seconds: number): boolean
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if not ctx.alive() then return false end
		task.wait(0.1)
	end
	return ctx.alive()
end

function Event.CanStart(ctx): boolean
	return ctx.alive()
end

function Event.Run(ctx, deps)
	local gs = Util.State()
	local Creature, Round, Awakening, Personality = deps.CreatureService, deps.RoundService, deps.AwakeningService, deps.PersonalityService
	local head = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Creature") and workspace.World.Creature:FindFirstChild("Head")
	local originPart = head and head:FindFirstChild("SneezeOrigin")
	if not originPart then
		warn("[GiantSneeze] SneezeOrigin não encontrado")
		return
	end

	local B = Config.Balance
	local inhaleTime = math.max(B.MinInhale, Personality.Mod("InhaleTime", S.InhaleTime))
	-- 0) incômodo: o nariz coça
	gs:SetAttribute("EventPhase", "Itch")
	Creature.React("Itchy", 1.8)
	Util.FX("SneezeItch", {})
	if not waitAlive(ctx, 1.6) then return end
	-- 1) inspiração
	gs:SetAttribute("EventPhase", "Inhale")
	gs:SetAttribute("EventEndsAt", Util.Now() + inhaleTime)
	Creature.React("Inhale", inhaleTime + 0.4)
	Util.Notify(nil, "IT'S GONNA SNEEZE!  TAKE COVER!", "danger", inhaleTime)
	Util.FX("SneezeWarn", { Duration = inhaleTime })
	-- só pode ser atingido quem estava no jogo quando o aviso apareceu
	-- guarda o PERSONAGEM: quem morreu e renasceu durante o aviso não viu o alerta e não pode ser atingido
	local warned: { [Player]: Model } = {}
	for _, p in Players:GetPlayers() do
		if Util.Root(p) and p.Character then warned[p] = p.Character end
	end
	if not waitAlive(ctx, inhaleTime) then return end

	-- 2) espirro + onda
	local level = Awakening.Get()
	local strength = (0.8 + (level / 100) * 0.6) * Personality.Mod("Strength", 1) * Round.StrengthScale()
	local dir = Config.World.SneezeDirection.Unit
	local origin = originPart.Position
	Creature.React("Sneeze", 2.5)
	gs:SetAttribute("EventPhase", "Sneeze")
	Util.FX("SneezeWave", { Origin = origin, Direction = dir, Speed = S.WaveSpeed, Length = S.WaveLength, Strength = strength })
	local hit: { [Player]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local root = Util.Root(player)
		if root and warned[player] == player.Character then
			local d = (root.Position - origin):Dot(dir)
			if d > -25 and d < S.WaveLength then
				table.insert(threads, task.delay(math.max(d, 0) / S.WaveSpeed, function()
					if not ctx.alive() then return end
					local r = Util.Root(player)
					if not r or warned[player] ~= player.Character or Util.SpawnedWithin(player, B.SpawnProtection) then return end
					-- tolerância de latência (limitada): folga em studs + segunda checagem curta
					local pad = B.Latency.ShelterPad
					local safe = Util.IsSheltered(r.Position, pad)
					if not safe then
						task.wait(B.Latency.ShelterRecheck)
						r = Util.Root(player)
						if not r or not ctx.alive() or warned[player] ~= player.Character then return end
						safe = Util.IsSheltered(r.Position, pad)
					end
					if safe then
						Util.Notify(player, "SAFE! The sneeze blew right past you!", "good", 2)
						return
					end
					if hit[player] then return end -- nunca dano duplo no mesmo espirro
					hit[player] = true
					Round.Damage(player, B.SneezeDamage)
					Remotes.Get("SneezeHit"):FireClient(player, dir, strength)
				end))
			end
		end
	end
	if not waitAlive(ctx, S.WaveLength / S.WaveSpeed + 0.5) then return end

	-- 3) recuperação
	gs:SetAttribute("EventPhase", "Recover")
	Creature.React(Personality.Current().SneezeRecover, S.Recover + 0.5)
	for _, player in Players:GetPlayers() do
		if not hit[player] and Util.Root(player) then
			Round.Track(player, "SneezesSurvived", 1)
		end
	end
	waitAlive(ctx, S.Recover)
end

function Event.Cleanup()
	for _, t in threads do
		pcall(task.cancel, t)
	end
	threads = {}
	Util.State():SetAttribute("EventPhase", "")
end

return Event
