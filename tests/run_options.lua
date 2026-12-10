-- Laedt alle Dateien wie die TOC und prueft die Optionsseiten: jede Zeile
-- liest und schreibt die Einstellung, jeder Text ist uebersetzt.
local M = dofile("wowmock.lua")
function GetLocale() return "deDE" end
UISpecialFrames = {}
local ns = {}
for line in io.lines(ADDONDIR .. "/ForeverBuffWheel.toc") do
    if line ~= "" and not line:match("^##") then
        assert(loadfile(ADDONDIR .. "/" .. line:gsub("\\", "/")))("ForeverBuffWheel", ns)
    end
end
local spec
local build = ns.BuildOptions
ns.BuildOptions = function(s) spec = s; build(s) end
local function fire(event, ...)
    for _, f in ipairs(M.frames) do
        local h = f:GetScript("OnEvent")
        if h and f._events[event] then h(f, event, ...) end
    end
end
fire("ADDON_LOADED", "ForeverBuffWheel")
fire("PLAYER_LOGIN")

local pass, fail = 0, 0
local function check(label, got, want)
    if got == want then pass = pass + 1 else
        fail = fail + 1
        print(("  FAIL %-36s -> %s (erwartet: %s)"):format(label, tostring(got), tostring(want)))
    end
end

assert(spec, "keine Optionsseiten")
check("deutsch", ns.L.OPT_POSITION, "Platz")
check("zwei Seiten", ns.Window.PageCount(), 2)
-- Das Fenster baut sich mit allen Gold-Teilen auf, beide Seiten
check("Seite 1 oeffnet", (pcall(ns.Window.Open, 1)), true)
check("Seite 2 oeffnet", (pcall(ns.Window.ShowPage, 2)), true)
ns.Window.Toggle()

local key, positions, shows = nil, {}, {}
local missing = {}
for _, o in ipairs(spec) do
    if o.type == "keybind" then key = o end
    if o.label == "OPT_POSITION" then positions[#positions + 1] = o end
    if o.label == "OPT_SHOW" then shows[#shows + 1] = o end
    if type(o.label) == "string" and not ns.Locales.enUS[o.label] then missing[#missing + 1] = o.label end
    if type(o.label) == "function" and o.label():match("^BUFF_") then missing[#missing + 1] = o.label() end
    for _, b in ipairs(o.buttons or {}) do
        if not ns.Locales.enUS[b.label] then missing[#missing + 1] = b.label end
    end
end
for _, slots in ipairs({ ns.INNER_SLOTS, ns.OUTER_SLOTS }) do
    for _, slot in ipairs(slots) do
        local text = ns.SlotLabel(slot)
        if text:find("SLOT_") then missing[#missing + 1] = slot .. "=" .. text end
    end
end
check("Platzname aussen", ns.SlotLabel("o67.5"), "Aussen: zwischen Oben und Oben rechts")
check("24 Plaetze", #ns.INNER_SLOTS + #ns.OUTER_SLOTS, 24)
check("Texte vorhanden", table.concat(missing, ","), "")
check("je Buff Platz und An/Aus", #positions .. "/" .. #shows, #ns.defaults .. "/" .. #ns.defaults)

check("Taste Standard", key.get(), "BUTTON3")
key.set("CTRL-BUTTON4")
check("Taste gespeichert", ForeverBuffWheelDB.key, "CTRL-BUTTON4")
check("Taste gebunden", M.bindings["CTRL-BUTTON4"], "ForeverBuffWheelCastButton")
key.set(nil)
check("Taste entfernt", key.get(), nil)

local namePos
for _, o in ipairs(spec) do if o.label == "OPT_NAME_POSITION" then namePos = o end end
check("Name: Standard unten", namePos.get(), "below")
namePos.set("center")
check("Name: Mitte gespeichert", ForeverBuffWheelDB.namePosition, "center")
check("Name: Auswahl deutsch", namePos.choices()[2].label, "In der Mitte")

-- Addon-Sammelmenue (Zahnrad an der Karte): die TOC nennt globale Funktionen,
-- ein Klick oeffnet das Fenster direkt.
for line in io.lines(ADDONDIR .. "/ForeverBuffWheel.toc") do
    local fn = line:match("^## AddonCompartmentFunc%a*: *(%S+)")
    if fn then check("TOC-Funktion vorhanden: " .. fn, type(_G[fn]), "function") end
end
check("Fenster zu", ns.Window.IsShown(), false)
local opened
local echtesToggle = ns.Window.Toggle
ns.Window.Toggle = function() opened = true end
ForeverBuffWheel_OnAddonCompartmentClick()
ns.Window.Toggle = echtesToggle
check("Klick im Sammelmenue oeffnet", opened, true)

-- Chat-Befehle laufen durch und reden in der eingestellten Sprache
local said = {}
local echt = DEFAULT_CHAT_FRAME.AddMessage
DEFAULT_CHAT_FRAME.AddMessage = function(_, t) said[#said + 1] = t end
check("status laeuft", (pcall(SlashCmdList.FOREVERBUFFWHEEL, "status")), true)
check("Hilfe laeuft", (pcall(SlashCmdList.FOREVERBUFFWHEEL, "hilfe")), true)
DEFAULT_CHAT_FRAME.AddMessage = echt
check("status deutsch", said[1] ~= nil and said[1]:find("Taste:") ~= nil, true)
check("Hilfe deutsch", said[#said]:find("Vorschau") ~= nil, true)

positions[1].set("i0")                          -- Prayer of Fortitude nach rechts
check("Platz gesetzt", positions[1].get(), "i0")
shows[1].set(false)
check("abgeschaltet", ns.BuffEnabled(ns.defaults[1].key), false)

print(("Optionen: %d ok, %d fehlgeschlagen"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
