--!nonstrict
-- TitanCorruptionBuilder (DEV, rodar no modo Edit): adiciona sinais VISÍVEIS de Corrupção ao gigante sem tocar nas
-- peças originais. Rachaduras roxas (seguem a superfície via raycast), veias no pescoço, cristais 3D
-- (Assets3D.CorruptCrystal) nas patas/cauda/casco, raízes parasitárias (Assets3D.CorruptRoots), manchas escuras e
-- emissores de esporos. Cada peça: tag "TitanCorruption" + atributo CureAt (1..4) = nº de Núcleos Vitais que a remove.
-- As peças recebem os mesmos papéis do CreatureAnimator (Rigid na cabeça, Neck/Leg/Breath no corpo, Index na cauda)
-- para acompanhar a respiração e os movimentos. Sem colisão/consulta/toque. Build() é idempotente (Clear antes).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = {}
local TAG = "TitanCorruption"
local PURPLE = Color3.fromRGB(190, 70, 255)
local PURPLE_D = Color3.fromRGB(60, 18, 80)
local SPOT = Color3.fromRGB(42, 20, 58)

local rng = Random.new(7007)
local creature: Model
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include

local function mark(p: BasePart, cureAt: number, kind: string)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p:SetAttribute("CureAt", cureAt)
	p:SetAttribute("CorruptKind", kind)
	CollectionService:AddTag(p, TAG)
end

local function setRole(p: BasePart, role)
	if not role then return end
	for k, v in role do p:SetAttribute(k, v) end
end

local function surface(from: Vector3, to: Vector3)
	local r = workspace:Raycast(from, to - from, params)
	return r
end

-- rachadura ramificada que acompanha a superfície (segmentos neon finos)
local function crack(parent: Instance, hit, opts)
	local w = opts.width or 1.2
	local segLen = opts.seg or 8
	local n = opts.count or 4
	local pos, normal = hit.Position, hit.Normal
	local tangent = normal:Cross(Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1))).Unit
	local made = 0
	local function walk(p0: Vector3, n0: Vector3, dir: Vector3, k: number, width: number)
		for _ = 1, k do
			local jitter = n0:Cross(dir).Unit * rng:NextNumber(-0.6, 0.6)
			local d = (dir + jitter).Unit
			local guess = p0 + d * segLen * rng:NextNumber(0.7, 1.2)
			local h = surface(guess + n0 * segLen, guess - n0 * segLen)
			if not h then return end
			local p1 = h.Position
			local len = (p1 - p0).Magnitude
			if len < 0.5 then return end
			local seg = Instance.new("Part")
			seg.Name = "CorruptCrack"
			seg.Material = Enum.Material.Neon
			seg.Color = PURPLE
			seg.Size = Vector3.new(width, width * 0.35, len + width * 0.5)
			local mid = (p0 + p1) / 2 + (n0 + h.Normal).Unit * (width * 0.12)
			seg.CFrame = CFrame.lookAt(mid, p1 + (n0 + h.Normal).Unit * (width * 0.12), (n0 + h.Normal).Unit)
			mark(seg, opts.cureAt, "Crack")
			setRole(seg, opts.role)
			seg.Parent = parent
			made += 1
			-- ramo ocasional
			if rng:NextNumber() < 0.3 and width > 0.5 then
				local side = h.Normal:Cross(d).Unit * (rng:NextNumber() < 0.5 and -1 or 1)
				walk(p1, h.Normal, (d + side).Unit, 2, width * 0.6)
			end
			p0, n0, dir = p1, h.Normal, d
			width *= 0.9
		end
	end
	walk(pos, normal, tangent, n, w)
	walk(pos, normal, -tangent, math.max(1, n - 1), w * 0.85)
	return made
end

local function crystal(parent: Instance, hit, scale: number, cureAt: number, role, spores: boolean?)
	local src = ReplicatedStorage.Assets3D:FindFirstChild("CorruptCrystal")
	if not src then return nil end
	local c = src:Clone()
	c.Name = "CorruptCrystal"
	c.Size = src.Size * scale
	local up = hit.Normal
	c.CFrame = CFrame.lookAt(hit.Position, hit.Position + up:Cross(Vector3.new(0.3, 0.1, 1)).Unit, up)
		* CFrame.new(0, c.Size.Y * 0.38, 0) * CFrame.Angles(0, rng:NextNumber(0, 6.28), rng:NextNumber(-0.25, 0.25))
	mark(c, cureAt, "Crystal")
	setRole(c, role)
	local light = Instance.new("PointLight")
	light.Color = PURPLE
	light.Range = math.clamp(scale * 4, 8, 40)
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = c
	if spores then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Spores"
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(210, 120, 255), Color3.fromRGB(120, 60, 170))
		pe.LightEmission = 0.7
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, scale * 0.25), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new(0.2, 1)
		pe.Lifetime = NumberRange.new(3, 5)
		pe.Rate = 4
		pe.Speed = NumberRange.new(2, 5)
		pe.SpreadAngle = Vector2.new(40, 40)
		pe.Acceleration = Vector3.new(0, 1.5, 0)
		pe.Parent = c
	end
	c.Parent = parent
	return c
end

local function spot(parent: Instance, hit, size: Vector3, cureAt: number, role)
	local s = Instance.new("Part")
	s.Name = "CorruptSpot"
	s.Shape = Enum.PartType.Cylinder
	s.Material = Enum.Material.Slate
	s.Color = SPOT
	s.Transparency = 0.15
	s.Size = size
	local up = hit.Normal
	-- cilindro: eixo X ao longo da normal (disco achatado sobre a superfície)
	s.CFrame = CFrame.lookAt(hit.Position, hit.Position + up) * CFrame.Angles(0, math.rad(90), 0)
	mark(s, cureAt, "Spot")
	setRole(s, role)
	s.Parent = parent
	return s
end

local function roots(parent: Instance, hit, scale: number, cureAt: number, role)
	local src = ReplicatedStorage.Assets3D:FindFirstChild("CorruptRoots")
	if not src then return nil end
	local r = src:Clone()
	r.Name = "ParasiteRoots"
	r.Size = src.Size * scale
	local up = hit.Normal
	r.CFrame = CFrame.lookAt(hit.Position, hit.Position + up:Cross(Vector3.new(1, 0, 0.2)).Unit, up) * CFrame.new(0, r.Size.Y * 0.3, 0) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	mark(r, cureAt, "Roots")
	setRole(r, role)
	r.Parent = parent
	return r
end

function M.Clear()
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsDescendantOf(workspace) then p:Destroy() end
	end
end

function M.Build(): string
	creature = workspace.World.Creature
	M.Clear()
	local head, body, tail = creature.Head, creature.Body, creature.Tail
	-- só superfícies visíveis (a pasta Collision tem esferas invisíveis)
	params.FilterDescendantsInstances = { head, body, tail }
	-- várias peças visuais têm CanQuery=false: liga só durante a construção e restaura depois
	local restore = {}
	for _, m in { head, body, tail } do
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and not p.CanQuery and p.Transparency < 0.9 and not p:GetAttribute("CureAt") then
				restore[p] = true
				p.CanQuery = true
			end
		end
	end
	local ok, res = pcall(M._build, head, body, tail)
	for p in restore do p.CanQuery = false end
	if not ok then error(res) end
	return res
end

function M._build(head, body, tail)
	local stats = { crack = 0, crystal = 0, spot = 0, roots = 0 }

	-- ROSTO: fissuras discretas ao redor do olho direito do gigante (x<0) + uma na bochecha. Saem por último (4)/(2).
	local socket
	for _, p in head:GetChildren() do
		if p.Name == "Socket" and p.Position.X < 0 then socket = p end
	end
	if socket then
		local c = socket.Position
		for i, off in { Vector3.new(-22, 8, 0), Vector3.new(-16, -20, 0), Vector3.new(8, 24, 0) } do
			local h = surface(c + off + Vector3.new(0, 0, 80), c + off - Vector3.new(0, 0, 40))
			if h then stats.crack += crack(head, h, { width = 1.0, seg = 6, count = 3, cureAt = (i <= 2) and 4 or 2, role = { Role = "Rigid" } }) end
		end
	end
	-- cristal pequeno na base do chifre esquerdo (testa)
	for _, p in head:GetChildren() do
		if p.Name == "HornBase" and p.Position.X < 0 then
			local h = surface(p.Position + Vector3.new(-6, 40, 30), p.Position + Vector3.new(6, -20, -10))
			if h then crystal(head, h, 6.5, 3, { Role = "Rigid" }, true) stats.crystal += 1 end
		end
	end

	-- PESCOÇO: veias roxas subindo pelas bolas (Index igual ao segmento => respiram/levantam juntas)
	local neck = body:FindFirstChild("Neck")
	if neck then
		for _, seg in neck:GetChildren() do
			local idx = seg:GetAttribute("Index")
			if seg:IsA("BasePart") and seg:GetAttribute("BodyRole") == "Neck" and idx then
				local cure = idx <= 3 and 2 or 3
				for _, side in (idx % 2 == 0) and { (idx % 4 == 0) and 1 or -1 } or {} do
					local c = seg.Position
					local from = c + Vector3.new(side * seg.Size.X, seg.Size.Y * 0.3, 0)
					local h = surface(from, c)
					if h then stats.crack += crack(neck, h, { width = 2.2, seg = 10, count = 3, cureAt = cure, role = { BodyRole = "Neck", Index = idx } }) end
				end
				if idx % 3 == 0 then
					local h = surface(seg.Position + Vector3.new(-seg.Size.X, -seg.Size.Y * 0.2, 20), seg.Position)
					if h then spot(neck, h, Vector3.new(1, seg.Size.X * 0.35, seg.Size.X * 0.35), cure, { BodyRole = "Neck", Index = idx }) stats.spot += 1 end
				end
			end
		end
	end

	-- PATAS: cristais nas patas e cotovelos + mancha escura na articulação (cada pata cura em um estágio)
	local LEG_CURE = { FL = 1, BR = 2, FR = 3, BL = 4 }
	for _, leg in body:GetChildren() do
		local id = leg.Name:match("^Leg_(%u%u)$")
		if id then
			local role = { BodyRole = "Leg", LegId = id }
			local paw, elbow = leg:FindFirstChild("Paw"), leg:FindFirstChild("Elbow")
			if paw then
				local h = surface(paw.Position + Vector3.new(0, 40, 0), paw.Position)
				if h then crystal(leg, h, 4.5, LEG_CURE[id], role, true) stats.crystal += 1 end
			end
			if elbow then
				local h = surface(elbow.Position + Vector3.new(0, 50, 0), elbow.Position)
				if h then
					crystal(leg, h, 3.2, LEG_CURE[id], role)
					spot(leg, h, Vector3.new(1, 26, 26), LEG_CURE[id], role)
					stats.crystal += 1
					stats.spot += 1
				end
				local out = (elbow.Position - body:GetPivot().Position) * Vector3.new(1, 0, 1)
				local h2 = surface(elbow.Position + out.Unit * 40 + Vector3.new(0, 10, 0), elbow.Position)
				if h2 then stats.crack += crack(leg, h2, { width = 1.8, seg = 8, count = 3, cureAt = LEG_CURE[id], role = role }) end
			end
		end
	end

	-- CASCO: rachaduras nas placas da borda (Breath) + raízes parasitárias + cristais grandes
	local rim = body:FindFirstChild("RimPlates")
	if rim then
		local i = 0
		for _, plate in rim:GetChildren() do
			if plate:IsA("BasePart") and plate.Name == "RimPlate" then
				i += 1
				local cure = (i % 4) + 1
				local out = (plate.Position * Vector3.new(1, 0, 1)).Unit
				local h = surface(plate.Position + out * 40 + Vector3.new(0, 2, 0), plate.Position - out * 5)
				if h then stats.crack += crack(rim, h, { width = 1.3, seg = 7, count = 2, cureAt = cure, role = { BodyRole = "Breath" } }) end
				if i % 3 == 0 then
					local ht = surface(plate.Position + Vector3.new(0, 30, 0), plate.Position)
					if ht then crystal(rim, ht, 3, cure, { BodyRole = "Breath" }, i % 6 == 0) stats.crystal += 1 end
				end
				if i % 4 == 1 then
					local hr = surface(plate.Position + out * 30 + Vector3.new(0, 20, 0), plate.Position)
					if hr then roots(rim, hr, 6, cure, { BodyRole = "Breath" }) stats.roots += 1 end
				end
			end
		end
	end

	-- CAUDA: cristais e mancha (Index do segmento => balançam juntos). Cura no estágio 3.
	for _, seg in tail:GetChildren() do
		local n = tonumber(seg.Name:match("^Seg(%d+)$"))
		if n and (n == 4 or n == 7 or n == 10) and seg:IsA("BasePart") then
			local idx = seg:GetAttribute("Index") or 1
			local h = surface(seg.Position + Vector3.new(0, seg.Size.Y, 0), seg.Position)
			if h then
				crystal(tail, h, math.max(2, seg.Size.X / 14), 3, { Index = idx }, n == 7)
				spot(tail, h, Vector3.new(1, seg.Size.X * 0.5, seg.Size.X * 0.5), 3, { Index = idx })
				stats.crystal += 1
				stats.spot += 1
			end
		end
	end
	return string.format("cracks=%d crystals=%d spots=%d roots=%d total=%d", stats.crack, stats.crystal, stats.spot, stats.roots, #CollectionService:GetTagged(TAG))
end

return M
