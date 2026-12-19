--!nonstrict
-- TargetRegistry: tudo que os jogadores podem atacar (inimigos, ninhos, chefe, paredes quebráveis).
-- spec = { hp, maxHp, kind, radius, context (nil = mundo, "InfectedRoots" = dentro da caverna), part (barra de vida),
--         onDamage(player, amount, info) -> number aplicado (opcional), onDeath(player) }
local T = {}
local targets: { [Instance]: any } = {}
-- RPG (2026-11-09): ganchos centrais. DamageMod(player, amount, info, spec) -> amount (talentos/atributos do atacante;
-- pode marcar info.crit). Killed: ouvintes (model, spec, killer) chamados quando um alvo morre (XP do ProgressionService).
T.DamageMod = nil :: ((Player, number, any, any) -> number)?
local killed: { (Instance, any, Player?) -> () } = {}
function T.OnKilled(fn: (Instance, any, Player?) -> ())
	table.insert(killed, fn)
end

local function bar(spec)
	if not spec.part or spec.noBar then return end
	local bb = spec.part:FindFirstChild("HPBar")
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "HPBar"
		bb.Size = UDim2.fromOffset(spec.barWidth or 70, 9)
		bb.StudsOffsetWorldSpace = Vector3.new(0, spec.barHeight or 3, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 90
		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(20, 10, 30)
		bg.BorderSizePixel = 0
		bg.Parent = bb
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = spec.barColor or Color3.fromRGB(235, 70, 90)
		fill.Size = UDim2.fromScale(1, 1)
		fill.Parent = bg
		bb.Parent = spec.part
	end
	local fill = bb:FindFirstChild("Frame") and bb.Frame:FindFirstChild("Fill")
	if fill then fill.Size = UDim2.fromScale(math.clamp(spec.hp / spec.maxHp, 0, 1), 1) end
end
T.RefreshBar = function(model)
	local s = targets[model]
	if s then bar(s) end
end

function T.Register(model: Instance, spec)
	spec.hp = spec.hp or spec.maxHp
	spec.contrib = spec.contrib or {}
	targets[model] = spec
	bar(spec)
end

function T.Unregister(model: Instance)
	local s = targets[model]
	targets[model] = nil
	if s and s.part then
		local bb = s.part:FindFirstChild("HPBar")
		if bb then bb:Destroy() end
	end
end

function T.Get(model: Instance)
	return targets[model]
end

function T.Pos(model: Instance, spec): Vector3?
	if spec.getPos then return spec.getPos() end
	if model:IsA("Model") then
		local pp = model.PrimaryPart
		return pp and pp.Position or nil
	end
	return (model :: any).Position
end

-- alvos vivos num raio (mesmo contexto: mundo ou mesma caverna)
function T.Query(pos: Vector3, range: number, context: string?)
	local out = {}
	for model, spec in targets do
		if spec.hp > 0 and spec.context == context and not spec.invulnerable and model.Parent then
			local p = T.Pos(model, spec)
			if p then
				local d = (p - pos).Magnitude - (spec.radius or 2)
				if d <= range then table.insert(out, { model = model, spec = spec, pos = p, dist = d }) end
			end
		end
	end
	return out
end

-- aplica dano; registra contribuição (para loot compartilhado). Retorna dano aplicado e se morreu.
function T.Damage(model: Instance, player: Player?, amount: number, info): (number, boolean)
	local spec = targets[model]
	if not spec or spec.hp <= 0 or spec.invulnerable then return 0, false end
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then return 0, false end
	if spec.vulnerable then amount *= (spec.vulnerableMult or 2) end
	info = info or {}
	if player and T.DamageMod then
		local ok, v = pcall(T.DamageMod, player, amount, info, spec)
		if ok and type(v) == "number" and v == v and v > 0 then amount = v end
	end
	if spec.onDamage then
		amount = spec.onDamage(player, amount, info) or amount
	end
	amount = math.min(amount, spec.hp)
	spec.hp -= amount
	if player then spec.contrib[player] = os.clock() end
	bar(spec)
	local died = spec.hp <= 0
	if died then
		T.Unregister(model)
		if spec.onDeath then task.spawn(spec.onDeath, player, spec) end
		for _, fn in killed do task.spawn(fn, model, spec, player) end
	end
	return amount, died
end

-- jogadores que causaram dano nos últimos `window` s
function T.Contributors(spec, window: number): { Player }
	local out = {}
	for p, t in spec.contrib do
		if p.Parent and os.clock() - t <= window then table.insert(out, p) end
	end
	return out
end

function T.All()
	return targets
end

return T
