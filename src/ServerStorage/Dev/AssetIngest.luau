--!nonstrict
-- AssetIngest (DEV, só Studio): move meshes gerados (Roblox Studio generate_mesh / Cube) do Workspace para
-- ReplicatedStorage.Assets3D com nomes estáveis. Cada MeshPart guarda o prompt original em atributo.
-- Os MeshIds/TextureIds foram criados pela ferramenta do Studio (não são IDs inventados).
local M = {}
M.MAP = {
	{ "knight longsword", "GuardianSword" }, { "archer longbow weapon", "RangerBow" }, { "open-face helmet", "GuardianHelmetClosed" },
	{ "hero open helmet", "GuardianHelmet" }, { "heater shield", "GuardianShield" }, { "breastplate", "GuardianChest" },
	{ "shoulder pauldron", "GuardianPauldron" }, { "druid walking staff", "DruidStaff" }, { "archer quiver", "RangerQuiver" },
	{ "druid ceremonial mantle", "DruidMantle" }, { "ranger shoulder capelet", "RangerCapelet" }, { "archer robe lower", "RangerSkirt" },
	{ "mystical druid robe", "DruidSkirt" }, { "construction hammer", "EngineerHammer" }, { "inventor tech backpack", "EngineerBackpack" },
	{ "defense turret", "EngineerTurret" }, { "parasite crawler", "Crawler" }, { "spore spitter", "SporeSpitter" },
	{ "root worm", "RootParasite" }, { "parasite queen", "SporeMatriarch" }, { "corrupted glowing purple", "CorruptCrystal" },
	{ "nest pod", "CorruptNest" }, { "parasitic roots spreading", "CorruptRoots" },
}

function M.Add(pattern: string, key: string)
	table.insert(M.MAP, 1, { pattern, key })
end

function M.Run(): { string }
	local RS = game:GetService("ReplicatedStorage")
	local A = RS:FindFirstChild("Assets3D")
	if not A then
		A = Instance.new("Folder")
		A.Name = "Assets3D"
		A.Parent = RS
	end
	local got = {}
	for _, c in workspace:GetChildren() do
		if c:IsA("Model") and c.Name ~= "World" then
			for _, m in M.MAP do
				if c.Name:find(m[1], 1, true) then
					local mp = c:FindFirstChildWhichIsA("MeshPart", true)
					if mp and not A:FindFirstChild(m[2]) then
						mp.Parent = nil
						for _, d in mp:GetChildren() do
							if d:IsA("MeshPart") then d:Destroy() end
						end
						mp.Name = m[2]
						mp.Anchored = true
						mp.CanCollide = false
						mp.CanQuery = false
						mp.CanTouch = false
						mp.Massless = true
						mp.CollisionFidelity = Enum.CollisionFidelity.Box
						mp:SetAttribute("Prompt", c.Name)
						mp:SetAttribute("NativeSize", mp.Size)
						mp.Parent = A
						c:Destroy()
						table.insert(got, m[2])
					end
					break
				end
			end
		end
	end
	return got
end

return M
