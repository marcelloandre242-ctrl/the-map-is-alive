--!strict
-- FaunaController (cliente): visual dos animais do FaunaService.
-- Para cada âncora em workspace.Fauna monta um modelo procedural com volume (elipsóides, membros, orelhas, chifres, asas),
-- interpola a posição (servidor a 5 Hz), anima por estado (andar/correr, pastar, descansar, dormir, alerta, inquieto,
-- preparação de ataque, investida, voo) e mostra a corrupção gradual (Taint): cores escurecendo, veios luminosos,
-- olhos brilhantes, tremores, crescimentos orgânicos/cristais. LOD: animação completa perto, simplificada longe, oculto além.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Defs = require(ReplicatedStorage.Shared.FaunaDefinitions)
local FX = require(script.Parent.FXController) :: any
local Settings = require(script.Parent.ClientSettings)

local M = {}
local player = Players.LocalPlayer
local V = Vector3.new
local rad = math.rad

local NEAR, FAR = 150, 270
local CORR_BODY = Color3.fromRGB(46, 20, 62)
local CORR_LIGHT = Color3.fromRGB(120, 58, 150)
local VEIN = Color3.fromRGB(205, 70, 255)
local EYE_CORR = Color3.fromRGB(255, 60, 220)

-- Blueprint: grupos (pivô + tipo de animação) e partes { g, sh (S=elipsóide B=bloco W=cunha), s, o, r (graus), c, gr (crescimento corrompido), core }
type PartBP = { g: string?, sh: string, s: Vector3, o: Vector3, r: Vector3?, c: string, gr: boolean?, core: boolean? }
type BP = { groups: { [string]: { p: Vector3, k: string, ph: number? } }, parts: { PartBP }, colors: { [string]: Color3 }, scale: number?, legLen: number, flying: boolean? }

local function P(g: string?, sh: string, s: Vector3, o: Vector3, c: string, r: Vector3?, extra: { [string]: any }?): PartBP
	local t: any = { g = g, sh = sh, s = s, o = o, c = c, r = r }
	if extra then for k, v in extra do t[k] = v end end
	return t
end
local function legs(y: number, x: number, zf: number, zb: number, size: Vector3, c: string): { PartBP }
	return {
		P("lFL", "B", size, V(-x, y, -zf), c), P("lFR", "B", size, V(x, y, -zf), c),
		P("lBL", "B", size, V(-x, y, zb), c), P("lBR", "B", size, V(x, y, zb), c),
	}
end
local function legGroups(top: number, x: number, zf: number, zb: number)
	return {
		lFL = { p = V(-x, top, -zf), k = "leg", ph = 0 }, lFR = { p = V(x, top, -zf), k = "leg", ph = 1 },
		lBL = { p = V(-x, top, zb), k = "leg", ph = 1 }, lBR = { p = V(x, top, zb), k = "leg", ph = 0 },
	}
end
local function merge(a: { [string]: any }, b: { [string]: any }): { [string]: any }
	for k, v in b do a[k] = v end
	return a
end
local function cat(...): { PartBP }
	local out = {}
	for _, l in { ... } do for _, p in l do table.insert(out, p) end end
	return out
end
local rgb = Color3.fromRGB

local BP: { [string]: BP } = {}

BP.Rabbit = {
	legLen = 0.5,
	colors = { b = rgb(150, 118, 92), l = rgb(236, 230, 220), d = rgb(90, 70, 55), e = rgb(20, 14, 20), n = rgb(232, 150, 160) },
	groups = merge(legGroups(0.55, 0.32, 0.45, 0.4), { head = { p = V(0, 1.15, -0.5), k = "head" }, ear = { p = V(0, 1.6, -0.75), k = "ear" }, tail = { p = V(0, 0.95, 0.85), k = "tail" } }),
	parts = cat({
		P(nil, "S", V(1.15, 1.0, 1.55), V(0, 0.8, 0.1), "b", nil, { core = true }),
		P("head", "S", V(0.8, 0.78, 0.82), V(0, 1.3, -0.75), "b"),
		P("ear", "S", V(0.2, 0.95, 0.34), V(-0.18, 1.95, -0.7), "b", V(0, 0, 8)), P("ear", "S", V(0.2, 0.95, 0.34), V(0.18, 1.95, -0.7), "b", V(0, 0, -8)),
		P("head", "S", V(0.14, 0.14, 0.12), V(-0.27, 1.4, -1.08), "e"), P("head", "S", V(0.14, 0.14, 0.12), V(0.27, 1.4, -1.08), "e"),
		P("head", "S", V(0.14, 0.11, 0.1), V(0, 1.22, -1.17), "n"),
		P("tail", "S", V(0.42, 0.42, 0.42), V(0, 0.95, 0.95), "l"),
		P(nil, "S", V(0.7, 0.55, 0.6), V(0, 0.55, -0.35), "l"),
		P("ear", "S", V(0.2, 0.35, 0.2), V(0, 2.05, -0.55), "d", nil, { gr = true }),
	}, legs(0.28, 0.32, 0.45, 0.4, V(0.24, 0.55, 0.5), "b")),
}

BP.Fox = {
	legLen = 0.9,
	colors = { b = rgb(214, 108, 44), l = rgb(246, 236, 222), d = rgb(48, 34, 30), e = rgb(25, 18, 14), n = rgb(30, 22, 20) },
	groups = merge(legGroups(0.95, 0.3, 0.72, 0.72), { head = { p = V(0, 1.6, -0.95), k = "head" }, tail = { p = V(0, 1.45, 1.05), k = "tail" } }),
	parts = cat({
		P(nil, "S", V(1.0, 1.0, 2.2), V(0, 1.35, 0), "b", nil, { core = true }),
		P(nil, "S", V(0.8, 0.7, 1.0), V(0, 1.2, -0.55), "l"),
		P("head", "S", V(0.92, 0.82, 0.9), V(0, 1.8, -1.3), "b"),
		P("head", "S", V(0.42, 0.36, 0.7), V(0, 1.62, -1.85), "l"),
		P("head", "S", V(0.16, 0.14, 0.12), V(0, 1.68, -2.2), "n"),
		P("head", "W", V(0.12, 0.5, 0.3), V(-0.27, 2.32, -1.2), "b"), P("head", "W", V(0.12, 0.5, 0.3), V(0.27, 2.32, -1.2), "b"),
		P("head", "S", V(0.14, 0.12, 0.1), V(-0.24, 1.92, -1.7), "e"), P("head", "S", V(0.14, 0.12, 0.1), V(0.24, 1.92, -1.7), "e"),
		P("tail", "S", V(0.55, 0.55, 1.45), V(0, 1.4, 1.65), "b", V(-18, 0, 0)),
		P("tail", "S", V(0.48, 0.48, 0.55), V(0, 1.25, 2.3), "l"),
		P(nil, "B", V(0.12, 0.35, 0.5), V(0, 1.95, 0.2), "d", nil, { gr = true }),
	}, legs(0.48, 0.3, 0.72, 0.72, V(0.24, 0.95, 0.24), "d")),
}

BP.Deer = {
	legLen = 2.1,
	colors = { b = rgb(164, 110, 70), l = rgb(240, 230, 214), d = rgb(58, 44, 34), e = rgb(18, 12, 10), h = rgb(226, 210, 178), n = rgb(40, 30, 26) },
	groups = merge(legGroups(2.15, 0.45, 1.05, 1.05), { head = { p = V(0, 3.4, -1.1), k = "head" }, ear = { p = V(0, 4.6, -1.6), k = "ear" }, tail = { p = V(0, 3.2, 1.45), k = "tail" } }),
	parts = cat({
		P(nil, "S", V(1.4, 1.5, 3.0), V(0, 2.85, 0), "b", nil, { core = true }),
		P(nil, "S", V(1.0, 0.9, 2.2), V(0, 2.4, 0), "l"),
		P("head", "B", V(0.6, 1.5, 0.62), V(0, 3.7, -1.35), "b", V(-28, 0, 0)),
		P("head", "S", V(0.72, 0.76, 1.15), V(0, 4.35, -1.75), "b"),
		P("head", "S", V(0.46, 0.44, 0.6), V(0, 4.18, -2.3), "d"),
		P("head", "S", V(0.15, 0.15, 0.1), V(-0.3, 4.5, -2.0), "e"), P("head", "S", V(0.15, 0.15, 0.1), V(0.3, 4.5, -2.0), "e"),
		P("ear", "S", V(0.16, 0.55, 0.32), V(-0.45, 4.7, -1.55), "b", V(0, 0, 50)), P("ear", "S", V(0.16, 0.55, 0.32), V(0.45, 4.7, -1.55), "b", V(0, 0, -50)),
		-- galhadas (cada lado: haste + 2 ramos)
		P("head", "B", V(0.12, 1.25, 0.12), V(-0.32, 5.2, -1.6), "h", V(0, 0, 22)), P("head", "B", V(0.12, 1.25, 0.12), V(0.32, 5.2, -1.6), "h", V(0, 0, -22)),
		P("head", "B", V(0.1, 0.7, 0.1), V(-0.62, 5.55, -1.45), "h", V(25, 0, 55)), P("head", "B", V(0.1, 0.7, 0.1), V(0.62, 5.55, -1.45), "h", V(25, 0, -55)),
		P("head", "B", V(0.1, 0.6, 0.1), V(-0.5, 5.85, -1.75), "h", V(-20, 0, 10)), P("head", "B", V(0.1, 0.6, 0.1), V(0.5, 5.85, -1.75), "h", V(-20, 0, -10)),
		-- crescimentos corrompidos: pontas cristalinas deformadas
		P("head", "S", V(0.3, 0.45, 0.3), V(-0.85, 5.9, -1.4), "v", nil, { gr = true }), P("head", "S", V(0.3, 0.45, 0.3), V(0.85, 5.9, -1.4), "v", nil, { gr = true }),
		P(nil, "W", V(0.3, 0.8, 0.7), V(0, 3.75, 0.2), "v", nil, { gr = true }), P(nil, "W", V(0.25, 0.6, 0.55), V(0, 3.65, 0.9), "v", nil, { gr = true }),
		P("tail", "S", V(0.36, 0.55, 0.3), V(0, 3.2, 1.55), "l"),
	}, legs(1.08, 0.45, 1.05, 1.05, V(0.28, 2.15, 0.28), "b"), {
		P("lFL", "B", V(0.32, 0.25, 0.34), V(-0.45, 0.12, -1.05), "d"), P("lFR", "B", V(0.32, 0.25, 0.34), V(0.45, 0.12, -1.05), "d"),
		P("lBL", "B", V(0.32, 0.25, 0.34), V(-0.45, 0.12, 1.05), "d"), P("lBR", "B", V(0.32, 0.25, 0.34), V(0.45, 0.12, 1.05), "d"),
	}),
}

BP.Wolf = {
	legLen = 1.5,
	colors = { b = rgb(118, 124, 136), l = rgb(212, 212, 218), d = rgb(40, 40, 46), e = rgb(230, 200, 90), n = rgb(25, 25, 28) },
	groups = merge(legGroups(1.55, 0.42, 0.95, 0.9), { head = { p = V(0, 2.4, -1.25), k = "head" }, tail = { p = V(0, 2.15, 1.25), k = "tail" } }),
	parts = cat({
		P(nil, "S", V(1.2, 1.25, 2.6), V(0, 2.05, 0.1), "b", nil, { core = true }),
		P(nil, "S", V(1.35, 1.45, 1.25), V(0, 2.15, -0.85), "b"),
		P(nil, "S", V(0.9, 0.8, 1.1), V(0, 1.75, -0.85), "l"),
		P("head", "S", V(0.95, 0.88, 1.0), V(0, 2.65, -1.75), "b"),
		P("head", "B", V(0.5, 0.42, 0.75), V(0, 2.42, -2.35), "l"),
		P("head", "S", V(0.22, 0.18, 0.14), V(0, 2.55, -2.73), "n"),
		P("head", "W", V(0.14, 0.55, 0.32), V(-0.3, 3.25, -1.6), "b"), P("head", "W", V(0.14, 0.55, 0.32), V(0.3, 3.25, -1.6), "b"),
		P("head", "S", V(0.16, 0.12, 0.1), V(-0.26, 2.8, -2.2), "e"), P("head", "S", V(0.16, 0.12, 0.1), V(0.26, 2.8, -2.2), "e"),
		P("tail", "S", V(0.42, 0.42, 1.45), V(0, 2.1, 1.85), "b", V(-25, 0, 0)),
		-- crescimentos corrompidos: estruturas orgânicas nas costas
		P(nil, "W", V(0.3, 0.9, 0.6), V(0, 2.95, -0.6), "v", nil, { gr = true }), P(nil, "W", V(0.3, 1.1, 0.7), V(0, 3.0, 0.1), "v", nil, { gr = true }),
		P(nil, "W", V(0.26, 0.8, 0.55), V(0, 2.85, 0.8), "v", nil, { gr = true }), P(nil, "S", V(0.7, 0.5, 0.9), V(0.35, 2.55, 0.4), "g", nil, { gr = true }),
	}, legs(0.78, 0.42, 0.95, 0.9, V(0.3, 1.55, 0.3), "b")),
}

BP.Goat = {
	legLen = 1.3,
	colors = { b = rgb(226, 220, 204), l = rgb(244, 240, 230), d = rgb(88, 78, 68), e = rgb(30, 24, 16), h = rgb(122, 110, 94), n = rgb(70, 60, 55) },
	groups = merge(legGroups(1.35, 0.36, 0.72, 0.72), { head = { p = V(0, 2.3, -0.9), k = "head" }, tail = { p = V(0, 2.2, 1.0), k = "tail" } }),
	parts = cat({
		P(nil, "S", V(1.25, 1.25, 2.05), V(0, 1.95, 0), "b", nil, { core = true }),
		P("head", "S", V(0.7, 0.78, 0.95), V(0, 2.75, -1.3), "b"),
		P("head", "S", V(0.42, 0.4, 0.5), V(0, 2.55, -1.72), "d"),
		P("head", "B", V(0.14, 0.75, 0.16), V(-0.22, 3.3, -1.05), "h", V(-40, 0, 15)), P("head", "B", V(0.14, 0.75, 0.16), V(0.22, 3.3, -1.05), "h", V(-40, 0, -15)),
		P("head", "B", V(0.16, 0.42, 0.16), V(0, 2.2, -1.62), "d"),
		P("head", "S", V(0.13, 0.12, 0.1), V(-0.25, 2.88, -1.65), "e"), P("head", "S", V(0.13, 0.12, 0.1), V(0.25, 2.88, -1.65), "e"),
		P("head", "S", V(0.14, 0.38, 0.22), V(-0.42, 2.85, -1.2), "b", V(0, 0, 70)), P("head", "S", V(0.14, 0.38, 0.22), V(0.42, 2.85, -1.2), "b", V(0, 0, -70)),
		P("tail", "S", V(0.25, 0.35, 0.25), V(0, 2.35, 1.05), "b"),
	}, legs(0.68, 0.36, 0.72, 0.72, V(0.25, 1.35, 0.25), "d")),
}

BP.Lizard = {
	legLen = 0.2,
	colors = { b = rgb(108, 158, 88), l = rgb(204, 212, 122), d = rgb(52, 72, 40), e = rgb(240, 200, 40), a = rgb(178, 98, 54) },
	groups = merge(legGroups(0.25, 0.4, 0.5, 0.5), { head = { p = V(0, 0.3, -0.75), k = "head" }, tail = { p = V(0, 0.22, 0.75), k = "tail" } }),
	parts = cat({
		P(nil, "S", V(0.62, 0.38, 1.6), V(0, 0.28, 0), "b", nil, { core = true }),
		P("head", "S", V(0.46, 0.32, 0.62), V(0, 0.32, -1.0), "b"),
		P("head", "S", V(0.1, 0.1, 0.1), V(-0.18, 0.42, -1.12), "e"), P("head", "S", V(0.1, 0.1, 0.1), V(0.18, 0.42, -1.12), "e"),
		P("tail", "S", V(0.34, 0.24, 1.1), V(0, 0.22, 1.25), "b"), P("tail", "S", V(0.2, 0.15, 1.0), V(0, 0.18, 2.1), "d"),
		P(nil, "W", V(0.08, 0.16, 0.25), V(0, 0.5, -0.4), "a"), P(nil, "W", V(0.08, 0.18, 0.25), V(0, 0.5, 0), "a"), P(nil, "W", V(0.08, 0.16, 0.25), V(0, 0.5, 0.4), "a"),
	}, legs(0.12, 0.42, 0.5, 0.5, V(0.14, 0.22, 0.4), "d")),
}

local function birdBP(cb: Color3, cl: Color3, cn: Color3, scale: number): BP
	return {
		legLen = 0.3, flying = true, scale = scale,
		colors = { b = cb, l = cl, n = cn, d = rgb(40, 34, 30), e = rgb(15, 12, 12) },
		groups = { head = { p = V(0, 0.75, -0.3), k = "head" }, wL = { p = V(-0.25, 0.62, 0), k = "wingL" }, wR = { p = V(0.25, 0.62, 0), k = "wingR" }, tail = { p = V(0, 0.55, 0.4), k = "tail" } },
		parts = {
			P(nil, "S", V(0.6, 0.56, 0.95), V(0, 0.55, 0), "b", nil, { core = true }),
			P(nil, "S", V(0.46, 0.4, 0.6), V(0, 0.45, -0.15), "l"),
			P("head", "S", V(0.46, 0.44, 0.46), V(0, 0.9, -0.45), "b"),
			P("head", "W", V(0.12, 0.12, 0.32), V(0, 0.86, -0.78), "n"),
			P("head", "S", V(0.09, 0.09, 0.08), V(-0.17, 0.96, -0.6), "e"), P("head", "S", V(0.09, 0.09, 0.08), V(0.17, 0.96, -0.6), "e"),
			P("wL", "B", V(0.95, 0.07, 0.58), V(-0.72, 0.64, 0.05), "b"), P("wR", "B", V(0.95, 0.07, 0.58), V(0.72, 0.64, 0.05), "b"),
			P("wL", "B", V(0.5, 0.06, 0.35), V(-1.35, 0.64, 0.12), "d"), P("wR", "B", V(0.5, 0.06, 0.35), V(1.35, 0.64, 0.12), "d"),
			P("tail", "B", V(0.38, 0.06, 0.55), V(0, 0.55, 0.65), "d"),
			P(nil, "B", V(0.06, 0.3, 0.06), V(-0.12, 0.15, 0), "n"), P(nil, "B", V(0.06, 0.3, 0.06), V(0.12, 0.15, 0), "n"),
			P(nil, "W", V(0.12, 0.35, 0.3), V(0, 0.92, 0.05), "v", nil, { gr = true }), P("wL", "W", V(0.1, 0.25, 0.3), V(-1.0, 0.75, 0.1), "v", nil, { gr = true }), P("wR", "W", V(0.1, 0.25, 0.3), V(1.0, 0.75, 0.1), "v", nil, { gr = true }),
		},
	}
end
BP.Bird = birdBP(rgb(70, 122, 205), rgb(242, 200, 120), rgb(240, 170, 60), 1)
BP.Hawk = birdBP(rgb(122, 86, 56), rgb(232, 222, 200), rgb(240, 200, 60), 2.1)

BP.Owl = {
	legLen = 0.2, flying = true,
	colors = { b = rgb(140, 108, 78), l = rgb(222, 202, 170), d = rgb(80, 60, 44), e = rgb(252, 204, 60), n = rgb(60, 50, 40) },
	groups = { head = { p = V(0, 1.1, 0), k = "head" }, wL = { p = V(-0.42, 1.0, 0), k = "wingL" }, wR = { p = V(0.42, 1.0, 0), k = "wingR" } },
	parts = {
		P(nil, "S", V(0.9, 1.1, 0.85), V(0, 0.65, 0), "b", nil, { core = true }),
		P(nil, "S", V(0.62, 0.8, 0.5), V(0, 0.6, -0.2), "l"),
		P("head", "S", V(0.86, 0.74, 0.76), V(0, 1.38, -0.05), "b"),
		P("head", "S", V(0.66, 0.5, 0.2), V(0, 1.38, -0.38), "l"),
		P("head", "S", V(0.26, 0.26, 0.1), V(-0.18, 1.42, -0.47), "e"), P("head", "S", V(0.26, 0.26, 0.1), V(0.18, 1.42, -0.47), "e"),
		P("head", "W", V(0.1, 0.16, 0.14), V(0, 1.25, -0.5), "n"),
		P("head", "W", V(0.12, 0.3, 0.14), V(-0.3, 1.8, 0), "d"), P("head", "W", V(0.12, 0.3, 0.14), V(0.3, 1.8, 0), "d"),
		P("wL", "S", V(0.25, 0.85, 0.62), V(-0.5, 0.7, 0.02), "d"), P("wR", "S", V(0.25, 0.85, 0.62), V(0.5, 0.7, 0.02), "d"),
	},
}

BP.Butterfly = {
	legLen = 0, flying = true,
	colors = { b = rgb(255, 160, 60), l = rgb(255, 230, 120), d = rgb(30, 24, 30), e = rgb(30, 24, 30), n = rgb(30, 24, 30) },
	groups = { wL = { p = V(-0.03, 0, 0), k = "bfL" }, wR = { p = V(0.03, 0, 0), k = "bfR" } },
	parts = {
		P(nil, "B", V(0.06, 0.06, 0.38), V(0, 0, 0), "d", nil, { core = true }),
		P("wL", "S", V(0.5, 0.02, 0.42), V(-0.27, 0, -0.06), "b"), P("wR", "S", V(0.5, 0.02, 0.42), V(0.27, 0, -0.06), "b"),
		P("wL", "S", V(0.34, 0.02, 0.3), V(-0.2, 0, 0.18), "l"), P("wR", "S", V(0.34, 0.02, 0.3), V(0.2, 0, 0.18), "l"),
	},
}
local BUTTERFLY_COLORS = { { rgb(255, 160, 60), rgb(255, 230, 120) }, { rgb(80, 150, 255), rgb(200, 235, 255) }, { rgb(250, 120, 190), rgb(255, 220, 240) }, { rgb(255, 230, 80), rgb(255, 255, 200) } }

----------------------------------------------------------------------------- instâncias visuais
type VPart = { part: BasePart, bp: PartBP, base: Color3, key: string }
type Visual = {
	anchor: BasePart, species: string, bp: BP, model: Model, parts: { VPart }, veins: { BasePart }, eyes: { BasePart },
	cf: CFrame, phase: number, t0: number, flashUntil: number, taintShown: number, hostile: boolean, light: PointLight?,
	groundY: number?, nextGround: number, lod: number, frame: number, deadAt: number?, howlUntil: number, conns: { RBXScriptConnection },
	colors: { [string]: Color3 },
}
local visuals: { [BasePart]: Visual } = {}
local container: Folder

local function newPart(pb: PartBP, scale: number, color: Color3): BasePart
	local p: BasePart
	if pb.sh == "W" then p = Instance.new("WedgePart") else p = Instance.new("Part") end
	p.Size = pb.s * scale
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Color = color
	p.CastShadow = pb.core == true and scale >= 1
	if pb.sh == "S" then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	return p
end

local function corruptColor(key: string, base: Color3, t: number): Color3
	if key == "e" or key == "v" or key == "g" then return base end
	if key == "l" then return base:Lerp(CORR_LIGHT, t * 0.65) end
	return base:Lerp(CORR_BODY, t * 0.78)
end

local function build(anchor: BasePart): Visual?
	local species = anchor:GetAttribute("Species")
	local def = type(species) == "string" and Defs.Get(species) or nil
	if not def then return nil end
	local bp = BP[def.Body]
	if not bp then return nil end
	local scale = bp.scale or 1
	local colors = table.clone(bp.colors)
	colors.v = rgb(150, 40, 210)
	colors.g = rgb(60, 22, 70)
	if def.Body == "Butterfly" then
		local pal = BUTTERFLY_COLORS[((anchor:GetAttribute("Id") or 1) :: number) % #BUTTERFLY_COLORS + 1]
		colors.b, colors.l = pal[1], pal[2]
	end
	local model = Instance.new("Model")
	model.Name = species :: string
	local v: Visual = {
		anchor = anchor, species = species :: string, bp = bp, model = model, parts = {}, veins = {}, eyes = {},
		cf = anchor.CFrame, phase = math.random() * 6, t0 = os.clock() + math.random() * 10, flashUntil = 0, taintShown = -1,
		hostile = anchor:GetAttribute("Hostile") == true, light = nil, groundY = nil, nextGround = 0, lod = 0, frame = 0,
		deadAt = nil, howlUntil = 0, conns = {}, colors = colors,
	}
	local core: PartBP? = nil
	for _, pb in bp.parts do
		local base = colors[pb.c] or Color3.new(1, 1, 1)
		local p = newPart(pb, scale, base)
		if pb.c == "v" then p.Material = Enum.Material.Neon end
		p.Parent = model
		table.insert(v.parts, { part = p, bp = pb, base = base, key = pb.c })
		if pb.c == "e" then table.insert(v.eyes, p) end
		if pb.core then core = pb end
	end
	-- veios luminosos sobre o corpo (aparecem com Taint >= 0.3)
	if core and def.Body ~= "Butterfly" then
		for i = 1, 5 do
			local a = (i / 5) * math.pi * 1.6 + 0.3
			local off = V(math.cos(a) * core.s.X * 0.47, math.sin(a) * core.s.Y * 0.47, (i - 3) * core.s.Z * 0.16)
			local pb = P(nil, "B", V(0.07, 0.07, core.s.Z * 0.55), core.o + off, "v", V(0, (i * 37) % 30 - 15, math.deg(a)))
			local p = newPart(pb, scale, VEIN)
			p.Material = Enum.Material.Neon
			p.Transparency = 1
			p.Parent = model
			table.insert(v.parts, { part = p, bp = pb, base = VEIN, key = "vein" })
			table.insert(v.veins, p)
		end
	end
	model.Parent = container
	return v
end

local function destroyVisual(v: Visual)
	for _, c in v.conns do c:Disconnect() end
	v.model:Destroy()
end

-- aplica cores conforme Taint/hostil (chamado só quando muda)
local function applyTaint(v: Visual, t: number)
	v.taintShown = t
	if v.hostile then t = 1 end -- variante hostil = corrupção completa
	local growth = v.hostile or t >= 0.85
	for _, vp in v.parts do
		if vp.key ~= "vein" then
			vp.part.Color = corruptColor(vp.key, vp.base, t)
			if vp.bp.gr then vp.part.Transparency = growth and 0 or 1 end
		end
	end
	for _, e in v.eyes do
		if t >= 0.5 or v.hostile then
			e.Material = Enum.Material.Neon
			e.Color = EYE_CORR
		else
			e.Material = Enum.Material.SmoothPlastic
			e.Color = v.colors.e
		end
	end
	if (v.hostile or t >= 0.7) and not v.light and v.eyes[1] then
		local l = Instance.new("PointLight")
		l.Color = EYE_CORR
		l.Range = 7
		l.Brightness = 1.2
		l.Shadows = false
		l.Parent = v.eyes[1]
		v.light = l
	end
end

----------------------------------------------------------------------------- animação
local partsBuf: { BasePart } = {}
local cfBuf: { CFrame } = {}

local function groupRot(v: Visual, g: { p: Vector3, k: string, ph: number? }, state: string, speed: number, now: number, flyingNow: boolean): CFrame
	local k = g.k
	local ph = v.phase + (g.ph or 0) * math.pi
	if k == "leg" then
		if state == "REST" or state == "SLEEP" then return CFrame.Angles(rad(-75), 0, 0) end
		if flyingNow then return CFrame.identity end
		local amp = math.min(0.75, speed * 0.07)
		return CFrame.Angles(math.sin(ph) * amp, 0, 0)
	elseif k == "head" then
		if now < v.howlUntil then return CFrame.Angles(rad(40), 0, 0) end
		if state == "GRAZE" then
			local peck = v.bp.flying and math.max(0, math.sin(now * 9)) * 0.6 or 0
			return CFrame.Angles(rad(-48) - peck, math.sin(now * 0.7) * 0.15, 0)
		elseif state == "SLEEP" then return CFrame.Angles(rad(-30), rad(25), 0)
		elseif state == "ALERT" or state == "WARY" then return CFrame.Angles(rad(12), 0, 0)
		elseif state == "UNEASY" then return CFrame.Angles(rad(-10), math.sin(now * 3.2) * 0.6, 0)
		elseif state == "WINDUP" then return CFrame.Angles(rad(-22), 0, math.sin(now * 40) * 0.05)
		end
		return CFrame.Angles(math.sin(now * 1.3 + v.t0) * 0.05, math.sin(now * 0.5 + v.t0) * 0.12, 0)
	elseif k == "ear" then
		local tw = (math.sin(now * 0.9 + v.t0 * 3) > 0.97) and 0.35 or 0
		if state == "ALERT" or state == "WARY" then tw = -0.1 end
		if state == "FLEE" then tw = 0.5 end
		return CFrame.Angles(tw, 0, 0)
	elseif k == "tail" then
		local sp = (state == "ALERT" or state == "WINDUP") and 0 or (speed > 1 and 8 or 2.5)
		return CFrame.Angles(0, math.sin(now * sp + v.t0) * 0.3, 0)
	elseif k == "wingL" or k == "wingR" then
		local s = k == "wingL" and 1 or -1
		if flyingNow then
			local f = (state == "WINDUP") and 26 or (speed > 12 and 18 or 11)
			if v.bp.scale and v.bp.scale > 1.5 and state ~= "WINDUP" then f = 4 end -- falcão plana
			return CFrame.Angles(0, 0, s * math.sin(now * f) * 0.9)
		end
		return CFrame.Angles(0, 0, s * -0.12)
	elseif k == "bfL" or k == "bfR" then
		local s = k == "bfL" and 1 or -1
		return CFrame.Angles(0, 0, s * (0.2 + math.abs(math.sin(now * 16 + v.t0)) * 1.2))
	end
	return CFrame.identity
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function animate(v: Visual, dt: number, now: number, camPos: Vector3)
	local a = v.anchor
	local target = a.CFrame
	-- interpolação suave da âncora (servidor a 5 Hz)
	local alpha = 1 - math.exp(-dt * 9)
	v.cf = v.cf:Lerp(target, alpha)
	local dist = (v.cf.Position - camPos).Magnitude
	local lod = dist < NEAR and 0 or (dist < FAR and 1 or 2)
	if lod == 2 then
		if v.model.Parent then v.model.Parent = nil end
		return
	elseif not v.model.Parent then
		v.model.Parent = container
	end
	v.frame += 1
	if lod == 1 and v.frame % 4 ~= 0 then return end
	local state = (a:GetAttribute("State") or "IDLE") :: string
	local speed = (a:GetAttribute("Speed") or 0) :: number
	local taint = (a:GetAttribute("Taint") or 0) :: number
	local hostile = a:GetAttribute("Hostile") == true
	if hostile ~= v.hostile then v.hostile = hostile v.taintShown = -1 end
	if math.abs(taint - v.taintShown) > 0.015 then applyTaint(v, taint) end
	v.phase += dt * math.max(speed, 0.0) * (1.4 / math.max(0.6, v.bp.legLen + 0.3))
	-- voo: altura sobre o chão (raycast barato, 3x/s)
	local flyingNow = false
	if v.bp.flying then
		if now > v.nextGround then
			v.nextGround = now + 0.33
			local hit = workspace:Raycast(v.cf.Position + V(0, 0.5, 0), V(0, -60, 0), rayParams)
			v.groundY = hit and hit.Position.Y or nil
		end
		flyingNow = v.groundY == nil or (v.cf.Position.Y - (v.groundY :: number)) > 0.8 or v.species == "Butterfly"
	end
	local root = v.cf
	-- postura por estado
	local lower = 0
	if state == "REST" or state == "SLEEP" then lower = v.bp.legLen * 0.75
	elseif state == "WINDUP" and not flyingNow then lower = v.bp.legLen * 0.25 end
	local breath = math.sin(now * (state == "SLEEP" and 1.4 or 2.2) + v.t0) * 0.03
	local bob = (speed > 1 and not flyingNow) and math.abs(math.sin(v.phase)) * 0.12 or 0
	if v.species == "Butterfly" then bob = math.sin(now * 3 + v.t0) * 0.35 end
	local shake = CFrame.identity
	if hostile or taint >= 0.6 then
		-- instabilidade: tremor e espasmos ocasionais
		local k = hostile and 0.04 or 0.025
		if math.sin(now * 1.7 + v.t0) > 0.93 then k *= 5 end
		shake = CFrame.Angles(math.noise(now * 6, v.t0) * k * 4, math.noise(v.t0, now * 6) * k * 4, 0)
	end
	if state == "DEAD" then
		v.deadAt = v.deadAt or now
		local t = math.clamp((now - (v.deadAt :: number)) / 1.1, 0, 1)
		lower = v.bp.legLen + t * 1.5
		for _, vp in v.parts do vp.part.Transparency = math.max(vp.part.Transparency, t) end
	end
	if flyingNow and state ~= "DEAD" then root *= CFrame.Angles(rad(-6), 0, 0) end
	root = root * CFrame.new(0, -lower + breath + bob, 0) * shake
	local scale = v.bp.scale or 1
	local flash = now < v.flashUntil
	table.clear(partsBuf)
	table.clear(cfBuf)
	local gCache: { [string]: CFrame } = {}
	for _, vp in v.parts do
		local pb = vp.bp
		local local_ = CFrame.new(pb.o * scale)
		if pb.r then local_ *= CFrame.Angles(rad(pb.r.X), rad(pb.r.Y), rad(pb.r.Z)) end
		local cf
		if pb.g and lod == 0 then
			local gcf = gCache[pb.g]
			if not gcf then
				local g = v.bp.groups[pb.g]
				if g then
					local piv = CFrame.new(g.p * scale)
					gcf = piv * groupRot(v, g, state, speed, now, flyingNow) * piv:Inverse()
				else
					gcf = CFrame.identity
				end
				gCache[pb.g] = gcf
			end
			cf = root * (gcf :: CFrame) * local_
		else
			cf = root * local_
		end
		table.insert(partsBuf, vp.part)
		table.insert(cfBuf, cf)
		if flash and vp.key ~= "vein" then vp.part.Color = Color3.new(1, 0.85, 1) end
	end
	if not flash and v.flashUntil > 0 then v.flashUntil = 0 v.taintShown = -1 end
	-- veios pulsando
	if taint >= 0.3 or hostile then
		local vis = hostile and 1 or math.clamp((taint - 0.3) / 0.6, 0, 1)
		local pulse = 0.5 + math.sin(now * 2.6 + v.t0) * 0.5
		for _, p in v.veins do p.Transparency = 1 - vis * (0.45 + 0.5 * pulse) end
		if v.light then v.light.Brightness = 0.7 + pulse * 1.2 end
	elseif v.veins[1] and v.veins[1].Transparency < 1 then
		for _, p in v.veins do p.Transparency = 1 end
	end
	workspace:BulkMoveTo(partsBuf, cfBuf, Enum.BulkMoveMode.FireCFrameChanged)
end

----------------------------------------------------------------------------- ciclo
local function track(anchor: Instance)
	if not anchor:IsA("BasePart") or visuals[anchor] then return end
	local v = build(anchor)
	if not v then return end
	visuals[anchor] = v
	-- troca de espécie (transformação): reconstrói o modelo
	table.insert(v.conns, anchor:GetAttributeChangedSignal("Species"):Connect(function()
		local old = visuals[anchor]
		if old then destroyVisual(old) visuals[anchor] = nil end
		task.defer(track, anchor)
	end))
end

local function untrack(anchor: Instance)
	local v = visuals[anchor :: BasePart]
	if v then destroyVisual(v) visuals[anchor :: BasePart] = nil end
end

local function visualFor(part: any): Visual?
	return typeof(part) == "Instance" and visuals[part] or nil
end

local started = false
function M.Start()
	if started then return end
	started = true
	container = Instance.new("Folder")
	container.Name = "FaunaVisuals"
	container.Parent = workspace
	rayParams.FilterDescendantsInstances = { container }
	local fauna = workspace:WaitForChild("Fauna", 30)
	if not fauna then warn("[Fauna] pasta workspace.Fauna não apareceu") return end
	for _, a in fauna:GetChildren() do track(a) end
	fauna.ChildAdded:Connect(track)
	fauna.ChildRemoved:Connect(untrack)
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, d)
		if type(d) ~= "table" then return end
		if kind == "FaunaHit" then
			local v = visualFor(d.Part)
			if v then v.flashUntil = os.clock() + 0.12 end
		elseif kind == "FaunaTransform" then
			if typeof(d.Position) == "Vector3" then
				FX.Burst(d.Position + V(0, 2, 0), Color3.fromRGB(190, 60, 255), (Settings.Values :: any).ReduceFX and 8 or 18, 16)
				FX.Ring(d.Position, Color3.fromRGB(210, 90, 255), 14, 0.6)
			end
		elseif kind == "FaunaHowl" then
			local v = visualFor(d.Part)
			if v then v.howlUntil = os.clock() + 1.2 end
			if typeof(d.Position) == "Vector3" then FX.Ring(d.Position, Color3.fromRGB(170, 70, 230), 24, 0.9) end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local cam = workspace.CurrentCamera.CFrame.Position
		local now = os.clock()
		for anchor, v in visuals do
			if anchor.Parent then
				local ok, err = pcall(animate, v, dt, now, cam)
				if not ok then
					warn("[Fauna] " .. tostring(err))
					untrack(anchor)
				end
			else
				untrack(anchor)
			end
		end
	end)
end

return M
