--[[---------------------------------------------------------------------------
Options.lua -- die Optionsseiten (OptionsPanel.lua baut sie): Allgemein mit
Taste, Groessen und Hintergrund; Buffs mit An/Aus und Platz je Buff.
-----------------------------------------------------------------------------]]

local ADDON, ns = ...
local L, ui = ns.L, ns.ui

local SIZE_KEYS = { "radius", "outerRadius", "iconSize", "iconSelected", "deadZone", "backdropAlpha" }

-- Die gespeicherten Werte nach ns.ui, sonst der Standard; beim Login und wenn
-- Suite.lua den Speicher ersetzt hat.
local SHIPPED = {}
for key, value in pairs(ui) do SHIPPED[key] = value end
function ns.LoadUI()
    local db = ns.AccountDB()
    for _, key in ipairs(SIZE_KEYS) do ui[key] = type(db[key]) == "number" and db[key] or SHIPPED[key] end
    ui.namePosition = db.namePosition or SHIPPED.namePosition
    ui.portrait = SHIPPED.portrait
    if db.portrait ~= nil then ui.portrait = db.portrait end
    ui.backdropStyle = db.backdropStyle or SHIPPED.backdropStyle
    if ns.Wheel then ns.Wheel:SetBackdropStyle(ui.backdropStyle) end
end

-- Ein Wert aus ns.ui, kontoweit gespeichert; wirkt beim naechsten Oeffnen.
local function slider(key, label, min, max, scale)
    scale = scale or 1
    return { label = label, min = min, max = max, step = 1,
             get = function() return ui[key] * scale end,
             set = function(v) ui[key] = v / scale; ns.AccountDB()[key] = ui[key] end }
end

local NAMED = { [90] = true, [45] = true, [0] = true, [315] = true,
                [270] = true, [225] = true, [180] = true, [135] = true }

-- "Innen: Oben", "Aussen: Oben", "Aussen: zwischen Oben und Oben rechts".
local function slotLabel(slot)
    local ring, angle = ns.ParseSlot(slot)
    local where
    if NAMED[angle] then
        where = L["SLOT_" .. angle]
    else
        where = L.SLOT_BETWEEN:format(L["SLOT_" .. (angle + 22.5) % 360], L["SLOT_" .. (angle - 22.5) % 360])
    end
    return (ring == "o" and L.RING_OUTER or L.RING_INNER) .. ": " .. where
end
ns.SlotLabel = slotLabel

local function slotChoices()
    local list = {}
    for _, slots in ipairs({ ns.INNER_SLOTS, ns.OUTER_SLOTS }) do
        for _, slot in ipairs(slots) do list[#list + 1] = { value = slot, label = slotLabel(slot) } end
    end
    return list
end

-- "Zuletzt gewaehlt" und jeder gelernte Zauber der eigenen Klasse und Fraktion.
local LAST = "last"
local function combatChoices()
    local list = { { value = LAST, label = L.COMBAT_LAST } }
    for _, d in ipairs(ns.defaults) do
        local id = ns.ForMyFaction(d) and ns.Api.HighestKnown(ns.FormsOf(d))
        local name = id and ns.Api.Name(id)
        if name then list[#list + 1] = { value = d.key, label = name } end
    end
    return list
end

local function buffRows(page, d)
    page[#page + 1] = { type = "header", label = function() return ns.EntryName(ns.FormsOf(d)) or d.key end,
        -- Das Zaubersymbol: hoechster gelernter Rang, sonst der erste.
        icon = function()
            local forms = ns.FormsOf(d)
            return ns.Api.Texture(ns.Api.HighestKnown(forms) or forms[1][1])
        end }
    page[#page + 1] = { type = "check", label = "OPT_SHOW",
        get = function() return ns.BuffEnabled(d.key) end,
        set = function(v) ns.SetBuffEnabled(d.key, v) end }
    page[#page + 1] = { type = "select", label = "OPT_POSITION", choices = slotChoices,
        get = function() return ns.BuffSlot(d.key) end,
        -- Ein belegter Platz wird getauscht; die andere Zeile aendert sich mit.
        set = function(v) ns.SetBuffSlot(d.key, v); ns.RefreshOptions() end }
end

ns.On("PLAYER_LOGIN", function()
    local db = ns.AccountDB()
    ns.LoadUI()

    local spec = {
        { type = "tab", label = "TAB_GENERAL", icon = "IconGeneral" },
        { type = "header", label = "OPT_KEY_HEADER", icon = "IconKey" },
        { type = "keybind", label = "OPT_KEY",
          get = function() return ns.BindingKey() end,
          set = function(key)
              db.key = key or false
              -- Im Kampf gesperrt; PLAYER_REGEN_ENABLED holt es nach.
              if not ns.ApplyBinding() then ns.Print(L.MSG_KEY_COMBAT) end
          end },
        { type = "select", label = "OPT_COMBAT", choices = combatChoices,
          get = function() return ns.CombatKey() or LAST end,
          -- Im Kampf gesperrt; PLAYER_REGEN_ENABLED setzt den Zauber danach.
          set = function(v) ns.SetCombatKey(v ~= LAST and v or nil); ns.ApplyCombatSpell() end },
        { type = "header", label = "OPT_SIZES", icon = "IconSizes" },
        slider("radius", "OPT_RADIUS", 60, 200),
        slider("outerRadius", "OPT_OUTER_RADIUS", 120, 320),
        slider("iconSize", "OPT_ICON", 24, 80),
        slider("iconSelected", "OPT_ICON_SELECTED", 24, 110),
        slider("deadZone", "OPT_DEADZONE", 0, 100),
        { type = "select", label = "OPT_NAME_POSITION",
          choices = function()
              return { { value = "below", label = L.NAME_BELOW }, { value = "center", label = L.NAME_CENTER } }
          end,
          get = function() return ui.namePosition end,
          set = function(v) ui.namePosition = v; db.namePosition = v end },
        { type = "check", label = "OPT_PORTRAIT",
          get = function() return ui.portrait end,
          set = function(v) ui.portrait = v; db.portrait = v end },
        { type = "header", label = "OPT_BACKDROP", icon = "IconOpacity" },
        slider("backdropAlpha", "OPT_BACKDROP_ALPHA", 0, 100, 100),
        { type = "check", label = "OPT_BACKDROP_MASK",
          get = function() return (ui.backdropStyle or "mask") == "mask" end,
          set = function(v)
              ui.backdropStyle = v and "mask" or "texture"
              db.backdropStyle = ui.backdropStyle
              if ns.Wheel then ns.Wheel:SetBackdropStyle(ui.backdropStyle) end
          end },
        { type = "buttons", buttons = {
            { label = "OPT_PREVIEW", width = 160, onClick = function() SlashCmdList.FOREVERBUFFWHEEL("show") end },
        } },
        { type = "tab", label = "TAB_BUFFS", icon = "IconWheel" },
    }
    local fixed = #spec

    -- Die Buff-Seite: nur die eigene Fraktion und nur, was der Client kennt.
    -- Direkt nach dem Login liefert C_Spell.GetSpellName noch nicht alle Namen
    -- (Befund aus Forever Consumables), deshalb wird sie beim ersten Oeffnen des
    -- Fensters neu gebaut; bis dahin gilt die Fassung vom Login.
    local function buildBuffPage()
        for i = #spec, fixed + 1, -1 do spec[i] = nil end
        for _, d in ipairs(ns.defaults) do
            if ns.ForMyFaction(d) and ns.EntryName(ns.FormsOf(d)) then buffRows(spec, d) end
        end
        ns.BuildOptions(spec)
    end
    -- Die Klasse steht erst beim Login sicher fest.
    ns.SetClass(select(2, UnitClass("player")))
    buildBuffPage()

    local open, built = ns.Window.Open, false
    ns.Window.Open = function(...)
        if not built and not ns.Window.IsShown() then
            built = true
            buildBuffPage()
        end
        return open(...)
    end
end)
