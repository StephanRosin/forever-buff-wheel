local _, ns = ...

-- English is the base language and always loads first. Every other language
-- (Locales/<code>.lua) fills a table of its own; Locale.lua picks one. ns.L
-- looks a key up in the chosen language, then in English; a key missing from
-- both comes back as it is.
local L = {}
ns.Locales = { enUS = L }

local active = L
ns.L = setmetatable({}, {
    __index = function(_, key)
        local v = active[key]
        if v == nil then v = L[key] end
        if v == nil then return key end
        return v
    end,
    __newindex = function() error("ns.L is read-only; add strings to Locales/*.lua") end,
})

-- Locale.lua only: shows the given language's table through ns.L.
function ns.SetActiveLocale(code)
    active = ns.Locales[code] or L
end

L.ADDON_NAME = "Forever Buff Wheel"
L.LANGUAGE_AUTO = "Game language"
L.OPT_LANGUAGE = "Language"
L.OPEN_OPTIONS = "Open options"
L.BUTTON_CLICK = "Click: options"
L.INHERITED = "inherited"
L.RESET_OVERRIDE = "Reset"
L.KEY_NONE = "Not bound"
L.KEY_PRESS = "Press a key ..."
L.MSG_KEY_COMBAT = "The key will be bound after combat."

L.TAB_GENERAL = "General"
L.TAB_BUFFS = "Buffs"
L.OPT_KEY_HEADER = "Key"
L.OPT_KEY = "Hold to open the wheel"
L.OPT_SIZES = "Sizes"
L.OPT_RADIUS = "Radius"
L.OPT_ICON = "Icon"
L.OPT_ICON_SELECTED = "Highlighted icon"
L.OPT_DEADZONE = "Dead zone in the middle"
L.OPT_BACKDROP = "Background"
L.OPT_BACKDROP_ALPHA = "Opacity"
L.OPT_BACKDROP_MASK = "Sharp mask instead of texture"
L.OPT_PREVIEW = "Show wheel (4 s)"
L.OPT_SHOW = "Show in the wheel"
L.OPT_POSITION = "Position"
L.OPT_NAME_POSITION = "Spell name"
L.NAME_BELOW = "Below the wheel"
L.NAME_CENTER = "In the middle"

L.BUFF_prayerFort = "Prayer of Fortitude"
L.BUFF_prayerSpirit = "Prayer of Spirit"
L.BUFF_prayerShadow = "Prayer of Shadow Protection"
L.BUFF_fort = "Power Word: Fortitude"
L.BUFF_spirit = "Divine Spirit"
L.BUFF_shadow = "Shadow Protection"
L.BUFF_innerFire = "Inner Fire"

L.SLOT_90 = "Top"
L.SLOT_45 = "Top right"
L.SLOT_0 = "Right"
L.SLOT_315 = "Bottom right"
L.SLOT_270 = "Bottom"
L.SLOT_225 = "Bottom left"
L.SLOT_180 = "Left"
L.SLOT_135 = "Top left"
