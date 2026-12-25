-- NexLoot: Munition fuer Jaeger (0.62.2)
-- Ein kleiner Knopf (nur Jaeger, nur im Raid; /nex munition blendet ihn auch sonst ein) zeigt die Munition im Munitionsplatz.
-- Linksklick: zwischen Boss- und Trash-Munition wechseln. Rechtsklick: welche Sorte fuer Boss / Trash, "automatisch" an/aus,
-- Knopf ausblenden. Welche Sorten gehen, richtet sich nach der Fernkampfwaffe (Bogen/Armbrust: Pfeile, Gewehr: Kugeln).
-- Beim Bereitschaftscheck: liegt noch Trash-Munition drin und ist Boss-Munition in der Tasche, blinkt der Knopf (Hinweis im
-- Chat). Automatisch (aus bis zum Einschalten): beim Bereitschaftscheck auf Boss-Munition, nach dem Bosskampf zurueck auf
-- Trash-Munition (erst nach dem Kampf - im Kampf wechselt NexLoot nie, das kann das Spiel blockieren).
-- Gewechselt wird mit C_Item.EquipItemByName (wie /equip). Gespeichert: NexLootDB.ammo = { boss, trash, auto, hide, pos }.
-- 0.62.11: WoW Forever hat die alten Namen (GetItemInfoInstant, GetItemCount, GetItemInfo, GetItemIcon, EquipItemByName) nicht mehr,
-- nur noch C_Item. Bis 0.62.10 fragte der Knopf die alten: er zaehlte nichts in der Tasche, und der Klick wechselte nichts.
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local ipairs, type, tonumber, pcall, math, select = ipairs, type, tonumber, pcall, math, select

-- Sorten, die beste zuerst (Item-ID, Pfeil oder Kugel, Schaden pro Sekunde laut Spieldaten)
NL.AMMO = {
  { id = 274387, k = "A", d = 24.5 }, -- Flinkfederpfeil (episch)
  { id = 12654, k = "A", d = 20 },    -- Verhaengnisschuss
  { id = 18042, k = "A", d = 17.5 },  -- Thoriumpfeil
  { id = 19316, k = "A", d = 16.5 },  -- Eisfadenpfeil
  { id = 10579, k = "A", d = 14.5 },  -- Explosivpfeil
  { id = 11285, k = "A", d = 13 },    -- Gezackter Pfeil
  { id = 9399, k = "A", d = 11.5 },   -- Praezisionspfeil
  { id = 274388, k = "B", d = 24.5 }, -- Flinkschlagschuss (episch)
  { id = 13377, k = "B", d = 20.5 },  -- Miniaturkanonenkugeln
  { id = 11630, k = "B", d = 18 },    -- Felssplitterkugeln
  { id = 15997, k = "B", d = 17.5 },  -- Thoriumpatronen
  { id = 19317, k = "B", d = 16.5 },  -- Eisfadenkugel
  { id = 10513, k = "B", d = 15 },    -- Mithrilgyroschuss
  { id = 11284, k = "B", d = 13 },    -- Praezisionskugeln
  { id = 10512, k = "B", d = 12.5 },  -- Mithrilschrot
}
local AMMO_BY = {}
for _, a in ipairs(NL.AMMO) do AMMO_BY[a.id] = a end
NL.AMMO_BY = AMMO_BY
-- 0.63.0: Pfeil ("A") oder Kugel ("B")? Auch einfache Munition vom Haendler. Unbekannt: nil
local PLAIN = { A = { 2512, 2515, 3029, 3030, 3031, 3464 }, B = { 2516, 2519, 3032, 3033, 3034, 3465, 4960, 5568, 8067, 8068, 8069 } }
local AMMO_K = {}
for k, l in pairs(PLAIN) do for _, id in ipairs(l) do AMMO_K[id] = k end end
for id, a in pairs(AMMO_BY) do AMMO_K[id] = a.k end
function NL.AmmoType(id) return id and AMMO_K[id] or nil end

local function ItemFn(name) return (C_Item and C_Item[name]) or _G[name] end -- 0.62.11
local function Hunter()
  if not UnitClass then return false end
  local _, cls = UnitClass("player")
  return cls == "HUNTER"
end
local function Combat() return (InCombatLockdown and InCombatLockdown()) and true or false end
local function DB()
  if not NexLootDB then return nil end
  if type(NexLootDB.ammo) ~= "table" then NexLootDB.ammo = {} end
  return NexLootDB.ammo
end
-- Pfeile ("A") oder Kugeln ("B") - nach der Fernkampfwaffe (Platz 18). Unbekannt: nil
function NL.AmmoKind()
  local id = GetInventoryItemID and GetInventoryItemID("player", 18)
  if not id then return nil end
  local f, sub = ItemFn("GetItemInfoInstant"), nil
  if f then sub = tonumber((select(8, pcall(f, id)))) end
  if sub == 2 or sub == 18 then return "A" end -- Bogen, Armbrust
  if sub == 3 then return "B" end -- Gewehr
  return nil
end
function NL.AmmoCount(id)
  if not id then return 0 end
  local f = ItemFn("GetItemCount")
  if not f then return 0 end
  local ok, n = pcall(f, id)
  return ok and tonumber(Plain(n)) or 0
end
local AMMO_SLOT = (type(INVSLOT_AMMO) == "number") and INVSLOT_AMMO or 0
function NL.AmmoSlot() -- 0.63.0: Item im Munitionsplatz (nil: leer), gerade nicht lesbar?
  if not GetInventoryItemID then return nil, true end
  local ok, id = pcall(GetInventoryItemID, "player", AMMO_SLOT)
  if not ok then return nil, true end
  return Plain(id), id ~= nil and Plain(id) == nil
end
function NL.AmmoNow() return (NL.AmmoSlot()) end
local function Name(id)
  if not id then return "?" end
  local n = NL.RecipeName and NL.RecipeName("i" .. id) -- (fordert die Item-Daten an, wenn das Spiel sie noch nicht hat)
  return n or ("#" .. id)
end
NL.AmmoName = Name
-- die Sorten dieser Art, die du dabei hast, die beste zuerst
function NL.AmmoOwned(kind)
  local out = {}
  for _, a in ipairs(NL.AMMO) do
    if (not kind or a.k == kind) and (NL.AmmoCount(a.id) > 0 or NL.AmmoNow() == a.id) then out[#out + 1] = a.id end
  end
  return out
end
-- Boss / Trash: deine Wahl, sonst die beste (Boss) bzw. die zweitbeste (Trash), die du dabei hast
function NL.AmmoFor(role)
  local db, kind = DB(), NL.AmmoKind()
  local own = NL.AmmoOwned(kind)
  local want = db and tonumber(db[role])
  if want and AMMO_BY[want] and (not kind or AMMO_BY[want].k == kind) then return want end
  if role == "boss" then return own[1] end
  return own[2] or own[1]
end
-- anlegen: true, wenn es geklappt hat oder schon drin ist; sonst false, Grund
function NL.AmmoEquip(id)
  if not id then return false, "none" end
  if NL.AmmoNow() == id then return true end
  if Combat() then return false, "combat" end
  if NL.AmmoCount(id) <= 0 then return false, "bag" end
  local f = ItemFn("EquipItemByName")
  if not f then return false, "api" end
  local ok = pcall(f, id)
  if not ok then return false, "api" end
  return true
end
local function SayWhy(id, why)
  if why == "combat" then say(T("Munition: im Kampf wechselt NexLoot nicht - nach dem Kampf noch einmal klicken."))
  elseif why == "bag" then say(T("Munition: %s hast du nicht dabei.", Name(id)))
  elseif why == "none" then say(T("Munition: keine passende Munition in der Tasche (Bogen/Armbrust: Pfeile, Gewehr: Kugeln)."))
  elseif why == "one" then say(T("Munition: du hast nur eine Sorte dabei (%s) - zum Wechseln brauchst du eine zweite.", Name(id)))
  else say(T("Munition: Wechseln ging nicht - bitte von Hand (Rechtsklick auf die Munition in der Tasche).")) end
end
function NL.AmmoSwitch(role)
  local id = NL.AmmoFor(role)
  local ok, why = NL.AmmoEquip(id)
  if ok then
    NL.AmmoRefresh()
    C_Timer.After(0.5, function() NL.AmmoRefresh() end)
  else SayWhy(id, why) end
  return ok
end
function NL.AmmoToggle()
  local boss, trash = NL.AmmoFor("boss"), NL.AmmoFor("trash")
  if boss and boss == trash and NL.AmmoNow() == boss then return SayWhy(boss, "one") end -- 0.62.11: sonst tat der Klick scheinbar nichts
  NL.AmmoSwitch((NL.AmmoNow() == boss and boss ~= trash) and "trash" or "boss")
end

---------------------------------------------------------------
-- Knopf
---------------------------------------------------------------
local B
local function Shown()
  local db = DB()
  if not db or db.hide then return false end
  if not Hunter() then return false end
  if B and B.docked then return true end
  return db.always or (IsInRaid and IsInRaid()) or false
end
-- (0.62.3) am Bereitschaftscheck-Fenster (/nex check): Knopf rechts daneben, solange es offen ist
local function Place(b)
  b:ClearAllPoints()
  if b.docked and NL.rc and NL.rc.w then
    b:SetPoint("TOPLEFT", NL.rc.w, "TOPRIGHT", 10, -34)
    return
  end
  local d, sc = DB(), b:GetScale() or 1
  if d and type(d.pos) == "table" and tonumber(d.pos[1]) and tonumber(d.pos[2]) then
    b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", d.pos[1] / sc, d.pos[2] / sc)
  else
    b:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
  end
end
local function Tip(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(T("Munition"))
  local now, boss, trash = NL.AmmoNow(), NL.AmmoFor("boss"), NL.AmmoFor("trash")
  GameTooltip:AddLine(T("Drin: %s", now and Name(now) or T("keine")), 1, 1, 1)
  GameTooltip:AddLine(T("Boss: %s (%d)", boss and Name(boss) or "-", NL.AmmoCount(boss)), 1, 0.82, 0.2)
  GameTooltip:AddLine(T("Trash: %s (%d)", trash and Name(trash) or "-", NL.AmmoCount(trash)), 0.7, 0.75, 0.85)
  local db = DB()
  GameTooltip:AddLine(T("Automatisch: %s", (db and db.auto) and T("an") or T("aus")), 0.7, 0.75, 0.85)
  GameTooltip:AddLine(T("Linksklick: wechseln · Rechtsklick: einstellen"), 0.6, 0.6, 0.6)
  GameTooltip:AddLine(T("Strg + Mausrad: Größe · ziehen: verschieben"), 0.6, 0.6, 0.6)
  GameTooltip:Show()
end
local function Menu(anchor)
  if not NL.Dropdown then return end
  local kind, db = NL.AmmoKind(), DB()
  local entries = {}
  for _, role in ipairs({ "boss", "trash" }) do
    entries[#entries + 1] = { text = (role == "boss") and T("Boss-Munition:") or T("Trash-Munition:"), disabled = true }
    local cur = db and tonumber(db[role])
    entries[#entries + 1] = { text = T("Automatisch (die beste bzw. zweitbeste, die du dabei hast)"), value = role .. ":0", active = cur == nil }
    for _, a in ipairs(NL.AMMO) do
      if not kind or a.k == kind then
        local n = NL.AmmoCount(a.id)
        if n > 0 or cur == a.id then
          entries[#entries + 1] = { text = "   " .. Name(a.id) .. "  (" .. n .. ")", value = role .. ":" .. a.id, active = cur == a.id }
        end
      end
    end
  end
  entries[#entries + 1] = { text = (db and db.auto) and T("Automatisch wechseln: an (ausschalten)") or T("Automatisch wechseln: aus (einschalten)"), value = "auto" }
  entries[#entries + 1] = { text = T("Knopf ausblenden (/nex munition holt ihn zurück)"), value = "hide" }
  NL.Dropdown(anchor, entries, function(v)
    local d = DB()
    if not d or not v then return end
    if v == "auto" then
      d.auto = not d.auto or nil
      say(d.auto and T("Munition: automatisch an - beim Bereitschaftscheck Boss-Munition, nach dem Boss wieder Trash-Munition.")
        or T("Munition: automatisch aus."))
    elseif v == "hide" then
      d.hide = true; d.always = nil
      say(T("Munition: Knopf ausgeblendet - /nex munition holt ihn zurück."))
    else
      local role, id = v:match("^(%a+):(%d+)$")
      id = tonumber(id)
      d[role] = (id and id > 0) and id or nil
    end
    NL.AmmoRefresh()
  end, { width = 300 })
end
local function Build()
  if B then return B end
  local b = CreateFrame("Button", "NexLootAmmoButton", UIParent, "BackdropTemplate")
  b:SetSize(40, 40)
  b:SetFrameStrata("MEDIUM")
  b:SetMovable(true); b:EnableMouse(true); b:RegisterForDrag("LeftButton"); b:SetClampedToScreen(true)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
  b.role = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.role:SetPoint("BOTTOM", b, "TOP", 0, 2)
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  if b.SetBackdrop then b:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 }) end
  b:SetScript("OnDragStart", function(self) if not Combat() and not self.docked then self:StartMoving() end end)
  b:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local d, sc, x, y = DB(), self:GetScale() or 1, self:GetLeft(), self:GetTop()
    if d and x and y and not self.docked then d.pos = { math.floor(x * sc + 0.5), math.floor(y * sc + 0.5), u = 1 } end -- (0.62.11: nicht am Fenster)
  end)
  b:SetScript("OnClick", function(self, btn)
    if btn == "RightButton" then Menu(self) else self.blink = nil; NL.AmmoToggle() end
  end)
  -- (0.62.6) Strg + Mausrad: groesser/kleiner (50 % bis 200 %), wird gemerkt
  if b.EnableMouseWheel then b:EnableMouseWheel(true) end
  b:SetScript("OnMouseWheel", function(self, delta)
    if not (IsControlKeyDown and IsControlKeyDown()) or Combat() then return end
    local d = DB()
    if not d then return end
    local sc = math.floor(((tonumber(d.scale) or 1) + (delta > 0 and 0.1 or -0.1)) * 10 + 0.5) / 10
    sc = math.max(0.5, math.min(2, sc))
    d.scale = (sc ~= 1) and sc or nil
    self:SetScale(sc)
    Place(self)
  end)
  b:SetScript("OnEnter", Tip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local t = 0
  b:SetScript("OnUpdate", function(self, el)
    if not self.blink then return end
    t = t + (el or 0)
    local a = 0.55 + 0.45 * math.abs(math.sin(t * 4))
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(1, 0.82, 0.2, a) end
  end)
  B = b
  do
    local d = DB()
    local sc, p = tonumber(d and d.scale) or 1, d and d.pos
    b:SetScale(sc)
    -- 0.62.11: der Platz steht in Bildschirm-Einheiten (u = 1) - bis 0.62.10 in denen des Knopfs, dann sprang er beim Vergroessern
    if type(p) == "table" and not p.u and tonumber(p[1]) and tonumber(p[2]) then d.pos = { p[1] * sc, p[2] * sc, u = 1 } end
  end
  Place(b)
  NL.ammoBtn = b
  return b
end
local function Refresh()
  if not Shown() then if B then B:Hide() end return end
  if Combat() and not (B and B:IsShown()) then return end -- (im Kampf nichts Neues aufbauen)
  local b = Build()
  local now, boss = NL.AmmoNow(), NL.AmmoFor("boss")
  local icon
  if now and GetInventoryItemTexture then local ok, v = pcall(GetInventoryItemTexture, "player", AMMO_SLOT); icon = ok and Plain(v) or nil end
  if now and not icon and GetIcon then local ok, v = pcall(GetIcon, now); icon = ok and Plain(v) or nil end
  b.icon:SetTexture(icon or "Interface\\Icons\\INV_Ammo_Arrow_02")
  b.icon:SetDesaturated(now == nil)
  local isBoss = now ~= nil and now == boss
  b.role:SetText(now and (isBoss and T("Boss") or T("Trash")) or T("leer"))
  local okc, cnt = pcall(function() return GetInventoryItemCount and GetInventoryItemCount("player", AMMO_SLOT) end)
  b.count:SetText((now and okc and cnt) and tostring(cnt) or "")
  if not b.blink and b.SetBackdropBorderColor then
    if isBoss then b:SetBackdropBorderColor(1, 0.82, 0.2, 1) else b:SetBackdropBorderColor(0.45, 0.5, 0.6, 1) end
  end
  b:Show()
end
-- (0.62.3) Fehler beim Aufbau nicht verschlucken: einmal im Chat melden, damit man sieht, was im Spiel klemmt
local lastErr
function NL.AmmoRefresh()
  local ok, err = pcall(Refresh)
  if not ok then
    err = tostring(err)
    if err ~= lastErr then lastErr = err; say(T("Munition: Fehler beim Anzeigen des Knopfs - bitte an den Gildenleiter: %s", err)) end
    return false
  end
  return true
end
function NL.AmmoDock(on)
  if not Hunter() then return end
  local db = DB()
  if not db or db.hide then return end
  if on and not (NL.rc and NL.rc.w and NL.rc.w:IsShown()) then return end
  if Combat() then return end
  local b = Build()
  if on and not b.dockHook and NL.rc.w.HookScript then
    b.dockHook = true
    NL.rc.w:HookScript("OnHide", function() NL.AmmoDock(false) end)
  end
  b.docked = on and true or nil
  Place(b)
  NL.AmmoRefresh()
end
if NL.RcOpen then
  local orig = NL.RcOpen
  NL.RcOpen = function(...)
    local r = orig(...)
    if r then NL.AmmoDock(true) end
    return r
  end
end
function NL.AmmoAuto() -- 0.63.0: wechselt NexLoot beim Bereitschaftscheck von selbst?
  local db = DB()
  return (db and db.auto and not db.hide and Hunter() and not Combat()) and true or false
end
-- Bereitschaftscheck: Boss-Munition? (automatisch: wechseln, sonst blinken)
function NL.AmmoOnReadyCheck()
  if not Hunter() then return end
  local db = DB()
  if not db or db.hide then return end
  local boss = NL.AmmoFor("boss")
  if not boss or NL.AmmoNow() == boss then return end
  if db.auto and not Combat() then
    if NL.AmmoSwitch("boss") then say(T("Munition: Boss-Munition angelegt (%s).", Name(boss))) end
    return
  end
  NL.AmmoRefresh()
  if B and B:IsShown() then
    B.blink = true
    C_Timer.After(30, function() if B then B.blink = nil; NL.AmmoRefresh() end end)
  end
  if NL.RcHasAmmo and NL.RcHasAmmo() then return end -- (0.63.0: steht schon im Fenster des Bereitschaftschecks)
  say(T("Munition: noch Trash-Munition drin - Klick auf den Munitions-Knopf legt %s an.", Name(boss)))
end
local pendTrash = false
function NL.AmmoAfterFight()
  local db = DB()
  if not (db and db.auto and Hunter()) then return end
  local trash = NL.AmmoFor("trash")
  if not trash or NL.AmmoNow() == trash then pendTrash = false return end
  if Combat() then pendTrash = true return end
  pendTrash = false
  NL.AmmoSwitch("trash")
end

do
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "READY_CHECK", "ENCOUNTER_END", "PLAYER_REGEN_ENABLED",
    "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED" }) do
    pcall(f.RegisterEvent, f, e)
  end
  f:SetScript("OnEvent", function(_, event, a1)
    if not NexLootDB or not Hunter() then return end
    if event == "READY_CHECK" then
      NL.AmmoOnReadyCheck()
    elseif event == "ENCOUNTER_END" then
      C_Timer.After(1, NL.AmmoAfterFight)
    elseif event == "PLAYER_REGEN_ENABLED" then
      if pendTrash then C_Timer.After(1, NL.AmmoAfterFight) end
      NL.AmmoRefresh()
    elseif event == "UNIT_INVENTORY_CHANGED" then
      if a1 == "player" then NL.AmmoRefresh() end
    else
      NL.AmmoRefresh()
    end
  end)
end

NL.SLASH = NL.SLASH or {}
NL.SLASH["munition"] = function(rest)
  local db = DB()
  if not db then return end
  rest = strlower(rest or "")
  if not Hunter() then say(T("Munition: nur für Jäger.")) return end
  if rest == "auto" or rest == "auto an" or rest == "auto on" then
    db.auto = true; say(T("Munition: automatisch an - beim Bereitschaftscheck Boss-Munition, nach dem Boss wieder Trash-Munition."))
  elseif rest == "auto aus" or rest == "auto off" then
    db.auto = nil; say(T("Munition: automatisch aus."))
  elseif rest == "aus" or rest == "off" or rest == "hide" then
    db.hide = true; db.always = nil; say(T("Munition: Knopf ausgeblendet - /nex munition holt ihn zurück."))
  elseif rest == "boss" then NL.AmmoSwitch("boss")
  elseif rest == "trash" then NL.AmmoSwitch("trash")
  else
    if db.always and not db.hide and B and B:IsShown() then -- (0.62.3) zweites Mal: wieder aus
      db.always = nil; db.hide = true
      NL.AmmoRefresh()
      say(T("Munition: Knopf ausgeblendet - /nex munition holt ihn zurück."))
      return
    end
    db.hide = nil; db.always = true
    if NL.AmmoRefresh() then
      if B and B:IsShown() then
        say(T("Munition: Knopf eingeblendet (Bildschirmmitte, verschiebbar). Linksklick wechselt Boss/Trash, Rechtsklick stellt ein. Noch einmal /nex munition blendet ihn aus."))
      else
        say(T("Munition: Knopf konnte nicht angezeigt werden (im Kampf? dann gleich danach noch einmal)."))
      end
    end
    return
  end
  NL.AmmoRefresh()
end
NL.SLASH["ammo"] = NL.SLASH["munition"]
