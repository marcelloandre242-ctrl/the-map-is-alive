--!strict
-- AudioDefinitions: catálogo central de música e ambiência por CONTEXTO.
-- Fontes: somente áudio licenciado pela Roblox para uso em experiências (APMOfficial / ProSoundEffects /
-- DistrokidOfficial, Creator Store, grátis). Escolhidos pela descrição — PROVISÓRIOS até o Marco ouvir e aprovar.
-- Trilha própria do jogo: trocar os ids aqui (lista vazia = silêncio, sem erro).
local M = {}

export type Track = { Id: string, Name: string, Volume: number? }
export type Context = { Tracks: { Track }, Loop: boolean, Gap: { number }?, Volume: number? }

local function t(id: number, name: string, vol: number?): Track
	return { Id = "rbxassetid://" .. id, Name = name, Volume = vol }
end

-- MÚSICA (uma por vez; crossfade). Gap = silêncio aleatório (s) entre repetições quando Loop = false.
M.Music = {
	Village = { Loop = false, Gap = { 8, 20 }, Tracks = { t(1837597619, "Joy in Fantasyland 2 (APM)"), t(1836363323, "Dream Fantasy (APM)") } },
	Forest = { Loop = false, Gap = { 10, 25 }, Tracks = { t(1836363323, "Dream Fantasy (APM)"), t(1848350082, "Discovery (APM)") } },
	Highlands = { Loop = false, Gap = { 10, 25 }, Tracks = { t(9043695083, "Mountainside Awakening (APM)") } },
	Ruins = { Loop = false, Gap = { 12, 28 }, Tracks = { t(1836582496, "Desert Mystery (APM)") } },
	Scar = { Loop = false, Gap = { 14, 30 }, Tracks = { t(113725748108878, "Echoes of the Ancient Wood (Distrokid)", 0.8) } },
	Corrupted = { Loop = false, Gap = { 14, 30 }, Tracks = { t(113725748108878, "Echoes of the Ancient Wood (Distrokid)", 0.8) } },
	Night = { Loop = false, Gap = { 20, 40 }, Tracks = { t(113725748108878, "Echoes of the Ancient Wood (Distrokid)", 0.7) } },
	Cave = { Loop = false, Gap = { 15, 30 }, Tracks = { t(1836582496, "Desert Mystery (APM)", 0.7) } },
	Combat = { Loop = true, Tracks = { t(9045929119, "Ancient Grounds underscore (APM)") } },
	MiniBoss = { Loop = true, Tracks = { t(1842057745, "Action Hero a60 (APM)") } },
	Boss = { Loop = true, Tracks = { t(9046506025, "Imminent Closure underscore C (APM)") } },
	Purification = { Loop = false, Tracks = { t(1848350082, "Discovery (APM)") } },
	Cutscene = { Loop = false, Tracks = { t(9043169852, "Defy the Impossible 60 C (APM)") } },
} :: { [string]: Context }

-- AMBIÊNCIA (camada única, crossfade, sempre em loop)
M.Ambience = {
	DayNature = { Loop = true, Volume = 0.5, Tracks = { t(9112835068, "Neighborhood Birds 2 (PSE)") } },
	NightNature = { Loop = true, Volume = 0.5, Tracks = { t(9117114084, "Night Jungle 6 (PSE)") } },
	Corruption = { Loop = true, Volume = 0.6, Tracks = { t(9112795463, "Hollow Rumble 1 (PSE)") } },
	Heart = { Loop = true, Volume = 0.55, Tracks = { t(9125351901, "Afterworld Weird Rumbling (PSE)") } },
	Cave = { Loop = true, Volume = 0.6, Tracks = { t(9120505297, "Water Cave Trickle (PSE)") } },
	-- Highlands de dia: vento uivando nas montanhas
	HighlandsWind = { Loop = true, Volume = 0.45, Tracks = { t(81404060588532, "Howling Wind (Distrokid)") } },
} :: { [string]: Context }

-- MONSTROS (efeitos 3D curtos, variados por sorteio + tom). Small = rastejantes/esporos/predadores;
-- Large = guardião de raízes, colosso, sentinela e chefes.
M.Monsters = {
	Small = { t(9125475724, "Creature Spider Growl Hiss 1 (PSE)"), t(9125475751, "Creature Spider Growl Hiss 2 (PSE)"), t(9125475729, "Creature Spider Growl Hiss 3 (PSE)"), t(9125476000, "Creature Spider Growl Hiss 5 (PSE)"), t(9125476001, "Creature Spider Growl Hiss 8 (PSE)") },
	Large = { t(9114628321, "Goliath Deep Growl 17 (PSE)"), t(9114628620, "Goliath Deep Growl 21 (PSE)"), t(9114628818, "Goliath Deep Growl 22 (PSE)"), t(9114630281, "Goliath Deep Growl 46 (PSE)") },
} :: { [string]: { Track } }

return M
