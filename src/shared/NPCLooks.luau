-- What every NPC wears. The numbers are item ids from the Roblox catalog: open
-- roblox.com/catalog/<id> to see one, and swap the number to change it. NPCs wear them for free.
--   skin           color of the head, arms and legs
--   shirt, pants   classic clothing
--   face           their expression, a name from FACES below
--   the rest       Hat, Hair, Face (beards, glasses), Neck, Shoulders, Front, Back, Waist accessories
-- Tenants are listed by kind, then by name: every name in TenantCatalog has its own look.
-- Anyone missing here (or whose items are gone from the catalog) shows up as a yellow noob.
local LIGHT, TAN = Color3.fromRGB(234, 184, 146), Color3.fromRGB(204, 142, 105)
local BROWN, DARK = Color3.fromRGB(175, 127, 92), Color3.fromRGB(105, 64, 40)

local NPCLooks = {}

-- Roblox's classic faces. These are picture ids; the catalog search doesn't list them any more.
NPCLooks.FACES = {
	Cheerful = 25321744, BigGrin = 33321688, Friendly = 616394568, SquintGrin = 26424652, Laughing = 32058103,
	Chill = 7074749, Smirk = 7074780, Wink = 22828283, Bandaid = 20418584, Singing = 66329905, Whistling = 22877631,
	Stare = 8560915, Stern = 21311520, Annoyed = 20418518, Skeptical = 31117192, Bored = 66329524,
	Nervous = 23219775, SadEyes = 629933140, Anguished = 8560912, Yawning = 20010294, Tired = 15637705,
}

-- Green plaid shirt, brown work apron, grey hair and a mustache.
NPCLooks.Vendor = {
	skin = LIGHT, face = "Cheerful", shirt = 16280993552, pants = 95922565018573,
	Front = 140313233159752, Hair = 81053574391534, Face = 103395143072346,
}

-- Worn-out clothes, warm hats and scarves.
NPCLooks.Drifter = {
	Earl = { skin = LIGHT, face = "Nervous", shirt = 15781447471, pants = 3076821914, Hat = 74692490588869, Face = 90919239001891 },
	Gus = { skin = TAN, face = "Skeptical", shirt = 9103800197, pants = 11372486912, Hat = 16728048088, Face = 117521306481515, Neck = 113615007749147 },
	Otis = { skin = BROWN, face = "Yawning", shirt = 10658460405, pants = 14021050974, Hat = 74692490588869, Face = 96842327519524, Neck = 80145642139840 },
	Walt = { skin = DARK, face = "SadEyes", shirt = 81980719989185, pants = 130659598028985, Hat = 16728044187, Face = 134050595089533, Back = 85250984805885 },
	Rosie = { skin = TAN, face = "Chill", shirt = 127824947394791, pants = 850316677, Hair = 13515119525, Neck = 80145642139840, Back = 90715712857498 },
}

-- Each has an instrument on their back.
NPCLooks.Musician = {
	Benny = { skin = DARK, face = "Wink", shirt = 6204422783, pants = 1550706173, Hat = 14012017490, Back = 13503210265 },
	Ruby = { skin = DARK, face = "Laughing", shirt = 16407537174, pants = 877319996, Hair = 112586356873829, Back = 13775556673 },
	Stevie = { skin = BROWN, face = "Singing", shirt = 3434356197, pants = 17082847232, Hat = 6377276400, Back = 13775556673, Neck = 12762004743 },
	Lou = { skin = TAN, face = "BigGrin", shirt = 8770969009, pants = 17082847232, Hat = 133691669884709, Back = 13503210265, Face = 103395143072346 },
	Frankie = { skin = DARK, face = "Smirk", shirt = 5374474826, pants = 1550706173, Hair = 15563758601, Back = 16629423010, Face = 16058881593 },
}

-- Overalls or flannel, and always a tool belt.
NPCLooks.Handyman = {
	Hank = { skin = LIGHT, face = "Friendly", shirt = 96770470910747, pants = 101019795625995, Hat = 122618864966877, Waist = 14986285452 },
	Bob = { skin = TAN, face = "Stern", shirt = 118891778121701, pants = 95922565018573, Hat = 11844853, Waist = 14449406347, Face = 96842327519524 },
	Dale = { skin = BROWN, face = "Skeptical", shirt = 16280998807, pants = 101019795625995, Hat = 90482090587085, Waist = 130338349198580, Face = 103395143072346 },
	Rick = { skin = DARK, face = "Bandaid", shirt = 10822764215, pants = 10822790139, Hat = 138871126861460, Waist = 14986285452 },
	Tony = { skin = LIGHT, face = "SquintGrin", shirt = 16280993552, pants = 101019795625995, Hair = 5163619571, Waist = 14449406347, Face = 13597777419 },
}

-- What the finished model is called in ReplicatedStorage.NPCs.
function NPCLooks.key(kind: string, name: string?): string
	return if name then kind .. "_" .. name else kind
end

return NPCLooks
