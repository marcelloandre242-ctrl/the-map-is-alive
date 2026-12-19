--!nonstrict
local Players = game:GetService("Players")
local Tween = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local TS = game:GetService("TeleportService")
local Debris = game:GetService("Debris")
local C = require(game.ReplicatedStorage.Shared.MatchConfig)
local M = {}
local started = false
local function new(class, properties, parent)
	local item = Instance.new(class)
	for k, v in properties do item[k] = v end
	item.Parent = parent
	return item
end
local function round(item, r)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, item)
end
local function text(parent, value, pos, size, color, fontSize)
	return new("TextLabel", {Text = value, Position = pos, Size = size, BackgroundTransparency = 1,
		TextColor3 = color, Font = Enum.Font.GothamMedium, TextSize = fontSize, TextWrapped = true}, parent)
end

function M.Start()
	if started or not C.Enabled then return end
	started = true
	local runtime = game.ReplicatedStorage:WaitForChild("MatchRuntime")
	local remote = runtime:WaitForChild("Action")
	while not runtime:GetAttribute("Role") do runtime:GetAttributeChangedSignal("Role"):Wait() end
	local role = runtime:GetAttribute("Role")
	local player = Players.LocalPlayer
	local gui = new("ScreenGui", {Name = "TMIA_MatchLobby", ResetOnSpawn = false, DisplayOrder = 30, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, player:WaitForChild("PlayerGui"))
	local ink, white, muted = Color3.fromRGB(28, 24, 52), Color3.fromRGB(255, 249, 233), Color3.fromRGB(202, 197, 221)
	local card = new("Frame", {AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.fromOffset(350, 155), BackgroundColor3 = ink, BackgroundTransparency = 0.06, Visible = false}, gui)
	round(card, 15)
	local stroke = new("UIStroke", {Color = Color3.fromRGB(110, 224, 194), Thickness = 1.5, Transparency = 0.2}, card)
	local title = text(card, "EQUIPE", UDim2.fromOffset(14, 12), UDim2.new(1, -28, 0, 24), white, 20)
	title.Font = Enum.Font.FredokaOne
	local count = text(card, "", UDim2.fromOffset(14, 41), UDim2.new(1, -28, 0, 22), muted, 16)
	local status = text(card, "", UDim2.fromOffset(14, 67), UDim2.new(1, -28, 0, 23), white, 14)
	local leave = new("TextButton", {Text = "SAIR DO GRUPO", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = white,
		Position = UDim2.fromOffset(16, 101), Size = UDim2.new(1, -32, 0, 44), BackgroundColor3 = Color3.fromRGB(76, 58, 108), Selectable = true}, card)
	round(leave, 10)
	leave.Activated:Connect(function() remote:FireServer("Leave") end)
	local back = new("TextButton", {Text = "VOLTAR AO LOBBY", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = white,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 65), Size = UDim2.fromOffset(175, 44), BackgroundColor3 = ink, Visible = role == "Gameplay", Selectable = true}, gui)
	round(back, 10)
	back.Activated:Connect(function() remote:FireServer("Return") end)
	local hint = text(gui, "Entre em um círculo para formar sua equipe", UDim2.new(0.5, -205, 1, -64), UDim2.fromOffset(410, 36), white, 16)
	hint.Visible = role == "Lobby"
	local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
	local HttpService = game:GetService("HttpService")
	local cosmeticModal = new("Frame", {Name = "CosmeticsModal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(680, 420), BackgroundColor3 = ink, BackgroundTransparency = 0.03, Visible = false, ZIndex = 8}, gui)
	round(cosmeticModal, 16)
	new("UIStroke", {Color = Color3.fromRGB(175, 125, 255), Thickness = 2, Transparency = 0.15}, cosmeticModal)
	local cmTitle = text(cosmeticModal, "✦ LOJA DE COSMÉTICOS", UDim2.fromOffset(18, 12), UDim2.new(1, -240, 0, 28), Color3.fromRGB(215, 180, 255), 20)
	cmTitle.Font, cmTitle.ZIndex, cmTitle.TextXAlignment = Enum.Font.FredokaOne, 9, Enum.TextXAlignment.Left
	local cmSub = text(cosmeticModal, "Seus Dream Shards: ◆ 0", UDim2.fromOffset(18, 40), UDim2.new(1, -240, 0, 20), Color3.fromRGB(255, 210, 95), 13)
	cmSub.Font, cmSub.ZIndex, cmSub.TextXAlignment = Enum.Font.GothamBold, 9, Enum.TextXAlignment.Left
	if RunService:IsStudio() then
		local cmGrant = new("TextButton", {Text = "+2000 ◆ (STUDIO)", Font = Enum.Font.FredokaOne, TextSize = 13, TextColor3 = white, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -58, 0, 10), Size = UDim2.fromOffset(156, 38), BackgroundColor3 = Color3.fromRGB(58, 175, 125), ZIndex = 9, Selectable = true}, cosmeticModal)
		round(cmGrant, 10)
		cmGrant.Activated:Connect(function() remote:FireServer("StudioGrantShards") end)
	end
	local cmClose = new("TextButton", {Text = "X", Font = Enum.Font.FredokaOne, TextSize = 18, TextColor3 = white, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(38, 38), BackgroundColor3 = Color3.fromRGB(220, 75, 85), ZIndex = 9}, cosmeticModal)
	round(cmClose, 10)
	cmClose.Activated:Connect(function() cosmeticModal.Visible = false end)
	local cmGrid = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(16, 68),
		Size = UDim2.new(1, -26, 1, -82),
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Color3.fromRGB(185, 145, 255),
		ZIndex = 9,
	}, cosmeticModal)
	new("UIPadding", { PaddingRight = UDim.new(0, 8) }, cmGrid)
	new("UIGridLayout", {CellSize = UDim2.new(0.5, -8, 0, 102), CellPadding = UDim2.fromOffset(12, 10), SortOrder = Enum.SortOrder.LayoutOrder}, cmGrid)
	local cmCards = {}
	local order = GameConfig.CosmeticsOrder or {"AngelicWings", "SolarHaloAura", "FrostPetalAura", "AbyssalWings", "AncestralMantle", "CrystalWisp", "SolarBlade", "StarlightBow", "PureTurret", "MotherStaff"}
	for idx, cid in order do
		local item = GameConfig.Cosmetics and GameConfig.Cosmetics[cid]
		if item then
			local c = new("Frame", {BackgroundColor3 = Color3.fromRGB(40, 34, 74), LayoutOrder = idx, ZIndex = 9}, cmGrid)
			round(c, 12)
			new("UIStroke", {Color = item.Color, Thickness = 1.5, Transparency = 0.35}, c)
			local t1 = text(c, item.Category .. "  •  ◆ " .. tostring(item.Price), UDim2.fromOffset(10, 6), UDim2.new(1, -20, 0, 16), item.Color, 11)
			t1.Font, t1.ZIndex, t1.TextXAlignment = Enum.Font.GothamBold, 10, Enum.TextXAlignment.Left
			local t2 = text(c, item.Title, UDim2.fromOffset(10, 22), UDim2.new(1, -20, 0, 20), white, 15)
			t2.Font, t2.ZIndex, t2.TextXAlignment = Enum.Font.FredokaOne, 10, Enum.TextXAlignment.Left
			local t3 = text(c, item.Desc, UDim2.fromOffset(10, 42), UDim2.new(1, -20, 0, 26), muted, 11)
			t3.ZIndex, t3.TextXAlignment = 10, Enum.TextXAlignment.Left
			local b = new("TextButton", {Text = "COMPRAR POR ◆ " .. tostring(item.Price), Font = Enum.Font.FredokaOne, TextSize = 12, TextColor3 = white,
				AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.new(1, -16, 0, 24), BackgroundColor3 = Color3.fromRGB(130, 82, 210), ZIndex = 10, Selectable = true}, c)
			round(b, 6)
			b.Activated:Connect(function()
				remote:FireServer("Cosmetic", item.Id)
			end)
			cmCards[item.Id] = { def = item, tag = t1, btn = b }
		end
	end
	local function updateLobbyCosmetics()
		local shards = tonumber(player:GetAttribute("Shards")) or 0
		cmSub.Text = string.format("Seus Dream Shards: ◆ %d  •  Compre no Santuário Diário ou nas Partidas!", shards)
		local owned, equipped = {}, {}
		local rawO = player:GetAttribute("CosmeticsOwned")
		local rawE = player:GetAttribute("CosmeticsEquipped")
		if type(rawO) == "string" and rawO ~= "" then
			local ok, t = pcall(function() return HttpService:JSONDecode(rawO) end)
			if ok and type(t) == "table" then owned = t end
		end
		if type(rawE) == "string" and rawE ~= "" then
			local ok, t = pcall(function() return HttpService:JSONDecode(rawE) end)
			if ok and type(t) == "table" then equipped = t end
		end
		for id, c in cmCards do
			local isOwned = owned[id] == true
			local isEq = equipped[c.def.Slot] == id
			if isEq then
				c.tag.Text = c.def.Category .. "  •  ✓ EQUIPADO"
				c.btn.Text = "✓ EQUIPADO (CLIQUE P/ TIRAR)"
				c.btn.BackgroundColor3 = Color3.fromRGB(60, 160, 95)
			elseif isOwned then
				c.tag.Text = c.def.Category .. "  •  ADQUIRIDO"
				c.btn.Text = "EQUIPAR AGORA"
				c.btn.BackgroundColor3 = Color3.fromRGB(70, 135, 215)
			else
				c.tag.Text = c.def.Category .. "  •  ◆ " .. tostring(c.def.Price)
				c.btn.Text = "COMPRAR POR ◆ " .. tostring(c.def.Price)
				c.btn.BackgroundColor3 = shards >= c.def.Price and Color3.fromRGB(145, 85, 225) or Color3.fromRGB(75, 68, 105)
			end
		end
	end
	player:GetAttributeChangedSignal("Shards"):Connect(updateLobbyCosmetics)
	player:GetAttributeChangedSignal("CosmeticsOwned"):Connect(updateLobbyCosmetics)
	player:GetAttributeChangedSignal("CosmeticsEquipped"):Connect(updateLobbyCosmetics)
	updateLobbyCosmetics()
	local cosmeticLobbyBtn = new("TextButton", {Name = "CosmeticsLobbyBtn", Text = "✦ COSMÉTICOS", Font = Enum.Font.FredokaOne, TextSize = 14, TextColor3 = white,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 16), Size = UDim2.fromOffset(185, 42), BackgroundColor3 = Color3.fromRGB(130, 82, 210), Visible = role == "Lobby", Selectable = true}, gui)
	round(cosmeticLobbyBtn, 10)
	new("UIStroke", {Color = Color3.fromRGB(255, 215, 110), Thickness = 1.5, Transparency = 0.25}, cosmeticLobbyBtn)
	local passesModal = new("Frame", {Name = "PassesModal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(660, 415), BackgroundColor3 = ink, BackgroundTransparency = 0.03, Visible = false, ZIndex = 8}, gui)
	round(passesModal, 16)
	new("UIStroke", {Color = Color3.fromRGB(255, 205, 85), Thickness = 2, Transparency = 0.12}, passesModal)
	local pmTitle = text(passesModal, "★ LOJA DE GAME PASSES & VIP", UDim2.fromOffset(18, 12), UDim2.new(1, -80, 0, 28), Color3.fromRGB(255, 210, 95), 20)
	pmTitle.Font, pmTitle.ZIndex = Enum.Font.FredokaOne, 9
	local pmSub = text(passesModal, "Desbloqueie classes, bônus de XP, 2x Dream Shards e vantagens permanentes!", UDim2.fromOffset(18, 40), UDim2.new(1, -80, 0, 20), muted, 13)
	pmSub.ZIndex = 9
	local pmClose = new("TextButton", {Text = "X", Font = Enum.Font.FredokaOne, TextSize = 18, TextColor3 = white, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(38, 38), BackgroundColor3 = Color3.fromRGB(220, 75, 85), ZIndex = 9}, passesModal)
	round(pmClose, 10)
	pmClose.Activated:Connect(function() passesModal.Visible = false end)
	local pmList = new("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 68), Size = UDim2.new(1, -32, 1, -80), ZIndex = 9}, passesModal)
	new("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, pmList)
	local passButtons = {}
	local lobbyPassesInfo = {}
	local function updatePassButtons()
		for id, btn in passButtons do
			local info = lobbyPassesInfo[id]
			local owned = (info and info.Owned) or player:GetAttribute("Pass_" .. id) == true
			if owned then
				btn.Text = (info and info.State == "dev") and "ATIVO (STUDIO)" or "ADQUIRIDO ✓"
				btn.BackgroundColor3 = Color3.fromRGB(65, 155, 95)
			elseif info and info.PurchaseEnabled then
				btn.Text = "COMPRAR" .. (info.Price and (" R$ " .. info.Price) or "")
				btn.BackgroundColor3 = Color3.fromRGB(220, 150, 30)
			else
				btn.Text = "EM BREVE"
				btn.BackgroundColor3 = Color3.fromRGB(95, 88, 115)
			end
		end
	end
	for idx, pdef in {
		{Id = "Druid", Title = "CLASSE DRUIDA", Desc = "Desbloqueia o Druida: cura em área, raízes que prendem inimigos e +poder de purificação.", Col = Color3.fromRGB(65, 220, 195)},
		{Id = "VIP", Title = "PASSE VIP & +50% XP", Desc = "+50% de XP, 1 Renascimento Heroico GRÁTIS por partida, Respec grátis ilimitado e tag [VIP].", Col = Color3.fromRGB(255, 200, 70)},
		{Id = "DoubleShards", Title = "2x DREAM SHARDS", Desc = "Receba o dobro de Dream Shards ao sobreviver à noite, derrotar chefes, missões e baús.", Col = Color3.fromRGB(170, 115, 250)},
		{Id = "MasterHarvester", Title = "MESTRE COLETOR (+2 PODER)", Desc = "+2 de Poder de Coleta em todas as classes (quebra árvores, rochas, ferro e cristais mais rápido).", Col = Color3.fromRGB(115, 215, 95)},
	} do
		local row = new("Frame", {BackgroundColor3 = Color3.fromRGB(40, 34, 74), Size = UDim2.new(1, 0, 0, 76), LayoutOrder = idx, ZIndex = 9}, pmList)
		round(row, 12)
		new("UIStroke", {Color = pdef.Col, Thickness = 1.5, Transparency = 0.3}, row)
		local rt = text(row, pdef.Title, UDim2.fromOffset(14, 8), UDim2.new(1, -200, 0, 22), pdef.Col, 16)
		rt.Font, rt.ZIndex, rt.TextXAlignment = Enum.Font.FredokaOne, 10, Enum.TextXAlignment.Left
		local rd = text(row, pdef.Desc, UDim2.fromOffset(14, 32), UDim2.new(1, -200, 0, 36), muted, 12)
		rd.ZIndex, rd.TextXAlignment = 10, Enum.TextXAlignment.Left
		local buyBtn = new("TextButton", {Text = "CARREGANDO...", Font = Enum.Font.FredokaOne, TextSize = 14, TextColor3 = white,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(165, 42), BackgroundColor3 = Color3.fromRGB(220, 150, 30), ZIndex = 10, Selectable = true}, row)
		round(buyBtn, 10)
		buyBtn.Activated:Connect(function() remote:FireServer("BuyPass", pdef.Id) end)
		passButtons[pdef.Id] = buyBtn
	end
	updatePassButtons()
	local passesLobbyBtn = new("TextButton", {Name = "PassesLobbyBtn", Text = "★ PASSES / VIP", Font = Enum.Font.FredokaOne, TextSize = 14, TextColor3 = white,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -210, 0, 16), Size = UDim2.fromOffset(165, 42), BackgroundColor3 = Color3.fromRGB(215, 148, 30), Visible = role == "Lobby", Selectable = true}, gui)
	round(passesLobbyBtn, 10)
	new("UIStroke", {Color = Color3.fromRGB(255, 235, 145), Thickness = 1.5, Transparency = 0.2}, passesLobbyBtn)
	local updateModal = new("Frame", {Name = "NextUpdateModal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(660, 420), BackgroundColor3 = ink, BackgroundTransparency = 0.03, Visible = false, ZIndex = 8}, gui)
	round(updateModal, 16)
	new("UIStroke", {Color = Color3.fromRGB(110, 235, 210), Thickness = 2, Transparency = 0.12}, updateModal)
	local umTitle = text(updateModal, "🔮 PRÓXIMO UPDATE • ROADMAP", UDim2.fromOffset(18, 12), UDim2.new(1, -80, 0, 28), Color3.fromRGB(255, 212, 95), 20)
	umTitle.Font, umTitle.ZIndex, umTitle.TextXAlignment = Enum.Font.FredokaOne, 9, Enum.TextXAlignment.Left
	local umSub = text(updateModal, "O que está chegando para expandir THE MAP IS ALIVE!", UDim2.fromOffset(18, 40), UDim2.new(1, -80, 0, 20), muted, 13)
	umSub.ZIndex, umSub.TextXAlignment = 9, Enum.TextXAlignment.Left
	local umClose = new("TextButton", {Text = "X", Font = Enum.Font.FredokaOne, TextSize = 18, TextColor3 = white, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(38, 38), BackgroundColor3 = Color3.fromRGB(220, 75, 85), ZIndex = 9}, updateModal)
	round(umClose, 10)
	umClose.Activated:Connect(function() updateModal.Visible = false end)
	local umList = new("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 70), Size = UDim2.new(1, -32, 1, -84), ZIndex = 9}, updateModal)
	new("UIListLayout", {Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder}, umList)
	for idx, udef in {
		{ Tag = "EM BREVE", Title = "⛰️ CAPÍTULO II: MINAS DE CRISTAL PROFUNDO", Desc = "Novo bioma subterrâneo com boss Colosso de Cristal, 2º Núcleo Vital, novos minérios e equipamentos épicos.", Col = Color3.fromRGB(95, 240, 212) },
		{ Tag = "CAP. III", Title = "🏛️ VEIAS DO TITÃ ANCESTRAL", Desc = "Explore a masmorra das ruínas antigas, enfrente o Guardião Corrompido e desbloqueie relíquias lendárias.", Col = Color3.fromRGB(195, 130, 255) },
		{ Tag = "EXTRA", Title = "✨ NOVAS AURAS, ASAS & MELHORIAS", Desc = "Mais cosméticos colecionáveis no Lobby, ajustes contínuos de combate nas classes e desafios sazonais.", Col = Color3.fromRGB(255, 205, 85) },
		{ Tag = "MAPA 2", Title = "🌊 ARQUIPÉLAGO DOS TITÃS", Desc = "Um segundo mundo totalmente novo cercado pelos mares dos Titãs — em desenvolvimento ativo!", Col = Color3.fromRGB(110, 210, 255) },
	} do
		local uRow = new("Frame", {BackgroundColor3 = Color3.fromRGB(40, 34, 74), Size = UDim2.new(1, 0, 0, 76), LayoutOrder = idx, ZIndex = 9}, umList)
		round(uRow, 12)
		new("UIStroke", {Color = udef.Col, Thickness = 1.5, Transparency = 0.25}, uRow)
		local uTag = new("TextLabel", {Text = udef.Tag, Font = Enum.Font.FredokaOne, TextSize = 12, TextColor3 = white,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(92, 32),
			BackgroundColor3 = udef.Col:Lerp(ink, 0.45), ZIndex = 10}, uRow)
		round(uTag, 8)
		local ut = text(uRow, udef.Title, UDim2.fromOffset(14, 8), UDim2.new(1, -124, 0, 22), udef.Col, 15)
		ut.Font, ut.ZIndex, ut.TextXAlignment = Enum.Font.FredokaOne, 10, Enum.TextXAlignment.Left
		local ud = text(uRow, udef.Desc, UDim2.fromOffset(14, 32), UDim2.new(1, -124, 0, 38), muted, 12)
		ud.ZIndex, ud.TextXAlignment = 10, Enum.TextXAlignment.Left
	end
	local updateLobbyBtn = new("TextButton", {Name = "NextUpdateLobbyBtn", Text = "🔮 NOVIDADES", Font = Enum.Font.FredokaOne, TextSize = 14, TextColor3 = white,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -384, 0, 16), Size = UDim2.fromOffset(154, 42), BackgroundColor3 = Color3.fromRGB(72, 128, 178), Visible = role == "Lobby", Selectable = true}, gui)
	round(updateLobbyBtn, 10)
	new("UIStroke", {Color = Color3.fromRGB(115, 240, 215), Thickness = 1.5, Transparency = 0.2}, updateLobbyBtn)
	updateLobbyBtn.Activated:Connect(function()
		cosmeticModal.Visible = false
		passesModal.Visible = false
		updateModal.Visible = not updateModal.Visible
	end)

	passesLobbyBtn.Activated:Connect(function()
		cosmeticModal.Visible = false
		updateModal.Visible = false
		passesModal.Visible = not passesModal.Visible
		if passesModal.Visible then updatePassButtons() end
	end)
	cosmeticLobbyBtn.Activated:Connect(function()
		passesModal.Visible = false
		updateModal.Visible = false
		cosmeticModal.Visible = not cosmeticModal.Visible
		if cosmeticModal.Visible then updateLobbyCosmetics() end
	end)
	local toast = text(gui, "", UDim2.new(0.5, -230, 0, 70), UDim2.fromOffset(460, 72), white, 15)
	toast.BackgroundColor3, toast.BackgroundTransparency, toast.Visible = ink, 0.05, false
	round(toast, 12)
	local fade = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(14, 12, 24), BackgroundTransparency = 1, Visible = false, ZIndex = 10}, gui)
	local loading = text(fade, "ABRINDO SEU MUNDO", UDim2.new(0.1, 0, 0.43, 0), UDim2.new(0.8, 0, 0, 70), white, 24)
	loading.ZIndex, loading.Font = 11, Enum.Font.FredokaOne
	local details = text(fade, "Conectando à partida privada...", UDim2.new(0.1, 0, 0.57, 0), UDim2.new(0.8, 0, 0, 36), muted, 15)
	details.ZIndex = 11
	local teleportGui = new("ScreenGui", {Name = "TMIA_Teleport", IgnoreGuiInset = true}, nil)
	local teleportBackground = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = ink}, teleportGui)
	text(teleportBackground, "THE MAP IS ALIVE\nCarregando seu mundo...", UDim2.fromScale(0.1, 0.35), UDim2.fromScale(0.8, 0.3), white, 26)
	TS:SetTeleportGui(teleportGui)
	local arriving = TS:GetArrivingTeleportGui()
	if arriving then arriving:Destroy() end
	local lastState, toastId = "", 0
	local function resize()
		local viewport = workspace.CurrentCamera.ViewportSize
		card.Size = UDim2.fromOffset(math.min(350, viewport.X - 28), 155)
		toast.Size = UDim2.fromOffset(math.min(460, viewport.X - 28), 72)
		toast.Position = UDim2.new(0.5, -toast.Size.X.Offset / 2, 0, 70)
		hint.Size = UDim2.fromOffset(math.min(410, viewport.X - 28), 46)
		hint.Position = UDim2.new(0.5, -hint.Size.X.Offset / 2, 1, -70)
	end
	resize()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
	remote.OnClientEvent:Connect(function(kind, data)
		if kind == "Passes" and type(data) == "table" then
			lobbyPassesInfo = data
			updatePassButtons()
		elseif kind == "Message" then
			toastId += 1
			local id = toastId
			toast.Text, toast.Visible = tostring(data), true
			task.delay(6, function() if id == toastId then toast.Visible = false end end)
		elseif kind == "State" then
			card.Visible = data.Mode ~= nil and data.State ~= "TELEPORTING"
			hint.Visible = role == "Lobby" and not data.Mode
			back.Visible = role == "Gameplay" and data.State ~= "TELEPORTING"
			if data.Mode then
				title.Text = data.Mode .. (data.State == "COUNTDOWN" and " READY" or " MATCH")
				count.Text = string.format("Jogadores: %d/%d", data.Count, data.Capacity)
				status.Text = data.State == "COUNTDOWN" and ("Começando em " .. data.Seconds .. " segundos...") or ("Aguardando " .. (data.Capacity - data.Count) .. " jogador(es)...")
				for _, mode in C.Modes do if mode.Name == data.Mode then stroke.Color = mode.Color title.TextColor3 = mode.Color end end
			end
			if lastState ~= data.State then
				lastState = data.State
				if data.State == "TELEPORTING" then
					fade.Visible = true
					loading.Text = data.Mode and (data.Mode .. " • " .. C.Maps[C.DefaultMap].Name) or "VOLTANDO AO LOBBY"
					Tween:Create(fade, TweenInfo.new(0.5), {BackgroundTransparency = 0.08}):Play()
				else
					Tween:Create(fade, TweenInfo.new(0.3), {BackgroundTransparency = 1}):Play()
					task.delay(0.3, function() if lastState ~= "TELEPORTING" then fade.Visible = false end end)
				end
			end
		end
	end)
	remote:FireServer("Refresh")
	if role == "Lobby" then
		local world = workspace:WaitForChild("MatchLobby")
		local platforms = world:WaitForChild("Platforms")
		for _, mode in C.Modes do
			local platform = platforms:WaitForChild(mode.Name)
			local previous = 0
			local function changed()
				local n = platform:GetAttribute("Count") or 0
				for i = 1, mode.Capacity do
					local slot = platform:FindFirstChild("Slot" .. i)
					if slot and slot:IsA("BasePart") then
						Tween:Create(slot, TweenInfo.new(0.25), {Color = i <= n and mode.Color or mode.Color:Lerp(ink, 0.7)}):Play()
					end
				end
				if n > previous then
					local surface = platform:FindFirstChild("Surface")
					if surface and surface:IsA("BasePart") then
						local pulse = surface:Clone()
						pulse.Name, pulse.Material, pulse.Color = "EntryPulse", Enum.Material.Neon, mode.Color
						pulse.CanCollide, pulse.CanTouch, pulse.CanQuery, pulse.Transparency = false, false, false, 0.7
						pulse.CFrame += Vector3.new(0, 0.2, 0)
						pulse.Parent = world
						Tween:Create(pulse, TweenInfo.new(0.55), {Size = pulse.Size + Vector3.new(0, 3, 3), Transparency = 1}):Play()
						Debris:AddItem(pulse, 0.65)
					end
				end
				previous = n
			end
			platform:GetAttributeChangedSignal("Count"):Connect(changed)
			changed()
		end
		-- Conecta o prompt da placa de Próximo Update
		local updateBoard = world:FindFirstChild("NextUpdateBoard")
		local updateScreen = updateBoard and updateBoard:FindFirstChild("UpdateScreen")
		local updatePrompt = updateScreen and updateScreen:FindFirstChild("UpdateBoardPrompt")
		if updatePrompt and updatePrompt:IsA("ProximityPrompt") then
			updatePrompt.Triggered:Connect(function()
				cosmeticModal.Visible = false
				passesModal.Visible = false
				updateModal.Visible = true
			end)
		end

		-- Atmosfera local encantada de entardecer apenas no Lobby (LocalScript não afeta Gameplay)
		local Lighting = game:GetService("Lighting")
		Lighting.ClockTime = 17.45
		Lighting.Brightness = 2.05
		Lighting.Ambient = Color3.fromRGB(112, 96, 144)
		Lighting.OutdoorAmbient = Color3.fromRGB(145, 120, 158)
		Lighting.ExposureCompensation = 0.05
		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		if atm then
			atm.Density = 0.28
			atm.Offset = 0.14
			atm.Color = Color3.fromRGB(205, 174, 228)
			atm.Decay = Color3.fromRGB(118, 84, 152)
			atm.Glare = 0.25
			atm.Haze = 1.6
		end
		local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
		if bloom then
			bloom.Intensity = 0.55
			bloom.Size = 22
			bloom.Threshold = 1.15
		end
		local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
		if cc then
			cc.Saturation = 0.16
			cc.Contrast = 0.10
			cc.TintColor = Color3.fromRGB(255, 246, 240)
		end

		-- Vagalumes / partículas mágicas locais pairando sobre o santuário
		local ffHost = Instance.new("Part")
		ffHost.Name, ffHost.Size = "LobbyAmbientFireflies", Vector3.new(90, 12, 90)
		ffHost.Position = C.LobbyOrigin + Vector3.new(0, 7.5, 0)
		ffHost.Anchored, ffHost.CanCollide, ffHost.CanQuery, ffHost.Transparency = true, false, false, 1
		ffHost.Parent = world
		local ffEmit = Instance.new("ParticleEmitter")
		ffEmit.Color = ColorSequence.new(Color3.fromRGB(130, 250, 220), Color3.fromRGB(255, 215, 115))
		ffEmit.Rate = 24
		ffEmit.Lifetime = NumberRange.new(3.5, 6.0)
		ffEmit.Speed = NumberRange.new(0.6, 1.6)
		ffEmit.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(0.5, 0.34), NumberSequenceKeypoint.new(1, 0) })
		ffEmit.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.15), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 1) })
		ffEmit.LightEmission = 1
		ffEmit.SpreadAngle = Vector2.new(180, 180)
		ffEmit.Parent = ffHost

		-- Pré-indexa objetos animados do Lobby para movimento suave a 60fps
		local decor = world:FindFirstChild("WorldAestheticDecor")
		local animFolder = decor and decor:FindFirstChild("AnimatedProps")
		local veinsFolder = decor and decor:FindFirstChild("CorruptionVeins")
		local veinDark, veinBright = Color3.fromRGB(105, 24, 155), Color3.fromRGB(225, 85, 255)

		local heartModel = world:FindFirstChild("AnimatedHeart")
		local heartParts = {}
		local heartOrigin = (heartModel and heartModel:GetAttribute("Center")) or (C.LobbyOrigin + Vector3.new(0, 6.2, 0))
		if heartModel then
			for _, p in heartModel:GetChildren() do
				if p:IsA("BasePart") then
					table.insert(heartParts, { part = p, rel = CFrame.new(heartOrigin):ToObjectSpace(p.CFrame) })
				end
			end
		end

		local orbitRing = animFolder and animFolder:FindFirstChild("HeartOrbitRing")
		local orbitParts = {}
		local orbitOrigin = (orbitRing and orbitRing:GetAttribute("Origin")) or (C.LobbyOrigin + Vector3.new(0, 5.6, 0))
		if orbitRing then
			for _, p in orbitRing:GetChildren() do
				if p:IsA("BasePart") then
					table.insert(orbitParts, { part = p, rel = CFrame.new(orbitOrigin):ToObjectSpace(p.CFrame) })
				end
			end
		end

		local floatingIslets = {}
		local bobCrystals = {}
		if animFolder then
			for _, ch in animFolder:GetChildren() do
				if ch:IsA("Model") and string.sub(ch.Name, 1, 14) == "FloatingIslet_" then
					local basePos = ch:GetAttribute("BasePos")
					if typeof(basePos) == "Vector3" then
						ch.WorldPivot = CFrame.new(basePos)
						table.insert(floatingIslets, { model = ch, basePos = basePos, phase = tonumber(ch:GetAttribute("Phase")) or 0 })
					end
				elseif ch:IsA("BasePart") then
					table.insert(bobCrystals, { part = ch, basePos = ch.Position, phase = tonumber(ch:GetAttribute("Phase")) or 0, tilt = math.rad(8) })
				end
			end
		end

		local dailyShrine = world:FindFirstChild("DailyRewardShrine")
		local rewardCrystal = dailyShrine and dailyShrine:FindFirstChild("RewardCrystal")
		if rewardCrystal and rewardCrystal:IsA("BasePart") then
			table.insert(bobCrystals, { part = rewardCrystal, basePos = rewardCrystal.Position, phase = 0.4, tilt = math.rad(8), spin = 1.0 })
		end
		for _, mode in C.Modes do
			local pf = platforms:FindFirstChild(mode.Name)
			if pf then
				for _, ch in pf:GetChildren() do
					if ch:IsA("BasePart") and ch.Name == "Gem" then
						table.insert(bobCrystals, { part = ch, basePos = ch.Position, phase = tonumber(ch:GetAttribute("Phase")) or 0, tilt = 0, spin = 0.85 })
					end
				end
			end
		end

		RunService.RenderStepped:Connect(function()
			local t = os.clock()
			local heartY = math.sin(t * 1.5) * 0.35
			local heartSpin = CFrame.new(heartOrigin + Vector3.new(0, heartY, 0)) * CFrame.Angles(0, t * 0.55, 0)
			for _, hp in heartParts do
				hp.part.CFrame = heartSpin * hp.rel
			end
			local ringSpin = CFrame.new(orbitOrigin + Vector3.new(0, math.sin(t * 1.2 + 1) * 0.2, 0)) * CFrame.Angles(math.rad(6) * math.sin(t * 0.7), -t * 0.45, 0)
			for _, op in orbitParts do
				op.part.CFrame = ringSpin * op.rel
			end
			for _, isl in floatingIslets do
				local dy = math.sin(t * 0.75 + isl.phase) * 0.9
				isl.model:PivotTo(CFrame.new(isl.basePos + Vector3.new(0, dy, 0)))
			end
			for _, bc in bobCrystals do
				local dy = math.sin(t * 1.8 + bc.phase) * 0.24
				local sp = (bc.spin or 0.75) * t + bc.phase
				bc.part.CFrame = CFrame.new(bc.basePos + Vector3.new(0, dy, 0)) * CFrame.Angles(0, sp, bc.tilt or 0)
			end
		end)

		local accumulator = 0
		RunService.Heartbeat:Connect(function(dt)
			accumulator += dt if accumulator < 0.1 then return end accumulator = 0
			local t = os.clock()
			for _, mode in C.Modes do
				local p = platforms:FindFirstChild(mode.Name)
				local surface = p and p:FindFirstChild("Surface")
				if surface and surface:IsA("BasePart") then
					local ready = p:GetAttribute("State") == "COUNTDOWN"
					surface.Color = Color3.fromRGB(58, 55, 82):Lerp(mode.Color, ready and (0.14 + 0.08 * math.sin(t * 4)) or 0)
				end
			end
			if veinsFolder then
				for _, ch in veinsFolder:GetChildren() do
					if ch:IsA("BasePart") then
						if ch.Name == "CorruptVein" then
							local phase = tonumber(ch:GetAttribute("PhaseOffset")) or 0
							local alpha = 0.5 + 0.5 * math.sin(t * 2.8 - phase)
							ch.Color = veinDark:Lerp(veinBright, alpha)
						elseif ch.Name == "CorruptPod" then
							local pulse = 0.15 + 0.12 * math.sin(t * 3.2)
							ch.Transparency = pulse
						end
					end
				end
			end
		end)
	end
	return role
end
return M

