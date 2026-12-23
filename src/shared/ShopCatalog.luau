-- What the shop sells, sorted into tabs. The tabs are empty for now: add entries to `items` when
-- there's something to sell (and draw them in client/ShopUI, where the "soon" text is now).
--   icon   a drawing from client/Artwork
--   soon   shown while the tab is empty
local ShopCatalog = {}

ShopCatalog.TABS = {
	{ id = "Build", icon = "Hammer", soon = "Faster tools for putting buildings up", items = {} },
	{ id = "Gather", icon = "Axe", soon = "Better axes and pickaxes for wood and stone", items = {} },
	{ id = "Destroy", icon = "Sledgehammer", soon = "Bigger ways to knock buildings down", items = {} },
	{ id = "Carry", icon = "Wood", soon = "Gear for carrying more pieces at once", items = {} },
	{ id = "Supplies", icon = "Brick", soon = "Extra wood, stone and metal", items = {} },
	{ id = "Extras", icon = "Wrench", soon = "Handy things for your city", items = {} },
}

-- What the vendor says when you walk up.
ShopCatalog.GREETINGS = {
	"Fresh hammers! Slightly used!",
	"Welcome to my stand!",
	"You break it, you build it!",
	"Everything must go! Someday!",
	"Nice plot you've got there.",
	"New stock coming soon!",
}

return ShopCatalog
