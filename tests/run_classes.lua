-- Andere Klassen: Magier mit zwei Ringen (Portale aussen), Ersatzzauber,
-- Hexenmeister neben SummonWheel, Schurke ohne Buffs.
local function load(class, setup)
    local M = dofile("wowmock.lua")
    M.state.class = class
    M.state.known = {}
    if setup then setup(M) end
    local ns = {}
    for _, f in ipairs({ "Locales/enUS.lua", "Core.lua", "Config.lua", "Wheel.lua", "Input.lua" }) do
        assert(loadfile(ADDONDIR .. "/" .. f))("ForeverBuffWheel", ns)
    end
    ForeverBuffWheelDB = nil
    local events, driver
    for _, f in ipairs(M.frames) do
        if f._events and f._events["SPELL_UPDATE_COOLDOWN"] then events = f end
        if f:GetScript("OnUpdate") then driver = f end
    end
    events:GetScript("OnEvent")(events, "PLAYER_LOGIN")
    return M, ns, events, driver, M.byName["ForeverBuffWheelCastButton"]
end

local pass, fail = 0, 0
local function check(label, got, want)
    if got == want then pass = pass + 1 else
        fail = fail + 1
        print(("  FAIL %-36s -> %s (erwartet: %s)"):format(label, tostring(got), tostring(want)))
    end
end

local function flicker(M, driver, button)
    return function(dx, dy)
        M.state.cursor = { 500, 500 }
        button:GetScript("PreClick")(button, "LeftButton", true)
        M.state.cursor = { 500 + dx, 500 + dy }
        if driver:GetScript("OnUpdate") then driver:GetScript("OnUpdate")(driver, 0.016) end
        button:GetScript("PreClick")(button, "LeftButton", false)
        local mt = M.attributes.macrotext
        button:GetScript("PostClick")(button, "LeftButton", false)
        return mt and mt:match("^/cast (.+)$")
    end
end

-- Magier (Allianz)
local M, ns, events, driver, button = load("MAGE", function(M)
    M.state.known = { ["Arcane Intellect"] = true, ["Frost Armor"] = true, ["Ice Armor"] = true,
                      ["Portal: Stormwind"] = true, ["Teleport: Stormwind"] = true,
                      ["Teleport: Ironforge"] = true }
    M.state.items = { [17031] = 3, [17032] = 0 }
end)
local flick = flicker(M, driver, button)
local d = 185 / math.sqrt(2)
check("Magier: Taste", M.bindings.BUTTON3, "ForeverBuffWheelCastButton")
check("innen unten", flick(0, -100), "Arcane Intellect")
check("Ice Armor vor Frost Armor", flick(70, 70), "Ice Armor")
check("aussen oben links: Portal", flick(-d, d), "Portal: Stormwind")
check("aussen unten links: Teleport", flick(-d, -d), "Teleport: Stormwind")
check("zwischen den Ringen zaehlt aussen", flick(-105, -105), "Teleport: Stormwind")
check("innen trotz Richtung Portal", flick(-60, 60), "Ice Armor")
check("zu weit draussen: nichts", flick(0, 400), nil)
check("Fallback je Klasse", ns.Fallback(), "Ice Armor")
check("Fallback-Speicher", ForeverBuffWheelDB.fallbacks.MAGE, "Ice Armor")
check("Runen: Teleport", ns.Api.ReagentCount(3561, { default = 17031 }), 3)
-- Horde-Portal teilt den Platz und zieht beim Verschieben mit
ns.SetBuffSlot("portalStormwind", "o180")
check("Horde-Partner zieht mit", ns.BuffSlot("portalOrgrimmar"), "o180")
check("verschobenes Portal", flick(-185, 0), "Portal: Stormwind")
-- Optionen zeigen nur die eigene Fraktion
check("Fraktion: Allianz-Portal", ns.ForMyFaction({ faction = "Alliance" }), true)
check("Fraktion: Horde-Portal", ns.ForMyFaction({ faction = "Horde" }), false)

-- Nur der innere Ring gelernt: Wurf nach aussen trifft den inneren Ring
M, ns, events, driver, button = load("MAGE", function(M) M.state.known = { ["Arcane Intellect"] = true } end)
flick = flicker(M, driver, button)
check("leerer Aussenring: innen", flick(0, -160), "Arcane Intellect")

-- Hexenmeister mit SummonWheel: mittlere Taste bleibt frei
M = load("WARLOCK", function(M) M.state.loaded = { SummonWheel = true } end)
check("Hexer + SummonWheel: keine Taste", M.bindings.BUTTON3, nil)
M = load("WARLOCK")
check("Hexer ohne SummonWheel: Taste", M.bindings.BUTTON3, "ForeverBuffWheelCastButton")

-- Schurke: keine Buffs, nichts gebunden
M = load("ROGUE")
check("Schurke: keine Taste", next(M.bindings), nil)

-- Jede Klassenliste: Schluessel eindeutig, Plaetze gueltig
M, ns = load("PRIEST")
local seen, bad = {}, {}
local valid = {}
for _, s in ipairs(ns.INNER_SLOTS) do valid[s] = true end
for _, s in ipairs(ns.OUTER_SLOTS) do valid[s] = true end
for class, list in pairs(ns.classBuffs) do
    for _, e in ipairs(list) do
        if seen[e.key] then bad[#bad + 1] = "doppelt " .. e.key end
        seen[e.key] = true
        if not valid[e.slot] then bad[#bad + 1] = class .. " " .. e.key .. " " .. e.slot end
    end
end
check("Klassenlisten gueltig", table.concat(bad, ", "), "")

-- Porträts: jeder Pfad zeigt auf eine Datei, Lücken ergeben nil
local races = { "Human", "Dwarf", "NightElf", "Gnome", "Orc", "Scourge", "Tauren", "Troll" }
local classes = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local count, missing = 0, {}
for _, r in ipairs(races) do
    for _, c in ipairs(classes) do
        for _, sex in ipairs({ 2, 3 }) do
            local path = ns.PortraitPath(r, c, sex)
            if path then
                count = count + 1
                local file = ADDONDIR .. "/" .. path:gsub("^Interface\\AddOns\\ForeverBuffWheel\\", ""):gsub("\\", "/") .. ".tga"
                if not io.open(file) then missing[#missing + 1] = file end
            end
        end
    end
end
check("Porträts: 144 Pfade", count, 144)
check("Porträts: alle Dateien da", table.concat(missing, ", "), "")
check("Porträt Untoter (neuer Name)", ns.PortraitPath("Undead", "PRIEST", 3), ns.PortraitPath("Scourge", "PRIEST", 3))
check("Porträt weiblich", ns.PortraitPath("Scourge", "PRIEST", 3):sub(-1), "f")
check("Gnom-Priester (Forever)", ns.PortraitPath("Gnome", "PRIEST", 3) ~= nil, true)
check("kein Porträt: fremde Rasse", ns.PortraitPath("BloodElf", "MAGE", 2), nil)

print(("Klassen: %d ok, %d fehlgeschlagen"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
