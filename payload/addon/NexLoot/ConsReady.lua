-- NexLoot: Bereitschaftscheck-Fenster (0.56.10)
-- Beim Bereitschaftscheck im Raid (Optionen "Beim Bereitschaftscheck": an) zeigt NexLoot dir in einem Fenster, was dir laut
-- Pflichtliste fehlt oder bald ablaeuft - statt des Textes in der Mitte des Bildschirms (die Zeile im Chat bleibt). Zwei
-- Ansichten, ein Knopf oben im Fenster wechselt (gespeichert: NexLootDB.cons.rcMode = "bar"):
--   Liste:  je Platz Symbol, Name, welches Item genommen wird, wie viele in der Tasche, Knopf "Nehmen" / "Essen" / "Erneuern"
--   Leiste: nur die Symbole (rot = fehlt, orange = laeuft bald ab, grau = geht gerade nicht; 0.57.1: Pflicht mit gelbem Rand),
--           Details beim Drueberfahren
-- Ein Klick nimmt das Item aus deinen Taschen - ueber sichere Knoepfe von Blizzard (SecureActionButtonTemplate, type "item";
-- Items benutzen darf ein Addon nur so). Steine und Oele gehen gleich auf die richtige Hand ("target-slot" 16 / 17), alles
-- andere auf dich ("unit" player: ein Juju ginge sonst auf dein Ziel). Ausgeloest wird beim Loslassen der Maustaste
-- ("useOnKeyDown" aus), ein Klick = ein Item. Welches Item: das erste der Pflichtliste, das du dabei hast - bei Steinen eins,
-- das zur Waffe passt (Wetzstein: Klingen, Gewichtsstein: stumpfe Waffen), und keins, das mit einem Buff, den du schon hast,
-- nicht stapelt. Nach einem Klick ist der Knopf kurz gesperrt (Essen 12 s: sitzen bleiben), damit nichts doppelt verbraucht
-- wird. Im Kampf gesperrt (Regel von Blizzard): das Fenster geht nur ausserhalb auf und schliesst sich, sobald ein Kampf
-- beginnt (beim Bereitschaftscheck im Kampf dann wie bisher der Text in der Mitte). Ist alles drin, schliesst es sich nach
-- 3 s; endet der Bereitschaftscheck und gibt es nichts mehr zu klicken, auch. Von Hand: /nex check (auch ausserhalb des Raids).
-- 0.56.12: Klickst du beim Bereitschaftscheck "Bereit", geht das Fenster zu - auch wenn noch etwas fehlt. Hast du ihn selbst
-- gestartet (dann fragt WoW dich nicht), wenn er vorbei ist. Die Leiste hat keine Legende mehr.
-- Position je Ansicht: NexLootDB.cons.rcPos = { list = { x, y }, bar = { x, y } } (oben links, nur nach Verschieben).
-- 0.57.0: Das Fenster zeigt auch die optionalen Cons der Pflichtliste, die fehlen oder bald ablaufen - unter den Pflicht-Cons,
-- schwaecher. Die Pflicht-Cons sind hervorgehoben (goldener Rahmen; in der Leiste 0.57.1: nur der Rand ums Symbol, keine Flaeche),
-- denn nur sie zaehlen in der Bosskampf-Liste der Offiziere.
-- Aufgehen beim Bereitschaftscheck und von selbst zugehen richtet sich weiter nur nach der Pflicht (von Hand: nach allem).
-- 0.56.17: Rechtsklick auf ein Symbol (Leiste) oder eine Zeile (Liste): welches Item der Liste dein Standard ist - das bietet
-- das Fenster dann zuerst an, wenn du es dabei hast ("Automatisch" = das erste der Liste, das du dabei hast). Gespeichert je
-- Profil: NexLootDB.cons.pick[Profil][Platz] = Item. Die sicheren Knoepfe nehmen nur beim Linksklick ("type1").
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, pcall, math, table, select = pairs, ipairs, type, tostring, tonumber, pcall, math, table, select

NL.rc = { busy = setmetatable({}, { __mode = "k" }), rows = {}, heads = {}, icons = {} }
local RC = NL.rc
local RED, ORANGE, GREEN = { 1, 0.42, 0.38 }, { 1, 0.66, 0.22 }, { 0.40, 0.85, 0.45 }
local GOLD, OPT = { 1, 0.82, 0.2 }, { 0.55, 0.62, 0.78 } -- 0.57.0: Pflicht hervorgehoben / optional
local LIST_W, ROW_H, ICON, STEP = 500, 36, 40, 46 -- (Leiste: 0.56.17 enger, vorher 64; 0.56.18 alle Spalten gleich, 46)
local WAIT, WAIT_FOOD = 2, 12 -- Sekunden gesperrt nach einem Klick (Essen: 10 s sitzen, bis "Satt" kommt)

local function Combat() return (InCombatLockdown and InCombatLockdown()) and true or false end
local function Count(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not f then return 0 end
  local ok, n = pcall(f, id)
  return ok and tonumber(Plain(n)) or 0
end

---------------------------------------------------------------
-- Welches Item fuer welchen Platz
---------------------------------------------------------------
-- Waffe in der Hand (16 Haupthand, 17 Nebenhand)? true + Unterklasse (Enum.ItemWeaponSubclass) - false: leer, Schild,
-- Gegenstand fuer die Schildhand
local BLADE = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true } -- Aexte, Stangenwaffen, Schwerter, Dolche
local BLUNT = { [4] = true, [5] = true, [10] = true } -- Streitkolben, Staebe
local function HandWeapon(slot)
  local id = GetInventoryItemID and Plain(GetInventoryItemID("player", slot))
  if not id then return false end
  local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not info then return true end
  local ok, _, _, _, loc, _, cls, sub = pcall(info, id)
  if not ok then return true end
  if loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then return false end
  if cls ~= nil and cls ~= 2 then return false end
  return true, sub
end
local function StoneFits(id, sub) -- Wetzstein nur fuer Klingen, Gewichtsstein nur fuer stumpfe Waffen (Oel, Gift: jede)
  if sub == nil then return true end
  local n = tostring(NL.CONS[id] and NL.CONS[id].n or "")
  if n:find("Sharpening Stone", 1, true) then return not BLUNT[sub] end
  if n:find("Weightstone", 1, true) then return not BLADE[sub] end
  return true
end
local function ByLvl(a, b)
  local ca, cb = NL.CONS[a], NL.CONS[b]
  local va, vb = (ca.k == "V") and 1 or 0, (cb.k == "V") and 1 or 0 -- (Steine und Oele vor Giften & Co.)
  if va ~= vb then return va < vb end
  if (ca.l or 0) ~= (cb.l or 0) then return (ca.l or 0) > (cb.l or 0) end
  return a < b
end
-- Items, die fuer einen Platz zaehlen, das beste zuerst: das Symbol-Item der Liste, dann die Liste. Ohne Liste (Flaeschchen,
-- Essen, Waffe: jedes zaehlt) alle dieser Art nach Stufe.
function NL.RcCands(s)
  local out, seen = {}, {}
  local function add(id) if id and NL.CONS[id] and not seen[id] then seen[id] = true; out[#out + 1] = id end end
  if #(s.i or {}) > 0 then
    if NL.ConsHas(s.i, s.p) then add(s.p) end
    for _, id in ipairs(s.i) do add(id) end
    if s.k ~= "S" then return out end -- (0.58.1: Essen - jedes zaehlt: nach dem Vorschlag die anderen)
  end
  if not (s.k == "F" or s.k == "S" or s.k == "W" or s.k == "O") then return out end
  local w, all = (s.k == "W" or s.k == "O"), {}
  for id, c in pairs(NL.CONS) do
    if c.k == s.k or (w and (c.k == "W" or c.k == "V")) then all[#all + 1] = id end
  end
  table.sort(all, ByLvl)
  add(s.p)
  for _, id in ipairs(all) do add(id) end
  return out
end
-- Gruppen der Buffs, die gerade drin sind (Gruppe -> Item): ein anderes Item derselben Gruppe stapelt nicht
local function ActiveGroups(act)
  local g = {}
  for _, a in pairs(act or {}) do
    local c = type(a) == "table" and a.id and NL.CONS[a.id]
    if c and c.g and (c.k == "E" or c.k == "J") then g[c.g] = a.id end
  end
  return g
end
-- id (nil = keins), Grund ("bag" keins dabei, "hand" keine Waffe, "stack" stapelt nicht), Hand (16/17), bei "stack": das Item
-- und der Buff, mit dem es nicht stapelt. low = der Buff, der bald ablaeuft (erneuern: am liebsten dasselbe Item)
-- 0.56.17: dein Standard je Platz (je Profil)
local function SlotKey(s) return tostring(s.k) .. "|" .. tostring(s.g or "") .. "|" .. tostring((s.own and s.n) or "") end
function NL.RcPref(prof, s)
  local db = NL.ConsDB()
  local t = db and type(db.pick) == "table" and db.pick[prof or ""]
  return type(t) == "table" and tonumber(t[SlotKey(s)]) or nil
end
function NL.RcSetPref(prof, s, id)
  local db = NL.ConsDB()
  if not (db and prof and s) then return end
  if type(db.pick) ~= "table" then db.pick = {} end
  local t = type(db.pick[prof]) == "table" and db.pick[prof] or {}
  t[SlotKey(s)] = tonumber(id)
  db.pick[prof] = next(t) and t or nil
end
local function AmmoFits(id) -- 0.63.0: Pfeile nur fuer Bogen und Armbrust, Kugeln nur fuer Gewehre
  local want, x = NL.AmmoKind and NL.AmmoKind(), NL.AMMO_BY and NL.AMMO_BY[id]
  return not (want and x and x.k ~= want)
end
-- 0.63.0: steht im Fenster gerade "Munition anlegen"? (dann sagt es der Munitions-Knopf nicht noch einmal)
function NL.RcHasAmmo()
  if not (RC.w and RC.w:IsShown()) then return false end
  for _, r in ipairs(RC.cur or {}) do if r.s and r.s.k == "A" and r.id then return true end end
  return false
end
local function Pick(s, groups, low, pref)
  local hand = (s.k == "W" and 16) or (s.k == "O" and 17) or nil
  local sub
  if hand then
    local has, sb = HandWeapon(hand)
    if not has then return nil, "hand", hand end
    sub = sb
  end
  local cands = NL.RcCands(s)
  if pref then -- 0.56.17: dein Standard zuerst (nur, wenn er auf der Liste steht)
    for j, id in ipairs(cands) do if id == pref then table.remove(cands, j); table.insert(cands, 1, pref); break end end
  end
  if low and low.id then table.insert(cands, 1, low.id) end
  local blk, other
  for _, id in ipairs(cands) do
    local c = NL.CONS[id]
    local h, sb = hand, sub
    if not h and c and (c.k == "W" or c.k == "V") then -- 0.56.13: Stein/Oel in einer Kategorie (z. B. Feuerstein): auf die Haupthand
      local has, x = HandWeapon(16)
      h, sb = has and 16 or false, x
    end
    if c and c.k == "A" and not AmmoFits(id) then h = false end -- 0.63.0
    if h ~= false and Count(id) > 0 and (not h or StoneFits(id, sb)) then
      local o = c and c.g and groups[c.g]
      if o and o ~= id and not low then
        if not blk then blk, other = id, o end
      else
        return id, nil, h
      end
    end
  end
  if blk then return nil, "stack", hand, blk, other end
  return nil, "bag", hand
end
-- 0.56.16: die anderen Items der Pflichtliste fuer diesen Platz, die du dabei hast ("Name (Anzahl)", hoechstens 5) - fuer den Tooltip
function NL.RcAlt(r)
  local out, sub = {}, nil
  if r.hand then
    local has, sb = HandWeapon(r.hand)
    if not has then return out end
    sub = sb
  end
  for _, id in ipairs(NL.RcCands(r.s)) do
    if id ~= r.id then
      local n = Count(id)
      if n > 0 and (not r.hand or StoneFits(id, sub)) and AmmoFits(id) then out[#out + 1] = NL.ConsName(id) .. " (" .. n .. ")" end
      if #out >= 5 then break end
    end
  end
  return out
end
-- Zeilen des Fensters: je Platz der Pflichtliste, der fehlt (miss) oder bald ablaeuft (low) - 0.57.0: auch die optionalen
-- (req = false). sec: "miss" (es gibt ein Item zum Klicken), "low", "none" (fehlt, geht gerade nicht). Reihenfolge: erst die
-- Pflicht, dann optional; je: fehlt, laeuft bald ab, geht nicht - sonst wie die Liste.
local ORDER = { miss = 1, low = 2, none = 3 }
-- 0.62.9: fehlt etwas Pflicht ganz (nicht nur "läuft bald ab")?
function NL.RcReqMiss(rows)
  for _, r in ipairs(rows or {}) do if r.req and r.st == "miss" then return true end end
  return false
end
function NL.RcRows()
  local res = NL.ConsEval(ME)
  local act = (res.st and res.st.act) or {}
  local groups, unow, rows = ActiveGroups(act), time(), {}
  for i, c in ipairs(res.cells) do
    local s = c.s
    local req = s.on and true or false
    if (req and (c.st == "miss" or c.st == "low" or c.swap)) or (not req and (c.st == "off" or c.st == "low")) then -- (0.63.0: swap)
      local low = (c.st == "low") and c.a or nil
      local pref = NL.RcPref(res.prof, s)
      local id, why, hand, blk, other = Pick(s, groups, low, pref)
      local r = { s = s, st = c.st, id = id, why = why, hand = hand, blk = blk, other = other, i = i, food = (s.k == "S"),
                  pref = pref, prof = res.prof, req = req }
      r.show = id or blk or (low and low.id) or s.p or (s.i and s.i[1])
      if s.k == "A" and not id then -- 0.63.0: keine dabei - Pfeil oder Kugel, je nach Waffe
        for _, x in ipairs(s.i or {}) do if AmmoFits(x) then r.show = x break end end
      end
      r.n = id and Count(id) or 0
      if low and low.x then r.min = math.max(0, math.ceil((low.x - unow) / 60)) end
      r.sec = (c.st == "low") and "low" or (id and "miss" or "none")
      rows[#rows + 1] = r
    end
  end
  table.sort(rows, function(a, b)
    if a.req ~= b.req then return a.req end
    if ORDER[a.sec] ~= ORDER[b.sec] then return ORDER[a.sec] < ORDER[b.sec] end
    return a.i < b.i
  end)
  rows.res = res
  rows.nReq = 0
  for _, r in ipairs(rows) do if r.req then rows.nReq = rows.nReq + 1 end end
  return rows
end

---------------------------------------------------------------
-- Texte
---------------------------------------------------------------
local function IsJuju(id)
  local c = NL.CONS[id]
  return c ~= nil and c.k == "J" and tostring(c.n or ""):find("^Juju") ~= nil
end
local function Name(id) return id and NL.ConsName(id) or "?" end
local function Busy(r) local t = RC.busy[r.s] return t ~= nil and t > GetTime() end
function NL.RcSubText(r)
  local p = {}
  if r.id then
    local t = Name(r.id)
    if r.hand then t = t .. " · " .. T(r.hand == 17 and "Nebenhand" or "Haupthand") -- (0.56.16: kein Pfeil - zeigt WoW als Kaestchen)
    elseif r.food then t = t .. " · " .. T("sitzen bleiben")
    elseif IsJuju(r.id) then t = t .. " · " .. T("auf dich") end
    p[1] = t
    if r.min then p[#p + 1] = T("noch %d Min.", r.min) end
    p[#p + 1] = T("%d in der Tasche", r.n)
  elseif r.why == "hand" then
    p[1] = T(r.hand == 17 and "keine Waffe in der Nebenhand" or "keine Waffe in der Haupthand")
  elseif r.why == "stack" then
    p[1] = T("%s stapelt nicht mit %s", Name(r.blk), Name(r.other))
  else
    local any = #(r.s.i or {}) == 0
    p[1] = (any and not r.min) and T("kein passendes Item in der Tasche") or Name(r.show)
    if r.min then
      p[#p + 1] = T("noch %d Min.", r.min)
      p[#p + 1] = T("keins mehr in der Tasche")
    elseif not any then
      p[#p + 1] = T("keins dabei")
    end
  end
  return table.concat(p, " · ")
end
local function BtnLabel(r)
  if Busy(r) then return r.food and "isst …" or "…" end
  if r.sec == "low" then return "Erneuern" end
  if r.food then return (NL.lang == "en") and "Eat" or "Essen" end
  if r.s.k == "A" then return "Anlegen" end -- 0.63.0
  return "Nehmen"
end
local function Tip(self)
  local r = self.row
  if not r then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(NL.ConsSlotName(r.s))
  if r.req then GameTooltip:AddLine(T("Pflicht - zählt in der Bosskampf-Liste der Offiziere"), 1, 0.82, 0.2, true) -- 0.57.0
  else GameTooltip:AddLine(T("Optional - zählt nicht"), 0.6, 0.6, 0.7) end
  GameTooltip:AddLine(NL.RcSubText(r), 1, 1, 1, true)
  local alt = NL.RcAlt(r) -- 0.56.16
  if #alt > 0 then GameTooltip:AddLine(T("Auch in der Tasche: %s", table.concat(alt, ", ")), 0.75, 0.75, 0.75, true) end
  if r.pref then GameTooltip:AddLine(T("Dein Standard: %s", NL.ConsName(r.pref)), 0.75, 0.75, 0.75, true) end -- 0.56.17
  if #NL.RcCands(r.s) > 1 then GameTooltip:AddLine(T("Rechtsklick: anderes Item als Standard"), 0.6, 0.6, 0.7) end
  if r.id then
    GameTooltip:AddLine(T(r.sec == "low" and "Klick: erneuern" or (r.s.k == "A" and "Klick: anlegen") or "Klick: nehmen"), GREEN[1], GREEN[2], GREEN[3])
  elseif r.why == "stack" then
    GameTooltip:AddLine(T("Erst den anderen Buff entfernen (Rechtsklick auf das Symbol oben rechts)."), 0.75, 0.75, 0.75, true)
  end
  GameTooltip:Show()
end

---------------------------------------------------------------
-- Fenster
---------------------------------------------------------------
-- Knopf belegen (nur ausserhalb des Kampfs): Item benutzen, Stein/Oel auf die Hand, sonst auf dich
local function Arm(b, r)
  if Combat() then return false end
  b:SetAttribute("type", nil) -- (0.56.17: nur der Linksklick nimmt - Rechtsklick: Auswahl „dein Standard“)
  if r and r.id then
    b:SetAttribute("type1", "item")
    b:SetAttribute("item", "item:" .. r.id)
    b:SetAttribute("unit", (not r.hand) and "player" or nil)
    b:SetAttribute("target-slot", r.hand)
  else
    b:SetAttribute("type1", nil)
    b:SetAttribute("item", nil)
    b:SetAttribute("unit", nil)
    b:SetAttribute("target-slot", nil)
  end
  return true
end
-- nach dem Klick (beim Loslassen, die Aktion ist dann schon gelaufen): kurz sperren
local function PostClick(self, button, down)
  if down then return end
  if button == "RightButton" then return NL.RcPickMenu(self, self.row) end -- 0.56.17
  local r = self.row
  if not (r and r.id) then return end
  local wait = r.food and WAIT_FOOD or WAIT
  RC.busy[r.s] = GetTime() + wait
  if not Combat() then
    self:Disable()
    if self.SetLabel then self:SetLabel(BtnLabel(r)) end
    if self.icon then self.icon:SetDesaturated(true) end
    if self.busyT then self.busyT:SetText("…") end
  end
  C_Timer.After(wait + 0.1, function() if RC.w and RC.w:IsShown() then NL.RcRefresh() end end)
end
-- 0.56.17: Auswahl „dein Standard“ fuer einen Platz (Rechtsklick)
function NL.RcPickMenu(anchor, r)
  if not (r and r.s and r.prof) or Combat() or not NL.Dropdown then return end
  local name = NL.ConsSlotShort(r.s)
  local entries = { { text = T("Automatisch: das erste der Liste, das du dabei hast"), value = false, active = r.pref == nil } }
  for _, id in ipairs(NL.RcCands(r.s)) do
    local n = Count(id)
    entries[#entries + 1] = { text = NL.ConsName(id) .. "  " .. ((n > 0) and ("(" .. n .. ")") or T("(keins dabei)")), value = id, active = r.pref == id }
    if #entries >= 14 then break end
  end
  NL.Dropdown(anchor, entries, function(v)
    NL.RcSetPref(r.prof, r.s, v or nil)
    if v then say(T("%s: dein Standard ist jetzt %s.", name, NL.ConsName(v)))
    else say(T("%s: wieder automatisch - das erste der Liste, das du dabei hast.", name)) end
    if RC.w and RC.w:IsShown() then NL.RcRefresh() end
  end, { width = 280 })
end
local function Secure(b)
  b:SetAttribute("useOnKeyDown", false) -- (ausloesen beim Loslassen - wie jeder Knopf; unabhaengig von "Aktion beim Druecken")
  if b.RegisterForClicks then b:RegisterForClicks("AnyUp") end
  b:SetScript("PostClick", PostClick)
end
local function SavePos()
  local w, db = RC.w, NL.ConsDB()
  local x, y = w:GetLeft(), w:GetTop()
  if not (db and x and y) then return end
  if type(db.rcPos) ~= "table" then db.rcPos = {} end
  db.rcPos[RC.mode == "bar" and "bar" or "list"] = { math.floor(x + 0.5), math.floor(y + 0.5) }
end
local function Place()
  local w, db = RC.w, NL.ConsDB()
  local bar = RC.mode == "bar"
  local p = db and type(db.rcPos) == "table" and db.rcPos[bar and "bar" or "list"]
  w:ClearAllPoints()
  if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) then
    w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
  elseif bar then
    w:SetPoint("TOP", UIParent, "CENTER", 0, -80) -- unter dem Fenster des Bereitschaftschecks (Mitte, 323 x 112)
  else
    w:SetPoint("TOPLEFT", UIParent, "CENTER", 180, 220) -- rechts daneben
  end
end
local function Timer()
  local w = RC.w
  if not w then return end
  local left = RC.endAt and math.ceil(RC.endAt - GetTime()) or nil
  local bar = RC.mode == "bar" -- (0.57.1: in der Leiste oben in der Kopfzeile)
  if left and left > 0 then
    w.timer:SetText(bar and "" or T("Bereitschaftscheck  ·  noch %d s", left))
    w.htimer:SetText(bar and T("noch %d s", left) or "")
  else
    RC.endAt = nil
    w.timer:SetText("")
    w.htimer:SetText("")
  end
end
local function PaintToggle()
  local on = NL.ConsRcMeOn()
  RC.w.tog:SetLabel(on and "an" or "aus")
  RC.w.tog:SetActive(on)
end
local function Build()
  local C = NL.C
  local w = Window("NexLootReadyFrame", LIST_W, 300, "NexLoot - Bereitschaftscheck")
  RC.w = w
  w.mode = FlatButton(w.header, "Leiste", 64, 22)
  w.mode:SetPoint("RIGHT", w.close, "LEFT", -6, 0)
  w.mode:SetScript("OnClick", function()
    if Combat() then return end
    local db = NL.ConsDB()
    if db then db.rcMode = (db.rcMode ~= "bar") and "bar" or nil end
    NL.RcRefresh(true)
  end)
  w.mode:Tip("ANCHOR_TOP", function()
    if RC.mode == "bar" then return "Als Liste zeigen", "Mit Namen, Item und Knopf je Zeile. Bleibt so eingestellt." end
    return "Als Leiste zeigen", "Nur die Symbole: klein, ein Klick aufs Symbol nimmt das Item. Bleibt so eingestellt."
  end)
  w.who = NL.Label(w, "GameFontNormalLarge", "", "TOPLEFT", 16, -42)
  w.timer = NL.Label(w, "GameFontHighlight", "", "TOPRIGHT", -16, -44)
  NL.SetTC(w.timer, C.dim)
  w.htimer = NL.Label(w.header, "GameFontHighlightSmall", "", "RIGHT", w.mode, "LEFT", -10, 0) -- 0.57.1: Restzeit (Leiste)
  NL.SetTC(w.htimer, C.dim)
  w.sub = NL.Label(w, "GameFontHighlightSmall", "", "TOPLEFT", 16, -66)
  NL.SetTC(w.sub, C.dim)
  w.done = NL.Label(w, "GameFontNormal", "", "TOP", 0, -100)
  w.done:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
  w.hint = NL.Label(w, "GameFontHighlightSmall", "", "BOTTOMLEFT", 16, 50)
  w.hint:SetJustifyH("LEFT")
  NL.SetTC(w.hint, C.faint)
  w.tl = NL.Label(w, "GameFontHighlightSmall", "Beim Bereitschaftscheck zeigen", "BOTTOMLEFT", 16, 20)
  NL.SetTC(w.tl, C.dim)
  w.tog = FlatButton(w, "an", 44, 22)
  w.tog:SetPoint("LEFT", w.tl, "RIGHT", 10, 0)
  w.tog:SetScript("OnClick", function()
    local db = NL.ConsDB()
    if db then if db.rcme == false then db.rcme = nil else db.rcme = false end end
    PaintToggle()
    if NL.RefreshOptions then NL.RefreshOptions() end
  end)
  w.tog:Tip("ANCHOR_TOP", function() return "Beim Bereitschaftscheck an/aus",
    "Aus: beim Bereitschaftscheck kommt kein Fenster (und keine Zeile im Chat). Wieder an: hier oder in den Optionen. Von Hand geht es immer: /nex check" end)
  w.closeB = FlatButton(w, "Schließen", 100, 24)
  w.closeB:SetPoint("BOTTOMRIGHT", -14, 14)
  w.closeB:SetScript("OnClick", function() w:Hide() end)
  w.header:HookScript("OnDragStop", SavePos)
  w:HookScript("OnHide", function() RC.endAt, RC.closeAt = nil, nil end)
  local acc, chk = 0, 0
  w:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 0.2 then return end
    chk = chk + acc
    acc = 0
    Timer()
    -- 0.62.7: ein Buff wird knapp oder laeuft aus, ohne dass das Spiel etwas meldet (z. B. "Satt" unter 5 Min.): alle 10 s nachsehen
    if chk >= 10 then
      chk = 0
      if not Combat() and RC.cur then
        local ok, rows = pcall(NL.RcRows)
        if ok and type(rows) == "table" and NL.RcSig(rows) ~= NL.RcSig(RC.cur) then NL.RcRefresh() end
      end
    end
  end)
  return w
end
-- Liste: Abschnitts-Ueberschrift, Zeile (Symbol, Name, Item, Knopf)
local function Head(i)
  local h = RC.heads[i]
  if h then return h end
  local w = RC.w
  h = { fs = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), ln = w:CreateTexture(nil, "ARTWORK") }
  h.ln:SetHeight(1)
  RC.heads[i] = h
  return h
end
local function ListRow(i)
  local f = RC.rows[i]
  if f then return f end
  local w, C = RC.w, NL.C
  f = CreateFrame("Frame", nil, w, "BackdropTemplate")
  f:SetBackdrop(FLAT)
  NL.Skin(f, C.box, 1, C.line)
  f:SetHeight(ROW_H)
  f.stripe = f:CreateTexture(nil, "OVERLAY")
  f.stripe:SetSize(3, ROW_H - 2)
  f.stripe:SetPoint("LEFT", 1, 0)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(28, 28)
  f.icon:SetPoint("LEFT", 9, 0)
  f.cnt = NL.Label(f, "GameFontHighlightSmall", "", "BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 1, 1)
  f:EnableMouse(true) -- 0.56.17: Rechtsklick auf die Zeile: dein Standard
  f:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then NL.RcPickMenu(self, self.row) end end)
  f.t1 = NL.Label(f, "GameFontHighlight", "", "TOPLEFT", 46, -4)
  f.t2 = NL.Label(f, "GameFontHighlightSmall", "", "TOPLEFT", 46, -20)
  f.tag = NL.Label(f, "GameFontNormalSmall", "", "TOPRIGHT", -100, -5) -- 0.57.0: "PFLICHT"
  f.tag:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  for _, t in ipairs({ f.t1, f.t2 }) do
    t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
  end
  local b = FlatButton(f, "Nehmen", 86, 24, nil, "SecureActionButtonTemplate")
  b:SetPoint("RIGHT", -6, 0)
  Secure(b)
  b:SetScript("OnEnter", function(self) self.hover = true; self:Paint(); Tip(self) end)
  b:SetScript("OnLeave", function(self) self.hover = false; self:Paint(); GameTooltip:Hide() end)
  f.btn = b
  RC.rows[i] = f
  return f
end
-- Leiste: Symbol als Knopf, Rand in der Farbe des Zustands, Anzahl, Restzeit darueber, Name darunter
local function BarIcon(i)
  local b = RC.icons[i]
  if b then return b end
  local w = RC.w
  b = CreateFrame("Button", nil, w, "SecureActionButtonTemplate,BackdropTemplate")
  b:SetSize(ICON, ICON)
  b:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", 2, -2)
  hl:SetPoint("BOTTOMRIGHT", -2, 2)
  hl:SetColorTexture(1, 1, 1, 0.18)
  b.cnt = NL.Label(b, "GameFontHighlightSmall", "", "BOTTOMRIGHT", -3, 3)
  b.busyT = NL.Label(b, "GameFontNormalLarge", "", "CENTER")
  b.top = NL.Label(b, "GameFontNormalSmall", "", "BOTTOM", b, "TOP", 0, 3)
  b.top:SetTextColor(ORANGE[1], ORANGE[2], ORANGE[3])
  b.lab = NL.Label(w, "GameFontHighlightSmall", "", "TOP", b, "BOTTOM", 0, -4)
  b.lab:SetWidth(STEP - 2)
  if b.lab.SetWordWrap then b.lab:SetWordWrap(true) end -- (0.56.17: enger - dafuer mehrere Zeilen; 0.56.18: bis zu drei)
  if b.lab.SetMaxLines then b.lab:SetMaxLines(3) end
  b.lab:SetJustifyH("CENTER")
  Secure(b)
  b:SetScript("OnEnter", Tip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  RC.icons[i] = b
  return b
end
local function Off(b) Arm(b, nil); b.row = nil; b:Hide() end
local function FillRow(f, r)
  local C = NL.C
  local col = (r.sec == "miss" and RED) or (r.sec == "low" and ORANGE) or C.faint
  if not r.req and r.sec ~= "none" then col = OPT end -- 0.57.0: optional schwaecher
  f.row = r
  f.stripe:SetColorTexture(col[1], col[2], col[3], 1)
  f.nlb = r.req and GOLD or C.line -- 0.57.0: Pflicht mit goldenem Rahmen
  NL.SkinFrame(f)
  if r.req then f:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1) end
  NL.SetT(f.tag, r.req and "PFLICHT" or "optional")
  if r.req then f.tag:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) else NL.SetTC(f.tag, C.faint) end
  f.tag:ClearAllPoints()
  f.tag:SetPoint("TOPRIGHT", r.id and -100 or -10, -5)
  f.icon:SetTexture(NL.ConsIcon(r.show))
  f.icon:SetDesaturated(r.sec == "none")
  f.icon:SetAlpha(r.sec == "none" and 0.4 or 1)
  f.cnt:SetText((r.id and r.n > 0) and tostring(r.n) or "")
  f.t1:SetText(NL.ConsSlotName(r.s))
  NL.SetTC(f.t1, (r.sec == "none" or not r.req) and (r.sec == "none" and C.faint or C.dim) or C.text)
  f.t2:SetText(NL.RcSubText(r))
  NL.SetTC(f.t2, r.sec == "none" and C.faint or C.dim)
  local tw = LIST_W - 24 - 46 - (r.id and 100 or 10) - 56
  f.t1:SetWidth(tw)
  f.t2:SetWidth(tw)
  local b = f.btn
  b.row = r
  if r.id then
    if r.sec == "low" then b.tint, b.active = ORANGE, false else b.tint, b.active = nil, true end
    b:SetLabel(BtnLabel(r))
    Arm(b, r)
    if Busy(r) then b:Disable() else b:Enable() end
    b:Show()
    b:Paint()
  else
    Off(b)
  end
end
local function FillIcon(b, r)
  local C = NL.C
  local col = (r.sec == "miss" and RED) or (r.sec == "low" and ORANGE) or C.faint
  if not r.req and r.sec ~= "none" then col = OPT end -- 0.57.0
  local busy = r.id and Busy(r)
  b.row = r
  if r.req then col = GOLD end -- 0.57.1: Pflicht = gelber Rand ums Symbol (0.57.0: goldene Flaeche dahinter)
  b:SetBackdropBorderColor(col[1], col[2], col[3], (r.sec == "none") and 0.6 or 1)
  b.icon:SetTexture(NL.ConsIcon(r.show))
  b.icon:SetDesaturated((r.sec == "none" or busy) and true or false)
  b.icon:SetAlpha((r.sec == "none" and 0.35) or (not r.req and 0.75) or 1)
  b.cnt:SetText((r.id and r.n > 0) and tostring(r.n) or "")
  b.top:SetText(r.min and T("%d Min.", r.min) or "")
  b.busyT:SetText(busy and "…" or "")
  b.lab:SetText(NL.ConsSlotShort(r.s))
  if r.sec == "low" and r.req then b.lab:SetTextColor(ORANGE[1], ORANGE[2], ORANGE[3])
  else NL.SetTC(b.lab, (r.sec == "none" or not r.req) and C.faint or C.text) end
  Arm(b, r.id and r or nil)
  if r.id and not busy then b:Enable() else b:Disable() end
  b:Show()
  b.lab:Show()
end
local function CountText(res)
  local p = {}
  if res.miss > 0 then p[#p + 1] = (res.miss == 1) and T("1 fehlt") or T("%d fehlen", res.miss) end
  if res.low > 0 then p[#p + 1] = (res.low == 1) and T("1 läuft bald ab") or T("%d laufen bald ab", res.low) end
  local from, own = NL.ConsFromText(res.prof), select(2, NL.ConsReq(res.prof))
  local src = T("Pflichtliste: Vorlage") -- (eigene Liste: wer sie eingestellt hat, wie in den Optionen)
  if own then src = from and T("Pflichtliste %s", from) or T("Pflichtliste: geändert") end
  if #p == 0 then return src end
  return table.concat(p, ", ") .. "  ·  " .. src
end
local function LayoutList(rows)
  local w, C = RC.w, NL.C
  for _, b in ipairs(RC.icons) do Off(b); b.lab:Hide() end
  NL.SetT(w.title, "NexLoot - Bereitschaftscheck")
  w.mode:SetLabel("Leiste")
  for _, x in ipairs({ w.who, w.sub, w.tl, w.tog, w.closeB }) do x:Show() end
  local _, cls = UnitClass("player")
  local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
  w.who:SetText((tostring(ME):match("^(%S+)") or ME) .. "  ·  " .. NL.ConsProfName(rows.res.prof))
  if cc then w.who:SetTextColor(cc.r, cc.g, cc.b) end
  w.sub:SetText(CountText(rows.res))
  w.timer:ClearAllPoints()
  w.timer:SetPoint("TOPRIGHT", -16, -44)
  local y, n, nh, last = -96, 0, 0, nil
  local noneWhy = "bag"
  for _, r in ipairs(rows) do if r.sec == "none" and r.why ~= "bag" then noneWhy = "other" end end
  if rows.nReq == 0 and #rows > 0 then -- 0.57.0: Pflicht ist komplett, nur optionale fehlen
    w.done:ClearAllPoints()
    w.done:SetPoint("TOPLEFT", 16, y - 6)
    NL.SetT(w.done, "Alle Pflicht-Cons drin.")
    y = y - 26
  end
  for _, r in ipairs(rows) do
    local sec = r.req and r.sec or "opt" -- 0.57.0: optionale in einem eigenen Abschnitt
    if sec ~= last then
      last = sec
      nh = nh + 1
      local h = Head(nh)
      local col = (sec == "miss" and RED) or (sec == "low" and ORANGE) or (sec == "opt" and OPT) or C.faint
      local title = (sec == "miss" and "PFLICHT - FEHLT  ·  Klick = nehmen") or (sec == "low" and "PFLICHT - LÄUFT BALD AB")
        or (sec == "opt" and "OPTIONAL  ·  zählt nicht, aber hilft") or (noneWhy == "bag" and "PFLICHT - NICHT IN DER TASCHE" or "PFLICHT - GEHT GERADE NICHT")
      h.fs:SetText(T(title))
      h.fs:SetTextColor(col[1], col[2], col[3])
      h.fs:ClearAllPoints()
      h.fs:SetPoint("TOPLEFT", 16, y - 4)
      h.ln:SetColorTexture(col[1], col[2], col[3], 0.35)
      h.ln:ClearAllPoints()
      h.ln:SetPoint("TOPLEFT", 16, y - 19)
      h.ln:SetPoint("TOPRIGHT", -16, y - 19)
      h.fs:Show()
      h.ln:Show()
      y = y - 24
    end
    n = n + 1
    local f = ListRow(n)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", 12, y)
    f:SetPoint("TOPRIGHT", -12, y)
    FillRow(f, r)
    f:Show()
    y = y - ROW_H - 4
  end
  for i = n + 1, #RC.rows do Off(RC.rows[i].btn); RC.rows[i]:Hide() end
  for i = nh + 1, #RC.heads do RC.heads[i].fs:Hide(); RC.heads[i].ln:Hide() end
  if rows.nReq > 0 or n == 0 then
    w.done:ClearAllPoints()
    w.done:SetPoint("TOP", 0, y - 14)
    w.done:SetText(n == 0 and T("Alles drin - viel Erfolg!") or "")
  end
  if n == 0 then y = y - 44 end
  w.hint:Show()
  w.hint:ClearAllPoints()
  w.hint:SetPoint("BOTTOMLEFT", 16, 50)
  w.hint:SetWidth(LIST_W - 32)
  NL.SetT(w.hint, "Klick: nehmen  ·  Rechtsklick: anderes Item als Standard  ·  im Kampf gesperrt")
  PaintToggle()
  w:SetWidth(LIST_W)
  w:SetHeight(-y + 78)
end
-- 0.56.18: Namen unter den Symbolen. Alle Spalten sind gleich breit (STEP); ein Wort, das nicht in die Zeile passt, wird an
-- einer Silbengrenze getrennt ("Angriffs-" / "kraft", "Beweg-" / "lichkeit") - bis 0.56.17 machte es seine Spalte breiter.
-- Regeln wie im Deutschen: von mehreren Konsonanten kommt der letzte in die naechste Zeile ("sch", "ch", "ck", "ph", "th",
-- "qu" zaehlen als einer); bei drei und mehr ein Silbenanfang wie "kr", "gr", "st", "str" ("An-griff", "Angriffs-kraft").
-- Gemessen wird in der Schrift der Namen.
local VOW = {}
for ch in ("aeiouyäöüéèàâêîôûAEIOUYÄÖÜÉ"):gmatch("[%z\1-\127\194-\244][\128-\191]*") do VOW[ch] = true end
local UNITS = { "sch", "ch", "ck", "ph", "th", "qu" }
local ONSET = { str = true, spr = true, schl = true, schm = true, schn = true, schr = true, schw = true, bl = true, br = true,
  dr = true, fl = true, fr = true, gl = true, gr = true, kl = true, kn = true, kr = true, pl = true, pr = true, tr = true,
  zw = true, sp = true, st = true }
local function Chars(w)
  local t = {}
  for ch in tostring(w or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do t[#t + 1] = ch end
  return t
end
-- erlaubte Trennstellen eines Worts: { k = Zeichen davor, dash = dort steht schon ein "-" }
function NL.RcSplitPoints(w)
  local ch = Chars(w)
  local n, units, i = #ch, {}, 1
  while i <= n do
    local len = 1
    for _, x in ipairs(UNITS) do
      local ok = true
      for k = 1, #x do if (ch[i + k - 1] or ""):lower() ~= x:sub(k, k) then ok = false break end end
      if ok then len = #x break end
    end
    units[#units + 1] = { at = i, vowel = (len == 1) and VOW[ch[i]] or false, dash = ch[i] == "-",
      text = table.concat(ch, "", i, i + len - 1):lower() }
    i = i + len
  end
  local pts = {}
  for _, u in ipairs(units) do if u.dash and u.at >= 3 and u.at <= n - 2 then pts[#pts + 1] = { k = u.at, dash = true } end end
  local k = 1
  while k <= #units do
    if units[k].vowel then
      local j = k + 1
      while j <= #units and not units[j].vowel and not units[j].dash do j = j + 1 end
      local nc = j - k - 1 -- Konsonanten zwischen zwei Vokalen
      if j <= #units and units[j].vowel and nc >= 1 then
        local cut = j - 1
        if nc >= 3 then
          for take = math.min(3, nc - 1), 2, -1 do
            local t = ""
            for q = j - take, j - 1 do t = t .. units[q].text end
            if ONSET[t] then cut = j - take break end
          end
        end
        local before = units[cut].at - 1
        if before >= 2 and n - before >= 2 then pts[#pts + 1] = { k = before } end
      end
      k = j
    else
      k = k + 1
    end
  end
  table.sort(pts, function(a, b) return a.k < b.k end)
  return pts, ch
end
local function Fits(t, maxw)
  local m = RC.meas
  if not m then
    m = RC.w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    m:Hide()
    RC.meas = m
  end
  m:SetText(t)
  local x = m:GetStringWidth() or 0
  if x == 0 and t ~= "" then return true end -- (nicht messbar: WoW bricht selbst um)
  return x <= maxw
end
local function Hyphenate(word, maxw)
  local out, rest = {}, word
  for _ = 1, 4 do
    if Fits(rest, maxw) then break end
    local pts, ch = NL.RcSplitPoints(rest)
    local best
    for _, pt in ipairs(pts) do
      if Fits(table.concat(ch, "", 1, pt.k) .. (pt.dash and "" or "-"), maxw) then best = pt end
    end
    if not best then break end -- (keine Trennstelle passt: WoW kuerzt das Wort mit "...")
    out[#out + 1] = table.concat(ch, "", 1, best.k) .. (best.dash and "" or "-")
    rest = table.concat(ch, "", best.k + 1)
  end
  out[#out + 1] = rest
  return out
end
-- Name in Zeilen (hoechstens drei), jede hoechstens maxw breit: { text = "Angriffs-\nkraft", n = 2 }
function NL.RcWrap(text, maxw)
  RC.wrap = RC.wrap or {}
  local key = maxw .. "\t" .. tostring(text or "")
  if RC.wrap[key] then return RC.wrap[key] end
  local lines, cur = {}, ""
  for word in tostring(text or ""):gmatch("%S+") do
    local try = (cur == "") and word or (cur .. " " .. word)
    if Fits(try, maxw) then
      cur = try
    else
      if cur ~= "" then lines[#lines + 1] = cur; cur = "" end
      local parts = Hyphenate(word, maxw)
      for i = 1, #parts - 1 do lines[#lines + 1] = parts[i] end
      cur = parts[#parts]
    end
  end
  if cur ~= "" then lines[#lines + 1] = cur end
  if #lines > 3 then -- (mehr als drei Zeilen: der Rest in die dritte, WoW kuerzt sie mit "...")
    local tail = lines[3]
    for i = 4, #lines do
      if tail:sub(-1) == "-" then tail = tail:sub(1, -2) .. lines[i] else tail = tail .. " " .. lines[i] end
      lines[i] = nil
    end
    lines[3] = tail
  end
  local res = { text = table.concat(lines, "\n"), n = math.max(1, #lines) }
  RC.wrap[key] = res
  return res
end
local function LayoutBar(rows)
  local w = RC.w
  for _, f in ipairs(RC.rows) do Off(f.btn); f:Hide() end
  for _, h in ipairs(RC.heads) do h.fs:Hide(); h.ln:Hide() end
  for _, x in ipairs({ w.who, w.sub, w.tl, w.tog, w.closeB }) do x:Hide() end
  NL.SetT(w.title, "NexLoot - Dir fehlt (Klick = nehmen)")
  w.mode:SetLabel("Liste")
  local n = #rows
  local lines = 1
  local gap = (rows.nReq > 0 and rows.nReq < n) and 14 or 0 -- 0.57.0: Luecke zwischen Pflicht und optional
  if not w.sep then
    w.sep = w:CreateTexture(nil, "ARTWORK")
    w.sep:SetWidth(1)
    w.sep:SetColorTexture(0.55, 0.62, 0.78, 0.5)
  end
  w.sep:SetShown(gap > 0)
  for i, r in ipairs(rows) do -- (0.56.18: alle Spalten gleich, STEP Pixel, das Symbol in der Mitte)
    local b = BarIcon(i)
    FillIcon(b, r)
    local wr = NL.RcWrap(b.lab:GetText(), STEP - 4)
    b.lab:SetText(wr.text)
    lines = math.max(lines, wr.n)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 12 + (i - 1) * STEP + (STEP - ICON) / 2 + ((not r.req) and gap or 0), -56)
    if gap > 0 and i == rows.nReq + 1 then
      w.sep:ClearAllPoints()
      w.sep:SetPoint("TOPLEFT", 12 + (i - 1) * STEP + gap / 2, -50)
      w.sep:SetHeight(ICON + 12)
    end
  end
  for i = n + 1, #RC.icons do Off(RC.icons[i]); RC.icons[i].lab:Hide() end
  w.done:ClearAllPoints()
  w.done:SetPoint("TOP", 0, -62)
  w.done:SetText(n == 0 and T("Alles drin - viel Erfolg!") or "")
  w.hint:Hide() -- (0.56.12: ohne Legende)
  if rows.nReq == 0 and n > 0 then NL.SetT(w.title, "NexLoot - Pflicht drin · optional (Klick = nehmen)") end -- 0.57.0
  local W = math.max(440, 24 + n * STEP + gap)
  w.timer:SetText("")
  if RC.endAt then -- 0.57.1: die Restzeit steht oben in der Kopfzeile - neben dem Titel Platz dafuer lassen
    w.htimer:SetText(T("noch %d s", 88))
    W = math.max(W, math.ceil(34 + (w.title:GetStringWidth() or 0) + 14 + (w.htimer:GetStringWidth() or 0) + 10 + 97))
  end
  w:SetWidth(W)
  w:SetHeight(56 + ICON + 4 + lines * 12 + 14) -- (Namen bis zu drei Zeilen; 0.57.1: unten weniger Rand, vorher 158 / 170)
end
-- neu aufbauen (nur ausserhalb des Kampfs); place = an den gespeicherten Platz
-- 0.62.7: Kurzform der Zeilen (Platz, Zustand, Minuten) - aendert sie sich, wird neu aufgebaut
function NL.RcSig(rows)
  local o = {}
  for _, r in ipairs(rows or {}) do o[#o + 1] = tostring(r.s and r.s.k) .. tostring(r.i) .. ":" .. tostring(r.st) .. ":" .. tostring(r.min) .. ":" .. tostring(r.id) end
  return table.concat(o, ",")
end
function NL.RcRefresh(place)
  local w = RC.w
  if not w or Combat() then return end
  local db = NL.ConsDB()
  local mode = (db and db.rcMode == "bar") and "bar" or "list"
  local moved = mode ~= RC.mode
  RC.mode = mode
  local rows = NL.RcRows()
  RC.cur = rows
  if mode == "bar" then LayoutBar(rows) else LayoutList(rows) end
  if place or moved then Place() end
  Timer()
  local act = 0
  for _, r in ipairs(rows) do if r.id and r.req then act = act + 1 end end -- 0.57.0: nur Pflicht haelt es offen
  if #rows == 0 or (rows.nReq == 0 and not RC.manual) then -- alles drin (0.57.0: beim Bereitschaftscheck: alle Pflicht-Cons): nach 3 s zu
    if not RC.closeAt then
      RC.closeAt = GetTime() + 3
      C_Timer.After(3.05, function()
        if RC.closeAt and GetTime() >= RC.closeAt - 0.05 and w:IsShown() and not Combat() then w:Hide() end
      end)
    end
  else
    RC.closeAt = nil
    -- (Bereitschaftscheck vorbei, nichts zu klicken - 0.62.9: aber nicht, solange etwas Pflicht ganz fehlt: sonst sah man es nie)
    -- 0.62.11: nur deshalb noch offen ("Bereit" geklickt bzw. selbst gestartet und vorbei): zu, sobald nichts Pflicht mehr ganz fehlt
    if not RC.manual and not NL.RcReqMiss(rows) and w:IsShown() and (RC.wantClose or (RC.rcDone and act == 0)) then w:Hide() end
  end
  return rows
end
-- oeffnen: beim Bereitschaftscheck (timeLeft = Sekunden, initiator = wer ihn gestartet hat) oder von Hand (manual).
-- true = Fenster ist offen.
local function MyName(name)
  if type(name) ~= "string" or name == "" then return false end
  if Canon(name) == ME then return true end
  local ok, same = pcall(UnitIsUnit or function() return false end, "player", name)
  return ok and same == true
end
function NL.RcOpen(timeLeft, manual, initiator)
  if Combat() then
    if manual then say("Im Kampf geht das nicht - danach noch einmal.") end
    return false
  end
  local ok, err = pcall(function()
    if not RC.w then Build() end
    RC.endAt = tonumber(timeLeft) and (GetTime() + tonumber(timeLeft)) or nil
    RC.closeAt, RC.rcDone, RC.manual, RC.wantClose = nil, false, manual and true or false, nil
    RC.fromRc = (not manual) and tonumber(timeLeft) ~= nil -- 0.56.12: vom Bereitschaftscheck (dann zu bei "Bereit")
    RC.mine = RC.fromRc and MyName(initiator) -- (selbst gestartet: WoW fragt dich nicht)
    local shown = RC.w:IsShown()
    NL.RcRefresh(not shown)
    RC.w:Show()
    if RC.w.Raise then RC.w:Raise() end
  end)
  if not ok then
    if geterrorhandler then geterrorhandler()(err) end
    return false
  end
  return RC.w ~= nil and RC.w:IsShown()
end

do -- Taschen, Buffs, Waffe aendern sich: neu aufbauen; Kampf beginnt: zu (kurz bevor die Kampfsperre beginnt)
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "WEAPON_ENCHANT_CHANGED",
    "PLAYER_REGEN_DISABLED", "READY_CHECK_FINISHED", "READY_CHECK_CONFIRM" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player") else pcall(ev.RegisterEvent, ev, "UNIT_AURA") end
  local soon = false
  ev:SetScript("OnEvent", function(_, e, a1, a2)
    local w = RC.w
    if not (w and w:IsShown()) then return end
    if e == "PLAYER_REGEN_DISABLED" then w:Hide() return end
    if e == "READY_CHECK_CONFIRM" then -- 0.56.12: du hast "Bereit" geklickt - zu, auch wenn noch etwas fehlt
      local unit, ready = Plain(a1), Plain(a2)
      -- 0.62.9: fehlt noch etwas Pflicht ganz (z. B. Waffenöl), bleibt es offen - "Bereit" wird oft sofort geklickt
      if RC.fromRc and not RC.mine and ready == true and unit and UnitIsUnit and UnitIsUnit(unit, "player") and not Combat() then
        if NL.RcReqMiss(RC.cur) then RC.wantClose = true
        else
          RC.fromRc = false
          w:Hide()
        end
      end
      return
    end
    if (e == "UNIT_AURA" or e == "UNIT_INVENTORY_CHANGED") and a1 ~= "player" then return end
    if e == "READY_CHECK_FINISHED" then
      RC.endAt, RC.rcDone = nil, true
      if RC.mine and RC.fromRc and not Combat() then -- (0.56.12: selbst gestartet - zu, wenn er vorbei ist)
        if NL.RcReqMiss(RC.cur) then RC.wantClose = true -- 0.62.11: wie bei allen anderen - offen, solange etwas Pflicht ganz fehlt
        else
          RC.fromRc = false
          w:Hide()
          return
        end
      end
    end
    if soon then return end
    soon = true
    C_Timer.After(0.3, function()
      soon = false
      if RC.w and RC.w:IsShown() then NL.RcRefresh() end
    end)
  end)
end

NL.SLASH = NL.SLASH or {}
NL.SLASH["check"] = function() NL.RcOpen(nil, true) end
NL.SLASH["bereit"] = NL.SLASH["check"]
NL.SLASH["essen"] = function() say(NL.ConsFoodWhy()) end -- 0.62.9: welcher Buff als Essen zaehlt
NL.SLASH["food"] = NL.SLASH["essen"]
