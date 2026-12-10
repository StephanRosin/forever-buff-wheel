--[[---------------------------------------------------------------------------
Config.lua -- die Buffs je Klasse, die Masse und die gespeicherte Belegung.
-----------------------------------------------------------------------------]]

local ADDON, ns = ...

--[[ Plaetze. Ein Platz ist "i<Grad>" (innerer Ring, 8 Plaetze im Abstand von
45 Grad) oder "o<Grad>" (aeusserer Ring, 16 Plaetze im Abstand von 22,5 Grad).
Grad mathematisch: 0 = rechts, 90 = oben, 180 = links, 270 = unten.

Ein Eintrag nennt einen Zauber (spell) oder mehrere (spells): dann gilt der
erste gelernte, z. B. Ice Armor vor Frost Armor. Nicht gelernte Eintraege
bleiben unsichtbar; die Auswahl nimmt den winkelmaessig naechsten sichtbaren
Eintrag desselben Rings. Darum duerfen sich Horde- und Allianz-Zauber einen
Platz teilen. Gecastet wird per "/cast <Name>": hoechster gelernter Rang, auf
das freundliche Ziel oder sonst auf einen selbst.

reagent: Gegenstand, dessen Anzahl auf dem Symbol steht; je Rang (Zauber-ID
des hoechsten gelernten Rangs) oder "default".

shortcut: Zaubernamen sind englisch; ein anders lokalisierter Client findet
nichts. Umstellen auf Zauber-IDs, falls Nicht-Englisch-Spieler es brauchen. ]]

local function I(angle) return "i" .. angle end
local function O(angle) return "o" .. angle end

local HOLY_CANDLE, SACRED_CANDLE = 17028, 17029
local ARCANE_POWDER = 17020
local RUNE_TELEPORT, RUNE_PORTAL = 17031, 17032
local SYMBOL_OF_KINGS = 21177
local WILD_BERRIES, WILD_THORNROOT, WILD_QUILLVINE = 17021, 17026, 22148

-- Magier-Staedte: Allianz und Horde teilen sich die Plaetze.
local function cityPair(list, a, h, angle)
    list[#list + 1] = { key = "portal" .. a, slot = O(angle), spell = "Portal: " .. a,
                        reagent = { default = RUNE_PORTAL }, faction = "Alliance" }
    list[#list + 1] = { key = "portal" .. h, slot = O(angle), spell = "Portal: " .. h,
                        reagent = { default = RUNE_PORTAL }, faction = "Horde" }
    list[#list + 1] = { key = "teleport" .. a, slot = O(360 - angle), spell = "Teleport: " .. a,
                        reagent = { default = RUNE_TELEPORT }, faction = "Alliance" }
    list[#list + 1] = { key = "teleport" .. h, slot = O(360 - angle), spell = "Teleport: " .. h,
                        reagent = { default = RUNE_TELEPORT }, faction = "Horde" }
end

local mage = {
    { key = "arcaneBrilliance", slot = I(90),  spell = "Arcane Brilliance", reagent = { default = ARCANE_POWDER } },
    { key = "arcaneIntellect",  slot = I(270), spell = "Arcane Intellect" },
    { key = "iceArmor",         slot = I(45),  spells = { "Ice Armor", "Frost Armor" } },
    { key = "mageArmor",        slot = I(135), spell = "Mage Armor" },
    { key = "moltenArmor",      slot = I(0),   spell = "Molten Armor" },
    { key = "slowFall",         slot = I(180), spell = "Slow Fall" },
    { key = "dampenMagic",      slot = I(225), spell = "Dampen Magic" },
    { key = "amplifyMagic",     slot = I(315), spell = "Amplify Magic" },
}
-- Oben die Portale, unten gespiegelt die Teleports derselben Stadt.
cityPair(mage, "Stormwind", "Orgrimmar",     135)
cityPair(mage, "Ironforge", "Undercity",     112.5)
cityPair(mage, "Darnassus", "Thunder Bluff", 90)
cityPair(mage, "Exodar",    "Silvermoon",    67.5)
mage[#mage + 1] = { key = "portalShattrath",   slot = O(45),  spell = "Portal: Shattrath",
                    reagent = { default = RUNE_PORTAL } }
mage[#mage + 1] = { key = "teleportShattrath", slot = O(315), spell = "Teleport: Shattrath",
                    reagent = { default = RUNE_TELEPORT } }

-- Paladin: innen der Segen fuer ein Ziel, aussen darueber die Greater-Fassung.
local paladin = { { key = "righteousFury", slot = I(180), spell = "Righteous Fury" } }
for _, b in ipairs({ { "Might", 90 }, { "Wisdom", 45 }, { "Kings", 0 }, { "Salvation", 315 },
                     { "Light", 270 }, { "Sanctuary", 225 } }) do
    paladin[#paladin + 1] = { key = "blessing" .. b[1], slot = I(b[2]), spell = "Blessing of " .. b[1] }
    paladin[#paladin + 1] = { key = "greater" .. b[1], slot = O(b[2]), spell = "Greater Blessing of " .. b[1],
                              reagent = { default = SYMBOL_OF_KINGS } }
end

ns.classBuffs = {
    -- Oben die Gruppenbuffs, darunter derselbe Buff fuer ein Ziel.
    PRIEST = {
        { key = "prayerFort",   slot = I(135), spell = "Prayer of Fortitude",
          reagent = { [21562] = HOLY_CANDLE, default = SACRED_CANDLE } },   -- nur Rang 1: Holy Candle
        { key = "prayerSpirit", slot = I(90),  spell = "Prayer of Spirit",
          reagent = { default = SACRED_CANDLE } },
        { key = "prayerShadow", slot = I(45),  spell = "Prayer of Shadow Protection",
          reagent = { default = SACRED_CANDLE } },
        { key = "fort",         slot = I(225), spell = "Power Word: Fortitude" },
        { key = "spirit",       slot = I(270), spell = "Divine Spirit" },
        { key = "shadow",       slot = I(315), spell = "Shadow Protection" },
        { key = "innerFire",    slot = I(0),   spell = "Inner Fire" },
        { key = "fearWard",     slot = I(180), spell = "Fear Ward" },
    },
    MAGE = mage,
    DRUID = {
        { key = "giftOfTheWild", slot = I(90),  spell = "Gift of the Wild",
          reagent = { [21849] = WILD_BERRIES, [21850] = WILD_THORNROOT, default = WILD_QUILLVINE } },
        { key = "markOfTheWild", slot = I(270), spell = "Mark of the Wild" },
        { key = "thorns",        slot = I(315), spell = "Thorns" },
        { key = "omen",          slot = I(0),   spell = "Omen of Clarity" },
    },
    PALADIN = paladin,
    HUNTER = {
        { key = "aspectHawk",    slot = I(90),  spell = "Aspect of the Hawk" },
        { key = "aspectMonkey",  slot = I(45),  spell = "Aspect of the Monkey" },
        { key = "aspectCheetah", slot = I(0),   spell = "Aspect of the Cheetah" },
        { key = "aspectPack",    slot = I(315), spell = "Aspect of the Pack" },
        { key = "aspectWild",    slot = I(270), spell = "Aspect of the Wild" },
        { key = "aspectBeast",   slot = I(225), spell = "Aspect of the Beast" },
        { key = "aspectViper",   slot = I(180), spell = "Aspect of the Viper" },
        { key = "trueshot",      slot = I(135), spell = "Trueshot Aura" },
    },
    SHAMAN = {
        { key = "lightningShield", slot = I(90),  spell = "Lightning Shield" },
        { key = "waterShield",     slot = I(45),  spell = "Water Shield" },
        { key = "flametongue",     slot = I(135), spell = "Flametongue Weapon" },
        { key = "rockbiter",       slot = I(180), spell = "Rockbiter Weapon" },
        { key = "frostbrand",      slot = I(225), spell = "Frostbrand Weapon" },
        { key = "windfury",        slot = I(270), spell = "Windfury Weapon" },
        { key = "waterWalking",    slot = I(315), spell = "Water Walking" },
        { key = "waterBreathing",  slot = I(0),   spell = "Water Breathing" },
    },
    WARLOCK = {
        { key = "demonArmor",     slot = I(90),  spells = { "Demon Armor", "Demon Skin" } },
        { key = "felArmor",       slot = I(45),  spell = "Fel Armor" },
        { key = "unendingBreath", slot = I(270), spell = "Unending Breath" },
        { key = "detectInvis",    slot = I(225), spells = { "Detect Invisibility",
                                                            "Detect Greater Invisibility",
                                                            "Detect Lesser Invisibility" } },
    },
    WARRIOR = {
        { key = "battleShout",     slot = I(90),  spell = "Battle Shout" },
        { key = "commandingShout", slot = I(270), spell = "Commanding Shout" },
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

-- Die Zauber eines Eintrags in Reihenfolge.
function ns.SpellsOf(d)
    return d.spells or { d.spell }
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
}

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

function ns.BuffEnabled(key) return stored(key).enabled ~= false end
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
            list[#list + 1] = { key = d.key, spells = ns.SpellsOf(d), reagent = d.reagent,
                                ring = ring, angle = angle }
        end
    end
    return list
end

-- Zuletzt gewaehlter Zauber je Klasse: Ihn castet die Taste im Kampf.
function ns.Fallback()
    local f = ns.AccountDB().fallbacks
    return f and f[ns.class]
end

function ns.SetFallback(spell)
    local db = ns.AccountDB()
    db.fallbacks = db.fallbacks or {}
    db.fallbacks[ns.class] = spell
end

-- Standard: mittlere Maustaste. Ein Hexenmeister mit SummonWheel hat sie
-- schon dort belegt; dann bleibt die Taste frei, bis man eine waehlt.
function ns.DefaultKey()
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if ns.class == "WARLOCK" and loaded and loaded("SummonWheel") then return nil end
    return "BUTTON3"
end

function ns.BindingKey()
    local k = ns.AccountDB().key
    if k == nil then return ns.DefaultKey() end
    return k ~= false and k or nil      -- false = bewusst keine Taste
end
