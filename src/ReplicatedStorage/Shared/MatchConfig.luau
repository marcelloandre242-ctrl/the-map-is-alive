--!strict
-- One place currently exists. Public = lobby; reserved = gameplay.
-- For two places, copy the original map to a gameplay place in THIS experience,
-- then change Maps.Giant.PlaceId in BOTH places. Never put an invented ID here.
return {
	Enabled = true,
	LobbyPlaceId = 96748601975015,
	Maps = { Giant = { PlaceId = 96748601975015, Name = "THE LIVING GIANT" } },
	DefaultMap = "Giant",
	StudioRole = "Gameplay", -- "Gameplay" previews the original map locally; no cloud authorization in Studio.
	MaxPlayers = 4,
	PollInterval = 0.15,
	ZoneRadius = 7.4,
	ZoneHeight = 7,
	LobbyOrigin = Vector3.new(0, 1800, 0),
	SessionMap = "TMIA_MatchSessions_v2",
	AdmissionWindow = 120,
	RecordTTL = 21600,
	TeleportTimeout = 45,
	MaxAttempts = 3,
	Modes = {
		{ Name = "SOLO", Capacity = 1, Countdown = 5, Color = Color3.fromRGB(83, 177, 255), Offset = Vector3.new(-27, 0, -17) },
		{ Name = "DUO", Capacity = 2, Countdown = 10, Color = Color3.fromRGB(92, 232, 164), Offset = Vector3.new(-10, 0, -33) },
		{ Name = "TRIO", Capacity = 3, Countdown = 10, Color = Color3.fromRGB(183, 132, 255), Offset = Vector3.new(14, 0, -32) },
		{ Name = "SQUAD", Capacity = 4, Countdown = 10, Color = Color3.fromRGB(255, 207, 98), Offset = Vector3.new(31, 0, -13) },
	},
}

