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
L.MSG_BIND_FAILED = "Could not bind the key."
L.MSG_NO_BUFFS = "Your class has no spells for the wheel."
L.MSG_PREVIEW = "Preview for 4 seconds."
L.MSG_DEBUG_ON = "Debug output on."
L.MSG_DEBUG_OFF = "Debug output off."
L.STATUS_KEY = "Key: %s"
L.STATUS_PORTRAIT = "Portrait: %s (new image files need a game restart)"
L.STATUS_NO_PORTRAIT = "No portrait for race %s, class %s"
L.STATUS_COUNT = "%d spells in the wheel, in combat the key casts: %s"
L.STATUS_READY = "ready"
L.STATUS_BLOCKED = "not castable now"
L.SLASH_HELP = "/buffwheel: options  |  show: preview  |  status: what the wheel sees"

L.TAB_GENERAL = "General"
L.TAB_BUFFS = "Buffs"
L.OPT_KEY_HEADER = "Key"
L.OPT_KEY = "Hold to open the wheel"
L.OPT_COMBAT = "In combat the key casts"
L.COMBAT_LAST = "The last spell chosen"
L.OPT_SIZES = "Sizes"
L.OPT_RADIUS = "Radius"
L.OPT_OUTER_RADIUS = "Radius, outer ring"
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
L.OPT_PORTRAIT = "Portrait in the middle"
L.NAME_BELOW = "Below the wheel"
L.NAME_CENTER = "In the middle"


L.RING_INNER = "Inner"
L.RING_OUTER = "Outer"
L.SLOT_BETWEEN = "between %s and %s"
L.SLOT_90 = "Top"
L.SLOT_45 = "Top right"
L.SLOT_0 = "Right"
L.SLOT_315 = "Bottom right"
L.SLOT_270 = "Bottom"
L.SLOT_225 = "Bottom left"
L.SLOT_180 = "Left"
L.SLOT_135 = "Top left"
