--!nonstrict
-- CombatService: arma da classe (Tool na mochila, criada pelo servidor) + 1 habilidade por classe.
-- O cliente só ativa a ferramenta / pede a habilidade; alcance, ângulo, cooldown, alvo e dano são do servidor.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Weapons = require(ReplicatedStorage.Shared.WeaponDefinitions)
local Visuals = require(ReplicatedStorage.Shared.ItemVisuals)
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry)
local Analytics = require(script.Parent.Analytics)

local Service = {}
local Enemy, Prog
local turrets: { [Player]: { Model } } = {}
local hammerStun: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

-- RPG (2026-11-09): atributos/talentos do ProgressionService (padrão neutro se ainda não carregou)
local function stat(p: Player, key: string, default: number): number
	return Prog and Prog.Stat(p, key) or default
end
local function flag(p: Player, f: string): boolean
	return Prog ~= nil and Prog.HasFlag(p, f)
end

local function context(p: Player): string?
	local c = p:GetAttribute("InDungeon")
	return (type(c) == "string" and c ~= "") and c or nil
end

local function classOf(p: Player): string
	local c = p:GetAttribute("Class")
	return (type(c) == "string" and c ~= "") and c or "Bacon"
end

local function flatLook(root: BasePart): Vector3
	local l = root.CFrame.LookVector
	local f = Vector3.new(l.X, 0, l.Z)
	return f.Magnitude > 0 and f.Unit or Vector3.new(0, 0, -1)
end

local function angleTo(root: BasePart, pos: Vector3): number
	local d = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z)
	if d.Magnitude < 0.01 then return 0 end
	return math.deg(math.acos(math.clamp(flatLook(root):Dot(d.Unit), -1, 1)))
end

-- kind = "Melee" | "Ranged" | "Ability" (o TargetRegistry.DamageMod aplica o multiplicador certo + crítico)
local function hit(player: Player, t, dmg: number, kind: string?)
	local info = { source = "player", kind = kind or "Melee" }
	local done, died = Targets.Damage(t.model, player, dmg, info)
	if done > 0 then
		Util.FX("DamageNumber", { Position = t.pos + Vector3.new(0, 3, 0), Amount = math.floor(done + 0.5), Crit = info.crit == true or t.spec.vulnerable == true }, player)
		Analytics.Milestone(player, "FirstEnemyHit")
	end
	if died then Analytics.Milestone(player, "FirstEnemyKilled") end
	return done
end

local function weaponCosmeticColor(player: Player, classId: string): Color3?
	local cid = player:GetAttribute("Cosmetic_" .. classId)
	local def = (type(cid) == "string" and Config.Cosmetics) and Config.Cosmetics[cid] or nil
	return def and def.Color or nil
end

local function sanitizeAimPos(aimPos: any): Vector3?
	if typeof(aimPos) ~= "Vector3" then return nil end
	if aimPos.X ~= aimPos.X or aimPos.Y ~= aimPos.Y or aimPos.Z ~= aimPos.Z then return nil end
	if aimPos.Magnitude > 1e5 then return nil end
	return aimPos
end

----------------------------------------------------------------------------- ataque básico
local function attack(player: Player, aimPos: Vector3?)
	local root = Util.Root(player)
	if not root then return end
	local cId = classOf(player)
	local w = Weapons.For(cId)
	local cosmColor = weaponCosmeticColor(player, cId) or w.Color
	if not Util.Cooldown(player.UserId .. ":atk", w.Cooldown) then return end
	-- animação de classe em todos os clientes (só visual; o dano abaixo continua decidido aqui no servidor)
	Util.FX("ClassAnim", { UserId = player.UserId, Kind = "Attack", Class = cId })
	local ctx = context(player)
	local range = w.Range * stat(player, "WeaponRange", 1)
	if w.Kind == "Melee" then
		local list = Targets.Query(root.Position, range, ctx)
		table.sort(list, function(a, b) return a.dist < b.dist end)
		local n = 0
		local stunHammer = flag(player, "StunHammer")
		for _, t in list do
			if angleTo(root, t.pos) <= w.Arc / 2 or t.dist < 2 then
				hit(player, t, w.Damage, "Melee")
				if stunHammer and t.spec.kind ~= "Boss" and t.spec.kind ~= "Nest" and os.clock() >= (hammerStun[t.model] or 0) then
					hammerStun[t.model] = os.clock() + 4
					local d = 0.6 * stat(player, "StunDuration", 1)
					Enemy.Stun(t.model, d)
					if Prog then Prog.Support(player, "CC", d) end
				end
				n += 1
				if n >= 3 then break end
			end
		end
		Util.FX("Swing", { Position = root.Position + flatLook(root) * 3, Color = cosmColor })
	else
		local origin = root.Position + Vector3.new(0, 1.3, 0)
		local cleanAim = sanitizeAimPos(aimPos)
		local aimDir: Vector3
		local hasCursorAim = false
		if cleanAim and (cleanAim - origin).Magnitude > 0.25 then
			aimDir = (cleanAim - origin).Unit
			hasCursorAim = true
		else
			aimDir = flatLook(root)
		end
		local flatAim = Vector3.new(aimDir.X, 0, aimDir.Z)
		local flatAimUnit = flatAim.Magnitude > 0.01 and flatAim.Unit or flatLook(root)

		local best, score = nil, math.huge
		for _, t in Targets.Query(root.Position, range, ctx) do
			local targetCenter = t.pos + Vector3.new(0, 1.2, 0)
			local toTarget3D = targetCenter - origin
			local proj = toTarget3D:Dot(aimDir)
			if proj > -1 then
				local perpDist = (toTarget3D - aimDir * math.max(0, proj)).Magnitude
				local toFlat = Vector3.new(t.pos.X - root.Position.X, 0, t.pos.Z - root.Position.Z)
				local a = toFlat.Magnitude > 0.01 and math.deg(math.acos(math.clamp(flatAimUnit:Dot(toFlat.Unit), -1, 1))) or 0
				local hitRadius = (hasCursorAim and 4.5 or 3.0) + (t.spec.radius or 2)
				if perpDist <= hitRadius or a <= w.Cone / 2 then
					local s = perpDist * 3.5 + a * 0.4 + t.dist * 0.08
					if s < score then best, score = t, s end
				end
			end
		end
		local to
		if best then
			to = best.pos + Vector3.new(0, 1.1, 0)
		elseif cleanAim then
			local delta = cleanAim - origin
			local d = math.min(range, math.max(6, delta.Magnitude))
			to = origin + aimDir * d
		else
			to = origin + flatAimUnit * range
		end
		Util.FX("Shot", { From = origin, To = to, Color = cosmColor })
		if best then hit(player, best, w.Damage, "Ranged") end
	end
end

-- Diretiva 7.0: visual 3D real (ReplicatedStorage.Assets3D) soldado ao Handle invisível.
-- grip = posição da empunhadura no espaço da malha já orientada (o Handle fica na mão).
local MESH_WEAPONS = {
	Guardian = { asset = "GuardianSword", size = Vector3.new(1.6, 3.8, 0.57), cf = CFrame.new(0, 1.4, 0) * CFrame.Angles(0, 0, math.pi) },
	Ranger = { asset = "RangerBow", size = Vector3.new(1.46, 3.4, 0.24), cf = CFrame.new(0, 0, -0.45) * CFrame.Angles(0, math.rad(90), 0) },
	Engineer = { asset = "EngineerHammer", size = Vector3.new(1.45, 2.15, 1.23), cf = CFrame.new(0, 0.55, 0) },
	Druid = { asset = "DruidStaff", size = Vector3.new(1.0, 1.9, 1.0), cf = CFrame.new(0, 2.55, 0), shaft = true },
}

local function meshWeapon(tool: Tool, handle: BasePart, classId: string): boolean
	local spec = MESH_WEAPONS[classId]
	local folder = ReplicatedStorage:FindFirstChild("Assets3D")
	local src = spec and folder and folder:FindFirstChild(spec.asset)
	if not (src and src:IsA("MeshPart")) then return false end
	local mp = src:Clone()
	mp.Name = "Blade"
	mp.Size = spec.size
	mp.Anchored, mp.CanCollide, mp.CanQuery, mp.CanTouch, mp.Massless = false, false, false, false, true
	mp.CFrame = handle.CFrame * spec.cf
	mp.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = mp
	weld.Parent = mp
	if spec.shaft then
		-- haste longa de madeira sob a cabeça 3D do cajado
		handle.Size = Vector3.new(0.26, 4.2, 0.26)
		handle.Transparency = 0
		handle.Material = Enum.Material.Wood
		handle.Color = Color3.fromRGB(110, 72, 40)
		mp.CFrame = handle.CFrame * spec.cf
		local light = Instance.new("PointLight")
		light.Range, light.Brightness, light.Color, light.Shadows = 9, 0.9, Color3.fromRGB(70, 235, 215), false
		light.Parent = mp
	else
		handle.Transparency = 1
	end
	return true
end

local function makeWeapon(classId: string): Tool
	local w = Weapons.For(classId)
	local tool = Instance.new("Tool")
	tool.Name = "Weapon"
	tool.ToolTip = w.Name
	tool.CanBeDropped = false
	tool:SetAttribute("WeaponClass", classId)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.CanCollide = false
	handle.Massless = true
	handle.Color = Color3.fromRGB(90, 60, 40)
	handle.Material = Enum.Material.Wood
	handle.Size = Vector3.new(0.35, 1.2, 0.35)
	handle.Parent = tool
	-- Diretriz 9.0: modelo do Blender (ItemVisuals/Visuals3D). Malha IA antiga e blocos ficam só como reserva.
	if Visuals.AttachTool(tool, handle, Visuals.ForWeapon(classId)) then return tool end
	if meshWeapon(tool, handle, classId) then return tool end
	local head = Instance.new("Part")
	head.Name = "Blade"
	head.CanCollide = false
	head.Massless = true
	head.Color = w.Color
	head.Material = Enum.Material.Metal
	if classId == "Guardian" then
		head.Size = Vector3.new(0.25, 3.4, 0.6)
		head.CFrame = handle.CFrame * CFrame.new(0, 2.2, 0)
	elseif classId == "Ranger" then
		head.Size = Vector3.new(0.25, 4, 0.35)
		head.Material = Enum.Material.Wood
		head.CFrame = handle.CFrame * CFrame.new(0, 0, -0.35)
	elseif classId == "Engineer" then
		head.Size = Vector3.new(1.4, 0.8, 0.8)
		head.CFrame = handle.CFrame * CFrame.new(0, 1, 0)
	elseif classId == "Druid" then
		handle.Size = Vector3.new(0.3, 4.6, 0.3)
		head.Size = Vector3.new(0.5, 0.8, 0.5)
		head.Material = Enum.Material.Neon
		head.CFrame = handle.CFrame * CFrame.new(0, 2.6, 0)
	else
		head.Size = Vector3.new(0.6, 1.8, 0.6)
		head.Material = Enum.Material.Wood
		head.CFrame = handle.CFrame * CFrame.new(0, 1.3, 0)
	end
	head.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = head
	weld.Parent = head
	return tool
end

local function applyWeaponCosmetic(tool: Tool, player: Player, classId: string)
	for _, d in tool:GetDescendants() do
		if d.Name == "CosmeticWeaponFX" then d:Destroy() end
	end
	local w = Weapons.For(classId)
	local cid = player:GetAttribute("Cosmetic_" .. classId)
	local def = (type(cid) == "string" and Config.Cosmetics) and Config.Cosmetics[cid] or nil
	tool:SetAttribute("WeaponCosmetic", def and def.Id or "")
	if not def then
		tool.ToolTip = w.Name
		return
	end
	tool.ToolTip = "✦ " .. def.Title
	local hl = Instance.new("Highlight")
	hl.Name = "CosmeticWeaponFX"
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = def.Color
	hl.FillTransparency = 0.42
	hl.OutlineColor = Color3.new(1, 1, 1)
	hl.OutlineTransparency = 0
	hl.Parent = tool

	local targetPart = tool:FindFirstChild("Blade") or tool:FindFirstChild("Handle")
	if targetPart and targetPart:IsA("BasePart") then
		local light = Instance.new("PointLight")
		light.Name = "CosmeticWeaponFX"
		light.Color = def.Color
		light.Range = 13
		light.Brightness = 1.6
		light.Shadows = false
		light.Parent = targetPart

		local pe = Instance.new("ParticleEmitter")
		pe.Name = "CosmeticWeaponFX"
		pe.Rate = 12
		pe.Lifetime = NumberRange.new(0.6, 1.1)
		pe.Speed = NumberRange.new(0.6, 1.4)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new(0.24, 0)
		pe.LightEmission = 1
		pe.Color = ColorSequence.new(def.Color, Color3.new(1, 1, 1))
		pe.Transparency = NumberSequence.new(0.1, 1)
		pe.Parent = targetPart
	end
end

local function usesAimRemote(classId: string?): boolean
	return classId == "Ranger" or classId == "Druid"
end

-- garante exatamente uma arma da classe atual (troca de classe e respawn)
function Service.GiveWeapon(player: Player)
	local classId = classOf(player)
	local bp = player:FindFirstChildOfClass("Backpack")
	local ch = player.Character
	if not bp then return end
	for _, c in { bp, ch } do
		if c then
			for _, t in c:GetChildren() do
				if t:IsA("Tool") and t.Name == "Weapon" and t:GetAttribute("WeaponClass") ~= classId then t:Destroy() end
			end
		end
	end
	local existing = bp:FindFirstChild("Weapon") or (ch and ch:FindFirstChild("Weapon"))
	if existing and existing:IsA("Tool") then
		applyWeaponCosmetic(existing, player, classId)
		return
	end
	local tool = makeWeapon(classId)
	applyWeaponCosmetic(tool, player, classId)
	-- Ranger e Druida disparam pelo remote CombatAim (carregam a mira exata do cursor/retícula sem corrida de pacotes)
	if not usesAimRemote(classId) then
		tool.Activated:Connect(function()
			if Util.RateLimit(player, "Attack", 4, 4) then attack(player) end
		end)
	end
	tool.Parent = bp
end

----------------------------------------------------------------------------- habilidades
local ABILITY = {}

function ABILITY.ShieldBash(player: Player, root: BasePart)
	local ctx = context(player)
	local quake = flag(player, "QuakeBash")
	local radius = 10 * (quake and 1.6 or 1) * stat(player, "AbilityRange", 1)
	local stunT = 1.5 * stat(player, "StunDuration", 1)
	Util.FX("Bash", { Position = root.Position + flatLook(root) * 4 })
	if quake then Util.FX("Slam", { Position = root.Position, Radius = radius }) end
	for _, t in Targets.Query(root.Position, radius, ctx) do
		if quake or angleTo(root, t.pos) <= 60 then
			hit(player, t, 35, "Ability")
			if t.spec.kind ~= "Boss" and t.spec.kind ~= "Nest" then
				Enemy.Stun(t.model, stunT)
				if Prog then Prog.Support(player, "CC", stunT) end
			end
		end
	end
	-- Escudo Compartilhado (Protetor): aliados perto recebem redução de dano temporária
	if flag(player, "SharedShield") and Prog then
		local dr = 0.3 * stat(player, "ShieldPower", 1)
		for _, p in Players:GetPlayers() do
			local r = Util.Root(p)
			if r and context(p) == ctx and (r.Position - root.Position).Magnitude <= 18 then
				Prog.AddTemp(p, "DamageReduction", dr, 4)
				Util.FX("HealRing", { Position = r.Position, Radius = 4 })
				if p ~= player then Prog.Support(player, "Shield", 30) end
			end
		end
	end
end

function ABILITY.PiercingShot(player: Player, root: BasePart, aimPos: Vector3?)
	local ctx = context(player)
	local origin = root.Position
	local cleanAim = sanitizeAimPos(aimPos)
	local dir = flatLook(root)
	if cleanAim then
		local flat = Vector3.new(cleanAim.X - origin.X, 0, cleanAim.Z - origin.Z)
		if flat.Magnitude > 0.1 then dir = flat.Unit end
	end
	local shotLen = 85
	Util.FX("Pierce", { From = origin + Vector3.new(0, 1.3, 0), To = origin + dir * shotLen + Vector3.new(0, 1.3, 0) })
	for _, t in Targets.Query(origin, shotLen, ctx) do
		local rel = Vector3.new(t.pos.X - origin.X, 0, t.pos.Z - origin.Z)
		local along = rel:Dot(dir)
		local side = (rel - dir * along).Magnitude
		if along > 0 and side <= 4.5 + (t.spec.radius or 2) then
			hit(player, t, 40, "Ability")
			if flag(player, "HunterMark") then t.spec.markedUntil = os.clock() + 6 end
		end
	end
end

function ABILITY.DeployTurret(player: Player, root: BasePart)
	-- Torre Dupla (Inventor): até 2 torres; senão a nova substitui a antiga
	local list = turrets[player] or {}
	turrets[player] = list
	local maxT = flag(player, "TwinTurret") and 2 or 1
	for i = #list, 1, -1 do
		if not list[i].Parent then table.remove(list, i) end
	end
	while #list >= maxT do
		local old = table.remove(list, 1)
		if old then old:Destroy() end
	end
	local ctx = context(player)
	local duration = 15 * stat(player, "TurretDuration", 1)
	local interval = 0.7 / stat(player, "TurretFireRate", 1)
	local tRange = 45 * stat(player, "TurretRange", 1)
	local overcharge = flag(player, "Overcharge")
	local pos = root.Position + flatLook(root) * 4
	local gy = Enemy.GroundY(pos.X, pos.Z, pos.Y) or (pos.Y - 3)
	local m = Instance.new("Model")
	m.Name = "EngineerTurret"
	local function p(size, cf, color, mat)
		local x = Instance.new("Part")
		x.Size, x.CFrame, x.Color, x.Material = size, cf, color, mat or Enum.Material.Metal
		x.Anchored, x.CanCollide, x.CanQuery, x.CanTouch = true, false, false, false
		x.Parent = m
		return x
	end
	local base, gun
	local folder = ReplicatedStorage:FindFirstChild("Assets3D")
	local src = folder and folder:FindFirstChild("EngineerTurret")
	local facing = CFrame.lookAt(Vector3.new(pos.X, gy, pos.Z), Vector3.new(pos.X, gy, pos.Z) + flatLook(root))
	if src and src:IsA("MeshPart") then
		-- Diretiva 7.0: torreta 3D real (tripé de aço, corpo de cobre, núcleo laranja)
		base = p(Vector3.new(2.2, 0.4, 2.2), facing * CFrame.new(0, 0.2, 0), Color3.fromRGB(80, 80, 88))
		base.Transparency = 1
		local mesh = src:Clone()
		mesh.Name = "TurretMesh"
		mesh.Size = Vector3.new(2.1, 3.4, 3.64)
		mesh.Anchored, mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = true, false, false, false
		mesh.CFrame = facing * CFrame.new(0, 1.7, 0)
		mesh.Parent = m
		gun = p(Vector3.new(0.4, 0.4, 0.4), facing * CFrame.new(0, 2.7, -1.4), Color3.fromRGB(255, 150, 40), Enum.Material.Neon)
		gun.Transparency = 1
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromRGB(255, 150, 40), 8, 1, false
		light.Parent = mesh
	else
		base = p(Vector3.new(2.4, 1, 2.4), CFrame.new(pos.X, gy + 0.5, pos.Z), Color3.fromRGB(80, 80, 88))
		p(Vector3.new(0.6, 2, 0.6), CFrame.new(pos.X, gy + 2, pos.Z), Color3.fromRGB(168, 92, 44))
		gun = p(Vector3.new(1.2, 1, 2), CFrame.new(pos.X, gy + 3.3, pos.Z), Color3.fromRGB(190, 118, 58))
		p(Vector3.new(0.4, 0.4, 0.4), gun.CFrame * CFrame.new(0, 0.2, -1.1), Color3.fromRGB(255, 150, 40), Enum.Material.Neon)
	end
	m.PrimaryPart = base
	local isPureTurret = player:GetAttribute("Cosmetic_Engineer") == "PureTurret"
	if isPureTurret then
		local thl = Instance.new("Highlight")
		thl.DepthMode = Enum.HighlightDepthMode.Occluded
		thl.FillColor = Color3.fromRGB(90, 235, 255)
		thl.FillTransparency = 0.45
		thl.OutlineColor = Color3.fromRGB(255, 215, 110)
		thl.OutlineTransparency = 0
		thl.Parent = m
		local emitterTarget = m:FindFirstChild("TurretMesh") or gun
		if emitterTarget and emitterTarget:IsA("BasePart") then
			local oldLight = emitterTarget:FindFirstChildOfClass("PointLight")
			if oldLight then
				oldLight.Color = Color3.fromRGB(90, 235, 255)
				oldLight.Range = 13
				oldLight.Brightness = 1.6
			end
			local pe = Instance.new("ParticleEmitter")
			pe.Rate = 10
			pe.Lifetime = NumberRange.new(0.6, 1.1)
			pe.Speed = NumberRange.new(0.8, 1.8)
			pe.SpreadAngle = Vector2.new(180, 180)
			pe.Size = NumberSequence.new(0.24, 0)
			pe.LightEmission = 1
			pe.Color = ColorSequence.new(Color3.fromRGB(90, 235, 255), Color3.fromRGB(255, 225, 125))
			pe.Transparency = NumberSequence.new(0.1, 1)
			pe.Parent = emitterTarget
		end
	end
	m.Parent = workspace
	table.insert(list, m)
	local untilT = os.clock() + duration
	local shotCol = isPureTurret and Color3.fromRGB(90, 235, 255) or Color3.fromRGB(255, 160, 60)
	task.spawn(function()
		while m.Parent and os.clock() < untilT and player.Parent do
			task.wait(interval)
			local found = Targets.Query(gun.Position, tRange, ctx)
			table.sort(found, function(a, b) return a.dist < b.dist end)
			local t = found[1]
			if t then
				Util.FX("Shot", { From = gun.Position, To = t.pos, Color = shotCol })
				local done = Targets.Damage(t.model, player, 8, { source = "turret" })
				if done > 0 then Util.FX("DamageNumber", { Position = t.pos + Vector3.new(0, 3, 0), Amount = math.floor(done) }, player) end
				-- Sobrecarga (Tecnologia): explosão em área com metade do dano
				if overcharge then
					Util.FX("Slam", { Position = t.pos, Radius = 5 })
					for _, o in Targets.Query(t.pos, 5, ctx) do
						if o.model ~= t.model then Targets.Damage(o.model, player, 4, { source = "turret" }) end
					end
				end
			end
		end
		local i = table.find(list, m)
		if i then table.remove(list, i) end
		m:Destroy()
	end)
end

function ABILITY.NatureHeal(player: Player, root: BasePart)
	local radius = 18 * stat(player, "HealRadius", 1)
	local amount = 35 * stat(player, "Healing", 1)
	local bloom = flag(player, "Bloom")
	Util.FX("HealRing", { Position = root.Position, Radius = radius })
	for _, p in Players:GetPlayers() do
		local r = Util.Root(p)
		if r and context(p) == context(player) and (r.Position - root.Position).Magnitude <= radius then
			local hum = p.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				local before = hum.Health
				hum.Health = math.min(hum.MaxHealth, hum.Health + amount)
				-- crédito de suporte só pela cura REAL em aliados (curar a si mesmo ou vida cheia não dá XP)
				if p ~= player and Prog then Prog.Support(player, "Heal", hum.Health - before) end
				if bloom then
					task.spawn(function()
						for _ = 1, 5 do
							task.wait(1)
							if hum.Parent and hum.Health > 0 then
								local b = hum.Health
								hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * 0.03)
								if p ~= player and Prog then Prog.Support(player, "Heal", hum.Health - b) end
							end
						end
					end)
				end
			end
		end
	end
	-- Raízes Enredantes: prende inimigos no raio
	if flag(player, "Entangle") then
		local d = 2 * stat(player, "StunDuration", 1)
		for _, t in Targets.Query(root.Position, radius, context(player)) do
			if t.spec.kind ~= "Boss" and t.spec.kind ~= "Nest" and t.spec.kind ~= "Wall" then
				Enemy.Stun(t.model, d)
				Util.FX("RootBurst", { Position = t.pos, Radius = 3 })
				if Prog then Prog.Support(player, "CC", d) end
			end
		end
	end
end

-- mesmo caminho do clique na arma (usado também pelos testes via DevQA)
function Service.Attack(player: Player, aimPos: Vector3?)
	attack(player, aimPos)
end

function Service.UseAbility(player: Player, aimPos: Vector3?): (boolean, string?)
	local classId = classOf(player)
	local ab = Weapons.Abilities[classId]
	if not ab then return false, "Choose a class to get an ability" end
	local root = Util.Root(player)
	if not root then return false, nil end
	local cd = ab.Cooldown * (1 - stat(player, "AbilityCooldown", 0))
	if not Util.Cooldown(player.UserId .. ":ability", cd) then return false, nil end
	Util.FX("ClassAnim", { UserId = player.UserId, Kind = "Ability", Class = classId })
	ABILITY[ab.Id](player, root, aimPos)
	player:SetAttribute("AbilityReadyAt", workspace:GetServerTimeNow() + cd)
	Analytics.Milestone(player, "FirstAbilityUsed")
	return true
end

function Service.Init(d)
	Enemy = d.EnemyService
	Prog = d.ProgressionService
end

function Service.Start()
	if Config.Mode ~= "Survival" then return end
	Remotes.Get("CombatAim").OnServerEvent:Connect(function(player, action, aimPos)
		if action == "Fire" and Util.RateLimit(player, "Attack", 4, 4) then
			local ch = player.Character
			local weapon = ch and ch:FindFirstChild("Weapon")
			local wc = weapon and weapon:IsA("Tool") and weapon:GetAttribute("WeaponClass")
			if type(wc) == "string" and usesAimRemote(wc) then
				attack(player, aimPos)
			end
		end
	end)
	Remotes.Get("Ability").OnServerEvent:Connect(function(player, aimPos)
		if not Util.RateLimit(player, "Ability", 2, 3) then return end
		local ok, why = Service.UseAbility(player, aimPos)
		if not ok and why then Util.Notify(player, why, "info", 2) end
	end)
	local function hook(p: Player)
		p.CharacterAdded:Connect(function()
			task.defer(function()
				p:WaitForChild("Backpack", 5)
				Service.GiveWeapon(p)
			end)
		end)
		p:GetAttributeChangedSignal("Class"):Connect(function() Service.GiveWeapon(p) end)
		p:GetAttributeChangedSignal("CosmeticsEquipped"):Connect(function() Service.GiveWeapon(p) end)
		if p.Character then task.defer(Service.GiveWeapon, p) end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do hook(p) end
	Players.PlayerRemoving:Connect(function(p)
		for _, m in turrets[p] or {} do m:Destroy() end
		turrets[p] = nil
	end)
end

return Service
