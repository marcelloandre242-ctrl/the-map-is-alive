--!strict
-- LocalizeController (Fase 6): traduz TODO texto exibido (HUD, menus, avisos do servidor, placas no mundo,
-- ProximityPrompts) para o idioma escolhido em Settings.Language ("Auto" = idioma da conta Roblox).
-- Guarda a fonte de cada texto em tabelas fracas: quando o jogo muda o texto, a nova fonte é retraduzida;
-- quando o jogador troca o idioma, tudo é retraduzido a partir da fonte. AutoLocalize da Roblox fica desligado
-- nas nossas GUIs para não traduzir duas vezes.
local Players = game:GetService("Players")
local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Loc = require(ReplicatedStorage.Shared.Localization)
local Settings = require(script.Parent.ClientSettings)

local M = {}
local lang = "en"
local srcOf: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local outOf: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local hooked: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local listeners: { (string) -> () } = {}

function M.Lang(): string
	return lang
end

function M.T(text: string): string
	return Loc.T(text, lang)
end

function M.OnChanged(fn: (string) -> ())
	table.insert(listeners, fn)
end

local function apply(obj: Instance)
	if obj:IsA("TextLabel") or obj:IsA("TextButton") then
		if obj.RichText or obj:GetAttribute("NoLoc") then return end
		local cur = obj.Text
		if cur ~= outOf[obj] then srcOf[obj] = cur end
		local src = srcOf[obj] or cur
		local out = Loc.T(src, lang)
		outOf[obj] = out
		if out ~= cur then obj.Text = out end
	elseif obj:IsA("ProximityPrompt") then
		local p = obj :: ProximityPrompt
		local key = p.ActionText .. "\0" .. p.ObjectText
		if key ~= outOf[p] then srcOf[p] = key end
		local a, o = string.match(srcOf[p] or key, "^(.-)\0(.*)$")
		if not a or not o then return end
		local ta = Loc.T(a, lang)
		local to = o
		if o ~= "" then
			to = Loc.T(o, lang)
			if to == o then -- nomes de moradores existem como "Nome: " (prefixo de fala)
				to = (Loc.T(o .. ": ", lang):gsub("%s*[:：]%s*$", ""))
			end
		end
		outOf[p] = ta .. "\0" .. to
		if p.ActionText ~= ta then p.ActionText = ta end
		if p.ObjectText ~= to then p.ObjectText = to end
	end
end

local function hook(obj: Instance)
	if hooked[obj] then return end
	if obj:IsA("TextLabel") or obj:IsA("TextButton") then
		hooked[obj] = true
		obj:GetPropertyChangedSignal("Text"):Connect(function() apply(obj) end)
		apply(obj)
	elseif obj:IsA("ProximityPrompt") then
		hooked[obj] = true
		obj:GetPropertyChangedSignal("ActionText"):Connect(function() apply(obj) end)
		obj:GetPropertyChangedSignal("ObjectText"):Connect(function() apply(obj) end)
		apply(obj)
	elseif obj:IsA("LayerCollector") then
		(obj :: any).AutoLocalize = false
	end
end

local function resolve()
	local ok, rl = pcall(function() return LocalizationService.RobloxLocaleId end)
	local nl = Loc.Resolve((Settings.Values :: any).Language, ok and rl or "en-us")
	if nl ~= lang then
		lang = nl
		Loc.Load(lang)
		for obj in hooked do
			if obj.Parent then apply(obj) end
		end
		for _, f in listeners do task.spawn(f, lang) end
	end
end

function M.Start()
	resolve()
	Settings.OnChanged(resolve)
	-- QA (só Studio): trocar idioma pelo atributo local QALanguage, sem clicar na tela
	if game:GetService("RunService"):IsStudio() then
		local lp = Players.LocalPlayer
		lp:GetAttributeChangedSignal("QALanguage"):Connect(function()
			local v = lp:GetAttribute("QALanguage")
			if type(v) == "string" then Settings.Set("Language", v) end
		end)
	end
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, d in pg:GetDescendants() do hook(d) end
	pg.DescendantAdded:Connect(hook)
	-- placas/billboards/prompts no mundo (em lotes para não travar a entrada)
	task.spawn(function()
		local n = 0
		for _, d in workspace:GetDescendants() do
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("ProximityPrompt") or d:IsA("LayerCollector") then hook(d) end
			n += 1
			if n % 4000 == 0 then task.wait() end
		end
	end)
	workspace.DescendantAdded:Connect(function(d)
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("ProximityPrompt") or d:IsA("LayerCollector") then hook(d) end
	end)
end

return M
