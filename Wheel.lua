--[[---------------------------------------------------------------------------
Wheel.lua -- das Zeichnen. Weiss nichts von Zaubern, Bindings oder Kampf.

Oeffentliche Schnittstelle:
  Wheel:Open(entries, cx, cy)   Rad an Bildschirmposition aufklappen
  Wheel:Update(elapsed, index)  Animation weiterlaufen, Segment hervorheben
  Wheel:Close()
-----------------------------------------------------------------------------]]

local ADDON, ns = ...
local ui = ns.ui

local Wheel = {}
ns.Wheel = Wheel

local frame, backdrop, nameText, portrait
local slices = {}          -- wiederverwendete Icon-Frames
local shown = {}           -- aktuell sichtbare Eintraege
local elapsedTotal = 0
local highlighted

local cos, sin, rad, min = math.cos, math.sin, math.rad, math.min

-- --------------------------------------------------------------------------
-- Aufbau
-- --------------------------------------------------------------------------
local function CreateSlice(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(ui.iconSize, ui.iconSize)

    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints(true)

    -- Abklingzeit (vor allem die globale) als Uhrzeiger-Schatten ueber dem Icon.
    s.cooldown = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.cooldown:SetAllPoints(true)
    if s.cooldown.SetHideCountdownNumbers then s.cooldown:SetHideCountdownNumbers(true) end

    -- Reagenzien der Gruppenbuffs, unten rechts wie auf einer Aktionsleiste.
    -- Eigene Ebene ueber dem Schatten: Ein Cooldown-Rahmen blendet sich ohne
    -- laufende Abklingzeit aus und naehme die Zahl mit.
    s.overlay = CreateFrame("Frame", nil, s)
    s.overlay:SetAllPoints(true)
    s.overlay:SetFrameLevel(s.cooldown:GetFrameLevel() + 2)
    s.count = s.overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    s.count:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -2, 2)

    s.glow = s:CreateTexture(nil, "OVERLAY")
    s.glow:SetPoint("CENTER")
    s.glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    s.glow:SetBlendMode("ADD")
    s.glow:Hide()

    return s
end

-- Der Hintergrund war urspruenglich die Minimap-Textur. Die ist fuer ~140 px
-- gedacht und pixelt bei unseren 300 px sichtbar. Eine Farbflaeche hat dagegen
-- gar keine Aufloesung; die runde Form kommt aus einer Maske und bleibt damit
-- in jeder Groesse scharf.
--
-- Faellt eine der Masken-Funktionen aus, wird auf die alte Textur
-- zurueckgefallen -- lieber pixelig als gar kein Hintergrund.
local mask

function Wheel:SetBackdropStyle(style)
    if not backdrop then return end
    ui.backdropStyle = style

    if mask and backdrop.RemoveMaskTexture then
        pcall(backdrop.RemoveMaskTexture, backdrop, mask)
    end

    if style == "none" then
        backdrop:Hide()
        return
    end
    backdrop:Show()

    if style == "mask" and frame.CreateMaskTexture and backdrop.AddMaskTexture then
        if not mask then
            local ok, created = pcall(frame.CreateMaskTexture, frame)
            if ok then mask = created end
        end
        if mask then
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask",
                            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(backdrop)
            local ok = pcall(backdrop.AddMaskTexture, backdrop, mask)
            if ok then
                backdrop:SetColorTexture(0, 0, 0)
                return
            end
        end
    end

    -- Rueckfall
    backdrop:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    backdrop:SetVertexColor(0, 0, 0)
end

local function Build()
    if frame then return end

    frame = CreateFrame("Frame", "ForeverBuffWheelFrame", UIParent)
    frame:SetSize(1, 1)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:Hide()

    -- Runder, dunkler Hintergrund. Faellt die Textur aus, bleibt sie schlicht
    -- unsichtbar -- das wirft keinen Fehler.
    backdrop = frame:CreateTexture(nil, "BACKGROUND")
    backdrop:SetPoint("CENTER")
    backdrop:SetAlpha(ui.backdropAlpha)
    Wheel:SetBackdropStyle(ui.backdropStyle)

    portrait = frame:CreateTexture(nil, "ARTWORK")
    portrait:SetPoint("CENTER")
    nameText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    for i = 1, #ns.defaults do
        slices[i] = CreateSlice(frame)
    end
end

-- --------------------------------------------------------------------------
-- Oeffnen und schliessen
-- --------------------------------------------------------------------------
function Wheel:Open(entries, cx, cy)
    Build()
    shown = entries
    elapsedTotal = 0
    highlighted = nil

    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)

    for i, s in ipairs(slices) do
        local e = entries[i]
        if e then
            s.icon:SetTexture(e.texture)
            -- Nicht castbare Buffs: ausgegraut und halbtransparent.
            if e.usable == false then
                s.icon:SetDesaturated(true)
                s:SetAlpha(0.35)
            else
                s.icon:SetDesaturated(false)
                s:SetAlpha(1)
            end
            s.glow:Hide()
            Wheel.ShowCooldown(s, e)
            s.count:SetText(e.count and tostring(e.count) or "")
            if e.count == 0 then s.count:SetTextColor(1, 0.3, 0.3) else s.count:SetTextColor(1, 1, 1) end
            s:Show()
        else
            s:Hide()
        end
    end

    backdrop:SetAlpha(ui.backdropAlpha)   -- kann sich in den Optionen geaendert haben

    -- Der aeussere Ring zaehlt nur, wenn dort etwas steht.
    local outerShown = false
    for _, e in ipairs(entries) do if e.ring == "o" then outerShown = true end end
    local edge = (outerShown and ui.outerRadius or ui.radius) + ui.iconSelected / 2
    backdrop:SetSize(2 * edge + 20, 2 * edge + 20)

    -- Name in der Mitte oder unter dem Rad. Unten: Abstand aus der Icon-Groesse,
    -- sonst ueberdeckt ihn das hervorgehobene untere Icon.
    nameText:ClearAllPoints()
    if ui.namePosition == "center" then
        nameText:SetPoint("CENTER", frame, "CENTER", 0, 0)
        nameText:SetWidth(2 * (ui.radius - ui.iconSelected / 2) - 8)
    else
        nameText:SetPoint("CENTER", frame, "CENTER", 0, -(edge + 24))
        nameText:SetWidth(0)
    end
    nameText:SetText("")

    -- Porträt in der Mitte, so gross wie der Platz innerhalb des inneren Rings.
    local size = math.min(ui.portraitMax, 2 * (ui.radius - ui.iconSelected / 2) - 12)
    local path = ui.portrait and size > 0 and ns.PortraitPath(select(2, UnitRace("player")),
        select(2, UnitClass("player")), UnitSex("player"))
    if path then
        portrait:SetTexture(path)
        portrait:SetSize(size, size)
        portrait:SetAlpha(1)
        portrait:Show()
    else
        portrait:Hide()
    end
    frame:SetAlpha(0)
    frame:Show()
    self:Update(0, nil)
end

-- Der Eintrag bringt seine Abfrage mit; Wheel.lua kennt keine Zauber.
function Wheel.ShowCooldown(s, e)
    if e.showCooldown then e.showCooldown(s.cooldown) else s.cooldown:Clear() end
end

-- Neu abfragen, solange das Rad offen ist (SPELL_UPDATE_COOLDOWN).
function Wheel:RefreshCooldowns()
    if not (frame and frame:IsShown()) then return end
    for i, s in ipairs(slices) do
        if shown[i] then Wheel.ShowCooldown(s, shown[i]) end
    end
end

function Wheel:Close()
    if frame then frame:Hide() end
    shown = {}
    highlighted = nil
end

-- --------------------------------------------------------------------------
-- Animation und Hervorhebung
--
-- Wichtig: Die Auswahl haengt NUR am Winkel, nie an der Icon-Position. Die
-- Animation kann die Auswahl deshalb nicht stoeren, auch wenn sofort wieder
-- losgelassen wird.
-- --------------------------------------------------------------------------
function Wheel:Update(elapsed, index)
    if not frame or not frame:IsShown() then return end

    elapsedTotal = elapsedTotal + (elapsed or 0)
    local t = min(elapsedTotal / ui.openTime, 1)
    local ease = 1 - (1 - t) * (1 - t) * (1 - t)          -- ease-out kubisch
    local grow = ui.startRadius + (1 - ui.startRadius) * ease

    frame:SetAlpha(ease)

    for i, s in ipairs(slices) do
        local e = shown[i]
        if e then
            local a = rad(e.angle)
            local r = (e.ring == "o" and ui.outerRadius or ui.radius) * grow
            s:ClearAllPoints()
            s:SetPoint("CENTER", frame, "CENTER", cos(a) * r, sin(a) * r)

            local selected = (index == i)
            local size = selected and ui.iconSelected or ui.iconSize
            s:SetSize(size, size)
            s.glow:SetSize(size + 10, size + 10)
            s.glow:SetShown(selected)
        end
    end

    if index ~= highlighted then
        highlighted = index
        local e = index and shown[index]
        -- Ein Name in der Mitte steht ueber dem Porträt: das tritt dann zurueck.
        portrait:SetAlpha((e and ui.namePosition == "center") and 0.25 or 1)
        if e then
            nameText:SetText(e.label or e.spell or "")
            if e.usable == false then
                nameText:SetTextColor(1, 0.3, 0.3)
            else
                nameText:SetTextColor(1, 0.82, 0)
            end
        else
            nameText:SetText("")
        end
    end
end

function Wheel:IsShown()
    return frame and frame:IsShown()
end
