-- How the scripts that run a city tell Cities.server what to save, and get it back when a player
-- returns. Each function is filled in by the script named beside it.
local CityState = {}

CityState.tenancyOf = nil :: ((model: Model) -> any)? -- Tenants: who lives there, the mailbox, the sign
CityState.damageOf = nil :: ((model: Model) -> any)? -- Demolition: missing boards, or "gone"
CityState.damage = nil :: ((model: Model, player: Player, saved: any) -> ())? -- Demolition
CityState.loadRoads = nil :: ((plot: Model, saved: { any }) -> ())? -- Roads

CityState.mailboxes = nil :: ((player: Player, plot: Model) -> { any })? -- Tenants: every mailbox on a plot
CityState.collectRent = nil :: ((model: Model) -> number)? -- Tenants: empties one into the owner's cash

CityState.toolModel = nil :: ((id: string) -> Tool)? -- ToolKit: a copy of any tool, for workers

-- Harvest: what a lumberjack does with a tree and its logs. `body` is the worker's.
CityState.harvest = nil :: {
	strike: (owner: Player, plot: Model, target: Model, power: number, body: Model) -> (), -- waits for a tree to land
	pickUp: (owner: Player, part: BasePart, body: Model) -> (),
}?

-- Demolition: how the wrecking crew hits a finished building, one board at a time.
CityState.wreck = nil :: {
	boards: (owner: Player, model: Model) -> { any }, -- still standing: { part, skin }
	hit: (owner: Player, model: Model, part: BasePart, entry: any, body: Model) -> (), -- waits for what falls
}?

-- Everyone's hired workers: Workers uses the list, Cities saves it and puts it back.
CityState.workers = {} :: { [Player]: { any } }

-- Saved tenancies of buildings that were just put back. Tenants picks them up.
CityState.tenancy = {} :: { [Model]: any }

function CityState.wait()
	while not (CityState.tenancyOf and CityState.damageOf and CityState.damage and CityState.loadRoads) do
		task.wait()
	end
end

return CityState
