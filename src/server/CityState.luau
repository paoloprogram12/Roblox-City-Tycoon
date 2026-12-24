-- How the scripts that run a city tell Cities.server what to save, and get it back when a player
-- returns. Each function is filled in by the script named beside it.
local CityState = {}

CityState.tenancyOf = nil :: ((model: Model) -> any)? -- Tenants: who lives there, the mailbox, the sign
CityState.damageOf = nil :: ((model: Model) -> any)? -- Demolition: missing boards, or "gone"
CityState.damage = nil :: ((model: Model, player: Player, saved: any) -> ())? -- Demolition
CityState.loadRoads = nil :: ((plot: Model, saved: { any }) -> ())? -- Roads

-- Saved tenancies of buildings that were just put back. Tenants picks them up.
CityState.tenancy = {} :: { [Model]: any }

function CityState.wait()
	while not (CityState.tenancyOf and CityState.damageOf and CityState.damage and CityState.loadRoads) do
		task.wait()
	end
end

return CityState
