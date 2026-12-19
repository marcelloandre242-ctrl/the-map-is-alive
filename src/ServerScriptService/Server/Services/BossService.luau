--!nonstrict
-- BossService: SPORE MATRIARCH (chefe da Infected Roots). Padrões aprendíveis, todo ataque perigoso sinalizado.
-- Fase 1 (>66%): Slam, Spore Volley, Summon (limitado).
-- Fase 2 (33-66%): + Spore Cloud (zonas persistentes), Burrow (reaparece em outro ponto) -> PONTO FRACO exposto 5 s.
-- Fase 3 (<33%): + Spore Ring (anel com setor seguro) -> janela de vulnerabilidade 4 s.
-- Vida escala com jogadores na caverna (+55% por jogador extra), reajustada se alguém entra no meio.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry)

local Service = {}
Service.Defeated = Util.Signal() -- (contributors)
Service.Ended = Util.Signal() -- (reason)

local Enemy
local CONTEXT = "InfectedRoots"
-- RPG (2026-11-09): números no BalanceConfig central
local Balance = require(ReplicatedStorage.Shared.BalanceConfig)
local BASE_HP = Balance.Boss.BaseHP
local PER_PLAYER = Balance.Boss.PerPlayer

local boss = nil -- estado da luta atual

local function part(parent, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, true
	if shape == "Ball" then p.Shape = Enum.PartType.Ball elseif shape == "Cyl" then p.Shape = Enum.PartType.Cylinder end
	if shape == "Ellipsoid" then local m = Instance.new("SpecialMesh") m.MeshType = Enum.MeshType.Sphere m.Parent = p end
	p.Parent = parent
	return p
end

-- Diretiva 7.0: modelo 3D real (Assets3D.SporeMatriarch). Mantém as peças nomeadas que a lógica usa:
-- "Cap" (posição do alvo) e "WeakPoint" (ponto fraco que acende). Pivô nos pés.
local function buildMesh(): Model?
	local folder = ReplicatedStorage:FindFirstChild("Assets3D")
	local src = folder and folder:FindFirstChild("SporeMatriarch")
	if not (src and src:IsA("MeshPart")) then return nil end
	local m = Instance.new("Model")
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- StreamingEnabled: inimigo chega inteiro
	m.Name = "SporeMatriarch"
	local size = Vector3.new(17, 17.5, 17)
	local root = part(m, Vector3.new(8, 8, 8), CFrame.new(0, size.Y / 2, 0), Color3.new(1, 1, 1))
	root.Name = "Root"
	root.Transparency = 1
	root.CastShadow = false
	root.PivotOffset = CFrame.new(0, -size.Y / 2, 0)
	m.PrimaryPart = root
	local mesh = src:Clone()
	mesh.Name = "Body"
	mesh.Size = size
	mesh.Anchored, mesh.CanCollide, mesh.CanQuery, mesh.CanTouch, mesh.CastShadow = true, false, false, false, true
	mesh.CFrame = CFrame.new(0, size.Y / 2, 0)
	mesh.Parent = m
	-- alvo na mesma altura relativa do modelo antigo (ataques corpo a corpo alcançam: ~7 studs acima do chão)
	local cap = part(m, Vector3.new(12, 3, 12), CFrame.new(0, 7, 0), Color3.new(1, 1, 1))
	cap.Name = "Cap"
	cap.Transparency = 1
	cap.CastShadow = false
	local spores = Instance.new("ParticleEmitter")
	spores.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spores.Color = ColorSequence.new(Color3.fromRGB(200, 255, 140), Color3.fromRGB(190, 110, 255))
	spores.LightEmission = 0.8
	spores.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.8), NumberSequenceKeypoint.new(1, 0) })
	spores.Transparency = NumberSequence.new(0.2, 1)
	spores.Lifetime = NumberRange.new(3, 5)
	spores.Rate = 10
	spores.Speed = NumberRange.new(1, 3)
	spores.SpreadAngle = Vector2.new(180, 30)
	spores.Acceleration = Vector3.new(0, 1, 0)
	spores.Parent = cap
	local core = part(m, Vector3.new(2.8, 2.8, 2.8), CFrame.new(0, 6.8, -3.3), Color3.fromRGB(255, 220, 90), Enum.Material.Neon, "Ball")
	core.Name = "WeakPoint"
	core.Transparency = 0.75
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(200, 110, 255)
	glow.Range = 22
	glow.Brightness = 1.4
	glow.Parent = root
	return m
end

local function build(): Model
	local meshModel = buildMesh()
	if meshModel then return meshModel end
	local m = Instance.new("Model")
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- StreamingEnabled: inimigo chega inteiro
	m.Name = "SporeMatriarch"
	local I = CFrame.identity
	local body = part(m, Vector3.new(8, 6, 6), I * CFrame.new(0, 6, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(226, 210, 220), nil, "Cyl")
	m.PrimaryPart = body
	part(m, Vector3.new(18, 7, 18), CFrame.new(0, 13, 0), Color3.fromRGB(128, 44, 160), nil, "Ellipsoid").Name = "Cap"
	part(m, Vector3.new(15, 2.2, 15), CFrame.new(0, 10.2, 0), Color3.fromRGB(230, 170, 220), Enum.Material.Fabric, "Ellipsoid")
	for k = 1, 7 do
		local a = k * 0.9
		part(m, Vector3.new(1.6, 1.6, 1.6), CFrame.new(math.cos(a) * 6, 15.2, math.sin(a) * 6), Color3.fromRGB(170, 255, 120), Enum.Material.Neon, "Ball")
	end
	for _, x in { -1.2, 0, 1.2 } do
		part(m, Vector3.new(0.7, 0.7, 0.7), CFrame.new(x, 8.2, -3.1), Color3.fromRGB(255, 90, 200), Enum.Material.Neon, "Ball")
	end
	local core = part(m, Vector3.new(2.8, 2.8, 2.8), CFrame.new(0, 5.6, -3.3), Color3.fromRGB(255, 220, 90), Enum.Material.Neon, "Ball")
	core.Name = "WeakPoint"
	core.Transparency = 0.75
	for k = 1, 6 do
		local a = k * (math.pi / 3) + 0.3
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local top = Vector3.new(0, 6, 0) + dir * 2.5
		local foot = dir * 9
		local knee = dir * 7 + Vector3.new(0, 7, 0)
		for _, seg in { { top, knee }, { knee, foot } } do
			local mid = (seg[1] + seg[2]) / 2
			part(m, Vector3.new((seg[2] - seg[1]).Magnitude, 1.1, 1.1), CFrame.lookAt(mid, seg[2]) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(60, 24, 70), nil, "Cyl")
		end
	end
	return m
end

local function arena(): BasePart?
	for _, a in CollectionService:GetTagged("ArenaBounds") do
		if a:GetAttribute("Dungeon") == CONTEXT then return a end
	end
	return nil
end

local function playersInArena(): { Player }
	local a = arena()
	local out = {}
	if not a then return out end
	for _, p in Players:GetPlayers() do
		local r = Util.Root(p)
		if r and p:GetAttribute("InDungeon") == CONTEXT and Util.InZone(a, r.Position, 2) then table.insert(out, p) end
	end
	return out
end

local function playersInDungeon(): number
	local n = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InDungeon") == CONTEXT then n += 1 end
	end
	return n
end

local function publish()
	local gs = Util.State()
	if boss then
		gs:SetAttribute("BossName", "SPORE MATRIARCH")
		gs:SetAttribute("BossHP", math.max(0, math.floor(boss.spec.hp)))
		gs:SetAttribute("BossMaxHP", math.floor(boss.spec.maxHp))
		gs:SetAttribute("BossPhase", boss.phase)
		gs:SetAttribute("BossVulnerable", boss.spec.vulnerable == true)
	else
		gs:SetAttribute("BossName", "")
	end
end

local function scaleFor(n: number): number
	return 1 + PER_PLAYER * (math.clamp(n, 1, 8) - 1)
end

local function ground(pos: Vector3): Vector3
	local y = Enemy.GroundY(pos.X, pos.Z, pos.Y + 4)
	return Vector3.new(pos.X, y or pos.Y, pos.Z)
end

local function alive(): boolean
	return boss ~= nil and not boss.ended
end

local function waitAlive(t: number): boolean
	local t0 = os.clock()
	while os.clock() - t0 < t do
		if not alive() then return false end
		task.wait(0.1)
	end
	return alive()
end

local function setPos(p: Vector3)
	boss.pos = p
	boss.model:PivotTo(CFrame.new(p) * CFrame.Angles(0, boss.yaw, 0))
end

local function face(target: Vector3)
	local d = Vector3.new(target.X - boss.pos.X, 0, target.Z - boss.pos.Z)
	if d.Magnitude > 0.1 then boss.yaw = math.atan2(-d.X, -d.Z) end
	setPos(boss.pos)
end

local function setVulnerable(on: boolean, seconds: number?)
	boss.spec.vulnerable = on
	local wp = boss.model:FindFirstChild("WeakPoint")
	if wp then wp.Transparency = on and 0 or 0.75 end
	if on then Util.FX("BossVulnerable", { Position = boss.pos + Vector3.new(0, 6, 0), Duration = seconds or 4 }) end
	publish()
end

local function randomTargets(k: number): { BasePart }
	local list = {}
	for _, p in playersInArena() do
		local r = Util.Root(p)
		if r then table.insert(list, r) end
	end
	for i = #list, 2, -1 do
		local j = math.random(1, i)
		list[i], list[j] = list[j], list[i]
	end
	local out = {}
	for i = 1, math.min(k, #list) do out[i] = list[i] end
	return out
end

----------------------------------------------------------------------------- ataques
local ATK = {}

function ATK.Slam()
	local t = randomTargets(1)[1]
	if not t then return end
	local p = ground(t.Position)
	face(p)
	Util.FX("Telegraph", { Position = p, Radius = 9, Time = 1.3, Color = Color3.fromRGB(255, 80, 80) })
	if not waitAlive(1.3) then return end
	Util.FX("Slam", { Position = p, Radius = 9 })
	Enemy.DamagePlayersAt(p, 9, 22, CONTEXT, "Slam")
end

function ATK.SporeVolley()
	local targets = randomTargets(3)
	if #targets == 0 then return end
	local from = boss.pos + Vector3.new(0, 14, 0)
	for i = 1, 3 do
		local t = targets[((i - 1) % #targets) + 1]
		local off = i > #targets and Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)) or Vector3.zero
		local p = ground(t.Position + off)
		Util.FX("Telegraph", { Position = p, Radius = 4, Time = 1.1, Color = Color3.fromRGB(190, 255, 120) })
		Util.FX("Projectile", { From = from, To = p, Time = 1.1, Color = Color3.fromRGB(190, 255, 120), Radius = 4 })
		task.delay(1.1, function()
			if alive() then Enemy.DamagePlayersAt(p, 4, 12, CONTEXT, "Spore") end
		end)
	end
	waitAlive(1.2)
end

function ATK.Summon()
	if os.clock() < boss.nextSummon then return ATK.SporeVolley() end
	local n = 0
	for i = #boss.minions, 1, -1 do
		if boss.minions[i].Parent then n += 1 else table.remove(boss.minions, i) end
	end
	if n >= 4 then return ATK.Slam() end
	boss.nextSummon = os.clock() + 15
	Util.FX("Roar", {})
	for _ = 1, 2 do
		local a = math.random() * 6.28
		local m = Enemy.Spawn("Crawler", boss.pos + Vector3.new(math.cos(a) * 12, 2, math.sin(a) * 12), { context = CONTEXT, home = boss.pos, leash = 60, hpScale = 0.8 })
		if m then table.insert(boss.minions, m) end
	end
	waitAlive(1)
end

function ATK.SporeCloud()
	local targets = randomTargets(3)
	local spots = {}
	for _, t in targets do table.insert(spots, ground(t.Position)) end
	while #spots < 3 do
		local a = math.random() * 6.28
		table.insert(spots, ground(boss.home + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22)))
	end
	for _, p in spots do
		Util.FX("Telegraph", { Position = p, Radius = 8, Time = 1, Color = Color3.fromRGB(170, 230, 90) })
	end
	if not waitAlive(1) then return end
	for _, p in spots do Util.FX("SporeCloud", { Position = p, Radius = 8, Duration = 6 }) end
	task.spawn(function()
		for _ = 1, 6 do
			if not alive() then return end
			for _, p in spots do Enemy.DamagePlayersAt(p, 8, 6, CONTEXT, "SporeCloud") end
			task.wait(1)
		end
	end)
	waitAlive(1.5)
end

function ATK.Burrow()
	local start = boss.pos
	for i = 1, 6 do
		setPos(start - Vector3.new(0, i * 2.4, 0))
		task.wait(0.08)
	end
	boss.spec.invulnerable = true
	local a = math.random() * 6.28
	local t = randomTargets(1)[1]
	local dest = t and ground(t.Position) or ground(boss.home + Vector3.new(math.cos(a) * 20, 0, math.sin(a) * 20))
	-- mantém dentro da arena
	local off = dest - boss.home
	if Vector3.new(off.X, 0, off.Z).Magnitude > 30 then
		local f = Vector3.new(off.X, 0, off.Z).Unit * 30
		dest = ground(boss.home + f)
	end
	Util.FX("Telegraph", { Position = dest, Radius = 10, Time = 1.5, Color = Color3.fromRGB(255, 90, 60) })
	if not waitAlive(1.5) then return end
	setPos(dest)
	boss.spec.invulnerable = false
	Util.FX("Slam", { Position = dest, Radius = 10 })
	Enemy.DamagePlayersAt(dest, 10, 15, CONTEXT, "Burrow")
	setVulnerable(true, 5)
	waitAlive(5)
	if alive() then setVulnerable(false) end
end

function ATK.SporeRing()
	local safeA = math.random() * math.pi * 2
	local safeW = math.rad(70)
	local center = boss.pos
	Util.FX("RingWarn", { Position = center, SafeAngle = safeA, SafeWidth = safeW, Time = 1.6, MaxRadius = 45 })
	if not waitAlive(1.6) then return end
	Util.FX("RingWave", { Position = center, SafeAngle = safeA, SafeWidth = safeW, Time = 2, MaxRadius = 45 })
	local hitSet = {}
	local t0 = os.clock()
	while os.clock() - t0 < 2 and alive() do
		local r = 45 * (os.clock() - t0) / 2
		for _, p in playersInArena() do
			local root = Util.Root(p)
			if root and not hitSet[p] then
				local d = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
				if math.abs(d.Magnitude - r) < 2.6 then
					local ang = math.atan2(d.Z, d.X)
					local diff = math.abs((ang - safeA + math.pi) % (2 * math.pi) - math.pi)
					if diff > safeW / 2 then
						hitSet[p] = true
						local hum = p.Character:FindFirstChildOfClass("Humanoid")
						if hum then
							local final = require(script.Parent.ProgressionService).DamagePlayer(p, hum, 18)
							Util.FX("PlayerHit", { Amount = math.floor(final + 0.5), Source = "SporeRing" }, p)
						end
					end
				end
			end
		end
		task.wait(0.08)
	end
	setVulnerable(true, 4)
	waitAlive(4)
	if alive() then setVulnerable(false) end
end

local POOL = {
	{ { "Slam", 4 }, { "SporeVolley", 3 }, { "Summon", 2 } },
	{ { "Slam", 3 }, { "SporeVolley", 2 }, { "SporeCloud", 3 }, { "Burrow", 3 }, { "Summon", 1 } },
	{ { "Slam", 2 }, { "SporeCloud", 2 }, { "Burrow", 2 }, { "SporeRing", 4 }, { "Summon", 1 } },
}
local GAP = { 2.2, 1.8, 1.5 }

local function pick(phase: number): string
	local pool = POOL[phase]
	local total = 0
	for _, e in pool do
		if e[1] ~= boss.last then total += e[2] end
	end
	local r = math.random() * total
	for _, e in pool do
		if e[1] ~= boss.last then
			r -= e[2]
			if r <= 0 then return e[1] end
		end
	end
	return pool[1][1]
end

local function phaseFor(frac: number): number
	if frac > 0.66 then return 1 elseif frac > 0.33 then return 2 end
	return 3
end

local function finish(reason: string)
	if not boss or boss.ended then return end
	boss.ended = true
	local b = boss
	for _, m in b.minions do if m.Parent then Enemy.Despawn(function(e) return e.model == m end) end end
	Targets.Unregister(b.model)
	if reason == "Victory" then
		Util.FX("BossDeath", { Position = b.pos + Vector3.new(0, 8, 0) })
		task.delay(1.2, function() b.model:Destroy() end)
	else
		b.model:Destroy()
	end
	boss = nil
	publish()
	Service.Ended:Fire(reason, b)
end

function Service.Active(): boolean
	return boss ~= nil and not boss.ended
end

-- inicia a luta (chamado pelo DungeonService quando alguém entra na arena)
function Service.Begin(spawnPos: Vector3)
	if boss or typeof(spawnPos) ~= "Vector3" then return end
	local n = playersInDungeon()
	local model = build()
	local home = ground(spawnPos)
	model:PivotTo(CFrame.new(home))
	model.Parent = workspace:FindFirstChild("Enemies") or workspace
	boss = { model = model, pos = home, home = home, yaw = 0, phase = 1, last = "", minions = {}, nextSummon = 0, ended = false, n = n, contribAll = {} }
	local maxHp = math.floor(BASE_HP * scaleFor(n))
	boss.spec = {
		maxHp = maxHp, kind = "Boss", radius = 7, context = CONTEXT, part = model:FindFirstChild("Cap"), noBar = true,
		vulnerableMult = 2,
		onDamage = function(player, amount)
			if player then boss.contribAll[player] = true end
			Util.FX("EnemyHit", { Model = model })
			return amount
		end,
		onDeath = function()
			local contrib = {}
			for p in boss.contribAll do if p.Parent then table.insert(contrib, p) end end
			for _, p in playersInArena() do
				if not table.find(contrib, p) then table.insert(contrib, p) end
			end
			finish("Victory")
			Service.Defeated:Fire(contrib)
		end,
	}
	Targets.Register(model, boss.spec)
	publish()
	Util.FX("Roar", {})
	local me = boss
	task.spawn(function()
		if not waitAlive(2.5) then return end
		local emptySince = nil
		while boss == me and not me.ended do
			-- sem jogadores vivos na arena por 8 s => derrota da equipe (reinicia a luta, sem perder progresso)
			if #playersInArena() == 0 then
				emptySince = emptySince or os.clock()
				if os.clock() - emptySince > 8 then finish("Wipe") return end
				task.wait(0.5)
			else
				emptySince = nil
				-- entrou mais gente na caverna: vida acompanha (mesma fração)
				local cur = playersInDungeon()
				if cur > me.n then
					local frac = me.spec.hp / me.spec.maxHp
					me.spec.maxHp = math.floor(BASE_HP * scaleFor(cur))
					me.spec.hp = me.spec.maxHp * frac
					me.n = cur
				end
				local ph = phaseFor(me.spec.hp / me.spec.maxHp)
				if ph > me.phase then
					me.phase = ph
					me.spec.invulnerable = true
					setVulnerable(false)
					Util.FX("Roar", {})
					Util.Notify(nil, ph == 2 and "THE MATRIARCH RELEASES HER SPORES!" or "THE MATRIARCH IS ENRAGED!", "danger", 3)
					waitAlive(2)
					if me.ended then return end
					me.spec.invulnerable = false
				end
				publish()
				local atk = pick(me.phase)
				me.last = atk
				local ok, err = pcall(ATK[atk])
				if not ok then warn("[Boss] " .. atk .. ": " .. tostring(err)) end
				if me.ended then return end
				publish()
				waitAlive(GAP[me.phase])
			end
		end
	end)
end

function Service.Abort()
	finish("Reset")
end

function Service.Init(d)
	Enemy = d.EnemyService
end

function Service.Start() end -- bootstrap do Main (a luta começa via Begin)

return Service
