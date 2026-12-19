--!strict
-- Registro único de RemoteEvents (ReplicatedStorage.Remotes) e do estado global replicado (ReplicatedStorage.GameState).
-- Servidor cria; cliente espera. Cliente NUNCA envia valores de recompensa: só pedidos validados no servidor.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

-- S->C: Notify, Tutorial, SneezeHit, Results, FX, Discovery, Profile, ChoiceOffer
-- C->S: Choice, Settings, TutorialSkip
-- Survival C->S: Craft(recipeId), Build(typeId, pos, rot), Deconstruct(model)
Remotes.Names = {
	"Notify", "Tutorial", "SneezeHit", "Results", "FX", "Discovery", "Profile", "ChoiceOffer",
	"Choice", "Settings", "TutorialSkip",
	"Craft", "Build", "Deconstruct",
	"SelectClass",
	"Ability", "Lore", "Premium", "PremiumBuy",
	-- Diretriz 8.0 (C->S): Team(action, targetUserId), Stash(action, itemId, n)
	"Team", "Stash",
	-- 2026-11-09 (C->S): Defend(action) action = "Dodge" | "BlockStart" | "BlockEnd"
	"Defend",
	-- 2026-11-09 (C->S): Intro("Done") — abertura vista/pulada (marca no perfil)
	"Intro",
	-- RPG 2026-11-09 (C->S): Progression("Buy", nodeId, rankVisto) | Progression("Respec")
	"Progression",
	-- Lobby 2026-11-09: C->S Party(action, arg) action = Create|Join(code)|Invite(userId)|Accept|Decline|Leave|Kick(userId)|Start|Rejoin|Refresh
	--                  S->C Party("State", tabela) | Party("Invite", {From, Code})
	"Party",
	"Cosmetics",
	"Revive",
	"CombatAim",
}

local folder: Folder? = nil

function Remotes.Init()
	assert(RunService:IsServer(), "Remotes.Init só no servidor")
	local f = ReplicatedStorage:FindFirstChild("Remotes") :: Folder?
	if not f then
		local nf = Instance.new("Folder")
		nf.Name = "Remotes"
		nf.Parent = ReplicatedStorage
		f = nf
	end
	assert(f)
	for _, n in Remotes.Names do
		if not f:FindFirstChild(n) then
			local r = Instance.new("RemoteEvent")
			r.Name = n
			r.Parent = f
		end
	end
	folder = f
	if not ReplicatedStorage:FindFirstChild("GameState") then
		local gs = Instance.new("Folder")
		gs.Name = "GameState"
		gs.Parent = ReplicatedStorage
	end
end

function Remotes.Get(name: string): RemoteEvent
	if not folder then
		folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	end
	assert(folder)
	return folder:WaitForChild(name) :: RemoteEvent
end

function Remotes.State(): Folder
	return ReplicatedStorage:WaitForChild("GameState") :: Folder
end

return Remotes
