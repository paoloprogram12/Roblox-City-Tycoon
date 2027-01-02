-- What every NPC wears. The numbers are item ids from the Roblox catalog: open
-- roblox.com/catalog/<id> to see one, and swap the number to change it. NPCs wear them for free.
--   skin           color of the head, arms and legs
--   shirt, pants   classic clothing
--   uniform        plain colors instead: { top, legs }
--   gear           things they wear on top, from server/WorkerGear
--   face           their expression, a name from FACES below
--   size           1 is a grown-up; kids are smaller
--   the rest       Hat, Hair, Face (beards, glasses), Neck, Shoulders, Front, Back, Waist accessories
-- Tenants are listed by kind, then by name: every person in TenantCatalog has their own look.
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

-- The manager at the hiring office.
NPCLooks.HiringManager = {
	skin = DARK, face = "Friendly", shirt = 5857164175, pants = 10573397716, Hair = 13324683117, Face = 16058881593,
}

-- At the paint store.
NPCLooks.PaintSeller = {
	skin = BROWN, face = "BigGrin", uniform = { top = Color3.fromRGB(250, 246, 236), legs = Color3.fromRGB(74, 156, 150) }, Hair = 11417074302,
}

-- Hired workers, by job (see HiringCatalog). Rent collectors wear a blue uniform and carry a bag.
local MAIL = { top = Color3.fromRGB(58, 112, 186), legs = Color3.fromRGB(38, 48, 78) }
NPCLooks.RentCollector = {
	Rosa = { skin = TAN, face = "Cheerful", uniform = MAIL, gear = "Mail", Hair = 12270980095 },
	Tyrell = { skin = DARK, face = "BigGrin", uniform = MAIL, gear = "Mail", Hair = 108135886388668 },
	Mei = { skin = LIGHT, face = "Chill", uniform = MAIL, gear = "Mail", Hair = 16409592170 },
	Omar = { skin = BROWN, face = "Friendly", uniform = MAIL, gear = "Mail", Hair = 76461613235817, Face = 103395143072346 },
	Janelle = { skin = DARK, face = "Laughing", uniform = MAIL, gear = "Mail", Hair = 6983883787 },
	Pete = { skin = LIGHT, face = "Tired", uniform = MAIL, gear = "Mail", Hair = 5163619571, Face = 13597777419 },
	Lupe = { skin = TAN, face = "Smirk", uniform = MAIL, gear = "Mail", Hair = 122117226947549 },
	Hana = { skin = LIGHT, face = "Wink", uniform = MAIL, gear = "Mail", Hair = 120836523862952 },
}

-- Builders wear an orange vest and a hard hat.
local VEST = { top = Color3.fromRGB(238, 122, 44), legs = Color3.fromRGB(58, 78, 112) }
NPCLooks.Builder = {
	Diego = { skin = TAN, face = "BigGrin", uniform = VEST, gear = "Builder", Face = 103395143072346 },
	Bea = { skin = LIGHT, face = "Cheerful", uniform = VEST, gear = "Builder", Hair = 90847158093148 },
	Marcus = { skin = DARK, face = "Friendly", uniform = VEST, gear = "Builder" },
	Ines = { skin = TAN, face = "Smirk", uniform = VEST, gear = "Builder", Hair = 12270980095 },
	Kofi = { skin = DARK, face = "Laughing", uniform = VEST, gear = "Builder", Face = 13597777419 },
	Pam = { skin = DARK, face = "Wink", uniform = VEST, gear = "Builder", Hair = 13324683117 },
	Ravi = { skin = BROWN, face = "Chill", uniform = VEST, gear = "Builder", Face = 96842327519524 },
	Tess = { skin = LIGHT, face = "SquintGrin", uniform = VEST, gear = "Builder", Hair = 122117226947549 },
}

-- Lumberjacks wear a red shirt, jeans and suspenders.
local FLANNEL = { top = Color3.fromRGB(186, 54, 44), legs = Color3.fromRGB(56, 74, 108) }
NPCLooks.Lumberjack = {
	Jack = { skin = LIGHT, face = "BigGrin", uniform = FLANNEL, gear = "Lumberjack", Hat = 16728044187, Face = 134050595089533 },
	Hazel = { skin = TAN, face = "Cheerful", uniform = FLANNEL, gear = "Lumberjack", Hair = 90847158093148 },
	Bjorn = { skin = LIGHT, face = "Stern", uniform = FLANNEL, gear = "Lumberjack", Hat = 74692490588869, Face = 90919239001891 },
	Willow = { skin = BROWN, face = "Chill", uniform = FLANNEL, gear = "Lumberjack", Hair = 120836523862952 },
	Ash = { skin = DARK, face = "Friendly", uniform = FLANNEL, gear = "Lumberjack", Hat = 16728048088, Face = 96842327519524 },
	Olive = { skin = DARK, face = "Laughing", uniform = FLANNEL, gear = "Lumberjack", Hair = 6983883787 },
	Forrest = { skin = TAN, face = "SquintGrin", uniform = FLANNEL, gear = "Lumberjack", Hat = 122618864966877, Face = 103395143072346 },
	Juniper = { skin = LIGHT, face = "Wink", uniform = FLANNEL, gear = "Lumberjack", Hair = 122117226947549 },
}

-- Miners wear a green shirt, brown overalls and a helmet with a lamp.
local OVERALLS = { top = Color3.fromRGB(112, 134, 84), legs = Color3.fromRGB(92, 66, 46) }
NPCLooks.Miner = {
	Rocky = { skin = TAN, face = "Stern", uniform = OVERALLS, gear = "Miner", Face = 96842327519524 },
	Opal = { skin = DARK, face = "Cheerful", uniform = OVERALLS, gear = "Miner", Hair = 13324683117 },
	Flint = { skin = LIGHT, face = "Smirk", uniform = OVERALLS, gear = "Miner", Face = 13597777419 },
	Jade = { skin = LIGHT, face = "Wink", uniform = OVERALLS, gear = "Miner", Hair = 120836523862952 },
	Clay = { skin = BROWN, face = "BigGrin", uniform = OVERALLS, gear = "Miner", Face = 103395143072346 },
	Pearl = { skin = TAN, face = "Chill", uniform = OVERALLS, gear = "Miner", Hair = 122117226947549 },
	Dusty = { skin = DARK, face = "Laughing", uniform = OVERALLS, gear = "Miner", Face = 117521306481515 },
	Gemma = { skin = LIGHT, face = "SquintGrin", uniform = OVERALLS, gear = "Miner", Hair = 90847158093148 },
}

-- The wrecking crew wears black with yellow stripes, a hard hat and goggles.
local WRECKER = { top = Color3.fromRGB(56, 56, 64), legs = Color3.fromRGB(126, 104, 74) }
NPCLooks.WreckingCrew = {
	Bruno = { skin = LIGHT, face = "Stern", uniform = WRECKER, gear = "Wrecker", Face = 96842327519524 },
	Rhonda = { skin = DARK, face = "BigGrin", uniform = WRECKER, gear = "Wrecker", Hair = 13324683117 },
	Tank = { skin = BROWN, face = "Annoyed", uniform = WRECKER, gear = "Wrecker", Face = 103395143072346 },
	Maxine = { skin = LIGHT, face = "Smirk", uniform = WRECKER, gear = "Wrecker", Hair = 90847158093148 },
	Boomer = { skin = TAN, face = "Laughing", uniform = WRECKER, gear = "Wrecker", Face = 117521306481515 },
	Stella = { skin = TAN, face = "Wink", uniform = WRECKER, gear = "Wrecker", Hair = 122117226947549 },
	Dozer = { skin = DARK, face = "Tired", uniform = WRECKER, gear = "Wrecker", Face = 13597777419 },
	Roxy = { skin = BROWN, face = "SquintGrin", uniform = WRECKER, gear = "Wrecker", Hair = 120836523862952 },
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

-- Clean, everyday clothes. Couples and families move in together (see `people` in TenantCatalog).
NPCLooks.Couple = {
	Maya = { skin = TAN, face = "Friendly", shirt = 14003485661, pants = 9311905500, Hair = 120836523862952 },
	Leo = { skin = BROWN, face = "BigGrin", shirt = 398633584, pants = 17003354950, Hair = 76461613235817 },
	Priya = { skin = BROWN, face = "Cheerful", shirt = 5857164175, pants = 10790136648, Hair = 11417074302 },
	Sam = { skin = LIGHT, face = "Chill", shirt = 5082361423, pants = 17163877412, Hair = 5461547469 },
	Grace = { skin = DARK, face = "Laughing", shirt = 8830144841, pants = 16082844372, Hair = 13324683117 },
	Theo = { skin = DARK, face = "Friendly", shirt = 119059450257640, pants = 6397554249, Hair = 15442653160 },
	Nina = { skin = LIGHT, face = "Wink", shirt = 5768490156, pants = 82270379965093, Hair = 16289700027 },
	Zoe = { skin = TAN, face = "Smirk", shirt = 261804219, pants = 3478281621, Hair = 16409592170 },
}

local KID = 0.72
NPCLooks.Family = {
	Dana = { skin = LIGHT, face = "Cheerful", shirt = 7444471847, pants = 10292115504, Hair = 90847158093148 },
	Chris = { skin = LIGHT, face = "Tired", shirt = 398635081, pants = 17163877412, Hair = 124963695222729 },
	Lily = { skin = LIGHT, face = "BigGrin", shirt = 13267347651, pants = 6352189047, Hair = 9031689041, size = KID },
	Ada = { skin = DARK, face = "Friendly", shirt = 5269378961, pants = 9311905500, Hair = 6983883787 },
	Femi = { skin = DARK, face = "Cheerful", shirt = 5411389417, pants = 5346881935, Hair = 123196820777060 },
	Tobi = { skin = DARK, face = "Laughing", shirt = 1119101778, pants = 106615630948107, Hair = 108135886388668, size = KID },
	Elena = { skin = TAN, face = "Friendly", shirt = 132475235303168, pants = 10292115504, Hair = 122117226947549 },
	Marco = { skin = TAN, face = "Chill", shirt = 135967737114109, pants = 16082844372, Hair = 105034447346251 },
	Sofia = { skin = TAN, face = "Cheerful", shirt = 14746688170, pants = 3414987035, Hair = 12270980095, size = KID },
	Mateo = { skin = TAN, face = "Bandaid", shirt = 3168332699, pants = 134270320877477, Hair = 103313504240584, size = KID },
}

-- What the finished model is called in ReplicatedStorage.NPCs.
function NPCLooks.key(kind: string, name: string?): string
	return if name then kind .. "_" .. name else kind
end

return NPCLooks
