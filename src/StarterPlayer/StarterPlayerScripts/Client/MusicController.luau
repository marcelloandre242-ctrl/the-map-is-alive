--!strict
-- MusicController (cliente): música contextual + camada de ambiência, cada uma com UM canal ativo e crossfade.
-- Prioridade: Cutscene > Chefe > Combate > Purificação > Caverna > Corrompida(nível>=3) > Região/Noite > Vila.
-- SoundGroups em SoundService: Music, Ambience, SFX (volumes do ClientSettings). Catálogo: Shared.AudioDefinitions.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Audio = require(ReplicatedStorage.Shared.AudioDefinitions)
local Settings = require(script.Parent.ClientSettings)

local M = {}
local player = Players.LocalPlayer
local A = Config.Ambience
local ISLAND_MUSIC = { Forest = "Forest", Highlands = "Highlands", Ruins = "Ruins", Scar = "Scar" }

local function group(name: string): SoundGroup
	local g = SoundService:FindFirstChild(name)
	if not g then
		g = Instance.new("SoundGroup")
		g.Name = name
		g.Parent = SoundService
	end
	return g :: SoundGroup
end

local bad: { [string]: boolean } = {}

type Channel = {
	name: string, group: SoundGroup, catalog: { [string]: Audio.Context }, base: number,
	context: string?, sound: Sound?, gen: number,
}
local function newChannel(name: string, catalog, base: number): Channel
	return { name = name, group = group(name), catalog = catalog, base = base, context = nil, sound = nil, gen = 0 }
end

local function fadeOut(s: Sound)
	local tw = TweenService:Create(s, TweenInfo.new(A.MusicFade), { Volume = 0 })
	tw:Play()
	tw.Completed:Once(function() s:Destroy() end)
end

local function pickTrack(ctx: Audio.Context, last: string?): Audio.Track?
	local opts = {}
	for _, tr in ctx.Tracks do
		if not bad[tr.Id] and (tr.Id ~= last or #ctx.Tracks == 1) then table.insert(opts, tr) end
	end
	if #opts == 0 then return nil end
	return opts[math.random(1, #opts)]
end

local function play(ch: Channel, ctxName: string?)
	if ch.context == ctxName then return end
	ch.context = ctxName
	ch.gen += 1
	local gen = ch.gen
	if ch.sound then fadeOut(ch.sound) ch.sound = nil end
	local ctx = ctxName and ch.catalog[ctxName]
	if not ctx then return end
	local last: string? = nil
	local function start()
		if ch.gen ~= gen then return end
		local tr = pickTrack(ctx, last)
		if not tr then return end
		last = tr.Id
		local s = Instance.new("Sound")
		s.Name = ch.name .. "_" .. (ctxName :: string)
		s.SoundId = tr.Id
		s.Looped = ctx.Loop
		s.Volume = 0
		s.SoundGroup = ch.group
		s.Parent = ch.group
		s:SetAttribute("Track", tr.Name)
		ch.sound = s
		s:Play()
		local target = (tr.Volume or 1) * (ctx.Volume or 1)
		TweenService:Create(s, TweenInfo.new(A.MusicFade), { Volume = target }):Play()
		-- áudio que não carrega (moderado/privado) vira silêncio, avisado uma vez
		task.delay(12, function()
			if s.Parent and not s.IsLoaded then
				bad[tr.Id] = true
				warn("[Music] áudio não carregou: " .. tr.Name .. " " .. tr.Id)
			end
		end)
		if not ctx.Loop then
			s.Ended:Once(function()
				if ch.sound == s then ch.sound = nil end
				s:Destroy()
				if ch.gen ~= gen then return end
				local g = ctx.Gap or { 4, 8 }
				task.delay(math.random(g[1], g[2]), start) -- momentos de silêncio
			end)
		end
	end
	start()
end

local music: Channel, amb: Channel
local purifyUntil, combatUntil = 0, 0
local Atmos: any

local function enemyNear(pos: Vector3): boolean
	local f = workspace:FindFirstChild("Enemies")
	if not f then return false end
	for _, m in f:GetChildren() do
		local r = m:FindFirstChild("Root") or (m:IsA("Model") and m.PrimaryPart)
		if r and r:IsA("BasePart") and (r.Position - pos).Magnitude < 45 then return true end
	end
	return false
end

local function decide(gs: Instance): (string?, string?)
	local st = Atmos.State()
	local now = os.clock()
	local inDungeon = (player:GetAttribute("InDungeon") or "") ~= ""
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if r and enemyNear(r.Position) then combatUntil = now + A.CombatMemory end
	local night = st.period == "Night"
	-- ambiência
	local ambCtx: string?
	if inDungeon then ambCtx = "Cave"
	elseif st.level >= 4 then ambCtx = "Heart"
	else
		local isl0 = player:GetAttribute("CurrentIsland")
		local key0 = type(isl0) == "string" and ISLAND_MUSIC[isl0] or nil
		if key0 == "Highlands" then ambCtx = "HighlandsWind" -- montanha: vento manda (mesmo corrompida, dia ou noite)
		elseif st.level >= 2 then ambCtx = "Corruption"
		else ambCtx = night and "NightNature" or "DayNature" end
	end
	-- música
	local mus: string
	local boss = gs:GetAttribute("BossName")
	if player:GetAttribute("InCutscene") then mus = "Cutscene"
	elseif inDungeon and type(boss) == "string" and boss ~= "" then mus = "Boss"
	elseif now < combatUntil then mus = "Combat"
	elseif now < purifyUntil then mus = "Purification"
	elseif inDungeon then mus = "Cave"
	elseif st.level >= 3 then mus = "Corrupted"
	else
		local isl = player:GetAttribute("CurrentIsland")
		local key = type(isl) == "string" and ISLAND_MUSIC[isl] or nil
		if night then mus = key == "Scar" and "Scar" or "Night"
		else mus = key or "Village" end
	end
	return mus, ambCtx
end

local function applyVolumes()
	local v = Settings.Values :: any
	music.group.Volume = A.MusicVolume * (type(v.Music) == "number" and v.Music or 0.7)
	amb.group.Volume = A.AmbienceVolume * (type(v.Ambience) == "number" and v.Ambience or 0.8)
	group("SFX").Volume = 1
end

local started = false
function M.Start(atmosphere)
	if started then return end
	started = true
	Atmos = atmosphere
	music = newChannel("Music", Audio.Music, A.MusicVolume)
	amb = newChannel("Ambience", Audio.Ambience, A.AmbienceVolume)
	applyVolumes()
	Settings.OnChanged(applyVolumes)
	local gs = Remotes.State()
	Remotes.Get("FX").OnClientEvent:Connect(function(kind)
		if kind == "SectorPurified" then purifyUntil = os.clock() + 25 end
	end)
	task.spawn(function()
		while true do
			local ok, mus, ambCtx = pcall(decide, gs)
			if ok then
				play(music, mus)
				play(amb, ambCtx)
			else
				warn("[Music] " .. tostring(mus))
			end
			task.wait(0.5)
		end
	end)
end

-- estado para QA/depuração
function M.Current(): (string?, string?)
	return music and music.context, amb and amb.context
end

return M
