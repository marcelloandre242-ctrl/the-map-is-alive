--!strict
-- ElderBuilder (EDIT-TIME): Velho Musgo, chefe da vila, como personagem de verdade (rig R15 + roupas e acessórios),
-- no lugar do boneco de 7 blocos. Mantém: nome GuideNPC, tag GuideNPC, PrimaryPart (prompt de conversa do
-- InteractionService), posição e o BillboardGui com o nome. O antigo vai para _Arquivado.Fase8_ElderOld.
-- Malhas geradas (chapéu/cajado) são lidas de ServerStorage.Assets3D.Elder (Hat/Staff) se existirem.
-- Uso: require(ServerStorage.Dev.ElderBuilder:Clone()).Build()
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local M = {}
local V = Vector3.new
local CF = CFrame.new
local rgb = Color3.fromRGB
local MAT = Enum.Material

local function attach(model: Model, name: string, size: Vector3, to: string, offset: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): BasePart?
	local base = model:FindFirstChild(to)
	if not (base and base:IsA("BasePart")) then return nil end
	local p = Instance.new("Part")
	if shape then p.Shape = shape end
	p.Name = name
	p.Size, p.Color, p.Material = size, color, mat
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CFrame = base.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = base, p
	w.Parent = p
	p.Parent = model
	return p
end

local function attachMesh(model: Model, src: Instance?, to: string, offset: CFrame, fitHeight: number): BasePart?
	local base = model:FindFirstChild(to)
	if not (src and base and base:IsA("BasePart")) then return nil end
	local c = src:Clone()
	local mp: BasePart? = nil
	if c:IsA("BasePart") then mp = c elseif c:IsA("Model") then
		local parts = {}
		for _, d in c:GetDescendants() do if d:IsA("BasePart") then table.insert(parts, d) end end
		local holder = Instance.new("Model")
		holder.Name = src.Name
		for _, d in parts do d.Parent = holder end
		c:Destroy()
		local _, sz = holder:GetBoundingBox()
		holder:ScaleTo(fitHeight / math.max(sz.Y, 0.01))
		holder:PivotTo(base.CFrame * offset)
		for _, d in parts do
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.Massless = false, false, false, false, true
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = base, d
			w.Parent = d
		end
		holder.Parent = model
		return parts[1]
	end
	if not mp then c:Destroy() return nil end
	local s = fitHeight / math.max(mp.Size.Y, 0.01)
	mp.Size *= s
	mp.CFrame = base.CFrame * offset
	mp.Anchored, mp.CanCollide, mp.CanQuery, mp.CanTouch, mp.Massless = false, false, false, false, true
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = base, mp
	w.Parent = mp
	mp.Parent = model
	return mp
end

function M.Build(): string
	local village = workspace.World:FindFirstChild("Village")
	local old = village and village:FindFirstChild("GuideNPC")
	if not old then return "sem GuideNPC" end
	if old:GetAttribute("Rebuilt") then return "já reconstruído" end
	local oldPivot = (old :: Model):GetPivot()
	local bb = old:FindFirstChildWhichIsA("BillboardGui", true)
	-- chão sob o NPC
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(oldPivot.Position + V(0, 20, 0), V(0, -60, 0), rp)
	local groundY = hit and hit.Position.Y or (oldPivot.Position.Y - 4.9)

	local desc = Instance.new("HumanoidDescription")
	local skin = rgb(226, 188, 152)
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, rgb(70, 104, 62), rgb(70, 104, 62)
	desc.TorsoColor = rgb(62, 96, 58)
	desc.LeftLegColor, desc.RightLegColor = rgb(92, 70, 50), rgb(92, 70, 50)
	desc.HeightScale, desc.WidthScale, desc.DepthScale, desc.HeadScale = 1.12, 1.1, 1.1, 1.08
	local m = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	m.Name = "GuideNPC"
	local anim = m:FindFirstChild("Animate")
	if anim then anim:Destroy() end
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	local root = m:FindFirstChild("HumanoidRootPart") :: BasePart
	m.PrimaryPart = root
	-- de pé no chão, olhando para a praça
	local hip = hum.HipHeight + root.Size.Y / 2
	local plaza = village:FindFirstChild("Plaza")
	local look = (plaza and plaza:IsA("BasePart")) and plaza.Position or V(0, 13, 90)
	local pos = V(oldPivot.X, groundY + hip, oldPivot.Z)
	m:PivotTo(CFrame.lookAt(pos, V(look.X, pos.Y, look.Z)))
	root.Anchored = true

	local GREEN, GREEN_D, MOSS, WHITE, BARK = rgb(70, 104, 62), rgb(44, 70, 44), rgb(96, 140, 70), rgb(236, 234, 226), rgb(98, 70, 48)
	-- túnica longa (saia até o tornozelo) + cinto com bolsa
	attach(m, "Robe", V(2.5, 3.2, 1.7), "LowerTorso", CF(0, -1.7, 0), GREEN, MAT.Fabric)
	attach(m, "RobeHem", V(2.7, 0.35, 1.9), "LowerTorso", CF(0, -3.2, 0), GREEN_D, MAT.Fabric)
	attach(m, "Belt", V(2.3, 0.35, 1.45), "LowerTorso", CF(0, 0.25, 0), BARK, MAT.Leather)
	attach(m, "Pouch", V(0.6, 0.7, 0.4), "LowerTorso", CF(0.8, -0.1, -0.75), rgb(120, 86, 56), MAT.Leather)
	-- manto nas costas + gola de musgo
	attach(m, "Cloak", V(2.6, 4.6, 0.25), "UpperTorso", CF(0, -1.5, 0.72) * CFrame.Angles(math.rad(6), 0, 0), GREEN_D, MAT.Fabric)
	attach(m, "MossCollar", V(2.6, 0.6, 1.6), "UpperTorso", CF(0, 0.85, 0.05), MOSS, MAT.Grass)
	for _, s in { -1, 1 } do
		attach(m, "MossShoulder", V(1.1, 0.6, 1.2), "UpperTorso", CF(s * 1.15, 0.7, 0.05), MOSS, MAT.Grass, Enum.PartType.Ball)
		attach(m, "Leaf", V(0.5, 0.08, 0.3), "UpperTorso", CF(s * 1.3, 0.95, -0.3) * CFrame.Angles(0, 0, math.rad(s * 25)), rgb(120, 180, 80), MAT.Grass)
		attach(m, "Sleeve", V(1.15, 1.0, 1.15), (s < 0 and "LeftLowerArm" or "RightLowerArm"), CF(0, -0.35, 0), GREEN_D, MAT.Fabric)
	end
	-- barba longa, bigode e sobrancelhas grossas
	attach(m, "Beard", V(1.32, 1.38, 0.69), "Head", CF(0, -0.75, -0.42), WHITE, MAT.Fabric)
	attach(m, "BeardTip", V(0.75, 1.0, 0.45), "Head", CF(0, -1.75, -0.5) * CFrame.Angles(math.rad(-8), 0, 0), WHITE, MAT.Fabric)
	attach(m, "BeardTip2", V(0.35, 0.6, 0.3), "Head", CF(0, -2.45, -0.6), WHITE, MAT.Fabric)
	attach(m, "Mustache", V(1.25, 0.25, 0.3), "Head", CF(0, -0.18, -0.62), WHITE, MAT.Fabric)
	for _, s in { -1, 1 } do
		attach(m, "Brow", V(0.42, 0.14, 0.18), "Head", CF(s * 0.26, 0.32, -0.6) * CFrame.Angles(0, 0, math.rad(s * -10)), WHITE, MAT.Fabric)
		attach(m, "SideHair", V(0.25, 0.8, 0.9), "Head", CF(s * 0.62, 0.0, 0.1), WHITE, MAT.Fabric)
	end
	attach(m, "Nose", V(0.28, 0.32, 0.28), "Head", CF(0, 0.05, -0.62), rgb(214, 170, 136), MAT.SmoothPlastic, Enum.PartType.Ball)
	-- chapéu e cajado: malha gerada se existir, senão peças
	local assets = ServerStorage:FindFirstChild("Assets3D")
	local elder = assets and assets:FindFirstChild("Elder")
	local hat = attachMesh(m, elder and elder:FindFirstChild("Hat"), "Head", CF(0, 1.43, 0.05), 2.16) -- aba logo acima das sobrancelhas (ajustado visualmente)
	if not hat then
		attach(m, "HatBrim", V(3.4, 0.2, 3.4), "Head", CF(0, 0.6, 0), GREEN_D, MAT.Fabric, Enum.PartType.Cylinder)
		attach(m, "HatCone", V(1.6, 1.4, 1.6), "Head", CF(0, 1.3, 0.1), GREEN, MAT.Fabric)
	end
	local staffTop: BasePart? = nil
	local staff = attachMesh(m, elder and elder:FindFirstChild("Staff"), "RightHand", CF(0, 1.65, -0.15), 5.9)
	if staff then
		staffTop = attach(m, "StaffGlow", V(0.5, 0.5, 0.5), "RightHand", CF(0, 4.9, -0.15), rgb(140, 255, 170), MAT.Neon, Enum.PartType.Ball)
		if staffTop then staffTop.Transparency = 0.5 end
	else
		attach(m, "Staff", V(0.35, 7, 0.35), "RightHand", CF(0, 1.6, -0.15), BARK, MAT.Wood)
		staffTop = attach(m, "StaffCrystal", V(0.6, 1, 0.6), "RightHand", CF(0, 5.3, -0.15), rgb(140, 255, 170), MAT.Neon)
	end
	if staffTop then
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = rgb(150, 255, 170), 12, 0.9, false
		l.Parent = staffTop
	end
	-- placa de nome (a mesma do antigo)
	if bb then
		local nb = bb:Clone()
		nb.Adornee = nil
		nb.StudsOffsetWorldSpace = V(0, 2.4, 0)
		nb.Parent = m:FindFirstChild("Head")
	end
	-- arquiva o antigo, ativa o novo
	local arch = ServerStorage:FindFirstChild("_Arquivado") or Instance.new("Folder")
	arch.Name = "_Arquivado"
	arch.Parent = ServerStorage
	local f = arch:FindFirstChild("Fase8_ElderOld") or Instance.new("Folder")
	f.Name = "Fase8_ElderOld"
	f.Parent = arch
	for _, tg in CollectionService:GetTags(old) do CollectionService:RemoveTag(old, tg) end
	for k, v in old:GetAttributes() do m:SetAttribute(k, v) end
	old.Parent = f
	m:SetAttribute("Rebuilt", true)
	m:SetAttribute("NpcId", m:GetAttribute("NpcId") or "Chief")
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	m.Parent = village
	CollectionService:AddTag(m, "GuideNPC")
	return string.format("Velho Musgo reconstruído (%d peças, chapéu=%s, cajado=%s)", #m:GetDescendants(), hat and "malha" or "peças", staff and "malha" or "peças")
end

return M
