--[[---------------------------------------------------------------------------
Config.lua -- die Buffs je Klasse, die Masse und die gespeicherte Belegung.
-----------------------------------------------------------------------------]]

local ADDON, ns = ...

--[[ Plaetze. Ein Platz ist "i<Grad>" (innerer Ring, 8 Plaetze im Abstand von
45 Grad) oder "o<Grad>" (aeusserer Ring, 16 Plaetze im Abstand von 22,5 Grad).
Grad mathematisch: 0 = rechts, 90 = oben, 180 = links, 270 = unten.

Zauber stehen hier nur als IDs, je Eintrag alle Raenge vom niedrigsten zum
hoechsten (ids), oder mehrere Formen (forms), von denen die erste mit einem
gelernten Rang gilt: Ice Armor vor Frost Armor. Name, Symbol und ob ein Rang
gelernt ist, liest Input.lua zur Laufzeit aus dem Client; eine ID, die der
Client nicht kennt, faellt still weg. Darum stehen hier auch die TBC-IDs
(Anniversary) und die neuen IDs, die der WoW-Forever-Client unter demselben
Namen fuehrt (tools/check-ids gleicht alles mit den Zauberdaten des Clients ab).
Die Classic-IDs sind dieselben wie in Forever Unit Frames (Raid/BuffData.lua).

Nicht gelernte Eintraege bleiben unsichtbar; die Auswahl nimmt den
winkelmaessig naechsten sichtbaren Eintrag desselben Rings. Darum duerfen sich
Horde- und Allianz-Zauber einen Platz teilen.

reagent: Gegenstand, dessen Anzahl auf dem Symbol steht, je Rang-ID oder
"default". Eine Client-API fuer Reagenzien gibt es nicht.

optional: anfangs aus, in den Optionen einzuschalten (Schutzzauber wie die Wards). ]]

local function I(angle) return "i" .. angle end
local function O(angle) return "o" .. angle end

local HOLY_CANDLE, SACRED_CANDLE = 17028, 17029
local ARCANE_POWDER = 17020
local RUNE_TELEPORT, RUNE_PORTAL = 17031, 17032
local SYMBOL_OF_KINGS = 21177
local WILD_BERRIES, WILD_THORNROOT, WILD_QUILLVINE = 17021, 17026, 22148

-- Forever: Talent und die laut SpellLearnSpell mitgelernten Zauber.
ns.reagentEconomy = { 1225503, 1262636, 1262638, 1262643, 1262647, 1262650, 1262654, 1262662 }

-- Nur Gruppenbuffs, keine Runen fuer Portale und Teleports.
ns.groupBuffReagents = {
    [HOLY_CANDLE] = true, [SACRED_CANDLE] = true, [ARCANE_POWDER] = true,
    [SYMBOL_OF_KINGS] = true, [WILD_BERRIES] = true, [WILD_THORNROOT] = true, [WILD_QUILLVINE] = true,
}

-- Magier-Staedte: Allianz und Horde teilen sich die Plaetze; oben das Portal,
-- gespiegelt darunter der Teleport.
local mage = {
    { key = "arcaneBrilliance", slot = I(90),  ids = { 23028, 27127 }, reagent = { default = ARCANE_POWDER } },
    { key = "arcaneIntellect",  slot = I(270), ids = { 1459, 1460, 1461, 10156, 10157, 27126, 364161 } },
    { key = "iceArmor",         slot = I(45),  forms = { { 7302, 7320, 10219, 10220, 27124 },     -- Ice Armor
                                                         { 168, 7300, 7301 } } },                  -- Frost Armor
    { key = "mageArmor",        slot = I(135), ids = { 6117, 22782, 22783, 27125 } },
    { key = "moltenArmor",      slot = I(0),   ids = { 30482, 428741, 428743, 429307, 456403 } },
    { key = "slowFall",         slot = I(180), ids = { 130, 1317675 } },
    { key = "dampenMagic",      slot = I(225), ids = { 604, 8450, 8451, 10173, 10174, 33944 } },
    { key = "amplifyMagic",     slot = I(315), ids = { 1008, 8455, 10169, 10170, 27130, 33946 } },
    -- Schutzzauber, aussen links und rechts frei von den Staedten.
    { key = "fireWard",   slot = O(157.5), optional = true,
      ids = { 543, 8457, 8458, 10223, 10225, 27128, 412214, 412218, 412230, 412231, 412232 } },
    { key = "manaShield", slot = O(180),   optional = true,
      ids = { 1463, 8494, 8495, 10191, 10192, 10193, 27131, 412116, 412118, 412120, 412121, 412122, 412123 } },
    { key = "frostWard",  slot = O(202.5), optional = true,
      ids = { 6143, 8461, 8462, 10177, 28609, 32796, 412202, 412205, 412207, 412209, 412210 } },
    { key = "iceBarrier", slot = O(0),     optional = true, ids = { 11426, 13031, 13032, 13033, 27134, 33405, 1213278 } },
}
local function city(key, angle, portal, teleport, faction)
    mage[#mage + 1] = { key = "portal" .. key, slot = O(angle), ids = portal,
                        reagent = { default = RUNE_PORTAL }, faction = faction }
    mage[#mage + 1] = { key = "teleport" .. key, slot = O(360 - angle), ids = teleport,
                        reagent = { default = RUNE_TELEPORT }, faction = faction }
end
city("Stormwind",    135,   { 10059 }, { 3561 },  "Alliance")
city("Orgrimmar",    135,   { 11417 }, { 3567 },  "Horde")
city("Ironforge",    112.5, { 11416 }, { 3562 },  "Alliance")
city("Undercity",    112.5, { 11418 }, { 3563 },  "Horde")
city("Darnassus",    90,    { 11419 }, { 3565 },  "Alliance")
city("ThunderBluff", 90,    { 11420 }, { 3566 },  "Horde")
city("Exodar",       67.5,  { 32266 }, { 32271 }, "Alliance")       -- TBC
city("Silvermoon",   67.5,  { 32267 }, { 32272 }, "Horde")          -- TBC
city("Shattrath",    45,    { 33691, 35717 }, { 33690, 35715 })     -- TBC, je Fraktion eine ID

-- Paladin: innen der Segen fuer ein Ziel, aussen darueber die Greater-Fassung.
local paladin = { { key = "righteousFury", slot = I(180), ids = { 25780, 407627, 407628 } } }
local function blessing(key, angle, single, greater)
    paladin[#paladin + 1] = { key = "blessing" .. key, slot = I(angle), ids = single }
    paladin[#paladin + 1] = { key = "greater" .. key, slot = O(angle), ids = greater,
                              reagent = { default = SYMBOL_OF_KINGS } }
end
blessing("Might",     90,  { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 27140 }, { 25782, 25916, 27141 })
blessing("Wisdom",    45,  { 19742, 19850, 19852, 19853, 19854, 25290, 27142 },        { 25894, 25918, 27143 })
blessing("Kings",     0,   { 20217, 1213408 },                                                   { 25898 })
blessing("Salvation", 315, { 1038 },                                                    { 25895 })
blessing("Light",     270, { 19977, 19978, 19979, 27144 },                              { 25890, 27145 })
blessing("Sanctuary", 225, { 20911, 20912, 20913, 20914, 27168 },                       { 25899, 27169 })

ns.classBuffs = {
    -- Oben die Gruppenbuffs, darunter derselbe Buff fuer ein Ziel.
    PRIEST = {
        { key = "prayerFort",   slot = I(135), ids = { 21562, 21564, 25392, 450086 },
          reagent = { [21562] = HOLY_CANDLE, default = SACRED_CANDLE } },   -- nur Rang 1: Holy Candle
        { key = "prayerSpirit", slot = I(90),  ids = { 27681, 32999 }, reagent = { default = SACRED_CANDLE } },
        { key = "prayerShadow", slot = I(45),  ids = { 27683, 39374 }, reagent = { default = SACRED_CANDLE } },
        { key = "fort",         slot = I(225), ids = { 1243, 1244, 1245, 2791, 10937, 10938, 25389 } },
        { key = "spirit",       slot = I(270), ids = { 14752, 14818, 14819, 27841, 25312 } },
        { key = "shadow",       slot = I(315), ids = { 976, 10957, 10958, 25433 } },
        { key = "innerFire",    slot = I(0),   ids = { 588, 7128, 602, 1006, 10951, 10952, 25431 } },
        { key = "fearWard",     slot = I(180), ids = { 6346, 459699 } },
    },
    MAGE = mage,
    DRUID = {
        { key = "giftOfTheWild", slot = I(90),  ids = { 21849, 21850, 26991 },
          reagent = { [21849] = WILD_BERRIES, [21850] = WILD_THORNROOT, [26991] = WILD_QUILLVINE } },
        { key = "markOfTheWild", slot = I(270), ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 26990, 364163, 1291335, 1310503 } },
        { key = "thorns",        slot = I(315), ids = { 467, 782, 1075, 8914, 9756, 9910, 26992, 438294, 438326, 1213813, 1213816, 1213834, 1236308, 1291338, 1312955 } },
        { key = "omen",          slot = I(0),   ids = { 16864 } },
    },
    PALADIN = paladin,
    HUNTER = {
        { key = "aspectHawk",    slot = I(90),  ids = { 13165, 14318, 14319, 14320, 14321, 14322, 25296, 27044 } },
        { key = "aspectMonkey",  slot = I(45),  ids = { 13163 } },
        { key = "aspectCheetah", slot = I(0),   ids = { 5118 } },
        { key = "aspectPack",    slot = I(315), ids = { 13159 } },
        { key = "aspectWild",    slot = I(270), ids = { 20043, 20190, 27045 } },
        { key = "aspectBeast",   slot = I(225), ids = { 13161, 1299445, 1299446, 1299447 } },
        { key = "aspectViper",   slot = I(180), ids = { 34074, 415423, 415424, 415718 } },
        { key = "trueshot",      slot = I(135), ids = { 19506, 20905, 20906, 27066, 1299346, 1299348 } },
    },
    SHAMAN = {
        { key = "lightningShield", slot = I(90),  ids = { 324, 325, 905, 945, 8134, 10431, 10432, 25469, 25472, 432143, 432144, 432145, 432146, 432147, 432148, 432149, 466739, 470743, 470744, 470745, 470746, 470748, 470749, 470753, 1213479, 1270462 } },
        { key = "waterShield",     slot = I(45),  ids = { 24398, 33736, 408510, 408511, 409941 } },
        { key = "flametongue",     slot = I(135), ids = { 8024, 8027, 8030, 16339, 16341, 16342, 25489, 436519, 461634 } },
        { key = "rockbiter",       slot = I(180), ids = { 8017, 8018, 8019, 10399, 16314, 16315, 16316, 25479, 25485, 461635 } },
        { key = "frostbrand",      slot = I(225), ids = { 8033, 8038, 10456, 16355, 16356, 25500, 461633 } },
        { key = "windfury",        slot = I(270), ids = { 8232, 8235, 10486, 16362, 25505, 439431, 439440, 439441, 461636 } },
        { key = "waterWalking",    slot = I(315), ids = { 546, 1299351, 1310296 } },
        { key = "waterBreathing",  slot = I(0),   ids = { 131, 1320643, 1324752 } },
    },
    WARLOCK = {
        { key = "demonArmor",     slot = I(90),  forms = { { 706, 1086, 11733, 11734, 11735, 27260 },   -- Demon Armor
                                                           { 687, 696 } } },                             -- Demon Skin
        { key = "felArmor",       slot = I(45),  ids = { 28176, 28189, 403619 } },
        { key = "unendingBreath", slot = I(270), ids = { 5697 } },
        -- Lesser, normal, Greater; in Forever heissen alle drei "Detect Invisibility".
        { key = "detectInvis",    slot = I(225), ids = { 132, 2970, 11743 } },
        { key = "shadowWard",     slot = I(0),   optional = true, ids = { 6229, 11739, 11740, 28610 } },
    },
    WARRIOR = {
        { key = "battleShout",     slot = I(90),  ids = { 6673, 5242, 6192, 11549, 11550, 11551, 25289, 2048 } },
        { key = "commandingShout", slot = I(270), ids = { 469, 403215, 403435 } },
    },
}

-- Die Liste der eigenen Klasse; leer fuer Klassen ohne Buffs (Schurke).
function ns.SetClass(class)
    ns.class = class
    ns.defaults = ns.classBuffs[class] or {}
end
ns.SetClass(UnitClass and select(2, UnitClass("player")))

-- Eintraege der anderen Fraktion (Magier-Staedte) braucht man nicht einzustellen.
function ns.ForMyFaction(d)
    return not d.faction or not UnitFactionGroup or UnitFactionGroup("player") == d.faction
end

-- Die Formen eines Eintrags, jede eine Liste von Rang-IDs.
function ns.FormsOf(d)
    return d.forms or { d.ids }
end

ns.INNER_SLOTS, ns.OUTER_SLOTS = {}, {}
for k = 0, 7 do ns.INNER_SLOTS[#ns.INNER_SLOTS + 1] = I((90 - 45 * k) % 360) end      -- ab oben im Uhrzeigersinn
for k = 0, 15 do ns.OUTER_SLOTS[#ns.OUTER_SLOTS + 1] = O((90 - 22.5 * k) % 360) end

-- "i90" -> "i", 90
function ns.ParseSlot(slot)
    return slot:sub(1, 1), tonumber(slot:sub(2))
end

ns.ui = {
    radius        = 108,    -- innerer Ring: Abstand Mitte -> Icon
    outerRadius   = 185,    -- aeusserer Ring
    iconSize      = 46,
    iconSelected  = 62,     -- Groesse des hervorgehobenen Icons
    deadZone      = 35,     -- Zeiger naeher an der Mitte: keine Auswahl
    reach         = 60,     -- so weit ueber den aeussersten Ring hinaus gilt noch eine Auswahl
    openTime      = 0.12,   -- Aufklapp-Dauer in Sekunden
    startRadius   = 0.55,   -- Radius-Anteil zu Beginn der Animation
    backdropAlpha = 0.55,
    -- "mask"    = Farbflaeche, rund geschnitten per Maske (scharf in jeder Groesse)
    -- "texture" = Minimap-Textur (pixelt beim Hochskalieren)
    -- "none"    = kein Hintergrund
    backdropStyle = "mask",
    namePosition  = "below",   -- "below" = unter dem Rad, "center" = in der Mitte
    portrait      = true,      -- Porträt von Rasse/Klasse in der Mitte
    portraitMax   = 100,       -- groesser wirkt das 128-px-Bild unscharf
}

-- Porträts aus tools/make_portraits: jede Rasse (wie UnitRace) mit jeder
-- Klasse, denn WoW Forever erlaubt auch Kombinationen, die Classic nicht kennt.
local PORTRAIT_RACES = { Human = true, Dwarf = true, NightElf = true, Gnome = true,
    Orc = true, Scourge = true, Tauren = true, Troll = true }
local PORTRAIT_CLASSES = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true,
    PRIEST = true, SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true }

-- Pfad zum Porträt oder nil, wenn es fuer die Kombination keines gibt.
-- sex wie UnitSex: 3 = weiblich.
function ns.PortraitPath(race, class, sex)
    if race == "Undead" then race = "Scourge" end   -- neuere Clients
    if not (PORTRAIT_RACES[race or ""] and PORTRAIT_CLASSES[class or ""]) then return nil end
    return ("Interface\\AddOns\\%s\\Media\\Portraits\\%s_%s_%s"):format(
        ADDON, race, class, sex == 3 and "f" or "m")
end

-- Kontoweite Einstellungen. Locale.lua erwartet ns.AccountDB.
function ns.AccountDB()
    ForeverBuffWheelDB = ForeverBuffWheelDB or {}
    return ForeverBuffWheelDB
end

-- Gespeicherter Zustand eines Buffs: { enabled = bool, slot = "i90" }.
local function stored(key)
    local db = ns.AccountDB()
    db.buffs = db.buffs or {}
    db.buffs[key] = db.buffs[key] or {}
    return db.buffs[key]
end

function ns.BuffEnabled(key)
    local on = stored(key).enabled
    if on ~= nil then return on end
    for _, d in ipairs(ns.defaults) do if d.key == key then return not d.optional end end
    return true
end
function ns.SetBuffEnabled(key, on) stored(key).enabled = on and true or false end

function ns.BuffSlot(key)
    local st = stored(key)
    if st.slot then return st.slot end
    if st.angle then return "i" .. st.angle end      -- gespeichert von 0.5.x (nur innerer Ring)
    for _, d in ipairs(ns.defaults) do if d.key == key then return d.slot end end
end

-- Neuer Platz; wer dort sass, bekommt den alten Platz dieses Buffs. Eintraege,
-- die sich einen Platz teilen (Horde/Allianz), ziehen gemeinsam um.
function ns.SetBuffSlot(key, slot)
    local old = ns.BuffSlot(key)
    if old == slot then return end
    for _, d in ipairs(ns.defaults) do
        local s = ns.BuffSlot(d.key)
        if s == slot then stored(d.key).slot = old
        elseif s == old and d.key ~= key then stored(d.key).slot = slot end
    end
    stored(key).slot = slot
end

-- Die eingeschalteten Buffs mit ihrem Platz.
function ns.Entries()
    local list = {}
    for _, d in ipairs(ns.defaults) do
        if ns.BuffEnabled(d.key) then
            local ring, angle = ns.ParseSlot(ns.BuffSlot(d.key))
            list[#list + 1] = { key = d.key, forms = ns.FormsOf(d), reagent = d.reagent,
                                ring = ring, angle = angle }
        end
    end
    return list
end

-- Zuletzt gewaehlter Zauber je Klasse: Ihn castet die Taste im Kampf.
function ns.Fallback()
    local db = ns.AccountDB()
    -- Bis 0.5.x gab es nur Priester und einen Fallback fuer alle.
    if db.fallback and not db.fallbacks then
        db.fallbacks = { PRIEST = db.fallback }
        db.fallback = nil
    end
    return db.fallbacks and db.fallbacks[ns.class]
end

function ns.SetFallback(spell)
    local db = ns.AccountDB()
    db.fallbacks = db.fallbacks or {}
    db.fallbacks[ns.class] = spell
end

-- Fest eingestellter Kampfzauber je Klasse (Schluessel eines Eintrags);
-- nil = der zuletzt gewaehlte (ns.Fallback).
function ns.CombatKey()
    local keys = ns.AccountDB().combatKeys
    return keys and keys[ns.class]
end

function ns.SetCombatKey(key)
    local db = ns.AccountDB()
    db.combatKeys = db.combatKeys or {}
    db.combatKeys[ns.class] = key
end

-- Standard: mittlere Maustaste. Ein Hexenmeister mit SummonWheel hat sie
-- schon dort belegt; dann bleibt die Taste frei, bis man eine waehlt.
function ns.DefaultKey()
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if ns.class == "WARLOCK" and loaded and loaded("SummonWheel") then return nil end
    return "BUTTON3"
end

-- ns.muted (Suite.lua): no key until the next loading.
function ns.BindingKey()
    if ns.muted then return nil end
    local k = ns.AccountDB().key
    if k == nil then return ns.DefaultKey() end
    return k ~= false and k or nil      -- false = bewusst keine Taste
end
