--[[---------------------------------------------------------------------------
Config.lua -- die Buffs, die Masse und die gespeicherte Belegung.
-----------------------------------------------------------------------------]]

local ADDON, ns = ...

-- Winkel in Grad, mathematisch gezaehlt: 0 = rechts, 90 = oben, 180 = links,
-- 270 = unten. Es gibt acht Plaetze im Abstand von 45 Grad.
--
-- Oben die Gruppenbuffs, unten derselbe Buff fuer ein Ziel, jeweils
-- uebereinander. Nicht gelernte Buffs werden ausgeblendet; die Auswahl nimmt
-- immer den winkelmaessig naechsten sichtbaren Eintrag. Gecastet wird per
-- "/cast <Name>", also immer der hoechste gelernte Rang, auf das freundliche
-- Ziel oder sonst auf einen selbst.
--
-- shortcut: nur Priester; Magier/Druiden brauchen eine eigene Liste je Klasse.
ns.CLASS = "PRIEST"
-- Reagenzien der Gruppenbuffs je Rang (Zauber-ID des hoechsten gelernten
-- Rangs -> Gegenstand), sonst "default". Nur Prayer of Fortitude Rang 1
-- (21562) braucht die Holy Candle, alles andere die Sacred Candle.
local HOLY_CANDLE, SACRED_CANDLE = 17028, 17029
ns.defaults = {
    { key = "prayerFort",   angle = 135, spell = "Prayer of Fortitude",
      reagent = { [21562] = HOLY_CANDLE, default = SACRED_CANDLE } },
    { key = "prayerSpirit", angle = 90,  spell = "Prayer of Spirit",
      reagent = { default = SACRED_CANDLE } },
    { key = "prayerShadow", angle = 45,  spell = "Prayer of Shadow Protection",
      reagent = { default = SACRED_CANDLE } },
    { key = "fort",         angle = 225, spell = "Power Word: Fortitude" },
    { key = "spirit",       angle = 270, spell = "Divine Spirit" },
    { key = "shadow",       angle = 315, spell = "Shadow Protection" },
    -- Nur auf sich selbst; sitzt deshalb auf der Seite, nicht in den Spalten.
    { key = "innerFire",    angle = 0,   spell = "Inner Fire" },
}

ns.SLOTS = { 90, 45, 0, 315, 270, 225, 180, 135 }   -- im Uhrzeigersinn ab oben

ns.ui = {
    radius        = 108,    -- Abstand Mitte -> Icon
    iconSize      = 46,
    iconSelected  = 62,     -- Groesse des hervorgehobenen Icons
    deadZone      = 35,     -- Zeiger naeher an der Mitte: keine Auswahl
    maxDistance   = 240,    -- Zeiger weiter weg: keine Auswahl
    openTime      = 0.12,   -- Aufklapp-Dauer in Sekunden
    startRadius   = 0.55,   -- Radius-Anteil zu Beginn der Animation
    backdropSize  = 300,
    backdropAlpha = 0.55,
    -- "mask"    = Farbflaeche, rund geschnitten per Maske (scharf in jeder Groesse)
    -- "texture" = Minimap-Textur (pixelt beim Hochskalieren)
    -- "none"    = kein Hintergrund
    backdropStyle = "mask",
    namePosition  = "below",   -- "below" = unter dem Rad, "center" = in der Mitte
}

ns.DEFAULT_KEY = "BUTTON3"

-- Kontoweite Einstellungen. Locale.lua erwartet ns.AccountDB.
function ns.AccountDB()
    ForeverBuffWheelDB = ForeverBuffWheelDB or {}
    return ForeverBuffWheelDB
end

-- Gespeicherter Zustand eines Buffs: { enabled = bool, angle = Grad }.
local function stored(key)
    local db = ns.AccountDB()
    db.buffs = db.buffs or {}
    db.buffs[key] = db.buffs[key] or {}
    return db.buffs[key]
end

function ns.BuffEnabled(key) return stored(key).enabled ~= false end
function ns.SetBuffEnabled(key, on) stored(key).enabled = on and true or false end

function ns.BuffAngle(key)
    local a = stored(key).angle
    if a then return a end
    for _, d in ipairs(ns.defaults) do if d.key == key then return d.angle end end
end

-- Neuer Platz; wer dort sass, bekommt den alten Platz dieses Buffs.
function ns.SetBuffAngle(key, angle)
    local old = ns.BuffAngle(key)
    for _, d in ipairs(ns.defaults) do
        if d.key ~= key and ns.BuffAngle(d.key) == angle then stored(d.key).angle = old end
    end
    stored(key).angle = angle
end

-- Die eingeschalteten Buffs mit ihrem aktuellen Winkel.
function ns.Entries()
    local list = {}
    for _, d in ipairs(ns.defaults) do
        if ns.BuffEnabled(d.key) then
            list[#list + 1] = { key = d.key, spell = d.spell, reagent = d.reagent,
                                angle = ns.BuffAngle(d.key) }
        end
    end
    return list
end

function ns.BindingKey()
    local k = ns.AccountDB().key
    if k == nil then return ns.DEFAULT_KEY end
    return k ~= false and k or nil      -- false = bewusst keine Taste
end
