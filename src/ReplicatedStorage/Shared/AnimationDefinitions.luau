--!strict
-- AnimationDefinitions: animações R15 das classes (geradas no Studio com o gerador de animações da Roblox e publicadas
-- na conta do criador). Clipes de ação têm 2 s e são acelerados para caber no ritmo do combate (Length = duração alvo).
-- Idle = postura parada (loop), Attack = ataque básico, Ability = habilidade, Hit = reação ao dano (todas as classes).
local M = {}

export type Clip = { Id: string, Length: number } -- Length: duração desejada em segundos (0 = velocidade normal)

local function c(id: number, len: number): Clip
	return { Id = "rbxassetid://" .. id, Length = len }
end

M.Classes = {
	Guardian = { Idle = c(105916172743989, 0), Attack = c(98539335213881, 0.55), Ability = c(105680026089020, 0.75) },
	Ranger = { Idle = c(135096353887001, 0), Attack = c(112555295827071, 0.55), Ability = c(71299390390567, 0.9) },
	Engineer = { Idle = c(81291019336646, 0), Attack = c(125599913537707, 0.6), Ability = c(125599913537707, 1.0) },
	Druid = { Idle = c(97332030873724, 0), Attack = c(139144649081543, 0.55), Ability = c(110369839882189, 1.1) },
	-- sem classe escolhida (espada básica): golpe genérico, sem postura
	Bacon = { Attack = c(98539335213881, 0.6) },
} :: { [string]: { [string]: Clip } }

M.Hit = c(91758414066622, 0.45)
-- defesa e utilidades (2026-11-09)
M.Dodge = c(94643254067668, 0.5) -- rolamento (todas as classes menos o Guardião)
M.Block = c(127044124747527, 0) -- Guardião segurando o escudo (loop)
M.BlockHit = c(111069563406155, 0.4) -- golpe aparado no escudo
M.Build = c(103189894385426, 0.6) -- martelando ao construir

return M
