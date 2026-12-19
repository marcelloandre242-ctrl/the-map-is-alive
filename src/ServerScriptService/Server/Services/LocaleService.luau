--!strict
-- LocaleService (Fase 6): publica Shared.Localization + Shared.Locales num LocalizationTable em LocalizationService
-- ("TMIA_Strings"), para a ferramenta de tradução da Roblox e Translators. A tradução da UI em si é feita no
-- cliente (LocalizeController) para respeitar o idioma escolhido no menu, não só o da conta.
local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Loc = require(ReplicatedStorage.Shared.Localization)

local Service = {}

function Service.Init(_deps: any) end

function Service.Start()
	local ok, err = pcall(function()
		local old = LocalizationService:FindFirstChild("TMIA_Strings")
		if old then old:Destroy() end
		local t = Instance.new("LocalizationTable")
		t.Name = "TMIA_Strings"
		local entries = {}
		for i, src in Loc.Sources do
			local values = {}
			for _, l in Loc.Languages do
				local map = Loc.Load(l.code)
				if map then values[l.roblox] = map[src] end
			end
			table.insert(entries, { Key = "S" .. i, Source = src, Context = "", Example = "", Values = values })
		end
		t:SetEntries(entries)
		t.Parent = LocalizationService
	end)
	if not ok then warn("[Locale] LocalizationTable: " .. tostring(err)) end
end

return Service
