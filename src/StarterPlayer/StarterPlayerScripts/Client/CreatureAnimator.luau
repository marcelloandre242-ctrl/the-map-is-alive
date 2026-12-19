--!nonstrict
-- CreatureAnimator v2: animação procedural NO CLIENTE da criatura inteira.
-- Cabeça: respiração, piscadas naturais, olhar limitado, sobrancelhas, boca, narinas, "lift" (levantar a cabeça).
-- Corpo: placas e pescoço respiram, patas se mexem quando acordada, respiradouros soltam vapor, cauda balança,
-- coração pulsa com o Awakening Level, vaga-lumes flutuam. Só lê atributos de ReplicatedStorage.GameState.
-- Colisões críticas são estáticas no servidor; o cliente só desloca poucas unidades.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Settings = require(script.Parent.ClientSettings)

local M = {}

-- open(L,R) 0..1, brow (elevação), angry (inclinação), jaw 0..1, pitch (+ abaixa), roll, nostril, wide, lift 0..1
local EXPR = {
	Sleep = { openL = 0, openR = 0, brow = 0, angry = 0, jaw = 0, pitch = 0, roll = 0, nostril = 1, wide = 1, lift = 0 },
	Snore = { openL = 0, openR = 0, brow = 0.5, angry = 0, jaw = 0.2, pitch = -0.02, roll = 0, nostril = 1.3, wide = 1, lift = 0.05 },
	Twitch = { openL = 0.15, openR = 0, brow = 1.5, angry = 0, jaw = 0, pitch = 0, roll = 0.02, nostril = 1.1, wide = 1, lift = 0.05, wiggle = true },
	Peek = { openL = 0, openR = 1, brow = 2.5, angry = 0, jaw = 0, pitch = 0, roll = -0.04, nostril = 1, wide = 1.05, lift = 0.25, look = true },
	Curious = { openL = 1, openR = 1, brow = 2.5, angry = 0, jaw = 0.08, pitch = 0, roll = 0.07, nostril = 1, wide = 1, lift = 0.5, look = true },
	Surprised = { openL = 1, openR = 1, brow = 4.5, angry = -0.12, jaw = 0.45, pitch = -0.05, roll = 0, nostril = 1.25, wide = 1.15, lift = 1, look = true },
	Happy = { openL = 0.4, openR = 0.4, brow = 2, angry = -0.14, jaw = 0.3, pitch = 0.02, roll = 0.06, nostril = 1, wide = 1, lift = 0.45, look = true },
	Giggle = { openL = 0.3, openR = 0.3, brow = 2.5, angry = -0.1, jaw = 0.35, pitch = 0, roll = 0, nostril = 1.1, wide = 1, lift = 0.5, look = true, giggle = true },
	Grumpy = { openL = 0.6, openR = 0.55, brow = -1.5, angry = 0.38, jaw = 0, pitch = 0.05, roll = 0, nostril = 1.4, wide = 1, lift = 0.35, look = true },
	Yawn = { openL = 0.1, openR = 0.1, brow = 1.5, angry = -0.05, jaw = 1, pitch = -0.1, roll = 0.03, nostril = 1.1, wide = 1, lift = 0.55 },
	Itchy = { openL = 0.5, openR = 0.35, brow = 2, angry = 0.05, jaw = 0.12, pitch = -0.02, roll = 0.03, nostril = 1.5, wide = 1, lift = 0.45, sniff = true },
	Inhale = { openL = 0.12, openR = 0.12, brow = 3.8, angry = -0.12, jaw = 0.22, pitch = -0.16, roll = 0, nostril = 1.9, wide = 1, lift = 0.9 },
	Sneeze = { openL = 0, openR = 0, brow = -1.2, angry = 0.22, jaw = 0.9, pitch = 0.16, roll = 0, nostril = 1.45, wide = 1, lift = 0.2, fast = true },
	Sniffle = { openL = 0.75, openR = 0.7, brow = 1, angry = 0, jaw = 0.1, pitch = 0, roll = 0.05, nostril = 1.3, wide = 1, lift = 0.4, look = true, sniff = true },
	Roar = { openL = 1, openR = 1, brow = -1, angry = 0.32, jaw = 1, pitch = -0.08, roll = 0, nostril = 1.5, wide = 1.1, lift = 1, look = true, shake = true },
	Drowsy = { openL = 0.3, openR = 0.25, brow = 0.5, angry = 0, jaw = 0.05, pitch = 0.02, roll = 0.03, nostril = 1, wide = 1, lift = 0.15 },
	-- Diretiva 7.0: desconforto da Corrupção (olho infectado aperta) e alívio quando ganha um Núcleo Vital
	Pain = { openL = 0.05, openR = 0.45, brow = -0.8, angry = 0.25, jaw = 0.12, pitch = 0.06, roll = -0.05, nostril = 1.5, wide = 1, lift = 0.1, shake = true },
	Relief = { openL = 0.55, openR = 0.55, brow = 2.6, angry = -0.16, jaw = 0.28, pitch = -0.02, roll = 0.05, nostril = 1.2, wide = 1.05, lift = 0.7, look = true },
}
local painUntil, nextPain, reliefUntil, lastCores = 0, os.clock() + 20, 0, nil
local BASE = {
	SLEEPING = "Sleep", RESTLESS = "Sleep", WARNING = "Curious", AWAKENING = "Surprised", ACTIVE = "Curious", CALMING_DOWN = "Drowsy", RESETTING = "Sleep",
}
local PERSONALITY_BASE = {
	GRUMPY = { WARNING = "Grumpy", ACTIVE = "Grumpy" },
	SLEEPY = { WARNING = "Drowsy", ACTIVE = "Drowsy", CALMING_DOWN = "Yawn" },
}
local AWAKE_AMOUNT = { SLEEPING = 0, RESTLESS = 0.15, WARNING = 0.45, AWAKENING = 1, ACTIVE = 0.8, CALMING_DOWN = 0.2, RESETTING = 0 }
local KEYS = { "openL", "openR", "brow", "angry", "jaw", "pitch", "roll", "nostril", "wide", "yaw", "lookX", "lookY", "lift" }
-- RPG (2026-11-09): humor do gigante pela corrupção 0-100 (GameState.GiantCorruption, servidor). Somado à expressão base,
-- interpolado entre âncoras (Sereno 12.5 / Preocupado 37.5 / Irritado 62.5 / Furioso 87.5) e suavizado no tempo.
local MOOD_ANCHORS = {
	{ at = 0, brow = 0.4, angry = -0.05, nostril = 0, jaw = 0, open = 0.05 },
	{ at = 12.5, brow = 0.3, angry = -0.04, nostril = 0, jaw = 0, open = 0.05 }, -- Sereno
	{ at = 37.5, brow = 1.3, angry = -0.13, nostril = 0.1, jaw = 0.04, open = 0.1 }, -- Preocupado (sobrancelhas internas sobem)
	{ at = 62.5, brow = -0.9, angry = 0.17, nostril = 0.3, jaw = 0, open = -0.1 }, -- Irritado
	{ at = 87.5, brow = -1.8, angry = 0.32, nostril = 0.55, jaw = 0.12, open = -0.15 }, -- Furioso
	{ at = 100, brow = -2, angry = 0.34, nostril = 0.6, jaw = 0.14, open = -0.15 },
}
local function moodAt(c: number)
	for i = 1, #MOOD_ANCHORS - 1 do
		local a, b = MOOD_ANCHORS[i], MOOD_ANCHORS[i + 1]
		if c <= b.at then
			local t = math.clamp((c - a.at) / (b.at - a.at), 0, 1)
			return {
				brow = a.brow + (b.brow - a.brow) * t, angry = a.angry + (b.angry - a.angry) * t, nostril = a.nostril + (b.nostril - a.nostril) * t,
				jaw = a.jaw + (b.jaw - a.jaw) * t, open = a.open + (b.open - a.open) * t,
			}
		end
	end
	return MOOD_ANCHORS[#MOOD_ANCHORS]
end
local IRIS_CALM = Color3.fromRGB(60, 210, 195)
local IRIS_ANGRY = Color3.fromRGB(235, 60, 120)

function M.Start()
	local gs = Remotes.State()
	local world = workspace:WaitForChild("World")
	local creature = world:WaitForChild("Creature")
	local head = creature:WaitForChild("Head")
	local pivot = head:WaitForChild("Pivot")
	local hingePart = head:WaitForChild("JawHinge")
	local bodyModel = creature:WaitForChild("Body")
	task.wait(1) -- replicação completa
	local rest: CFrame = pivot.CFrame
	local hinge = rest:ToObjectSpace(hingePart.CFrame)
	local entries = {}
	for _, p in head:GetDescendants() do
		if p:IsA("BasePart") then
			local role = p:GetAttribute("Role") or "Rigid"
			if role ~= "Pivot" and role ~= "Hinge" then
				table.insert(entries, { part = p, role = role, side = p:GetAttribute("Side"), off = rest:ToObjectSpace(p.CFrame), size = p.Size, baseT = p.Transparency, lastY = -1 })
			end
		end
	end
	local eyeCenter = {}
	for _, e in entries do
		if e.role == "EyeWhite" then eyeCenter[e.side] = e.off end
	end
	local headParts, headCFs = {}, {}
	for i, e in entries do headParts[i] = e.part end

	-- corpo
	local body = {}
	local neckCount = 0
	for _, p in bodyModel:GetDescendants() do
		if p:IsA("BasePart") then
			local r = p:GetAttribute("BodyRole")
			if r then
				local idx = p:GetAttribute("Index")
				if r == "Neck" and idx then neckCount = math.max(neckCount, idx) end
				table.insert(body, { part = p, role = r, cf = p.CFrame, leg = p:GetAttribute("LegId"), idx = idx, baseT = p.Transparency, name = p.Name })
			end
		end
	end
	-- partes do pescoço sem índice (musgo/placa) herdam o índice da bola mais próxima
	for _, b in body do
		if b.role == "Neck" and not b.idx then
			local best, bd = 1, math.huge
			for _, o in body do
				if o.role == "Neck" and o.idx then
					local d = (o.cf.Position - b.cf.Position).Magnitude
					if d < bd then best, bd = o.idx, d end
				end
			end
			b.idx = best
		end
	end
	local bodyParts, bodyCFs = {}, {}
	for i, b in body do bodyParts[i] = b.part end
	local LEG_PHASE = { FL = 0, FR = 2.2, BL = 3.6, BR = 1.1 }

	local tail = {}
	local tailModel = creature:FindFirstChild("Tail")
	if tailModel then
		for _, p in tailModel:GetChildren() do
			if p:IsA("BasePart") then table.insert(tail, { part = p, cf = p.CFrame, i = p:GetAttribute("Index") or 1 }) end
		end
	end
	local tailParts, tailCFs = {}, {}
	for i, t in tail do tailParts[i] = t.part end

	local vents = {}
	for _, v in CollectionService:GetTagged("BreathVent") do
		if v.PrimaryPart then
			local s = Instance.new("Smoke")
			s.Color = Color3.fromRGB(210, 245, 240)
			s.Opacity = 0.12
			s.RiseVelocity = 6
			s.Size = 3
			s.Enabled = false
			s.Parent = v.PrimaryPart
			table.insert(vents, { core = v.PrimaryPart, smoke = s })
		end
	end
	local wisps = {}
	for _, w in CollectionService:GetTagged("Wisp") do
		table.insert(wisps, { part = w, cf = w.CFrame, seed = math.random() * 10 })
	end
	local wispParts, wispCFs = {}, {}
	for i, w in wisps do wispParts[i] = w.part end

	local heartModel = world:FindFirstChild("HeartCave") and world.HeartCave:FindFirstChild("Heart")
	local heartGlow = heartModel and heartModel:FindFirstChild("Glow")
	local heartCore = heartModel and heartModel:FindFirstChild("Core")
	local heartLight = heartCore and heartCore:FindFirstChildOfClass("PointLight")
	local heartGlowSize = heartGlow and heartGlow.Size
	local heartCoreSize = heartCore and heartCore.Size
	local cracks = {}
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("PulseFX") then table.insert(cracks, { part = d, baseT = d.Transparency }) end
	end

	local cur = { openL = 0, openR = 0, brow = 0, angry = 0, jaw = 0, pitch = 0, roll = 0, nostril = 1, wide = 1, yaw = 0, lookX = 0, lookY = 0, lift = 0 }
	local tgt = table.clone(cur)
	local awake = 0
	local heartNear = true
	local blinkUntil, nextBlink, doubleBlink = 0, os.clock() + 3, false
	local saccadeX, saccadeY, nextSaccade = 0, 0, 0
	local peekUntil, nextPeek = 0, os.clock() + 8 -- dormindo: espia quem chega perto (só neste cliente)
	local frame = 0
	local moodV = gs:GetAttribute("GiantCorruption") or 100 -- valor suavizado (sem saltos)
	local irisParts = {}
	for _, e in entries do
		if e.role == "Iris" then table.insert(irisParts, e.part) end
	end
	-- reação à purificação (servidor avisa com FX GiantRelief): alívio visível no rosto
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, _d)
		if kind == "GiantRelief" then reliefUntil = os.clock() + 6 end
	end)

	local function lookTargetPos(): Vector3?
		local uid = gs:GetAttribute("LookTarget") or 0
		if uid == 0 then return nil end
		local pl = Players:GetPlayerByUserId(uid)
		local ch = pl and pl.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		return r and r.Position or nil
	end

	RunService.Heartbeat:Connect(function(dt)
		frame += 1
		local now = os.clock()
		local state = gs:GetAttribute("CreatureState") or "SLEEPING"
		local exprName = gs:GetAttribute("Expression")
		if exprName == nil or exprName == "" then
			local pb = PERSONALITY_BASE[gs:GetAttribute("Personality") or ""]
			exprName = (pb and pb[state]) or BASE[state] or "Sleep"
		end
		-- Corrupção: espasmos de dor ocasionais (mais frequentes com Corrupção alta, nunca com o corpo purificado)
		local coresNow = gs:GetAttribute("VitalCores") or 0
		if lastCores ~= nil and coresNow > lastCores then reliefUntil = now + 6 end
		lastCores = coresNow
		local corrNow = gs:GetAttribute("Corruption") or 0
		if coresNow < 4 and corrNow >= 25 and now > nextPain and (gs:GetAttribute("Expression") or "") == "" then
			painUntil = now + 1.8
			nextPain = now + 22 + math.random() * 20 - corrNow * 0.12
		end
		if now < reliefUntil then
			exprName = "Relief"
		elseif now < painUntil and state ~= "AWAKENING" then
			exprName = "Pain"
		end
		local ex = EXPR[exprName] or EXPR.Sleep
		for _, k in KEYS do
			if ex[k] ~= nil then tgt[k] = ex[k] end
		end
		-- humor (corrupção): mistura suave por cima da expressão; espirro/inspiração/alívio ficam puros
		local corrTarget = gs:GetAttribute("GiantCorruption") or 100
		moodV += (corrTarget - moodV) * (1 - math.exp(-0.6 * dt))
		if not ex.fast and exprName ~= "Inhale" and exprName ~= "Relief" then
			local md = moodAt(moodV)
			tgt.brow += md.brow
			tgt.angry += md.angry
			tgt.nostril += md.nostril
			tgt.jaw = math.clamp(tgt.jaw + md.jaw, 0, 1)
			if tgt.openL > 0.2 then tgt.openL = math.clamp(tgt.openL + md.open, 0.2, 1) end
			if tgt.openR > 0.2 then tgt.openR = math.clamp(tgt.openR + md.open, 0.2, 1) end
			if moodV >= 75 then tgt.yaw += math.sin(now * 3.1) * 0.012 end -- respiração tensa
		end
		if frame % 10 == 0 then
			local k = math.clamp((moodV - 25) / 75, 0, 1)
			local pulse = k > 0.5 and (math.sin(now * 4) * 0.5 + 0.5) * 0.25 * k or 0
			local c = IRIS_CALM:Lerp(IRIS_ANGRY, math.clamp(k + pulse, 0, 1))
			for _, ip in irisParts do ip.Color = c end
		end
		tgt.yaw, tgt.lookX, tgt.lookY = 0, 0, 0
		local lookPos = ex.look and lookTargetPos()
		if ex.look and not lookPos then
			local me = Players.LocalPlayer.Character
			local r = me and me:FindFirstChild("HumanoidRootPart")
			lookPos = r and r.Position
		end
		-- contato visual (2026-11-09): o gigante observa quem está perto da cabeça; dormindo, às vezes abre um olho e espia
		local myRoot = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		if not lookPos and myRoot then
			local dozing = state == "SLEEPING" or state == "RESTLESS" or state == "RESETTING"
			local dist = (myRoot.Position - (rest * (eyeCenter.R or CFrame.new())).Position).Magnitude
			if not dozing and dist < 230 then
				lookPos = myRoot.Position
			elseif dozing and dist < 170 then
				if now > nextPeek then
					peekUntil = now + 2.6
					nextPeek = now + 18 + math.random() * 16
				end
				if now < peekUntil then
					lookPos = myRoot.Position
					tgt.openR = math.max(tgt.openR, 0.4)
				end
			end
		end
		if lookPos then
			local d = rest:VectorToObjectSpace(lookPos - (rest * (eyeCenter.R or CFrame.new())).Position)
			local fwd = math.max(-d.Z, 5)
			tgt.lookX = math.clamp(d.X / fwd, -1, 1)
			tgt.lookY = math.clamp(d.Y / fwd, -1, 1)
			tgt.yaw = math.clamp(-math.atan2(d.X, fwd) * 0.45, -0.2, 0.2)
			tgt.pitch += math.clamp(-math.atan2(d.Y, fwd) * 0.3, -0.06, 0.1)
		elseif tgt.openR > 0.3 then
			-- olhar ocioso: pequenas sacadas naturais
			if now > nextSaccade then
				saccadeX, saccadeY = math.random() * 1.2 - 0.6, math.random() * 0.6 - 0.3
				nextSaccade = now + 0.8 + math.random() * 2
			end
			tgt.lookX, tgt.lookY = saccadeX, saccadeY
		end
		if state == "RESTLESS" and exprName == "Sleep" then
			tgt.openL = (math.noise(now * 0.7, 1) > 0.35) and 0.15 or 0
			tgt.brow = 0.8
		end
		if ex.wiggle then tgt.brow = 1.5 + math.sin(now * 22) * 1.2 end
		if ex.sniff then tgt.nostril += math.abs(math.sin(now * 14)) * 0.35 end
		if ex.giggle then
			tgt.jaw = 0.25 + math.abs(math.sin(now * 9)) * 0.3
			tgt.roll = math.sin(now * 9) * 0.05
		end
		if ex.shake then tgt.yaw += math.sin(now * 25) * 0.05 end
		-- piscadas naturais (às vezes dupla)
		if now > nextBlink and tgt.openR > 0.5 then
			blinkUntil = now + 0.13
			if doubleBlink then
				nextBlink = now + 0.28
				doubleBlink = false
			else
				nextBlink = now + 2.2 + math.random() * 4
				doubleBlink = math.random() < 0.2
			end
		end
		if now < blinkUntil then tgt.openL, tgt.openR = 0, 0 end

		local speed = ex.fast and 22 or 6
		local a = 1 - math.exp(-speed * dt)
		local ab = 1 - math.exp(-32 * dt)
		local al = 1 - math.exp(-(ex.fast and 14 or 2.2) * dt) -- levantar cabeça é lento e pesado
		for _, k in KEYS do
			local alpha = a
			if (k == "openL" or k == "openR") and now < blinkUntil + 0.05 then alpha = ab end
			if k == "lift" then alpha = al end
			cur[k] += (tgt[k] - cur[k]) * alpha
		end
		awake += ((AWAKE_AMOUNT[state] or 0) - awake) * (1 - math.exp(-1.5 * dt))

		local sleeping = (state == "SLEEPING" or state == "RESTLESS" or state == "RESETTING")
		local breathRate = sleeping and 1.15 or 2.0
		local breath = math.sin(now * breathRate)

		-- CABEÇA ---------------------------------------------------------------------
		local lift = cur.lift
		local headCF = CFrame.new(0, lift * 13 + breath * (sleeping and 0.7 or 0.4), 0) * rest
			* CFrame.Angles(-(cur.pitch + breath * 0.008 - lift * 0.1), cur.yaw, cur.roll)
		local jawCF = hinge * CFrame.Angles(-cur.jaw * math.rad(26), 0, 0) * hinge:Inverse()
		local nostril = cur.nostril + (sleeping and math.max(0, breath) * 0.15 or 0)
		for i, e in entries do
			local role = e.role
			local cf
			if role == "Rigid" then
				cf = headCF * e.off
			elseif role == "Lash" then
				local open = e.side == "L" and cur.openL or cur.openR
				local t = open > 0.2 and 1 or e.baseT
				if e.part.Transparency ~= t then e.part.Transparency = t end
				cf = headCF * e.off
			elseif role == "Jaw" then
				cf = headCF * jawCF * e.off
			elseif role == "Brow" then
				local s = e.side == "L" and -1 or 1
				cf = headCF * e.off * CFrame.new(0, cur.brow, 0) * CFrame.Angles(0, 0, cur.angry * s)
			else
				local open = e.side == "L" and cur.openL or cur.openR
				local y = e.size.Y
				local newSize = e.size
				local extra = CFrame.new()
				if role == "Lid" then
					local ny = y * (1 - 0.86 * open)
					newSize = Vector3.new(e.size.X, ny, e.size.Z)
					extra = CFrame.new(0, (y - ny) / 2 + open * 1.8, open * 3)
				elseif role == "EyeWhite" then
					newSize = Vector3.new(e.size.X * cur.wide, math.max(0.05, y * open * cur.wide), e.size.Z)
				elseif role == "Iris" or role == "Pupil" then
					local k = math.clamp(open * 1.4, 0.02, 1)
					newSize = Vector3.new(e.size.X, y * k, e.size.Z)
					extra = CFrame.new(cur.lookX * 6, cur.lookY * 5 * math.min(open, 1), 0)
				elseif role == "Nostril" then
					newSize = Vector3.new(e.size.X * nostril, e.size.Y * nostril, e.size.Z)
				end
				if math.abs(newSize.Y - e.lastY) > 0.02 or (role == "EyeWhite" and math.abs(newSize.X - e.part.Size.X) > 0.02) then
					e.part.Size = newSize
					e.lastY = newSize.Y
				end
				if role == "EyeWhite" or role == "Iris" or role == "Pupil" then
					local t = open < 0.06 and 1 or 0
					if e.part.Transparency ~= t then e.part.Transparency = t end
				end
				cf = headCF * e.off * extra
			end
			headCFs[i] = cf
		end
		workspace:BulkMoveTo(headParts, headCFs, Enum.BulkMoveMode.FireCFrameChanged)

		-- CORPO (30 Hz; desligado em "Reduce Effects") -------------------------------
		local reduce = Settings.Values.ReduceFX
		if not reduce and frame % 2 == 0 then
			local seamT = 0.15 + (1 - (breath * 0.5 + 0.5)) * 0.45
			for i, b in body do
				local cf = b.cf
				if b.role == "Breath" then
					cf = cf + Vector3.new(0, breath * 0.45 + awake * math.sin(now * 3 + cf.Position.X * 0.05) * 0.4, 0)
				elseif b.role == "Neck" then
					local k = (b.idx or 1) / math.max(neckCount, 1)
					-- levanta pouco (máx. ~6 studs, devagar) para nunca arremessar quem estiver em cima do pescoço
					cf = cf + Vector3.new(0, breath * 0.5 * k + lift * 6 * k ^ 2, 0)
				elseif b.role == "Leg" then
					local ph = LEG_PHASE[b.leg] or 0
					local step = math.max(0, math.sin(now * 1.6 + ph)) * awake
					local isShoulder = b.name == "Shoulder" or b.name == "ShoulderPlate" or b.name == "ShoulderMoss"
					cf = cf + Vector3.new(0, (isShoulder and 1 or 4) * step + breath * 0.3, 0)
				elseif b.role == "Seam" then
					if b.part.Transparency ~= seamT then b.part.Transparency = seamT end
				end
				bodyCFs[i] = cf
			end
			workspace:BulkMoveTo(bodyParts, bodyCFs, Enum.BulkMoveMode.FireCFrameChanged)
			-- cauda
			local wag = sleeping and 0.6 or 2.2
			for i, t in tail do
				tailCFs[i] = t.cf * CFrame.new(math.sin(now * wag - t.i * 0.5) * t.i * (sleeping and 0.35 or 0.9), math.sin(now * 0.9 + t.i) * 0.3, 0)
			end
			workspace:BulkMoveTo(tailParts, tailCFs, Enum.BulkMoveMode.FireCFrameChanged)
			-- vaga-lumes
			for i, w in wisps do
				wispCFs[i] = w.cf + Vector3.new(math.sin(now * 0.7 + w.seed) * 2, math.sin(now * 1.3 + w.seed * 2) * 1.5, math.cos(now * 0.6 + w.seed) * 2)
			end
			workspace:BulkMoveTo(wispParts, wispCFs, Enum.BulkMoveMode.FireCFrameChanged)
		end
		-- respiradouros: vapor ao expirar
		if frame % 6 == 0 then
			local exhale = breath < -0.2 and not reduce
			for _, v in vents do
				if v.smoke.Enabled ~= exhale then v.smoke.Enabled = exhale end
				v.core.Transparency = 0.15 + (breath * 0.5 + 0.5) * 0.5
			end
		end
		-- coração e rachaduras
		-- performance: só redimensiona o coração quando a câmera está perto da caverna
		if frame % 30 == 0 and heartCore then
			heartNear = (workspace.CurrentCamera.CFrame.Position - heartCore.Position).Magnitude < 260
		end
		if heartGlow and heartCore and heartNear then
			local lvl = gs:GetAttribute("Awakening") or 0
			local bpm = 45 + lvl * 1.1
			local ph = (now * bpm / 60) % 1
			local beat = math.max(0, 1 - ph * 5) + math.max(0, 1 - math.abs(ph - 0.28) * 6) * 0.6
			heartGlow.Size = heartGlowSize * (1 + beat * 0.12)
			heartCore.Size = heartCoreSize * (1 + beat * 0.07)
			if heartLight then heartLight.Brightness = 1.4 + beat * 2 end
			if frame % 2 == 0 then
				for _, c in cracks do c.part.Transparency = math.clamp(c.baseT + 0.25 - beat * 0.4, 0, 1) end
			end
		end
	end)
end

return M
