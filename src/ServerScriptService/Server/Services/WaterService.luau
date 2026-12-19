--!strict
-- WaterService (Fase 7): água, oxigênio e limites do mundo — autoritativo no servidor.
--  * Submerso = cabeça dentro de voxel de Água do Terrain (mar em y=-40, lagos, riachos). Lê 1 voxel por jogador a 4 Hz.
--  * Oxigênio (atributo "Oxygen" 0..100): cai debaixo d'água, volta na superfície. Em 0: perde 1 de coragem a cada
--    Config.Water.DrownTick s (o RoundService cuida de coragem 0 / resgate).
--  * Limite: além de SoftRadius aparece aviso de correnteza (atributo "Current" = direção de volta, usado pelo cliente
--    para empurrar suavemente); além de WorldBounds.Radius o RoundService devolve à vila (já existente).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)

local Service = {}
local Round: any = nil

local W = (Config :: any).Water or { MaxOxygen = 100, DrainPerSec = 6, RefillPerSec = 40, DrownTick = 2.5, SoftRadius = 980 }

type St = { oxy: number, under: boolean, lastDrown: number, warnedDrown: boolean, warnedCurrent: number }
local state: { [Player]: St } = {}

local function headUnderwater(head: Vector3): boolean
	local min = Vector3.new(math.floor(head.X / 4) * 4, math.floor(head.Y / 4) * 4, math.floor(head.Z / 4) * 4)
	local ok, mats, occ = pcall(function()
		return workspace.Terrain:ReadVoxels(Region3.new(min, min + Vector3.new(4, 4, 4)), 4)
	end)
	if not ok then return false end
	local m = (mats :: any)[1][1][1]
	local o = (occ :: any)[1][1][1]
	if m ~= Enum.Material.Water or o < 0.5 then return false end
	-- célula de água parcialmente cheia: compara com a superfície estimada da célula
	return head.Y < min.Y + 4 * o
end

local function tick(dt: number)
	local now = os.clock()
	for _, p in Players:GetPlayers() do
		local st = state[p]
		if not st then
			st = { oxy = W.MaxOxygen, under = false, lastDrown = 0, warnedDrown = false, warnedCurrent = 0 }
			state[p] = st
		end
		local ch = p.Character
		local head = ch and ch:FindFirstChild("Head") :: BasePart?
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local inDungeon = (p:GetAttribute("InDungeon") or "") ~= ""
		if head and hum and hum.Health > 0 and not inDungeon then
			local under = headUnderwater(head.Position + Vector3.new(0, 0.4, 0))
			st.under = under
			if under then
				st.oxy = math.max(0, st.oxy - W.DrainPerSec * dt)
				if st.oxy <= 0 and now - st.lastDrown >= W.DrownTick then
					st.lastDrown = now
					if not st.warnedDrown then
						st.warnedDrown = true
						Util.Notify(p, "You're drowning! Swim to the surface!", "danger", 3)
					end
					local courage = (p:GetAttribute("Courage") or 0) :: number
					if courage > 0 then
						if Round and Round.Damage then pcall(Round.Damage, p, 1) end
					else
						-- sem coragem e sem ar: o gigante resgata para a vila (nunca fica preso no fundo)
						local w = workspace:FindFirstChild("World")
						local v = w and w:FindFirstChild("Village")
						local sp = v and v:FindFirstChild("VillageSpawn")
						local cf = (sp and sp:IsA("BasePart")) and sp.CFrame or CFrame.new(0, 20, 120)
						local dest = cf + Vector3.new(math.random(-3, 3), 5, math.random(-3, 3))
						task.spawn(Util.Teleport, p, dest) -- não trava o tick de água dos outros jogadores
						st.oxy = W.MaxOxygen
						Util.Notify(p, "Whoa! The giant scooped you back to the village.", "info", 4)
					end
				end
			else
				st.oxy = math.min(W.MaxOxygen, st.oxy + W.RefillPerSec * dt)
				if st.oxy >= W.MaxOxygen then st.warnedDrown = false end
			end
			-- correnteza nas bordas do mundo
			local pos = head.Position
			local flat = Vector2.new(pos.X, pos.Z)
			if flat.Magnitude > W.SoftRadius then
				local back = -flat.Unit
				p:SetAttribute("Current", Vector3.new(back.X, 0, back.Y))
				if now - st.warnedCurrent > 8 then
					st.warnedCurrent = now
					Util.Notify(p, "Strong current! Head back to the islands.", "warn", 3)
				end
			elseif p:GetAttribute("Current") ~= nil then
				p:SetAttribute("Current", nil)
			end
		else
			st.oxy = W.MaxOxygen
			st.under = false
		end
		local rounded = math.floor(st.oxy + 0.5)
		if p:GetAttribute("Oxygen") ~= rounded then p:SetAttribute("Oxygen", rounded) end
		if p:GetAttribute("Underwater") ~= st.under then p:SetAttribute("Underwater", st.under) end
	end
end

function Service.Init(d: any)
	Round = d.RoundService
end

local started = false
function Service.Start()
	if started then return end
	started = true
	Players.PlayerRemoving:Connect(function(p) state[p] = nil end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.25)
			local now = os.clock()
			local ok, err = pcall(tick, now - last)
			last = now
			if not ok then warn("[Water] " .. tostring(err)) end
		end
	end)
end

-- QA
function Service.QAState(p: Player): string
	local st = state[p]
	return st and string.format("oxy=%.0f under=%s", st.oxy, tostring(st.under)) or "sem estado"
end

return Service
