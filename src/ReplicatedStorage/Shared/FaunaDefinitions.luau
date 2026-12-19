--!strict
-- FaunaDefinitions (compartilhado): espécies, hábitats e variantes corrompidas.
-- Servidor usa os dados de comportamento/combate; o cliente usa Name/Flying/Body para montar o visual.
-- História ambiental: Floresta rica e pacífica, Highlands de altitude, Ruins misteriosa, Scar só com fauna já transformada.
local M = {}

export type Attack = { Kind: string, Range: number, Windup: number, Cooldown: number, Damage: number, Radius: number?, Dash: number? }
export type Species = {
	Id: string, Name: string, Body: string, Flying: boolean?,
	Walk: number, Run: number, Flee: number, -- velocidades (studs/s) e raio de fuga (0 = não foge)
	Active: string, -- "Day" | "Night" | "Both": fora disso dorme/se esconde
	HideAtRest: boolean?, -- some (toca/abrigo) quando inativo em vez de dormir visível
	Wary: number?, -- mantém essa distância do jogador (lobo saudável)
	CorruptsTo: string?, -- espécie hostil em que se transforma
	Hostile: boolean?, Hp: number?, Aggro: number?, Attack: Attack?, PackCall: number?,
	Loot: { { any } }?, -- { item, qtd, chance }
}

M.Species = {
	Rabbit = { Id = "Rabbit", Name = "Coelho", Body = "Rabbit", Walk = 5, Run = 17, Flee = 20, Active = "Day", HideAtRest = true },
	Fox = { Id = "Fox", Name = "Raposa", Body = "Fox", Walk = 6, Run = 20, Flee = 24, Active = "Both" },
	Deer = { Id = "Deer", Name = "Cervo", Body = "Deer", Walk = 5.5, Run = 22, Flee = 32, Active = "Day", CorruptsTo = "CorruptedDeer" },
	Wolf = { Id = "Wolf", Name = "Lobo", Body = "Wolf", Walk = 7, Run = 20, Flee = 0, Wary = 22, Active = "Night", CorruptsTo = "CorruptedWolf" },
	Bird = { Id = "Bird", Name = "Pássaro", Body = "Bird", Flying = true, Walk = 3, Run = 24, Flee = 16, Active = "Day", HideAtRest = true, CorruptsTo = "CorruptedBird" },
	Butterfly = { Id = "Butterfly", Name = "Borboleta", Body = "Butterfly", Flying = true, Walk = 4, Run = 6, Flee = 0, Active = "Day", HideAtRest = true },
	Goat = { Id = "Goat", Name = "Cabra", Body = "Goat", Walk = 5, Run = 17, Flee = 18, Active = "Day" },
	Hawk = { Id = "Hawk", Name = "Falcão", Body = "Hawk", Flying = true, Walk = 16, Run = 26, Flee = 0, Active = "Day", HideAtRest = true },
	Owl = { Id = "Owl", Name = "Coruja", Body = "Owl", Flying = true, Walk = 3, Run = 18, Flee = 14, Active = "Night" },
	Lizard = { Id = "Lizard", Name = "Lagarto", Body = "Lizard", Walk = 4, Run = 18, Flee = 13, Active = "Day", HideAtRest = true },

	-- variantes corrompidas (IA, ataques e visual próprios)
	CorruptedDeer = {
		Id = "CorruptedDeer", Name = "Cervo Corrompido", Body = "Deer", Walk = 6, Run = 13, Flee = 0, Active = "Both",
		Hostile = true, Hp = 140, Aggro = 48,
		Attack = { Kind = "Charge", Range = 16, Windup = 0.9, Cooldown = 3.6, Damage = 13, Radius = 3.5, Dash = 22 },
		Loot = { { "CorruptedCrystal", 2, 1 }, { "Fiber", 3, 0.6 } },
	},
	CorruptedWolf = {
		Id = "CorruptedWolf", Name = "Lobo Corrompido", Body = "Wolf", Walk = 8, Run = 18, Flee = 0, Active = "Both",
		Hostile = true, Hp = 90, Aggro = 58, PackCall = 60,
		Attack = { Kind = "Lunge", Range = 8, Windup = 0.6, Cooldown = 2.6, Damage = 8, Radius = 3.2, Dash = 9 },
		Loot = { { "CorruptedCrystal", 1, 1 } },
	},
	CorruptedBird = {
		Id = "CorruptedBird", Name = "Ave Corrompida", Body = "Bird", Flying = true, Walk = 10, Run = 17, Flee = 0, Active = "Both",
		Hostile = true, Hp = 40, Aggro = 44,
		Attack = { Kind = "Dive", Range = 28, Windup = 1.0, Cooldown = 4.6, Damage = 7, Radius = 4 },
		Loot = { { "CorruptedCrystal", 1, 0.7 } },
	},
} :: { [string]: Species }

export type Habitat = { Id: string, Island: string?, Center: Vector3?, Radius: number?, Cap: number, Weights: { [string]: number } }

-- Island = usa Center/Radius de IslandDefinitions. Vila tem centro próprio (zona segura: só fauna pacífica).
M.Habitats = {
	{ Id = "Village", Center = Vector3.new(0, 0, 100), Radius = 62, Cap = 4, Weights = { Rabbit = 3, Bird = 3, Butterfly = 1 } },
	{ Id = "Forest", Island = "Forest", Cap = 10, Weights = { Rabbit = 3, Fox = 2, Deer = 3, Bird = 3, Butterfly = 1, Wolf = 2 } },
	{ Id = "Highlands", Island = "Highlands", Cap = 7, Weights = { Goat = 4, Hawk = 2, Wolf = 2, Bird = 1 } },
	{ Id = "Ruins", Island = "Ruins", Cap = 6, Weights = { Owl = 3, Lizard = 4, Bird = 1, Fox = 1 } },
	{ Id = "Scar", Island = "Scar", Cap = 4, Weights = { CorruptedWolf = 3, CorruptedBird = 2 } },
} :: { Habitat }

function M.Get(id: string?): Species?
	return id and M.Species[id] or nil
end

return M
