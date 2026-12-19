--!strict
-- FaunaService (servidor, autoritativo): animais vivos por hábitat (Shared.FaunaDefinitions).
-- • Cada animal = 1 Part âncora invisível em workspace.Fauna (posição/rotação + atributos Species/State/Taint).
--   O visual (modelo, animação, corrupção gradual) é montado no CLIENTE (FaunaController) — barato para o servidor.
-- • População limitada por hábitat e total; só existe/pensa perto de jogadores; longe = volta à contagem virtual.
-- • Comportamento: vagar, pastar/bicar, descansar, alerta ao jogador, fuga, dormir/esconder fora do horário ativo.
-- • Corrupção: espécies com CorruptsTo acumulam Taint em região corrompida (à noite ou perto de ninho ativo);
--   estágios visíveis no cliente e, em 1.0, viram a variante HOSTIL (IA, ataques telegrafados, alvo de combate, loot).
-- • Nunca há animal hostil dentro da SafeZone (vila). Dano em jogador só aqui, no servidor.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Defs = require(ReplicatedStorage.Shared.FaunaDefinitions)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local WorldClock = require(ReplicatedStorage.Shared.WorldClock)
local CorruptionLevels = require(ReplicatedStorage.Shared.CorruptionLevels)
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry)

local Service = {}
local F = Config.Fauna
local Inventory: any, Enemy: any
local folder: Folder

type Animal = {
	id: number, species: string, def: any, part: Part, habitat: any, home: Vector3,
	pos: Vector3, yaw: number, alt: number, altGoal: number,
	state: string, stateUntil: number, goal: Vector3?, speed: number,
	taint: number, uneasy: boolean, hostile: boolean, spec: any?, target: Player?,
	nextAttack: number, windupEnd: number, aim: Vector3?, dashFrom: Vector3?, dashT0: number, dashTime: number, hit: { [Player]: boolean },
	farSince: number?, dead: boolean, nextSense: number, sentState: string?, sentTaint: number,
}

local animals: { [Part]: Animal } = {}
local habCount: { [string]: number } = {}
local habNext: { [string]: number } = {}
local total, corrupted, nextId = 0, 0, 0

----------------------------------------------------------------------------- utilitários
local function habGeom(h): (Vector3, number)
	if h.Island then
		local isl = Islands.Get(h.Island)
		if isl then return isl.Center, isl.Radius * 0.85 end
	end
	return h.Center, h.Radius
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function refreshRay()
	local ex: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ex, p.Character) end
	end
	for _, n in { "Enemies", "ClientFX" } do
		local f = workspace:FindFirstChild(n)
		if f then table.insert(ex, f) end
	end
	rayParams.FilterDescendantsInstances = ex
end

-- chão válido (sem água). terrainOnly = só Terrain (pontos de nascimento: nunca em telhados/árvores)
local function ground(x: number, z: number, fromY: number, depth: number, terrainOnly: boolean?): number?
	local hit = workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -depth, 0), rayParams)
	if not hit then return nil end
	if hit.Material == Enum.Material.Water then return nil end
	if terrainOnly and hit.Instance ~= workspace.Terrain then return nil end
	return hit.Position.Y
end

local function inSafe(pos: Vector3): boolean
	return Enemy and Enemy.InSafeZone and Enemy.InSafeZone(pos) or false
end

local function activePlayers(): { { p: Player, root: BasePart } }
	local out = {}
	for _, p in Players:GetPlayers() do
		local r = Util.Root(p)
		local dun = p:GetAttribute("InDungeon")
		if r and (type(dun) ~= "string" or dun == "") then table.insert(out, { p = p, root = r }) end
	end
	return out
end

local function nearest(list, pos: Vector3, range: number, skipSafe: boolean?): (Player?, BasePart?, number)
	local best, br, bd = nil, nil, range
	for _, e in list do
		local d = (e.root.Position - pos).Magnitude
		if d < bd and not (skipSafe and inSafe(e.root.Position)) then best, br, bd = e.p, e.root, d end
	end
	return best, br, bd
end

local function isNight(): boolean
	return WorldClock.Nightness(WorldClock.Hour(Util.State())) > 0.5
end
local function activeNow(def, night: boolean): boolean
	return def.Active == "Both" or (def.Active == "Day" and not night) or (def.Active == "Night" and night)
end

local nests: { Vector3 } = {}
local function refreshNests()
	table.clear(nests)
	for _, m in CollectionService:GetTagged("CorruptionNest") do
		if m:IsDescendantOf(workspace) and m:GetAttribute("Active") ~= false then
			local ok, cf = pcall(function() return (m :: any):GetPivot() end)
			if ok then table.insert(nests, cf.Position) end
		end
	end
end
local function nearNest(pos: Vector3): boolean
	for _, n in nests do
		if (n - pos).Magnitude < F.NestRange then return true end
	end
	return false
end

local function setState(a: Animal, s: string, dur: number)
	a.state = s
	a.stateUntil = os.clock() + dur
end

----------------------------------------------------------------------------- vida e morte
local function giveLoot(a: Animal)
	if not a.def.Loot or not a.spec then return end
	for _, p in Targets.Contributors(a.spec, Config.Combat.LootShareWindow) do
		local got = {}
		for _, l in a.def.Loot do
			if math.random() < l[3] and Inventory.Add(p, l[1], l[2]) > 0 then table.insert(got, "+" .. l[2] .. " " .. l[1]) end
		end
		if #got > 0 then Util.FX("LootText", { Position = a.pos, Text = table.concat(got, "  ") }, p) end
	end
end

local function remove(a: Animal)
	if a.dead then return end
	a.dead = true
	animals[a.part] = nil
	total -= 1
	habCount[a.habitat.Id] = math.max(0, (habCount[a.habitat.Id] or 1) - 1)
	if a.hostile then corrupted -= 1 end
	Targets.Unregister(a.part)
end

local function despawn(a: Animal)
	remove(a)
	a.part:Destroy()
end

local function kill(a: Animal)
	if a.dead then return end
	giveLoot(a)
	remove(a)
	habNext[a.habitat.Id] = os.clock() + F.RespawnDelay
	Util.FX("EnemyDie", { Position = a.pos, Kind = a.species })
	a.part:SetAttribute("State", "DEAD")
	task.delay(1.2, function() a.part:Destroy() end) -- cliente dissolve o corpo
end

local function makeHostile(a: Animal)
	a.hostile = true
	corrupted += 1
	a.part:SetAttribute("Hostile", true)
	local def = a.def
	a.spec = {
		maxHp = def.Hp or 60, kind = a.species, radius = 2.4, context = nil, part = a.part, barHeight = 5,
		onDamage = function(player: Player?, amount: number)
			if player and not a.target then a.target = player end
			Util.FX("FaunaHit", { Part = a.part })
			return amount
		end,
		onDeath = function() kill(a) end,
	}
	Targets.Register(a.part, a.spec)
end

local function setSpecies(a: Animal, species: string)
	a.species = species
	a.def = Defs.Species[species]
	a.part.Name = species
	a.part:SetAttribute("Species", species)
end

local function transform(a: Animal)
	local to = a.def.CorruptsTo
	if not to or corrupted >= F.MaxCorrupted then return end
	setSpecies(a, to)
	a.taint = 1
	a.part:SetAttribute("Taint", 1)
	makeHostile(a)
	setState(a, "RECOVER", 1.6) -- pausa dramática da transformação
	Util.FX("FaunaTransform", { Part = a.part, Position = a.pos })
end

local function spawnAnimal(h, species: string, pos: Vector3): Animal
	nextId += 1
	local p = Instance.new("Part")
	p.Name = species
	p.Size = Vector3.new(1, 1, 1)
	p.Transparency = 1
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.CFrame = CFrame.new(pos)
	p:SetAttribute("Id", nextId)
	p:SetAttribute("Species", species)
	p:SetAttribute("State", "IDLE")
	p:SetAttribute("Taint", 0)
	local a: Animal = {
		id = nextId, species = species, def = Defs.Species[species], part = p, habitat = h, home = pos,
		pos = pos, yaw = math.random() * math.pi * 2, alt = 0, altGoal = 0,
		state = "IDLE", stateUntil = os.clock() + math.random() * 3, goal = nil, speed = 0,
		taint = 0, uneasy = false, hostile = false, spec = nil, target = nil,
		nextAttack = 0, windupEnd = 0, aim = nil, dashFrom = nil, dashT0 = 0, dashTime = 0, hit = {},
		farSince = nil, dead = false, nextSense = 0, sentState = "IDLE", sentTaint = 0,
	}
	if a.def.Flying then a.alt = species == "Hawk" and 34 or (species == "Butterfly" and 3 or 0) a.altGoal = a.alt end
	if a.def.Hostile then
		a.taint, a.sentTaint = 1, 1
		p:SetAttribute("Taint", 1)
		makeHostile(a)
	end
	p.Parent = folder
	animals[p] = a
	total += 1
	habCount[h.Id] = (habCount[h.Id] or 0) + 1
	return a
end

local function pickSpecies(h, night: boolean): string?
	local sum, opts = 0, {}
	for id, w in h.Weights do
		local d = Defs.Species[id]
		if d and (activeNow(d, night) or not d.HideAtRest) and not (d.Hostile and h.Id == "Village") then
			sum += w
			table.insert(opts, { id, w })
		end
	end
	if sum <= 0 then return nil end
	local r = math.random() * sum
	for _, o in opts do
		r -= o[2]
		if r <= 0 then return o[1] end
	end
	return opts[1][1]
end

local function trySpawn(h, night: boolean): boolean
	local species = pickSpecies(h, night)
	if not species then return false end
	local c, r = habGeom(h)
	for _ = 1, 6 do
		local ang, dist = math.random() * math.pi * 2, math.sqrt(math.random()) * r
		local x, z = c.X + math.cos(ang) * dist, c.Z + math.sin(ang) * dist
		local y = ground(x, z, 420, 900, true)
		if y then
			local pos = Vector3.new(x, y, z)
			local def = Defs.Species[species]
			if not (def.Hostile and inSafe(pos)) then
				-- parte dos nascimentos já vem corrompida, proporcional à corrupção real da região
				local inten = CorruptionLevels.Intensity(Util.State(), pos)
				if def.CorruptsTo and corrupted < F.MaxCorrupted and not inSafe(pos) and math.random() < inten * F.SpawnCorruptedShare then
					species = def.CorruptsTo
				end
				spawnAnimal(h, species, pos)
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------------------- movimento
-- move no plano; segue o chão; recusa água, degraus altos, saída do hábitat e (hostis) a vila
local function move(a: Animal, goal: Vector3, speed: number, dt: number, face: boolean?): boolean
	local flat = Vector3.new(goal.X - a.pos.X, 0, goal.Z - a.pos.Z)
	local dist = flat.Magnitude
	if dist < 0.4 then a.speed = 0 return true end
	if face ~= false then a.yaw = math.atan2(-flat.X, -flat.Z) end
	local stepLen = math.min(speed * dt, dist)
	local np = a.pos + flat.Unit * stepLen
	local c, r = habGeom(a.habitat)
	if Vector3.new(np.X - c.X, 0, np.Z - c.Z).Magnitude > r * 1.25 then a.speed = 0 return true end
	if a.hostile and inSafe(np) then a.speed = 0 return true end
	local y = ground(np.X, np.Z, a.pos.Y - a.alt + 7, 30)
	if not y then a.speed = 0 return true end
	if not a.def.Flying and math.abs(y - (a.pos.Y - a.alt)) > 4.5 then a.speed = 0 return true end
	a.pos = Vector3.new(np.X, y + a.alt, np.Z)
	a.speed = stepLen / dt
	return dist - stepLen < 0.4
end

local function randomGoal(a: Animal, radius: number): Vector3
	local ang, d = math.random() * math.pi * 2, 6 + math.random() * radius
	return a.home + Vector3.new(math.cos(ang) * d, 0, math.sin(ang) * d)
end

local function updateAlt(a: Animal, dt: number)
	if not a.def.Flying then a.alt = 0 return end
	local k = math.min(1, dt * 1.6)
	local na = a.alt + (a.altGoal - a.alt) * k
	a.pos += Vector3.new(0, na - a.alt, 0)
	a.alt = na
end

----------------------------------------------------------------------------- IA pacífica
local function peaceful(a: Animal, list, dt: number, night: boolean)
	local def = a.def
	local now = os.clock()
	local pl, proot, pd = nearest(list, a.pos, 80)
	local awake = activeNow(def, night)
	-- fora do horário: esconder (some) ou dormir visível
	if not awake and a.state ~= "FLEE" then
		if def.HideAtRest then
			if a.state ~= "HIDE" then setState(a, "HIDE", 6) a.altGoal = a.def.Flying and 18 or 0 end
			if now > a.stateUntil then despawn(a) end
			move(a, a.home + Vector3.new(0, 0, 30), def.Run * 0.6, dt)
			return
		end
		if not (proot and pd < def.Flee * 0.5) then
			if a.state ~= "SLEEP" then setState(a, "SLEEP", 9999) a.altGoal = 0 end
			a.speed = 0
			return
		end
	end
	-- fuga
	if proot and def.Flee > 0 and pd < def.Flee and a.state ~= "FLEE" then
		local away = Vector3.new(a.pos.X - proot.Position.X, 0, a.pos.Z - proot.Position.Z)
		if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
		a.goal = a.pos + away.Unit * (def.Flying and 34 or 26)
		setState(a, "FLEE", def.Flying and 3.5 or 2.6)
		if def.Flying then a.altGoal = 16 + math.random() * 8 end
	end
	if a.state == "FLEE" then
		if a.goal then move(a, a.goal, def.Run, dt) end
		if now > a.stateUntil then
			a.home = Vector3.new(a.pos.X, a.pos.Y - a.alt, a.pos.Z) -- se acomoda num lugar novo
			setState(a, "ALERT", 1.5)
			if def.Flying and a.species ~= "Butterfly" then a.altGoal = 0 end
		end
		return
	end
	-- lobo saudável: desconfiado, mantém distância encarando
	if proot and def.Wary and pd < def.Wary then
		local away = Vector3.new(a.pos.X - proot.Position.X, 0, a.pos.Z - proot.Position.Z)
		if away.Magnitude > 0.1 then move(a, a.pos + away.Unit * 6, def.Walk * 1.3, dt, false) end
		a.yaw = math.atan2(away.X, away.Z)
		if a.state ~= "WARY" then setState(a, "WARY", 2) end
		return
	end
	-- reação: para e observa o jogador que se aproxima
	if proot and pd < math.max(def.Flee * 1.7, 18) and a.state ~= "ALERT" and a.state ~= "WALK" and math.random() < 0.35 then
		setState(a, "ALERT", 1.2 + math.random())
	end
	if a.state == "ALERT" and proot then
		local to = Vector3.new(proot.Position.X - a.pos.X, 0, proot.Position.Z - a.pos.Z)
		if to.Magnitude > 0.1 then a.yaw = math.atan2(-to.X, -to.Z) end
		a.speed = 0
		if now < a.stateUntil then return end
	end
	-- inquietação pela corrupção (estágio 4: movimento instável)
	local unstable = a.taint >= 0.6
	if a.state == "WALK" and a.goal then
		local sp = (def.Flying and a.alt > 4) and def.Run * 0.55 or def.Walk
		if unstable then sp *= 1.6 end
		if move(a, a.goal, sp, dt) or now > a.stateUntil then
			setState(a, "IDLE", 1 + math.random() * 2)
			if def.Flying and a.species ~= "Butterfly" and a.species ~= "Hawk" then a.altGoal = 0 end
		end
		return
	end
	if now < a.stateUntil then a.speed = 0 return end
	-- próxima atividade
	local roll = math.random()
	if a.species == "Hawk" then
		a.goal = randomGoal(a, 60) setState(a, "WALK", 8) a.altGoal = 30 + math.random() * 10
	elseif a.species == "Butterfly" then
		a.goal = randomGoal(a, 14) setState(a, "WALK", 6) a.altGoal = 2 + math.random() * 3
	elseif roll < (unstable and 0.75 or 0.45) then
		a.goal = randomGoal(a, unstable and 14 or F.HomeRadius)
		setState(a, "WALK", 10)
		if def.Flying and math.random() < 0.6 then a.altGoal = 10 + math.random() * 8 end
	elseif roll < 0.8 then
		setState(a, "GRAZE", 3 + math.random() * 4) -- pastar / farejar / bicar
	else
		setState(a, "REST", 4 + math.random() * 5)
	end
	a.speed = 0
end

----------------------------------------------------------------------------- IA hostil (variantes corrompidas)
local function hitPlayers(a: Animal, list, pos: Vector3, radius: number, dmg: number)
	for _, e in list do
		if not a.hit[e.p] then
			local rp = e.root.Position
			local flat = Vector3.new(rp.X - pos.X, 0, rp.Z - pos.Z).Magnitude
			if flat <= radius and math.abs(rp.Y - pos.Y) < 8 and not inSafe(rp) then
				local hum = e.p.Character and e.p.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					a.hit[e.p] = true
					-- RPG: redução de dano/talentos do jogador (ProgressionService)
					local final = require(script.Parent.ProgressionService).DamagePlayer(e.p, hum, dmg)
					Util.FX("PlayerHit", { Amount = math.floor(final + 0.5), Source = a.species }, e.p)
				end
			end
		end
	end
end

local function packCall(a: Animal, target: Player)
	if not a.def.PackCall then return end
	Util.FX("FaunaHowl", { Part = a.part, Position = a.pos })
	for _, o in animals do
		if o ~= a and o.hostile and o.species == a.species and not o.target and (o.pos - a.pos).Magnitude < a.def.PackCall then
			o.target = target
		end
	end
end

local function hostile(a: Animal, list, dt: number, night: boolean)
	local def = a.def
	local atk = def.Attack
	local now = os.clock()
	if a.state == "RECOVER" then
		a.speed = 0
		if def.Flying then a.altGoal = 13 end
		if now > a.stateUntil then setState(a, "ROAM", 0) end
		return
	end
	if a.state == "WINDUP" then
		a.speed = 0
		if now >= a.windupEnd and a.aim then
			a.dashFrom = a.pos
			a.dashT0 = now
			a.dashTime = atk.Kind == "Dive" and 0.5 or (atk.Kind == "Charge" and 0.45 or 0.25)
			table.clear(a.hit)
			setState(a, "DASH", a.dashTime + 0.05)
		end
		return
	end
	if a.state == "DASH" and a.dashFrom and a.aim then
		local t = math.clamp((now - a.dashT0) / a.dashTime, 0, 1)
		local p = a.dashFrom:Lerp(a.aim, t)
		local gy = ground(p.X, p.Z, p.Y + 6, 30)
		if gy and not inSafe(p) then
			if atk.Kind == "Dive" then
				a.alt = math.max(0.5, (p.Y - gy))
				a.pos = Vector3.new(p.X, gy + a.alt, p.Z)
			else
				a.pos = Vector3.new(p.X, gy, p.Z)
			end
		end
		a.speed = 30
		if atk.Kind ~= "Dive" or t >= 0.85 then hitPlayers(a, list, a.pos, atk.Radius or 3, atk.Damage) end
		if t >= 1 then
			a.aim, a.dashFrom = nil, nil
			setState(a, "RECOVER", atk.Kind == "Charge" and 1.1 or 0.6)
			if def.Flying then a.altGoal = 13 end
		end
		return
	end
	-- alvo
	local root = a.target and Util.Root(a.target)
	if a.target then
		local dun = a.target:GetAttribute("InDungeon")
		if not root or (type(dun) == "string" and dun ~= "") or inSafe(root.Position) or (root.Position - a.pos).Magnitude > (def.Aggro or 40) * 1.8 then
			a.target, root = nil, nil
		end
	end
	if not a.target then
		local p, r = nearest(list, a.pos, (def.Aggro or 40) * (night and 1.25 or 1), true)
		if p then
			a.target, root = p, r
			packCall(a, p)
		end
	end
	if (a.pos - a.home).Magnitude > 95 then a.target, root = nil, nil end
	if not root then
		-- vagueia inquieto pelo território
		if not a.goal or now > a.stateUntil then
			a.goal = randomGoal(a, 30)
			setState(a, "ROAM", 5 + math.random() * 4)
			if def.Flying then a.altGoal = 12 + math.random() * 6 end
		end
		if a.goal and move(a, a.goal, def.Walk, dt) then a.goal = nil end
		return
	end
	local tp = root.Position
	local flat = Vector3.new(tp.X - a.pos.X, 0, tp.Z - a.pos.Z)
	local dist = flat.Magnitude
	if dist <= atk.Range and now >= a.nextAttack then
		-- ataque telegrafado: aviso no chão + postura de preparação
		if flat.Magnitude > 0.1 then a.yaw = math.atan2(-flat.X, -flat.Z) end
		local gy = ground(tp.X, tp.Z, tp.Y + 4, 20) or (tp.Y - 3)
		local aim
		if atk.Kind == "Dive" then
			aim = Vector3.new(tp.X, gy + 0.5, tp.Z)
		else
			local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, -1)
			local len = math.min(atk.Dash or 8, dist + 3)
			aim = Vector3.new(a.pos.X + dir.X * len, gy, a.pos.Z + dir.Z * len)
		end
		a.aim = aim
		a.windupEnd = now + atk.Windup
		a.nextAttack = now + atk.Cooldown
		setState(a, "WINDUP", atk.Windup + 0.1)
		Util.FX("Telegraph", { Position = aim, Radius = atk.Radius or 3, Time = atk.Windup + (atk.Kind == "Dive" and 0.5 or 0.3), Color = Color3.fromRGB(220, 70, 255) })
		return
	end
	if a.state ~= "CHASE" then setState(a, "CHASE", 0) end
	if def.Flying then a.altGoal = dist < atk.Range + 6 and 9 or 14 end
	move(a, tp, def.Run, dt)
	-- mantém distância mínima (não empilha no jogador)
	if dist < 3 then a.speed = 0 end
end

----------------------------------------------------------------------------- exposição à corrupção (1 Hz)
local function sense(a: Animal, night: boolean)
	if a.hostile or not a.def.CorruptsTo then return end
	local ground_ = Vector3.new(a.pos.X, a.pos.Y - a.alt, a.pos.Z)
	local inten = CorruptionLevels.Intensity(Util.State(), ground_)
	local exposed = inten >= F.ExposureMin and (night or nearNest(ground_))
	if exposed then
		a.taint += F.ExposurePerSec * F.SenseEvery * (inten / 0.75)
		if not a.uneasy and a.taint > 0.1 then
			a.uneasy = true
			setState(a, "UNEASY", 2.5) -- 1) detecta a corrupção: para e fareja
		end
	elseif a.taint < 0.85 then
		a.taint = math.max(0, a.taint - F.ExposureDecay * F.SenseEvery) -- ainda reversível
	end
	if a.taint >= 1 then
		if corrupted < F.MaxCorrupted and not inSafe(ground_) then transform(a) else a.taint = 0.99 end
	end
end

----------------------------------------------------------------------------- laços
local function publish(a: Animal)
	if a.dead then return end
	a.part.CFrame = CFrame.new(a.pos) * CFrame.Angles(0, a.yaw, 0)
	if a.sentState ~= a.state then
		a.sentState = a.state
		a.part:SetAttribute("State", a.state)
	end
	if math.abs(a.sentTaint - a.taint) >= 0.02 then
		a.sentTaint = a.taint
		a.part:SetAttribute("Taint", math.floor(a.taint * 100) / 100)
	end
	a.part:SetAttribute("Speed", math.floor(a.speed * 10) / 10)
end

local function aiLoop()
	local last = os.clock()
	local nextRay, nextNest = 0, 0
	while true do
		task.wait(F.Tick)
		local now = os.clock()
		local dt = math.min(0.5, now - last)
		last = now
		if total > 0 then
			if now > nextRay then nextRay = now + 1 refreshRay() end
			if now > nextNest then nextNest = now + 5 refreshNests() end
			local list = activePlayers()
			local night = isNight()
			for _, a in animals do
				if not a.dead then
					local _, _, d = nearest(list, a.pos, F.DespawnRange)
					if d >= F.DespawnRange then
						a.farSince = a.farSince or now
						if now - (a.farSince :: number) > F.DespawnAfter then despawn(a) end
					elseif d < Config.Combat.ActiveRange then
						a.farSince = nil
						local ok, err = pcall(function()
							if now >= a.nextSense then
								a.nextSense = now + F.SenseEvery
								sense(a, night)
							end
							if a.dead then return end
							if a.hostile then hostile(a, list, dt, night) else peaceful(a, list, dt, night) end
							updateAlt(a, dt)
						end)
						if not ok then warn("[Fauna] " .. tostring(err)) end
						publish(a)
					else
						a.farSince = nil -- simulação simplificada: parado entre 220 e 340
					end
				end
			end
		end
	end
end

local function spawnLoop()
	while true do
		task.wait(2)
		local list = activePlayers()
		if #list > 0 and total < F.MaxTotal then
			refreshRay()
			local night = isNight()
			local now = os.clock()
			for _, h in Defs.Habitats do
				if total >= F.MaxTotal then break end
				local c, r = habGeom(h)
				local _, _, d = nearest(list, c, F.ActivationRange + r)
				if d < F.ActivationRange + r and (habCount[h.Id] or 0) < h.Cap and now >= (habNext[h.Id] or 0) then
					if trySpawn(h, night) then habNext[h.Id] = now + 1.5 end
				end
			end
		end
	end
end

----------------------------------------------------------------------------- API / QA
function Service.Count(): (number, number)
	return total, corrupted
end

function Service.Summary(): string
	local byHab, bySp = {}, {}
	for _, a in animals do
		byHab[a.habitat.Id] = (byHab[a.habitat.Id] or 0) + 1
		bySp[a.species] = (bySp[a.species] or 0) + 1
	end
	local out = { string.format("total=%d corrupted=%d", total, corrupted) }
	for k, v in byHab do table.insert(out, k .. "=" .. v) end
	for k, v in bySp do table.insert(out, k .. ":" .. v) end
	return table.concat(out, " ")
end

-- QA: força exposição no animal corrompível mais próximo da posição
function Service.QATaintNearest(pos: Vector3, value: number): string
	local best, bd = nil, math.huge
	for _, a in animals do
		if not a.hostile and a.def.CorruptsTo and (a.pos - pos).Magnitude < bd then best, bd = a, (a.pos - pos).Magnitude end
	end
	if not best then return "none" end
	best.taint = value
	if value >= 1 then transform(best) end
	publish(best)
	return best.species .. " id=" .. best.id .. " dist=" .. math.floor(bd)
end

function Service.QASpawn(species: string, pos: Vector3): string
	if not Defs.Species[species] then return "bad species" end
	refreshRay()
	local y = ground(pos.X, pos.Z, pos.Y + 40, 200, true) or pos.Y
	local a = spawnAnimal(Defs.Habitats[2], species, Vector3.new(pos.X, y, pos.Z))
	return species .. " id=" .. a.id
end

function Service.Init(d)
	Inventory = d.InventoryService
	Enemy = d.EnemyService
end

local started = false
function Service.Start()
	if started or Config.Mode ~= "Survival" then return end
	started = true
	folder = workspace:FindFirstChild("Fauna") :: Folder or Instance.new("Folder")
	folder.Name = "Fauna"
	folder.Parent = workspace
	refreshRay()
	task.spawn(aiLoop)
	task.spawn(spawnLoop)
end

return Service
