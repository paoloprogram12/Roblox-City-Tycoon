-- What the shop sells, sorted into tabs.
--   icon   a drawing from client/Artwork
--   lines  which lines of ToolCatalog are sold here, one level at a time
--   packs  sells packs of materials (ToolCatalog.packs)
local ShopCatalog = {}

ShopCatalog.TABS = {
	{ id = "Build", icon = "Hammer", lines = { "Build" } },
	{ id = "Gather", icon = "Axe", lines = { "Axe", "Pickaxe" } },
	{ id = "Destroy", icon = "Sledgehammer", lines = { "Destroy" } },
	{ id = "Carry", icon = "Wood", lines = { "Carry" } },
	{ id = "Supplies", icon = "Brick", packs = true },
	{ id = "Extras", icon = "Shoes2", lines = { "Shoes" } },
} :: { any }

-- What the vendor says when you walk up.
ShopCatalog.GREETINGS = {
	"Fresh hammers! Slightly used!",
	"Welcome to my stand!",
	"You break it, you build it!",
	"Everything must go! Someday!",
	"Nice plot you've got there.",
	"Upgrade something, I've got bills!",
}

return ShopCatalog
