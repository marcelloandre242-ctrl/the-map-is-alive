--!nonstrict
-- EnemyService: inimigos PvE controlados 100% pelo servidor (sem Humanoid: modelos ancorados movidos por PivotTo).
-- Máquina de estados: IDLE -> CHASE -> WINDUP (aviso visual) -> ATTACK -> RECOVER -> (RETURN) -> DEAD.
-- Inimigos longe de todos os jogadores dormem. Nunca entram/perseguem dentro da SafeZone (Central Haven).
-- Contexto: inimigos do mundo só atacam jogadores fora da caverna; inimigos da caverna só quem está nela.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Balance = require(ReplicatedStorage.Shared.BalanceConfig)

-- 2026-11-09: população por ilha (dificuldade segue a campanha: Floresta < Highlands < Ruins < Scar)
-- { tipo, peso, estágio mínimo de Corrupção, só à noite?, máximo vivo }
local ISLAND_KINDS = {
	Forest = { { "Crawler", 4, 0 }, { "SporeSpitter", 2, 1 }, { "RootParasite", 1, 2 }, { "RootGuardian", 1, 1, true, 1 } },
	Highlands = { { "Crawler", 2, 0 }, { "Predator", 3, 0 }, { "RootParasite", 1, 1 } },
	Ruins = { { "Sentinel", 3, 0 }, { "Predator", 2, 0 }, { "SporeSpitter", 1, 0 } },
	Scar = { { "Aberration", 2, 0 }, { "Sentinel", 2, 0 }, { "Predator", 2, 0 }, { "Colossus", 1, 0, false, 1 } },
}
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry)

local Service = {}
Service.Died = Util.Signal() -- (model, kind, killer, opts)

local Inventory, Corruption, World, Prog
local folder: Folder
local enemies: { [Model]: any } = {}
local count = 0

local DEFS = {
	Crawler = { hp = 40, dmg = 10, speed = 15, range = 5, windup = 0.45, cd = 1.4, aggro = 60, radius = 2,
		loot = { { "Fiber", 1, 0.5 }, { "CorruptedCrystal", 1, 0.3 } } },
	SporeSpitter = { hp = 32, dmg = 12, speed = 9, range = 36, keep = 18, windup = 0.7, cd = 2.6, aggro = 70, radius = 2,
		projectile = { speed = 40, radius = 4 }, loot = { { "Crystal", 1, 0.5 }, { "CorruptedCrystal", 1, 0.4 } } },
	RootParasite = { hp = 60, dmg = 16, speed = 11, range = 26, windup = 1.2, cd = 3.4, aggro = 60, radius = 2.5, burrow = { radius = 6 },
		loot = { { "Wood", 2, 0.6 }, { "CorruptedCrystal", 1, 0.5 } } },
	-- 2026-11-09: famílias novas (attack = forma do golpe; todos telegrafados no chão antes do dano)
	RootGuardian = { hp = 220, dmg = 22, speed = 7, range = 9, windup = 1.1, cd = 3.2, aggro = 55, radius = 3.5, attack = "Slam", aoe = 7, reach = 4,
		loot = { { "Wood", 4, 1 }, { "CorruptedCrystal", 2, 0.8 } } },
	Predator = { hp = 110, dmg = 16, speed = 17, range = 18, keep = 6, windup = 0.7, cd = 2.8, aggro = 75, radius = 2.5, attack = "Leap", aoe = 4.5,
		loot = { { "Fiber", 3, 0.8 }, { "CorruptedCrystal", 1, 0.8 } } },
	Sentinel = { hp = 180, dmg = 18, speed = 9, range = 10, windup = 0.8, cd = 2.4, aggro = 60, radius = 2.5, attack = "Thrust", aoe = 3.6, reach = 6.5, guard = 0.4,
		loot = { { "Stone", 4, 1 }, { "CorruptedCrystal", 2, 0.8 }, { "PureCrystal", 1, 0.15 } } },
	Colossus = { hp = 600, dmg = 34, speed = 5, range = 12, windup = 1.6, cd = 4.5, aggro = 50, radius = 6, attack = "Quake", aoe = 11, weak = 2.5,
		loot = { { "Stone", 8, 1 }, { "IronOre", 3, 0.8 }, { "PureCrystal", 1, 0.6 } } },
	Aberration = { hp = 400, dmg = 24, speed = 11, range = 20, windup = 1.0, cd = 3.0, aggro = 65, radius = 3, attack = "Alternate", aoe = 9,
		loot = { { "CorruptedCrystal", 4, 1 }, { "PureCrystal", 1, 0.4 } } },
}
for k, d in DEFS do
	if not d.attack then d.attack = (k == "Crawler" and "Bite") or (k == "SporeSpitter" and "Projectile") or "Burrow" end
end
Service.Defs = DEFS

local function part(parent, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	if shape == "Ball" then p.Shape = Enum.PartType.Ball elseif shape == "Cyl" then p.Shape = Enum.PartType.Cylinder end
	if shape == "Ellipsoid" then
		local m = Instance.new("SpecialMesh") m.MeshType = Enum.MeshType.Sphere m.Parent = p
	end
	p.Parent = parent
	return p
end

-- Diretiva 7.0: modelos 3D reais (ReplicatedStorage.Assets3D) quando disponíveis. Raiz invisível = PrimaryPart
-- (posição/alvo/barra), pivô nos pés => a criatura pisa no chão. Sem malha => silhueta antiga de primitivas.
local MESH_SIZE = {
	Crawler = Vector3.new(3.3, 3.2, 3.1),
	SporeSpitter = Vector3.new(2.8, 4.1, 2.8),
	RootParasite = Vector3.new(2.6, 3.4, 4.0),
	-- proporções das malhas geradas (sem esticar)
	RootGuardian = Vector3.new(7.18, 8, 3.08),
	Predator = Vector3.new(2.3, 5.25, 6.1),
	Sentinel = Vector3.new(4.58, 7, 2.62),
	Colossus = Vector3.new(13.3, 14, 8.05),
	Aberration = Vector3.new(4.37, 7, 5.59),
}

local function buildMesh(kind: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("Assets3D")
	local src = folder and folder:FindFirstChild(kind)
	local size = MESH_SIZE[kind]
	if not (src and src:IsA("MeshPart") and size) then return nil end
	local m = Instance.new("Model")
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- StreamingEnabled: inimigo chega inteiro
	m.Name = kind
	local root = part(m, size * Vector3.new(0.8, 0.8, 0.8), CFrame.new(0, size.Y / 2, 0), Color3.new(1, 1, 1))
	root.Name = "Root"
	root.Transparency = 1
	root.PivotOffset = CFrame.new(0, -size.Y / 2, 0)
	m.PrimaryPart = root
	local mesh = src:Clone()
	mesh.Name = "Body"
	mesh.Size = size
	mesh.Anchored, mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = true, false, false, false
	mesh.CastShadow = true
	mesh.CFrame = CFrame.new(0, size.Y / 2, 0)
	mesh.Parent = m
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(210, 90, 255)
	glow.Range = 7
	glow.Brightness = 0.6
	glow.Shadows = false
	glow.Parent = root
	return m
end

-- silhuetas que comunicam a função (rastejador baixo e rápido, cuspidor bulboso, parasita de raiz alongado)
local function build(kind: string): Model
	local meshModel = buildMesh(kind)
	if meshModel then return meshModel end
	local m = Instance.new("Model")
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- StreamingEnabled: inimigo chega inteiro
	m.Name = kind
	local I = CFrame.identity
	if kind == "Crawler" then
		local body = part(m, Vector3.new(3, 1.6, 3.8), I * CFrame.new(0, 1.1, 0), Color3.fromRGB(70, 30, 90), nil, "Ellipsoid")
		m.PrimaryPart = body
		for _, sx in { -1, 1 } do
			part(m, Vector3.new(0.4, 0.4, 0.4), CFrame.new(sx * 0.6, 1.5, -1.7), Color3.fromRGB(255, 80, 200), Enum.Material.Neon, "Ball")
			for k = -1, 1 do
				part(m, Vector3.new(0.3, 1.4, 0.3), CFrame.new(sx * 1.6, 0.6, k * 1) * CFrame.Angles(0, 0, math.rad(-35 * sx)), Color3.fromRGB(40, 16, 50))
			end
		end
	elseif kind == "SporeSpitter" then
		local body = part(m, Vector3.new(3, 3.6, 3), CFrame.new(0, 2, 0), Color3.fromRGB(110, 60, 120), nil, "Ellipsoid")
		m.PrimaryPart = body
		part(m, Vector3.new(1.4, 0.9, 1.2), CFrame.new(0, 2.6, -1.3), Color3.fromRGB(200, 255, 120), Enum.Material.Neon, "Ellipsoid")
		for k = 1, 4 do
			local a = k * 1.57
			part(m, Vector3.new(0.5, 1.6, 0.5), CFrame.new(math.cos(a) * 1.2, 0.5, math.sin(a) * 1.2) * CFrame.Angles(math.sin(a) * 0.5, 0, -math.cos(a) * 0.5), Color3.fromRGB(60, 30, 70))
		end
		for k = 1, 3 do
			part(m, Vector3.new(0.5, 0.5, 0.5), CFrame.new(math.cos(k * 2) * 1.3, 2.8 + k * 0.2, math.sin(k * 2) * 1.3), Color3.fromRGB(190, 255, 140), Enum.Material.Neon, "Ball")
		end
	else -- RootParasite
		local body = part(m, Vector3.new(4.5, 1.2, 1.2), CFrame.new(0, 1, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(30, 22, 34), Enum.Material.Wood, "Cyl")
		m.PrimaryPart = body
		part(m, Vector3.new(1.6, 1.6, 1.6), CFrame.new(0, 1.3, -2.2), Color3.fromRGB(45, 30, 50), Enum.Material.Wood, "Ball")
		part(m, Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 1.6, -2.9), Color3.fromRGB(200, 70, 255), Enum.Material.Neon, "Ball")
		for k = 1, 3 do
			part(m, Vector3.new(0.3, 2, 0.3), CFrame.new(0, 2, 1.6 - k * 0.9) * CFrame.Angles(math.rad(-20), 0, math.rad((k - 2) * 25)), Color3.fromRGB(160, 60, 220), Enum.Material.Neon)
		end
	end
	return m
end

local function inSafeZone(pos: Vector3): boolean
	for _, z in CollectionService:GetTagged("SafeZone") do
		if z:IsA("BasePart") and Util.InZone(z, pos, 4) then return true end
	end
	return false
end
Service.InSafeZone = inSafeZone

local function playerContext(p: Player): string?
	local c = p:GetAttribute("InDungeon")
	return (type(c) == "string" and c ~= "") and c or nil
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local function refreshGroundParams()
	local ex = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ex, p.Character) end
	end
	local fx = workspace:FindFirstChild("ClientFX")
	if fx then table.insert(ex, fx) end
	groundParams.FilterDescendantsInstances = ex
end

local function groundY(x: number, z: number, fromY: number): number?
	local hit = workspace:Raycast(Vector3.new(x, fromY + 6, z), Vector3.new(0, -40, 0), groundParams)
	return hit and hit.Position.Y or nil
end
Service.GroundY = function(x, z, fromY)
	refreshGroundParams()
	return groundY(x, z, fromY)
end

local function giveLoot(e)
	local def = DEFS[e.kind]
	for _, p in Targets.Contributors(e.spec, Config.Combat.LootShareWindow) do
		local got = {}
		for _, l in def.loot do
			if math.random() < l[3] then
				if Inventory.Add(p, l[1], l[2]) > 0 then table.insert(got, "+" .. l[2] .. " " .. l[1]) end
			end
		end
		if #got > 0 then Util.FX("LootText", { Position = e.pos, Text = table.concat(got, "  ") }, p) end
	end
end

local function kill(e, killer)
	if e.dead then return end
	e.dead = true
	enemies[e.model] = nil
	count -= 1
	Util.FX("EnemyDie", { Position = e.pos, Kind = e.kind })
	giveLoot(e)
	Service.Died:Fire(e.model, e.kind, killer, e.opts)
	-- dissolução: afunda e some (0.6 s) antes de remover
	task.spawn(function()
		local m = e.model
		for k = 1, 6 do
			if not m.Parent then return end
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and p.Name ~= "Root" then p.Transparency = math.min(1, p.Transparency + 0.17) end
			end
			m:PivotTo(m:GetPivot() + Vector3.new(0, -0.25, 0))
			task.wait(0.1)
		end
		m:Destroy()
	end)
end

-- opts: { home = Vector3, context = "InfectedRoots"?, room = string?, hpScale = number?, leash = number? }
function Service.Spawn(kind: string, pos: Vector3, opts): Model?
	local def = DEFS[kind]
	if not def or count >= Config.Combat.MaxEnemies then return nil end
	opts = opts or {}
	if not opts.context and inSafeZone(pos) then return nil end
	refreshGroundParams()
	local y = groundY(pos.X, pos.Z, pos.Y + 10) or pos.Y
	local m = build(kind)
	local start = Vector3.new(pos.X, y, pos.Z)
	m:PivotTo(CFrame.new(start))
	m:SetAttribute("EnemyKind", kind)
	m.Parent = folder
	local e = {
		model = m, kind = kind, pos = start, home = opts.home or start, opts = opts, context = opts.context,
		state = "IDLE", target = nil, nextAttack = 0, stunUntil = 0, yaw = math.random() * 6.28, dead = false,
	}
	-- RPG (2026-11-09): dificuldade por ilha + participantes ativos (BalanceConfig). Quem já passa hpScale
	-- (caverna/chefe escalam por conta própria) não recebe a escala por jogadores de novo.
	local row = opts.context and Balance.Islands.Cave or nil
	if not row then
		local isl = Islands.At(start)
		row = (isl and Balance.Islands[isl.Id]) or Balance.Islands.Forest
	end
	local n = 1
	if not opts.hpScale then
		n = 0
		for _, p in Players:GetPlayers() do
			local r = Util.Root(p)
			if r and playerContext(p) == opts.context and (r.Position - start).Magnitude <= Balance.PlayerScaling.Range then n += 1 end
		end
		n = math.clamp(n, 1, Balance.PlayerScaling.MaxPlayers)
	end
	e.dmgMul = row.Damage * (1 + Balance.PlayerScaling.DamagePerExtra * (n - 1))
	local maxHp = math.floor(def.hp * (opts.hpScale or 1) * row.HP * (1 + Balance.PlayerScaling.HPPerExtra * (n - 1)))
	m:SetAttribute("Scale", n)
	e.spec = {
		maxHp = maxHp, kind = kind, radius = def.radius, context = opts.context, part = m.PrimaryPart, barHeight = 3,
		onDamage = function(player, amount)
			if player and not e.target then e.target = player end
			e.hitUntil = os.clock() + 0.18
			-- Sentinela: escudo reduz golpes vindos da frente (flanquear compensa)
			if def.guard and player then
				local r = Util.Root(player)
				if r then
					local to = Vector3.new(r.Position.X - e.pos.X, 0, r.Position.Z - e.pos.Z)
					local fwd = CFrame.Angles(0, e.yaw, 0).LookVector
					if to.Magnitude > 0.1 and fwd:Dot(to.Unit) > 0.35 then
						Util.FX("RuneFail", { Position = e.pos + Vector3.new(0, 2, 0) })
						return amount * def.guard
					end
				end
			end
			Util.FX("EnemyHit", { Model = m })
			return amount
		end,
		onDeath = function(player) kill(e, player) end,
	}
	Targets.Register(m, e.spec)
	enemies[m] = e
	count += 1
	return m
end

function Service.Stun(model: Model, seconds: number)
	local e = enemies[model]
	if e then
		e.stunUntil = os.clock() + seconds
		e.state = "CHASE"
		Util.FX("Stun", { Model = model, Duration = seconds })
	end
end

function Service.Count(): number return count end

function Service.Alive(filter: ((any) -> boolean)?): number
	local k = 0
	for _, e in enemies do
		if not e.dead and (not filter or filter(e)) then k += 1 end
	end
	return k
end

function Service.Despawn(filter: (any) -> boolean)
	for m, e in enemies do
		if filter(e) then
			Targets.Unregister(m)
			enemies[m] = nil
			count -= 1
			e.dead = true
			m:Destroy()
		end
	end
end

-- remove todos os inimigos de um contexto (nil = mundo; "*" = todos). Usado por resets e testes.
function Service.DespawnAll(ctx: string?)
	Service.Despawn(function(e) return ctx == "*" or e.context == ctx end)
end

local function damagePlayersAt(pos: Vector3, radius: number, dmg: number, context: string?, source: string)
	for _, p in Players:GetPlayers() do
		local root = Util.Root(p)
		if root and playerContext(p) == context then
			local flat = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z).Magnitude
			if flat <= radius and math.abs(root.Position.Y - pos.Y) < 9 then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				if hum then
					local final = dmg
					if Prog then final = Prog.DamagePlayer(p, hum, dmg) else hum:TakeDamage(dmg) end
					Util.FX("PlayerHit", { Amount = math.floor(final + 0.5), Source = source }, p)
				end
			end
		end
	end
end
Service.DamagePlayersAt = damagePlayersAt

local function nearestPlayer(e, range: number): (Player?, BasePart?)
	local best, bestRoot, bd = nil, nil, range
	for _, p in Players:GetPlayers() do
		local root = Util.Root(p)
		if root and playerContext(p) == e.context and (e.context or not inSafeZone(root.Position)) then
			local d = (root.Position - e.pos).Magnitude
			if d < bd then best, bestRoot, bd = p, root, d end
		end
	end
	return best, bestRoot
end

local function anyPlayerNear(pos: Vector3, r: number): boolean
	for _, p in Players:GetPlayers() do
		local root = Util.Root(p)
		if root and (root.Position - pos).Magnitude < r then return true end
	end
	return false
end

local function moveTowards(e, goal: Vector3, speed: number, dt: number, keepDist: number?)
	local flat = Vector3.new(goal.X - e.pos.X, 0, goal.Z - e.pos.Z)
	local dist = flat.Magnitude
	if dist > 0.1 then e.yaw = math.atan2(-flat.X, -flat.Z) end
	local want = dist - (keepDist or 0)
	if want > 0.2 then
		local step = flat.Unit * math.min(speed * dt, want)
		local nx, nz = e.pos.X + step.X, e.pos.Z + step.Z
		if not e.context and inSafeZone(Vector3.new(nx, e.pos.Y, nz)) then return end -- nunca invade a vila
		local y = groundY(nx, nz, e.pos.Y)
		if y and math.abs(y - e.pos.Y) < 6 then
			e.pos = Vector3.new(nx, y, nz)
		end
	end
end

local function dmgOf(e): number
	return math.floor(DEFS[e.kind].dmg * (e.dmgMul or 1) + 0.5)
end

local function resolveAttack(e)
	local def = DEFS[e.kind]
	local fwd = CFrame.Angles(0, e.yaw, 0).LookVector
	local atk = e.curAttack or def.attack
	if atk == "Slam" or atk == "Thrust" then
		local at = e.pos + fwd * (def.reach or 3)
		damagePlayersAt(at, def.aoe, dmgOf(e), e.context, e.kind)
		Util.FX(atk == "Slam" and "Slam" or "RootBurst", { Position = at, Radius = def.aoe })
		return
	elseif atk == "Leap" then
		local tp = e.aimPoint
		if tp then
			-- salta até o ponto marcado (nunca para dentro da vila)
			if e.context or not inSafeZone(tp) then e.pos = tp end
			damagePlayersAt(tp, def.aoe, dmgOf(e), e.context, e.kind)
			Util.FX("RootBurst", { Position = tp, Radius = def.aoe })
		end
		return
	elseif atk == "Quake" or atk == "Ring" then
		damagePlayersAt(e.pos, def.aoe, dmgOf(e), e.context, e.kind)
		Util.FX("Slam", { Position = e.pos, Radius = def.aoe })
		if atk == "Quake" and def.weak then
			-- ponto fraco: depois do tremor fica exposto (dano em dobro pelo TargetRegistry)
			e.spec.vulnerable = true
			e.model:SetAttribute("Vulnerable", true)
			Util.FX("BossVulnerable", { Position = e.pos + Vector3.new(0, 5, 0), Model = e.model, Duration = def.weak })
			task.delay(def.weak, function()
				if not e.dead then e.spec.vulnerable = false e.model:SetAttribute("Vulnerable", false) end
			end)
		end
		return
	end
	if e.kind == "Crawler" then
		local fwd = CFrame.Angles(0, e.yaw, 0).LookVector
		damagePlayersAt(e.pos + fwd * 2.5, 4.5, dmgOf(e), e.context, e.kind)
	elseif e.kind == "SporeSpitter" then
		-- projétil lento até um PONTO fixo: quem sair do marcador desvia
		local tp = e.aimPoint
		if not tp then return end
		local from = e.pos + Vector3.new(0, 2.6, 0)
		local t = (tp - from).Magnitude / def.projectile.speed
		Util.FX("Projectile", { From = from, To = tp, Time = t, Color = Color3.fromRGB(190, 255, 120), Radius = def.projectile.radius })
		local ctx = e.context
		local d = dmgOf(e)
		task.delay(t, function() damagePlayersAt(tp, def.projectile.radius, d, ctx, e.kind) end)
	elseif e.kind == "RootParasite" then
		local tp = e.aimPoint
		if tp then
			damagePlayersAt(tp, def.burrow.radius, dmgOf(e), e.context, e.kind)
			Util.FX("RootBurst", { Position = tp, Radius = def.burrow.radius })
		end
	end
end

local function step(e, dt: number)
	local def = DEFS[e.kind]
	local now = os.clock()
	if now < e.stunUntil then return end
	if e.state == "WINDUP" then
		if now >= e.windupEnd then
			resolveAttack(e)
			e.state = "RECOVER"
			e.recoverEnd = now + 0.4
		end
		return
	elseif e.state == "RECOVER" then
		if now >= e.recoverEnd then e.state = "CHASE" end
		return
	end
	-- alvo válido?
	local root = e.target and Util.Root(e.target)
	if e.target and (not root or playerContext(e.target) ~= e.context or (not e.context and inSafeZone(root.Position))) then
		e.target, root = nil, nil
	end
	if not e.target then
		e.target, root = nearestPlayer(e, def.aggro)
	end
	local leash = e.opts.leash or Config.Combat.Leash
	if (e.pos - e.home).Magnitude > leash then
		e.target, root = nil, nil
		e.state = "RETURN"
	end
	if not root then
		if (e.pos - e.home).Magnitude > 3 then
			moveTowards(e, e.home, def.speed * 0.8, dt)
		else
			e.state = "IDLE"
		end
		return
	end
	e.state = "CHASE"
	local tpos = root.Position
	local dist = Vector3.new(tpos.X - e.pos.X, 0, tpos.Z - e.pos.Z).Magnitude
	if dist <= def.range and now >= e.nextAttack then
		-- aviso visual antes de todo ataque perigoso
		e.state = "WINDUP"
		e.windupEnd = now + def.windup
		e.nextAttack = now + def.cd
		local flat = Vector3.new(tpos.X - e.pos.X, 0, tpos.Z - e.pos.Z)
		if flat.Magnitude > 0.1 then e.yaw = math.atan2(-flat.X, -flat.Z) end
		local atk = def.attack
		if atk == "Alternate" then
			-- Aberração: perto = anel de esporos em volta de si; longe = bote até o alvo
			atk = (dist < def.aoe * 0.8) and "Ring" or "Leap"
		end
		e.curAttack = atk
		local fwd = CFrame.Angles(0, e.yaw, 0).LookVector
		if atk == "Slam" or atk == "Thrust" then
			Util.FX("Telegraph", { Position = e.pos + fwd * (def.reach or 3), Radius = def.aoe, Time = def.windup })
		elseif atk == "Quake" or atk == "Ring" then
			Util.FX("Telegraph", { Position = e.pos, Radius = def.aoe, Time = def.windup, Color = Color3.fromRGB(220, 70, 255) })
		elseif atk == "Leap" then
			local gy = groundY(tpos.X, tpos.Z, tpos.Y) or (tpos.Y - 3)
			e.aimPoint = Vector3.new(tpos.X, gy, tpos.Z)
			Util.FX("Telegraph", { Position = e.aimPoint, Radius = def.aoe, Time = def.windup })
		elseif e.kind == "Crawler" then
			Util.FX("Telegraph", { Position = e.pos + fwd * 2.5, Radius = 4.5, Time = def.windup })
		else
			local gy = groundY(tpos.X, tpos.Z, tpos.Y) or (tpos.Y - 3)
			e.aimPoint = Vector3.new(tpos.X, gy, tpos.Z)
			local r = e.kind == "SporeSpitter" and def.projectile.radius or def.burrow.radius
			Util.FX("Telegraph", { Position = e.aimPoint, Radius = r, Time = def.windup + (e.kind == "SporeSpitter" and 0.9 or 0) })
		end
		return
	end
	moveTowards(e, tpos, def.speed, dt, def.keep or (def.range * 0.6))
end

function Service.Init(d)
	Inventory = d.InventoryService
	Corruption = d.CorruptionService
	World = d.WorldService
	Prog = d.ProgressionService
end

function Service.Start()
	folder = workspace:FindFirstChild("Enemies") or Instance.new("Folder")
	folder.Name = "Enemies"
	folder.Parent = workspace
	if Config.Mode ~= "Survival" then return end
	-- laço único de IA (10 Hz), só para inimigos perto de jogadores
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Config.Combat.Tick)
			local now = os.clock()
			local dt = math.min(0.3, now - last)
			last = now
			if count > 0 then
				refreshGroundParams()
				for m, e in enemies do
					if not e.dead and m.Parent then
						if anyPlayerNear(e.pos, Config.Combat.ActiveRange) then
							local ok, err = pcall(step, e, dt)
							if not ok then warn("[Enemy] " .. tostring(err)) end
							-- pose (10 Hz, só visual): preparação inclina para trás, golpe avança, andar balança, dano estremece
							local pose, lift = CFrame.identity, 0
							if e.state == "WINDUP" then
								pose = CFrame.Angles(math.rad(14), 0, 0)
								lift = (DEFS[e.kind].attack == "Leap") and 0.6 or 0.25
							elseif e.state == "RECOVER" then
								pose = CFrame.Angles(math.rad(-16), 0, 0)
							elseif e.state == "CHASE" or e.state == "RETURN" then
								lift = math.abs(math.sin(now * 7 + e.yaw)) * 0.35
								pose = CFrame.Angles(0, 0, math.sin(now * 7 + e.yaw) * 0.06)
							else
								lift = math.sin(now * 1.6 + e.yaw) * 0.12
							end
							if e.hitUntil and now < e.hitUntil then pose *= CFrame.Angles(math.rad(-8), 0, math.rad(math.random(-6, 6))) end
							m:PivotTo(CFrame.new(e.pos + Vector3.new(0, lift, 0)) * CFrame.Angles(0, e.yaw, 0) * pose)
						end
					elseif not m.Parent then
						enemies[m] = nil
						count -= 1
					end
				end
			end
		end
	end)
	-- spawns ambientes nos pontos EnemySpawn (quantidade cresce com o estágio de Corrupção)
	task.spawn(function()
		local owned: { [Instance]: { Model } } = {}
		while true do
			task.wait(6)
			local stage = Corruption and Corruption.Stage() or 1
			for _, sp in CollectionService:GetTagged("EnemySpawn") do
				if sp:IsA("BasePart") then
					local list = owned[sp] or {}
					owned[sp] = list
					for i = #list, 1, -1 do
						if not list[i].Parent then table.remove(list, i) end
					end
					local night = World and World.IsNight()
					local want = sp:GetAttribute("Region") == "Forest" and ((night or stage >= 2) and 1 or 0) or math.clamp(stage, 1, 3)
					if #list < want and anyPlayerNear(sp.Position, 120) then
						local isl = Islands.At(sp.Position)
						local pool = ISLAND_KINDS[isl and isl.Id or ""] or ISLAND_KINDS.Forest
						local opts, sum = {}, 0
						for _, k in pool do
							local okStage = stage >= k[3]
							local okNight = not k[4] or night
							local okMax = not k[5] or Service.Alive(function(x) return x.kind == k[1] end) < k[5]
							if okStage and okNight and okMax then
								table.insert(opts, k)
								sum += k[2]
							end
						end
						local kind = "Crawler"
						local roll = math.random() * math.max(sum, 0.001)
						for _, k in opts do
							roll -= k[2]
							if roll <= 0 then kind = k[1] break end
						end
						local a = math.random() * 6.28
						local m = Service.Spawn(kind, sp.Position + Vector3.new(math.cos(a) * 6, 0, math.sin(a) * 6), { home = sp.Position })
						if m then table.insert(list, m) end
					end
				end
			end
		end
	end)
end

return Service
