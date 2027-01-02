-- French (frFR) locale pack for Trashed! Combat Analysis.
-- Pure data: registers localized aliases, patterns, and encounter names against
-- numeric Map.dbc / NPC / Spell IDs defined in Trashed/Locale.lua.
-- To add another language (deDE, esES, ruRU, ...), copy this file and list it in Trashed.toc.
local _, ns = ...
if not ns or not ns.active or not ns.Locale then return end

ns.Locale.Register("frFR", {
    articles = { "les ", "la ", "le ", "l'" },
    conjunctions = { " et " },
    unknownSentinels = { "inconnu", "entite inconnue" },
    dummies = {
        "Mannequin d'entraînement",
        "Mannequin d'entrainement",
        "Cible factice",
        "Mannequin d'exercice",
        "mannequin cible",
        "mannequin de combat",
    },
    spiritWolves = { "esprit du loup", "loup esprit", "esprits du loup" },
    emergencyExit = { "sortie d'urgence" },
    imbues = {
        { pat = "furie%-des%-vents", canon = "Windfury Weapon" },
        { pat = "langue de feu", canon = "Flametongue Weapon" },
        { pat = "arme de givre", canon = "Frostbrand Weapon" },
        { pat = "viveterre", canon = "Earthliving Weapon" },
        { pat = "croque%-roc", canon = "Rockbiter Weapon" },
        { pat = "poison mortel", canon = "Deadly Poison" },
        { pat = "poison instantan", canon = "Instant Poison" },
        { pat = "poison douloureux", canon = "Wound Poison" },
        { pat = "poison affaiblissant", canon = "Crippling Poison" },
        { pat = "poison de distraction mentale", canon = "Mind-numbing Poison" },
        { pat = "poison anesth", canon = "Anesthetic Poison" },
        { pat = "pierre à aiguiser", canon = "Sharpening Stone" },
        { pat = "pierre à équilibrer", canon = "Weightstone" },
        { pat = "huile de sorcier", canon = "Wizard Oil" },
        { pat = "huile de mana", canon = "Mana Oil" },
    },
    itemSkipPrefixes = {
        "^equipe%s*:",
        "^utiliser%s*:",
        "^set%s*:",
        "^ensemble%s*:",
        "^chance de toucher%s*:",
        "^chances quand vous touchez%s*:",
        "^benefice de sertissage%s*:",
        "^bonus de sertissage%s*:",
        "^durabilite",
    },
    shields = {
        ["mot de pouvoir : barriere"] = { prio = 3, dur = 10 },
        ["gardien de l'ame"] = { prio = 3, dur = 30 },
        ["garde de l'ame"] = { prio = 3, dur = 30 },
        ["peau durcie"] = { prio = 3, dur = 10 },
        ["protection des anciens rois"] = { prio = 2, dur = 15 },
        ["benediction des anciens rois"] = { prio = 2, dur = 15 },
    },
    tooltipTags = { "tourmente", "magie", "malediction", "maladie", "poison" },
    tooltipNoise = {
        "^rang %d+$",
        "^%d[%d%., ]*seconde?s?%s+restante?s?$",
        "^%d[%d%., ]*minute?s?%s+restante?s?$",
        "^%d[%d%., ]*heure?s?%s+restante?s?$",
        "^%d[%d%., ]*jour?s?%s+restants?$",
        "^%d[%d%., ]*[smhj]%s+restante?s?$",
        "^%d[%d%., ]*[smhj]%s+restants?$",
        "^%d[%d%., ]*min%.?%s+restante?s?$",
        "^%d[%d%., ]*sec%.?%s+restante?s?$",
        "^instantane$",
        "^incantation immediate$",
        "^passif$",
        "^passive$",
        "^canalise$",
        "^allonge$",
        "^portee de melee$",
        "^portee de %d[%d%.,%- ]*m$",
        "^portee%s*:%s*%d[%d%.,%- ]*m$",
        "^%d[%d%.,%- ]*m de portee$",
        "^%d[%d%., ]*s%s+d'incantation$",
        "^%d[%d%., ]*sec%.?%s+d'incantation$",
        "^%d[%d%., ]*min%.?%s+d'incantation$",
        "^incantation%s*:%s*%d",
        "^%d[%d%., ]*[%a%.]+%s+de recharge$",
        "^recharge%s*:%s*%d",
        "^%d[%d%., ]*%%?%s*du%s+mana de base$",
        "^%d[%d%., ]*%%?%s*de%s+mana de base$",
        "^%d[%d%., ]*%%?%s*d?[eu']?%s*mana$",
        "^%d[%d%., ]*%s+energie$",
        "^%d[%d%., ]*%s+rage$",
        "^%d[%d%., ]*%s+puissance runique$",
    },
    tooltipSpellOnlyNoise = {
        "^%d[%d%.,%- ]*m$",
    },
    tooltipUnitNoise = {
        "^%d[%d%., ]*[smhdj]%s*$",
        "^%d[%d%., ]*min%.?%s*$",
        "^%d[%d%., ]*sec%.?%s*$",
        "^%d[%d%., ]*min%.?%s+%d[%d%., ]*s%s*$",
        "^%d[%d%., ]*h%s+%d[%d%., ]*min%.?%s*$",
    },
    maps = {
        [33] = { "Donjon d'Ombrecroc" }, -- Shadowfang Keep
        [34] = { "La Prison", "Prison de Hurlevent", "La prison de Hurlevent" }, -- The Stockade
        [36] = { "Les Mortemines", "Mortemines" }, -- The Deadmines
        [43] = { "Cavernes des lamentations" }, -- Wailing Caverns
        [47] = { "Kraal de Tranchebauge" }, -- Razorfen Kraul
        [48] = { "Profondeurs de Brassenoire" }, -- Blackfathom Deeps
        [70] = { "Uldaman" }, -- Uldaman
        [90] = { "Gnomeregan" }, -- Gnomeregan
        [109] = { "Le temple d'Atal'Hakkar", "Temple d'Atal'Hakkar", "Le temple englouti", "Temple englouti" }, -- The Temple of Atal'Hakkar
        [129] = { "Souilles de Tranchebauge" }, -- Razorfen Downs
        [189] = { "Monastère écarlate", "Le monastère écarlate", "Monastère écarlate : Cimetière", "Monastère écarlate : Bibliothèque", "Monastère écarlate : Armurerie", "Monastère écarlate : Cathédrale" }, -- Scarlet Monastery
        [209] = { "Zul'Farrak" }, -- Zul'Farrak
        [229] = { "Pic Blackrock", "Pic Rochenoire", "Bas du pic Blackrock", "Sommet du pic Blackrock" }, -- Blackrock Spire
        [230] = { "Profondeurs de Blackrock", "Profondeurs de Rochenoire" }, -- Blackrock Depths
        [249] = { "Repaire d'Onyxia", "Le repaire d'Onyxia" }, -- Onyxia's Lair
        [269] = { "Le Noir Marais", "Noir Marais", "Ouverture de la Porte des ténèbres" }, -- The Black Morass
        [289] = { "Scholomance" }, -- Scholomance
        [309] = { "Zul'Gurub" }, -- Zul'Gurub
        [329] = { "Stratholme" }, -- Stratholme
        [349] = { "Maraudon" }, -- Maraudon
        [389] = { "Gouffre de Ragefeu", "Le Gouffre de Ragefeu" }, -- Ragefire Chasm
        [409] = { "Cœur du Magma" }, -- Molten Core
        [429] = { "Hache-tripes", "Hache-tripes : Est", "Hache-tripes : Ouest", "Hache-tripes : Nord" }, -- Dire Maul
        [469] = { "Repaire de l'Aile noire" }, -- Blackwing Lair
        [509] = { "Ruines d'Ahn'Qiraj" }, -- Ruins of Ahn'Qiraj
        [531] = { "Temple d'Ahn'Qiraj", "Ahn'Qiraj" }, -- Temple of Ahn'Qiraj
        [532] = { "Karazhan" }, -- Karazhan
        [533] = { "Naxxramas" }, -- Naxxramas
        [534] = { "Sommet d'Hyjal", "La bataille du mont Hyjal", "Mont Hyjal" }, -- Hyjal Summit
        [540] = { "Les Salles brisées", "Salles brisées", "Citadelle des Flammes infernales : Les Salles brisées" }, -- The Shattered Halls
        [542] = { "La Fournaise du sang", "Fournaise du sang", "Citadelle des Flammes infernales : La Fournaise du sang" }, -- The Blood Furnace
        [543] = { "Remparts des Flammes infernales", "Citadelle des Flammes infernales : Remparts des Flammes infernales" }, -- Hellfire Ramparts
        [544] = { "Le repaire de Magtheridon", "Repaire de Magtheridon" }, -- Magtheridon's Lair
        [545] = { "Le Caveau de la vapeur", "Caveau de la vapeur", "Réservoir de Glissecroc : Le Caveau de la vapeur" }, -- The Steamvault
        [546] = { "La Basse-tourbière", "Basse-tourbière", "Réservoir de Glissecroc : La Basse-tourbière" }, -- The Underbog
        [547] = { "Les enclos aux esclaves", "Enclos aux esclaves", "Réservoir de Glissecroc : Les enclos aux esclaves" }, -- The Slave Pens
        [548] = { "Caverne du sanctuaire du Serpent", "Réservoir de Glissecroc : Caverne du sanctuaire du Serpent" }, -- Serpentshrine Cavern
        [550] = { "Donjon de la Tempête", "L'Œil", "Donjon de la Tempête : L'Œil" }, -- Tempest Keep
        [552] = { "L'Arcatraz", "Arcatraz", "Donjon de la Tempête : L'Arcatraz" }, -- The Arcatraz
        [553] = { "La Botanica", "Botanica", "Donjon de la Tempête : La Botanica" }, -- The Botanica
        [554] = { "Le Méchanar", "Méchanar", "Donjon de la Tempête : Le Méchanar" }, -- The Mechanar
        [555] = { "Labyrinthe des ombres", "Le Labyrinthe des ombres", "Auchindoun : Labyrinthe des ombres" }, -- Shadow Labyrinth
        [556] = { "Salles des Sethekk", "Les salles des Sethekk", "Auchindoun : Salles des Sethekk" }, -- Sethekk Halls
        [557] = { "Tombes-mana", "Auchindoun : Tombes-mana" }, -- Mana-Tombs
        [558] = { "Cryptes Auchenaï", "Auchindoun : Cryptes Auchenaï" }, -- Auchenai Crypts
        [560] = { "Contreforts de Hautebrande d'antan", "Les contreforts de Hautebrande d'antan", "L'évasion de Fort-de-Durn" }, -- Old Hillsbrad Foothills
        [564] = { "Temple noir", "Le Temple noir" }, -- Black Temple
        [565] = { "Repaire de Gruul", "Le repaire de Gruul" }, -- Gruul's Lair
        [568] = { "Zul'Aman" }, -- Zul'Aman
        [574] = { "Donjon d'Utgarde" }, -- Utgarde Keep
        [575] = { "Cime d'Utgarde", "La cime d'Utgarde" }, -- Utgarde Pinnacle
        [576] = { "Le Nexus", "Nexus" }, -- The Nexus
        [578] = { "L'Oculus", "Oculus" }, -- The Oculus
        [580] = { "Plateau du Puits de soleil", "Le plateau du Puits de soleil" }, -- Sunwell Plateau
        [585] = { "Terrasse des Magistères", "La Terrasse des Magistères" }, -- Magisters' Terrace
        [595] = { "L'Épuration de Stratholme", "Épuration de Stratholme" }, -- The Culling of Stratholme
        [599] = { "Les salles de Pierre", "Salles de Pierre" }, -- Halls of Stone
        [600] = { "Donjon de Drak'Tharon" }, -- Drak'Tharon Keep
        [601] = { "Azjol-Nérub" }, -- Azjol-Nerub
        [602] = { "Les salles de Foudre", "Salles de Foudre" }, -- Halls of Lightning
        [603] = { "Ulduar" }, -- Ulduar
        [604] = { "Gundrak" }, -- Gundrak
        [608] = { "Le fort Pourpre", "Fort Pourpre" }, -- The Violet Hold
        [615] = { "Le sanctum Obsidien", "Sanctum Obsidien" }, -- The Obsidian Sanctum
        [616] = { "L'Œil de l'éternité", "Œil de l'éternité" }, -- The Eye of Eternity
        [619] = { "Ahn'kahet : l'Ancien royaume", "Ahn'kahet" }, -- Ahn'kahet: The Old Kingdom
        [624] = { "Caveau d'Archavon", "Le caveau d'Archavon" }, -- Vault of Archavon
        [631] = { "Citadelle de la Couronne de glace", "La citadelle de la Couronne de glace" }, -- Icecrown Citadel
        [632] = { "La Forge des âmes", "Forge des âmes" }, -- The Forge of Souls
        [649] = { "L'épreuve du croisé", "Épreuve du croisé" }, -- Trial of the Crusader
        [650] = { "L'épreuve du champion", "Épreuve du champion" }, -- Trial of the Champion
        [658] = { "Fosse de Saron", "La Fosse de Saron" }, -- Pit of Saron
        [668] = { "Salles des Reflets", "Les Salles des Reflets" }, -- Halls of Reflection
        [724] = { "Le sanctum Rubis", "Sanctum Rubis" }, -- The Ruby Sanctum
    },
    encounters = {
        ["assembly of iron"] = "Assemblée de fer",
        ["baron rivendare"] = "Baron Vaillefendre",
        ["beasts of northrend"] = "Les bêtes du Norfendre",
        ["blood council"] = "Conseil de sang",
        ["blood prince council"] = "Conseil des princes de sang",
        ["bug trio"] = "Trio d'insectes",
        ["chess event"] = "Partie d'échecs",
        ["edge of madness"] = "Frontière de la folie",
        ["eredar twins"] = "Jumelles érédars",
        ["faction champions"] = "Champions de faction",
        ["four horsemen"] = "Quatre cavaliers",
        ["freya"] = "Freya",
        ["grand champions"] = "Grands champions",
        ["high king maulgar"] = "Haut roi Maulgar",
        ["icecrown gunship battle"] = "Bataille des canonnières",
        ["illidari council"] = "Conseil illidari",
        ["iron council"] = "Conseil de fer",
        ["kalecgos"] = "Kalecgos",
        ["krick & ick"] = "Krick et Ick",
        ["lord aurius rivendare"] = "Seigneur Aurius Vaillefendre",
        ["mograine and whitemane"] = "Mograine et Blanchetête",
        ["opera event"] = "Opéra",
        ["opera hall"] = "Salle d'opéra",
        ["reliquary of souls"] = "Reliquaire des âmes",
        ["ring of law"] = "Cercle de la loi",
        ["shade of akama"] = "Ombre d'Akama",
        ["silithid royalty"] = "Royauté silithide",
        ["skarvald & dalronn"] = "Skarvald et Dalronn",
        ["the beasts of northrend"] = "Les bêtes du Norfendre",
        ["the bug family"] = "La famille insecte",
        ["the eredar twins"] = "Les jumelles érédars",
        ["the four horsemen"] = "Les quatre cavaliers",
        ["the illidari council"] = "Le Conseil illidari",
        ["the iron council"] = "Le conseil de fer",
        ["the lich king"] = "Le roi-liche",
        ["the lost dwarves"] = "Les nains perdus",
        ["the seven"] = "Les Sept",
        ["the twin emperors"] = "Les empereurs jumeaux",
        ["the twin val'kyr"] = "Les jumelles val'kyr",
        ["tribunal of ages"] = "Tribunal des Âges",
        ["twin emperors"] = "Empereurs jumeaux",
        ["twin val'kyr"] = "Jumelles val'kyr",
        ["twin valkyr"] = "Jumelles val'kyr",
        ["warchief rend blackhand"] = "Chef de guerre Rend Main-noire",
        ["yogg-saron"] = "Yogg-Saron",
    },
})
