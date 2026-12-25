-- Paper Plates Options : petite liste de faits sur les donjons et raids, écrite par nous. Que des données.
-- Règles : la clé est le numéro d'instance du jeu, un mob est noté par son numéro de PNJ et son nom anglais (secours).
--   boss   : boss et mobs nommés rares. Toujours gardés, même si une autre source les dit amicaux (ils se fâchent ensuite).
--   caster : élites courantes qui ont de la mana. melee : élites courantes qui n'en ont pas.
--   Un doute sur la mana, le numéro ou le nom = on ne l'écrit pas. Jamais de déduction d'après le nom.
--   area   : numéros de zone (AreaTable) du lieu, pour chercher ses mobs dans une autre base.
local _, O = ...

local Facts = {}
O.Facts = Facts

Facts.dungeons = {
    -- ------------------------------------------------------------ donjons
    [389] = { area = { 2437 },                                                         -- Ragefire Chasm
        boss = { [11517] = "Oggleflint", [11518] = "Jergosh the Invoker", [11519] = "Bazzalan",
            [11520] = "Taragaman the Hungerer" },
        caster = { [11319] = "Ragefire Shaman", [11324] = "Searing Blade Warlock" },
        melee = { [11318] = "Ragefire Trogg", [11323] = "Searing Blade Enforcer" } },
    [43] = { area = { 718 },                                                           -- Wailing Caverns
        boss = { [3653] = "Kresh", [3654] = "Mutanus the Devourer", [3669] = "Lord Cobrahn", [3670] = "Lord Pythas",
            [3671] = "Lady Anacondra", [3673] = "Lord Serpentis", [3674] = "Skum", [5775] = "Verdan the Everliving",
            [5912] = "Deviate Faerie Dragon" },
        caster = { [3840] = "Druid of the Fang" },
        melee = { [3636] = "Deviate Ravager" } },
    [36] = { area = { 1581 },                                                          -- The Deadmines
        boss = { [639] = "Edwin VanCleef", [642] = "Sneed's Shredder", [643] = "Sneed", [644] = "Rhahk'Zor",
            [645] = "Cookie", [646] = "Mr. Smite", [647] = "Captain Greenskin", [1763] = "Gilnid",
            [3586] = "Miner Johnson" },
        caster = { [1729] = "Defias Evoker", [1732] = "Defias Squallshaper", [4418] = "Defias Wizard" },
        melee = { [634] = "Defias Overseer", [636] = "Defias Blackguard", [657] = "Defias Pirate",
            [4417] = "Defias Taskmaster" } },
    [33] = { area = { 209 },                                                           -- Shadowfang Keep
        boss = { [3872] = "Deathsworn Captain", [3886] = "Razorclaw the Butcher", [3887] = "Baron Silverlaine",
            [3914] = "Rethilgore", [3927] = "Wolf Master Nandos", [4274] = "Fenrus the Devourer",
            [4275] = "Archmage Arugal", [4278] = "Commander Springvale", [4279] = "Odo the Blindwatcher" },
        melee = { [3857] = "Shadowfang Glutton", [3859] = "Shadowfang Ragetooth" } },
    [34] = { area = { 717 },                                                           -- The Stockade
        boss = { [1663] = "Dextren Ward", [1666] = "Kam Deepfury", [1696] = "Targorr the Dread", [1716] = "Bazil Thredd",
            [1717] = "Hamhock", [1720] = "Bruegal Ironknuckle" },
        melee = { [1706] = "Defias Prisoner", [1707] = "Defias Captive", [1708] = "Defias Inmate",
            [1711] = "Defias Convict", [1715] = "Defias Insurgent" } },
    [48] = { area = { 719 },                                                           -- Blackfathom Deeps
        boss = { [4829] = "Aku'mai", [4830] = "Old Serra'kis", [4831] = "Lady Sarevess", [4832] = "Twilight Lord Kelris",
            [4887] = "Ghamoo-ra", [6243] = "Gelihast", [12876] = "Baron Aquanis", [12902] = "Lorgus Jett" },
        caster = { [4805] = "Blackfathom Sea Witch", [4809] = "Twilight Acolyte", [4811] = "Twilight Aquamancer",
            [4813] = "Twilight Shadowmage", [4814] = "Twilight Elementalist" },
        melee = { [4807] = "Blackfathom Myrmidon", [4810] = "Twilight Reaver" } },
    [90] = { area = { 721 },                                                           -- Gnomeregan
        boss = { [6228] = "Dark Iron Ambassador", [6229] = "Crowd Pummeler 9-60", [6235] = "Electrocutioner 6000",
            [7079] = "Viscous Fallout", [7361] = "Grubbis", [7800] = "Mekgineer Thermaplugg" },
        melee = { [6206] = "Caverndeep Burrower" } },
    [47] = { area = { 491 },                                                           -- Razorfen Kraul
        boss = { [4420] = "Overlord Ramtusk", [4421] = "Charlga Razorflank", [4422] = "Agathelos the Raging",
            [4424] = "Aggem Thorncurse", [4425] = "Blind Hunter", [4428] = "Death Speaker Jargba",
            [4842] = "Earthcaller Halmgar", [6168] = "Roogug" },
        caster = { [4440] = "Razorfen Totemic", [4516] = "Death's Head Adept", [4517] = "Death's Head Priest",
            [4518] = "Death's Head Sage", [4519] = "Death's Head Seer", [4520] = "Razorfen Geomancer",
            [4522] = "Razorfen Dustweaver", [4525] = "Razorfen Earthbreaker" },
        melee = { [4435] = "Razorfen Warrior", [4436] = "Razorfen Quilguard", [4442] = "Razorfen Defender" } },
    [189] = { area = { 796 },                                                          -- Scarlet Monastery
        boss = { [3974] = "Houndmaster Loksey", [3975] = "Herod", [3976] = "Scarlet Commander Mograine",
            [3977] = "High Inquisitor Whitemane", [3983] = "Interrogator Vishas", [4542] = "High Inquisitor Fairbanks",
            [4543] = "Bloodmage Thalnos", [6487] = "Arcanist Doan", [6488] = "Fallen Champion", [6489] = "Ironspine",
            [6490] = "Azshir the Sleepless" },
        caster = { [4289] = "Scarlet Evoker", [4291] = "Scarlet Diviner", [4294] = "Scarlet Sorcerer",
            [4296] = "Scarlet Adept", [4297] = "Scarlet Conjuror", [4299] = "Scarlet Chaplain", [4300] = "Scarlet Wizard",
            [4303] = "Scarlet Abbot" },
        melee = { [4286] = "Scarlet Soldier", [4290] = "Scarlet Guardsman", [4295] = "Scarlet Myrmidon",
            [4301] = "Scarlet Centurion" } },
    [129] = { area = { 722 },                                                          -- Razorfen Downs
        boss = { [7354] = "Ragglesnout", [7355] = "Tuten'kash", [7356] = "Plaguemaw the Rotting",
            [7357] = "Mordresh Fire Eye", [7358] = "Amnennar the Coldbringer", [8567] = "Glutton" },
        caster = { [7335] = "Death's Head Geomancer", [7337] = "Death's Head Necromancer", [7341] = "Skeletal Frostweaver",
            [7342] = "Skeletal Summoner" },
        melee = { [7345] = "Splinterbone Captain", [7348] = "Thorn Eater Ghoul" } },
    [70] = { area = { 1337 },                                                          -- Uldaman
        boss = { [2748] = "Archaedas", [4854] = "Grimlok", [6906] = "Baelog", [6907] = "Eric \"The Swift\"",
            [6908] = "Olaf", [6910] = "Revelosh", [7023] = "Obsidian Sentinel", [7206] = "Ancient Stone Keeper",
            [7228] = "Ironaya", [7291] = "Galgann Firehammer" },
        caster = { [4848] = "Shadowforge Darkcaster", [4852] = "Stonevault Oracle", [4853] = "Stonevault Geomancer" },
        melee = { [4855] = "Stonevault Brawler" } },
    [209] = { area = { 1176 },                                                         -- Zul'Farrak
        boss = { [7267] = "Chief Ukorz Sandscalp", [7271] = "Witch Doctor Zum'rah", [7272] = "Theka the Martyr",
            [7273] = "Gahz'rilla", [7275] = "Shadowpriest Sezz'ziz", [7795] = "Hydromancer Velratha",
            [7796] = "Nekrum Gutchewer", [7797] = "Ruuzlu", [8127] = "Antu'sul", [10080] = "Sandarr Dunereaver",
            [10081] = "Dustwraith", [10082] = "Zerillis" },
        caster = { [5648] = "Sandfury Shadowcaster", [5650] = "Sandfury Witch Doctor" },
        melee = { [7274] = "Sandfury Executioner" } },
    [349] = { area = { 2100 },                                                         -- Maraudon
        boss = { [12201] = "Princess Theradras", [12203] = "Landslide", [12225] = "Celebras the Cursed",
            [12236] = "Lord Vyletongue", [12237] = "Meshlok the Harvester", [12258] = "Razorlash", [13282] = "Noxxion",
            [13596] = "Rotgrip", [13601] = "Tinkerer Gizlock" } },
    [109] = { area = { 1477 },                                                         -- Temple of Atal'Hakkar
        boss = { [5708] = "Spawn of Hakkar", [5709] = "Shade of Eranikus", [5710] = "Jammal'an the Prophet",
            [5711] = "Ogom the Wretched", [5712] = "Zolo", [5713] = "Gasher", [5714] = "Loro", [5715] = "Hukku",
            [5716] = "Zul'Lor", [5717] = "Mijan", [5719] = "Morphaz", [5720] = "Weaver", [5721] = "Dreamscythe",
            [5722] = "Hazzas", [8443] = "Avatar of Hakkar", [8580] = "Atal'alarion" },
        caster = { [5259] = "Atal'ai Witch Doctor", [5269] = "Atal'ai Priest", [5273] = "Atal'ai High Priest" },
        melee = { [5256] = "Atal'ai Warrior" } },
    [230] = { area = { 1584, 1585 },                                                   -- Blackrock Depths
        boss = { [8923] = "Panzor the Invincible", [8929] = "Princess Moira Bronzebeard", [8983] = "Golem Lord Argelmach",
            [9016] = "Bael'Gar", [9017] = "Lord Incendius", [9018] = "High Interrogator Gerstahn",
            [9019] = "Emperor Dagran Thaurissan", [9024] = "Pyromancer Loregrain", [9025] = "Lord Roccor",
            [9027] = "Gorosh the Dervish", [9028] = "Grizzle", [9029] = "Eviscerator", [9030] = "Ok'thor the Breaker",
            [9031] = "Anub'shiah", [9032] = "Hedrum the Creeper", [9033] = "General Angerforge", [9034] = "Hate'rel",
            [9035] = "Anger'rel", [9036] = "Vile'rel", [9037] = "Gloom'rel", [9038] = "Seeth'rel", [9039] = "Doom'rel",
            [9040] = "Dope'rel", [9041] = "Warder Stilgiss", [9042] = "Verek", [9056] = "Fineous Darkvire",
            [9156] = "Ambassador Flamelash", [9319] = "Houndmaster Grebmar", [9476] = "Watchman Doomgrip",
            [9499] = "Plugger Spazzring", [9502] = "Phalanx", [9537] = "Hurley Blackbreath", [9543] = "Ribbly Screwspigot",
            [9938] = "Magmus" },
        caster = { [8894] = "Anvilrage Medic" },
        melee = { [8891] = "Anvilrage Guardsman", [8892] = "Anvilrage Footman", [8893] = "Anvilrage Soldier" } },
    [229] = { area = { 1583 },                                                         -- Blackrock Spire (bas et haut)
        boss = { [9196] = "Highlord Omokk", [9217] = "Spirestone Lord Magus", [9218] = "Spirestone Battle Lord",
            [9219] = "Spirestone Butcher", [9236] = "Shadow Hunter Vosh'gajin", [9237] = "War Master Voone",
            [9568] = "Overlord Wyrmthalak", [9596] = "Bannok Grimaxe", [9718] = "Ghok Bashguud",
            [9736] = "Quartermaster Zigris", [9816] = "Pyroguard Emberseer", [10220] = "Halycon",
            [10264] = "Solakar Flamewreath", [10268] = "Gizrul the Slavener", [10339] = "Gyth",
            [10363] = "General Drakkisath", [10376] = "Crystal Fang", [10429] = "Warchief Rend Blackhand",
            [10430] = "The Beast", [10509] = "Jed Runewatcher", [10584] = "Urok Doomhowl", [10596] = "Mother Smolderweb",
            [10899] = "Goraluk Anvilcrack", [16042] = "Lord Valthalak", [16080] = "Mor Grayhoof" },
        caster = { [9098] = "Scarshield Spellbinder", [9197] = "Spirestone Battle Mage", [9198] = "Spirestone Mystic",
            [9201] = "Spirestone Ogre Magus", [9239] = "Smolderthorn Mystic", [9240] = "Smolderthorn Shadow Priest",
            [9257] = "Scarshield Warlock", [9261] = "Firebrand Darkweaver", [9262] = "Firebrand Invoker",
            [9263] = "Firebrand Dreadweaver", [9264] = "Firebrand Pyromancer", [9266] = "Smolderthorn Witch Doctor",
            [9269] = "Smolderthorn Seer", [9693] = "Bloodaxe Evoker", [9717] = "Bloodaxe Summoner",
            [9817] = "Blackhand Dreadweaver", [9818] = "Blackhand Summoner" },
        melee = { [9097] = "Scarshield Legionnaire", [9199] = "Spirestone Enforcer", [9200] = "Spirestone Reaver",
            [9259] = "Firebrand Grunt", [9260] = "Firebrand Legionnaire", [9267] = "Smolderthorn Axe Thrower",
            [9268] = "Smolderthorn Berserker", [9583] = "Bloodaxe Veteran", [9692] = "Bloodaxe Raider",
            [9716] = "Bloodaxe Warmonger", [9819] = "Blackhand Veteran", [10317] = "Blackhand Elite" } },
    [429] = { area = { 2557, 10022, 10023, 10024, 10025, 10026, 10027 },               -- Dire Maul (ses trois ailes)
        boss = { [11467] = "Tsu'zee", [11486] = "Prince Tortheldrin", [11487] = "Magister Kalendris",
            [11488] = "Illyanna Ravenoak", [11489] = "Tendris Warpwood", [11490] = "Zevrim Thornhoof",
            [11492] = "Alzzin the Wildshaper", [11496] = "Immol'thar", [11501] = "King Gordok", [13280] = "Hydrospawn",
            [14321] = "Guard Fengus", [14322] = "Stomper Kreeg", [14323] = "Guard Slip'kik",
            [14324] = "Cho'Rush the Observer", [14325] = "Captain Kromcrush", [14326] = "Guard Mol'dar",
            [14327] = "Lethtendris", [14349] = "Pimgib", [14354] = "Pusillin", [14506] = "Lord Hel'nurath",
            [16097] = "Isalien" },
        caster = { [11444] = "Gordok Mage-Lord", [11448] = "Gordok Warlock", [11457] = "Wildspawn Hellcaller",
            [11470] = "Eldreth Sorcerer" },
        melee = { [11441] = "Gordok Brute", [11450] = "Gordok Reaver", [11452] = "Wildspawn Rogue" } },
    [289] = { area = { 2057 },                                                         -- Scholomance
        boss = { [1853] = "Darkmaster Gandling", [10432] = "Vectus", [10433] = "Marduk Blackpool",
            [10502] = "Lady Illucia Barov", [10503] = "Jandice Barov", [10504] = "Lord Alexei Barov",
            [10505] = "Instructor Malicia", [10506] = "Kirtonos the Herald", [10507] = "The Ravenian",
            [10508] = "Ras Frostwhisper", [10901] = "Lorekeeper Polkelt", [11261] = "Doctor Theolen Krastinov",
            [11622] = "Rattlegore", [14516] = "Death Knight Darkreaver", [14861] = "Blood Steward of Kirtonos",
            [16118] = "Kormok" },
        caster = { [10469] = "Scholomance Adept", [10470] = "Scholomance Neophyte", [10471] = "Scholomance Acolyte",
            [10472] = "Scholomance Occultist", [10476] = "Scholomance Necrolyte", [10477] = "Scholomance Necromancer",
            [11582] = "Scholomance Dark Summoner" },
        melee = { [10478] = "Splintered Skeleton", [10486] = "Risen Warrior", [10495] = "Diseased Ghoul" } },
    [329] = { area = { 2017 },                                                         -- Stratholme
        boss = { [10393] = "Skul", [10435] = "Magistrate Barthilas", [10436] = "Baroness Anastari", [10437] = "Nerub'enkan",
            [10438] = "Maleki the Pallid", [10439] = "Ramstein the Gorger", [10440] = "Baron Rivendare",
            [10516] = "The Unforgiven", [10558] = "Hearthsinger Forresten", [10808] = "Timmy the Cruel",
            [10809] = "Stonespine", [10811] = "Archivist Galford", [10812] = "Grand Crusader Dathrohan",
            [10813] = "Balnazzar", [10997] = "Cannon Master Willey", [11032] = "Malor the Zealous", [11058] = "Ezra Grimm",
            [11120] = "Crimson Hammersmith", [11121] = "Black Guard Swordsmith", [11143] = "Postmaster Malown",
            [16101] = "Jarien", [16102] = "Sothos" },
        caster = { [10398] = "Thuzadin Shadowcaster", [10400] = "Thuzadin Necromancer", [10419] = "Crimson Conjuror",
            [10420] = "Crimson Initiate", [10422] = "Crimson Sorcerer", [10423] = "Crimson Priest",
            [10425] = "Crimson Battle Mage", [10426] = "Crimson Inquisitor" },
        melee = { [10405] = "Plague Ghoul", [10406] = "Ghoul Ravener", [10407] = "Fleshflayer Ghoul",
            [10414] = "Patchwork Horror", [10418] = "Crimson Guardsman" } },

    -- ------------------------------------------------------------ raids : les boss seulement
    [249] = { area = { 2159 },                                                         -- Onyxia's Lair
        boss = { [10184] = "Onyxia" } },
    [409] = { area = { 2717 },                                                         -- Molten Core
        boss = { [11502] = "Ragnaros", [11982] = "Magmadar", [11988] = "Golemagg the Incinerator",
            [12018] = "Majordomo Executus", [12056] = "Baron Geddon", [12057] = "Garr", [12098] = "Sulfuron Harbinger",
            [12118] = "Lucifron", [12259] = "Gehennas", [12264] = "Shazzrah" } },
    [469] = { area = { 2677 },                                                         -- Blackwing Lair
        boss = { [11583] = "Nefarian", [11981] = "Flamegor", [11983] = "Firemaw", [12017] = "Broodlord Lashlayer",
            [12435] = "Razorgore the Untamed", [13020] = "Vaelastrasz the Corrupt", [14020] = "Chromaggus",
            [14601] = "Ebonroc" } },
    [309] = { area = { 1977 },                                                         -- Zul'Gurub
        boss = { [11380] = "Jin'do the Hexxer", [11382] = "Bloodlord Mandokir", [14507] = "High Priest Venoxis",
            [14509] = "High Priest Thekal", [14510] = "High Priestess Mar'li", [14515] = "High Priestess Arlokk",
            [14517] = "High Priestess Jeklik", [14834] = "Hakkar", [15082] = "Gri'lek", [15083] = "Hazza'rah",
            [15084] = "Renataki", [15085] = "Wushoolay", [15114] = "Gahz'ranka" } },
    [509] = { area = { 3429 },                                                         -- Ruins of Ahn'Qiraj
        boss = { [15339] = "Ossirian the Unscarred", [15340] = "Moam", [15341] = "General Rajaxx", [15348] = "Kurinnaxx",
            [15369] = "Ayamiss the Hunter", [15370] = "Buru the Gorger" } },
    [531] = { area = { 3428 },                                                         -- Temple of Ahn'Qiraj
        boss = { [15263] = "The Prophet Skeram", [15275] = "Emperor Vek'nilash", [15276] = "Emperor Vek'lor",
            [15299] = "Viscidus", [15509] = "Princess Huhuran", [15510] = "Fankriss the Unyielding", [15511] = "Lord Kri",
            [15516] = "Battleguard Sartura", [15517] = "Ouro", [15543] = "Princess Yauj", [15544] = "Vem",
            [15589] = "Eye of C'Thun", [15727] = "C'Thun" } },
    [533] = { area = { 3456 },                                                         -- Naxxramas
        boss = { [15928] = "Thaddius", [15929] = "Stalagg", [15930] = "Feugen", [15931] = "Grobbulus", [15932] = "Gluth",
            [15936] = "Heigan the Unclean", [15952] = "Maexxna", [15953] = "Grand Widow Faerlina",
            [15954] = "Noth the Plaguebringer", [15956] = "Anub'Rekhan", [15989] = "Sapphiron", [15990] = "Kel'Thuzad",
            [16011] = "Loatheb", [16028] = "Patchwerk", [16060] = "Gothik the Harvester", [16061] = "Instructor Razuvious",
            [16062] = "Highlord Mograine", [16063] = "Sir Zeliek", [16064] = "Thane Korth'azz",
            [16065] = "Lady Blaumeux" } },
}

-- Carte du monde (uiMapID) -> numéro de zone
Facts.zones = {
    -- Kalimdor
    [1411] = 14, [1412] = 215, [1413] = 17, [1438] = 141, [1439] = 148, [1440] = 331, [1441] = 400, [1442] = 406, [1443] = 405,
    [1444] = 357, [1445] = 15, [1446] = 440, [1447] = 16, [1448] = 361, [1449] = 490, [1450] = 493, [1451] = 1377, [1452] = 618,
    -- Royaumes de l'Est
    [1416] = 36, [1417] = 45, [1418] = 3, [1419] = 4, [1420] = 85, [1421] = 130, [1422] = 28, [1423] = 139, [1424] = 267,
    [1425] = 47, [1426] = 1, [1427] = 51, [1428] = 46, [1429] = 12, [1430] = 41, [1431] = 10, [1432] = 38, [1433] = 44,
    [1434] = 33, [1435] = 8, [1436] = 40, [1437] = 11,
    -- Capitales
    [1453] = 1519, [1454] = 1637, [1455] = 1537, [1456] = 1638, [1457] = 1657, [1458] = 1497,
    -- Zones propres à Forever
    [2482] = 616, [2521] = 16593, [2524] = 16606, [2548] = 16591, [2652] = 16651,
}
