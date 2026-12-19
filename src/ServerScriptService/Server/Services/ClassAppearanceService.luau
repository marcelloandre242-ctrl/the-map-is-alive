--!nonstrict
-- ClassAppearanceService: aplica o visual Bacon da classe (atributo Player.Class) no personagem.
-- 1) Humanoid:ApplyDescriptionReset(desc) => cabelo Bacon + cores, sem itens do avatar da conta
--    (StarterPlayer.LoadCharacterAppearance = false: o avatar da conta nunca é carregado nem alterado).
-- 2) ClassOutfits.Dress => roupas/armaduras 3D soldadas às partes do R15 (sem colisão/massa => hitbox intacta).
-- Feito no SERVIDOR => replica para todos os clientes. Token por jogador evita aplicações sobrepostas/duplicadas.
-- Também gera ReplicatedStorage.ClassPreviews (rigs para a tela de seleção).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Outfits = require(ReplicatedStorage.Shared.ClassOutfits)
local ClassDefs = require(ReplicatedStorage.Shared.ClassDefinitions)
local Util = require(script.Parent.Parent.Util)

local Service = {}
Service.Applied = Util.Signal() -- (player, classId?)

local token: { [Player]: number } = {}

local function currentClass(player: Player): string?
	local id = player:GetAttribute("Class")
	if type(id) == "string" and ClassDefs.Get(id) then return id end
	return nil
end

local function waitInWorld(char: Model): boolean
	local t0 = os.clock()
	while not char:IsDescendantOf(workspace) and os.clock() - t0 < 10 do task.wait(0.1) end
	return char:IsDescendantOf(workspace)
end

function Service.Apply(player: Player)
	local char = player.Character
	if not char then return end
	token[player] = (token[player] or 0) + 1
	local my = token[player]
	local classId = currentClass(player)
	task.spawn(function()
		if not waitInWorld(char) then return end
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if not hum or token[player] ~= my then return end
		local desc = Outfits.Description(classId)
		local ok, err = false, nil
		for _ = 1, 3 do
			ok, err = pcall(function() hum:ApplyDescriptionReset(desc) end)
			if ok or token[player] ~= my or not char.Parent then break end
			task.wait(1)
		end
		if not ok then warn("[ClassAppearance] ApplyDescription falhou (" .. player.Name .. "): " .. tostring(err)) end
		-- outra aplicação começou ou o personagem mudou enquanto carregava: abandona esta
		if token[player] ~= my or player.Character ~= char or not char.Parent then return end
		Outfits.Dress(char, classId)
		char:SetAttribute("ClassLook", classId or "Bacon")
		Service.Applied:Fire(player, classId)
	end)
end

-- rigs de prévia (um por classe + Bacon padrão) para os ViewportFrames da tela de seleção
local function buildPreviews()
	local folder = ReplicatedStorage:FindFirstChild("ClassPreviews")
	if folder then folder:Destroy() end
	folder = Instance.new("Folder")
	folder.Name = "ClassPreviews"
	local ids = { "Bacon" }
	for _, c in ClassDefs.List() do table.insert(ids, c.Id) end
	for _, id in ids do
		local ok, model = pcall(function()
			return Players:CreateHumanoidModelFromDescription(Outfits.Description(id ~= "Bacon" and id or nil), Enum.HumanoidRigType.R15)
		end)
		if ok and model then
			model.Name = id
			for _, d in model:GetDescendants() do
				if d:IsA("BaseScript") then d:Destroy() end
			end
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.Anchored = true
				model.PrimaryPart = root
				model:PivotTo(CFrame.new())
			end
			Outfits.Dress(model, id ~= "Bacon" and id or nil)
			model.Parent = folder
		else
			warn("[ClassAppearance] prévia falhou para " .. id .. ": " .. tostring(model))
		end
	end
	folder:SetAttribute("Ready", true)
	folder.Parent = ReplicatedStorage
end

function Service.Init() end

function Service.Start()
	local function hook(p: Player)
		p.CharacterAdded:Connect(function() Service.Apply(p) end)
		p:GetAttributeChangedSignal("CosmeticsEquipped"):Connect(function()
			if p.Character then
				Outfits.ApplyCosmetics(p.Character)
			end
		end)
		if p.Character then Service.Apply(p) end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do hook(p) end
	Players.PlayerRemoving:Connect(function(p) token[p] = nil end)
	task.spawn(buildPreviews)
end

return Service
