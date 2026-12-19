--!strict
-- ItemVisuals (Diretriz 9.0): registro CENTRAL de visual 3D. ItemId / arma de classe -> VisualId -> empunhadura.
-- Modelos em ReplicatedStorage.Visuals3D.<VisualId>: Model feito no Blender (TMIA_Weapons.blend), uma MeshPart por
-- material (sufixo _Wood, _Metal...), PrimaryPart "Grip" invisível = ponto da mão; eixo +Y = comprimento.
-- Visual é só cosmético: Massless, sem colisão/consulta/toque => dano, alcance e hitbox continuam nos *Definitions.
-- Para um item novo (ex.: IronAxe): exportar do Blender, importar em Visuals3D e adicionar 1 linha em Items/Specs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = {}

-- ItemId (ItemDefinitions) -> VisualId
M.Items = {
	StoneAxe = "StoneAxe",
	StonePickaxe = "StonePickaxe",
	-- RPG (2026-11-09): malhas geradas (generate_mesh) em Visuals3D; cabeça em +Y, mão no quarto inferior do cabo
	IronAxe = "IronAxe", IronPickaxe = "IronPickaxe", ForestAxe = "ForestAxe", CrystalPickaxe = "CrystalPickaxe",
	AncestralAxe = "AncestralAxe", AncestralPickaxe = "AncestralPickaxe", PurificationAxe = "PurificationAxe", PurifiedPickaxe = "PurifiedPickaxe",
}
-- arma da classe (WeaponDefinitions) -> VisualId
M.Weapons = {
	Bacon = "BasicSword",
	Guardian = "GuardianSword",
	Ranger = "RangerBow",
	Engineer = "EngineerHammer",
	Druid = "DruidStaff",
}

-- Grip = rotação/ajuste do modelo em relação ao Handle (Handle fica na mão). Icon = imagem da hotbar (TextureId).
export type Spec = { Grip: CFrame, Icon: string?, Light: Color3? }
-- ferramentas: girada 90° => a lâmina/ponta aponta para a frente do personagem (golpe de cima para baixo)
local TOOL_GRIP = CFrame.Angles(0, math.rad(90), 0)
M.Specs = {
	StoneAxe = { Grip = TOOL_GRIP },
	StonePickaxe = { Grip = TOOL_GRIP },
	IronAxe = { Grip = TOOL_GRIP },
	IronPickaxe = { Grip = TOOL_GRIP },
	ForestAxe = { Grip = TOOL_GRIP, Light = Color3.fromRGB(120, 230, 110) },
	CrystalPickaxe = { Grip = TOOL_GRIP, Light = Color3.fromRGB(80, 225, 240) },
	AncestralAxe = { Grip = TOOL_GRIP, Light = Color3.fromRGB(240, 190, 90) },
	AncestralPickaxe = { Grip = TOOL_GRIP, Light = Color3.fromRGB(240, 190, 90) },
	PurificationAxe = { Grip = TOOL_GRIP, Light = Color3.fromRGB(255, 245, 210) },
	PurifiedPickaxe = { Grip = TOOL_GRIP, Light = Color3.fromRGB(255, 245, 210) },
	BasicSword = { Grip = CFrame.new() },
	GuardianSword = { Grip = CFrame.new() },
	RangerBow = { Grip = CFrame.new() },
	EngineerHammer = { Grip = CFrame.new() },
	DruidStaff = { Grip = CFrame.new(), Light = Color3.fromRGB(70, 235, 215) },
	GuardianShield = { Grip = CFrame.new() },
} :: { [string]: Spec }

function M.Source(visualId: string?): Model?
	if not visualId then return nil end
	local folder = ReplicatedStorage:FindFirstChild("Visuals3D")
	local m = folder and folder:FindFirstChild(visualId)
	if m and m:IsA("Model") and m.PrimaryPart then return m end
	return nil
end

function M.Has(visualId: string?): boolean
	return M.Source(visualId) ~= nil
end

local function cosmetic(p: BasePart)
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
end

-- Clona o modelo e solda cada peça em `base` com offset `at` (CFrame do ponto de empunhadura no espaço de base).
-- Retorna a lista de peças criadas (já com parent = `parent`).
function M.WeldTo(visualId: string, base: BasePart, at: CFrame, parent: Instance, weldClass: string?): { BasePart }
	local src = M.Source(visualId)
	if not src then return {} end
	local spec = M.Specs[visualId]
	local m = src:Clone()
	local grip = m.PrimaryPart :: BasePart
	local gripCF = grip.CFrame
	local out = {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d ~= grip then
			local rel = gripCF:ToObjectSpace(d.CFrame)
			local off = at * (spec and spec.Grip or CFrame.new()) * rel
			cosmetic(d)
			d.CFrame = base.CFrame * off
			if weldClass == "Weld" then
				local w = Instance.new("Weld")
				w.Part0 = base
				w.Part1 = d
				w.C0 = off
				w.Parent = d
			else
				local w = Instance.new("WeldConstraint")
				w.Part0 = base
				w.Part1 = d
				w.Parent = d
			end
			d.Parent = parent
			table.insert(out, d)
		end
	end
	if spec and spec.Light and out[1] then
		local light = Instance.new("PointLight")
		light.Range, light.Brightness, light.Color, light.Shadows = 8, 0.7, spec.Light, false
		light.Parent = out[1]
	end
	m:Destroy()
	return out
end

-- Troca o visual de um Tool: Handle vira um ponto invisível na mão; o modelo 3D é soldado nele.
function M.AttachTool(tool: Tool, handle: BasePart, visualId: string?): boolean
	if not visualId or not M.Has(visualId) then return false end
	handle.Size = Vector3.new(0.3, 0.3, 0.3)
	handle.Transparency = 1
	cosmetic(handle)
	tool.Grip = CFrame.new()
	local parts = M.WeldTo(visualId, handle, CFrame.new(), tool)
	if #parts == 0 then return false end
	tool:SetAttribute("VisualId", visualId)
	local spec = M.Specs[visualId]
	if spec and spec.Icon and spec.Icon ~= "" then tool.TextureId = spec.Icon end
	return true
end

function M.ForItem(itemId: string): string?
	return M.Items[itemId]
end

function M.ForWeapon(classId: string?): string?
	return M.Weapons[classId or "Bacon"] or M.Weapons.Bacon
end

return M
