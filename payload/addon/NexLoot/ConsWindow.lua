-- NexLoot: Fenster "Consumables" (Offiziere und Raidleitung: wer hat was drin, 0.57.0: Bosskaempfe statt Uptime) und
-- "Consumables-Pflichtliste" (je Klasse und Spec, Vorlage aus wowsims Forever)
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, select, math, table, format =
  pairs, ipairs, type, tostring, tonumber, select, math, table, format

local W, H, RH, NROW = 900, 640, 32, 12
local X = { flask = 210, elix = 298, food = 422, weap = 510, extra = 606, pot = 666, expl = 732, up = 798 }
local FX, FCNT, FSW = 272, 206, 600 -- 0.57.0 Bosskaempfe: erste Spalte, "Nicht voll"; 0.58.0: Platz fuer die Pulls (alle nebeneinander)
local COL = { ok = { 0.30, 0.85, 0.40 }, low = { 1.00, 0.62, 0.15 }, miss = { 0.92, 0.30, 0.30 } }
local TXT = { ok = { 0.72, 0.70, 0.78 }, low = { 1.00, 0.63, 0.15 }, miss = { 1.00, 0.42, 0.42 }, off = { 0.40, 0.38, 0.46 },
  unk = { 0.40, 0.38, 0.46 } }
local NUMFONT = NumberFontNormalSmall and "NumberFontNormalSmall" or "GameFontHighlightSmall" -- 0.56.2: Zahl im Symbol (wie im Spiel)
NL.CONS_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function ClassTex(tex, cls)
  local tc = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]) or NL.CLASS_TC[cls]
  if tc then
    tex:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
    tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    tex:Show()
  else
    tex:Hide()
  end
end
local function FS(parent, font, x, y, w)
  local f = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  f:SetPoint("TOPLEFT", x, y)
  if w then
    f:SetWidth(w)
    f:SetWordWrap(false)
  end
  f:SetJustifyH("LEFT")
  return f
end
local function Dim(f, c) c = c or NL.C.dim; f:SetTextColor(c[1], c[2], c[3]); return f end
local function Mins(a)
  if not (a and a.x) then return "" end
  local m = math.max(0, math.ceil((a.x - time()) / 60))
  if m >= 60 then return format("%d:%02d h", math.floor(m / 60), m % 60) end
  return T("%d Min.", m)
end

-- Feld mit Symbol: ok gruen, low orange, miss rot mit x, unk ? (Waffe ohne NexLoot), opt = da, aber keine Pflicht
local function Cell(parent, size)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetSize(size, size)
  f:SetBackdrop(FLAT)
  f.ic = f:CreateTexture(nil, "ARTWORK")
  f.ic:SetPoint("TOPLEFT", 2, -2)
  f.ic:SetPoint("BOTTOMRIGHT", -2, 2)
  f.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.x = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.x:SetPoint("CENTER", 0, 0)
  f.n = f:CreateFontString(nil, "OVERLAY", NUMFONT) -- 0.56.2: Vorrat in der Tasche
  f.n:SetPoint("BOTTOMRIGHT", 0, 1)
  f.n:SetJustifyH("RIGHT")
  function f:SetCount(n, short)
    if not n then self.n:SetText("") return end
    self.n:SetText((n > 99) and "99+" or tostring(n))
    if short and n == 0 then self.n:SetTextColor(1, 0.42, 0.42)
    elseif short then self.n:SetTextColor(1, 0.63, 0.15)
    else self.n:SetTextColor(1, 1, 1) end
  end
  function f:Set(state, icon)
    if not state or state == "off" then self:Hide() return end
    self:Show()
    local C = NL.C
    NL.SetBG(self, C.input)
    self.ic:SetVertexColor(1, 1, 1)
    if state == "ok" or state == "low" or state == "opt" then
      local c = COL[state] or C.line2
      self:SetBackdropBorderColor(c[1], c[2], c[3], 1)
      self.ic:SetTexture(icon or 134400)
      self.ic:Show()
      self.x:SetText("")
    elseif state == "miss" then
      self:SetBackdropColor(0.92, 0.30, 0.30, 0.12)
      self:SetBackdropBorderColor(0.92, 0.30, 0.30, 1)
      self.ic:Hide()
      self.x:SetText("|cffff6a6a×|r")
    else
      NL.SetBD(self, C.line2)
      self.ic:Hide()
      self.x:SetText("|cff8a8699?|r")
    end
  end
  return f
end

-- Symbol eines Platzes: das gemeldete Item, sonst das Item der Vorlage
local function SlotIcon(c)
  local id = c.a and c.a.id or c.s.p
  return id and NL.ConsIcon(id) or 134400
end

---------------------------------------------------------------
-- Fenster "Consumables"
---------------------------------------------------------------
local u = { rows = {}, off = 0, filter = "all", view = "now", sessIdx = nil, shown = {} }
NL.consUI = u
local function RowTip(row)
  local res = row.res
  if not res then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(ColorName(res.name))
  GameTooltip:AddLine(NL.ConsProfName(res.prof), 0.75, 0.73, 0.82)
  if not res.nl then
    GameTooltip:AddLine(T(res.vis and "Ohne NexLoot: nur die Buffs, die man sieht (keine Waffe, keine Restzeit)." or "Noch nichts gemeldet."), 1, 0.63, 0.15, true)
  end
  for _, c in ipairs(res.cells) do
    if c.s.on or c.a then
      local tx, col
      if c.st == "ok" or c.st == "low" then
        tx = (c.a.id and NL.ConsName(c.a.id) or T("drin")) .. ((c.a.x) and (" · " .. Mins(c.a)) or "")
        if c.swap then tx = tx .. " · " .. T("nicht angelegt") end -- 0.63.0
        col = TXT[c.swap and "low" or c.st]
      elseif c.st == "miss" then
        tx, col = T("fehlt"), TXT.miss
      elseif c.st == "unk" then
        tx, col = T("unbekannt"), TXT.unk
      else
        tx, col = T("keine Pflicht"), TXT.off
      end
      if c.n then -- 0.56.2: Vorrat in der Tasche
        tx = tx .. "  " .. (c.short and ((c.n == 0) and "|cffff6a6a" or "|cffffa026") or "|cff9a94ab") .. T("· %d in der Tasche", c.n) .. "|r"
      end
      GameTooltip:AddDoubleLine(NL.ConsSlotName(c.s) .. (c.s.on and "" or (" " .. T("(optional)"))), tx, 0.85, 0.85, 0.9, col[1], col[2], col[3])
    end
  end
  local list = {} -- Traenke, Sprengstoff, Beschworenes in der Tasche (0.56.2: aus dem gemeldeten Vorrat, sonst aus CS)
  for id, n in pairs(res.bag or {}) do
    local k = NL.CONS[id] and NL.CONS[id].k
    if k == "P" or k == "X" or k == "C" then list[#list + 1] = { id = id, n = n } end
  end
  if #list > 0 then
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    local parts = {}
    for i = 1, math.min(8, #list) do parts[#parts + 1] = NL.ConsName(list[i].id) .. " ×" .. list[i].n end
    if #list > 8 then parts[#parts + 1] = T("+%d weitere", #list - 8) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(T("In der Tasche: %s", table.concat(parts, ", ")), 0.75, 0.73, 0.82, true)
  end
  if res.used and next(res.used) then
    local parts = {}
    for id, n in pairs(res.used) do parts[#parts + 1] = NL.ConsName(id) .. " ×" .. n end
    table.sort(parts)
    GameTooltip:AddLine(T("Letzter Boss benutzt: %s", table.concat(parts, ", ")), 0.75, 0.73, 0.82, true)
  end
  local fs = res.fs -- 0.57.0
  if fs and fs.n > 0 then
    GameTooltip:AddLine(T("Bosskämpfe heute: %d von %d nicht voll", fs.bad, fs.n), 0.75, 0.73, 0.82)
    if fs.bad > 0 then GameTooltip:AddLine(T("Fehlte beim Pull: %s", NL.ConsMostText(fs.miss)), 1, 0.42, 0.42, true) end
  end
  GameTooltip:Show()
end
---------------------------------------------------------------
-- 0.57.0: Ansicht "Bosskämpfe": je Spieler und Pull ein Feld - gruen: alle Pflicht-Buffs drin, rot mit Zahl: so viele fehlten
-- beim Pull, oranger Punkt: im Kampf ausgelaufen (nur Hinweis), Punkt: nicht dabei. Maus: Details, Klick: anfluestern.
---------------------------------------------------------------
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local function Dur(d) return format("%d:%02d", math.floor((d or 0) / 60), (d or 0) % 60) end
local function FightTip(self)
  local f, name, ev = self.fight, self.who, self.ev
  if not (f and name) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(tostring(f.n or ("#" .. tostring(f.e))) .. " - " .. T(f.ok and "Kill" or "Wipe"), 1, 1, 1)
  GameTooltip:AddLine(date("%H:%M", f.t or 0) .. ((f.d and f.d > 0) and ("  ·  " .. T("%s Min.", Dur(f.d))) or ""), 0.62, 0.6, 0.68)
  local p = type(f.p) == "table" and f.p[name] or nil -- 0.58.0: Spec aus dem Kampf (festgelegt / gemeldet)
  local prof = (ev and ev.pr) or (type(p) == "table" and NL.ConsFightProf(p, name)) or NL.ConsProfOf(name)
  GameTooltip:AddLine(ColorName(name) .. "  |cff9a94ab" .. NL.ConsProfName(prof) .. ((type(p) == "table" and p.pro) and ("  ·  " .. T("Spec von Hand festgelegt")) or "") .. "|r")
  if NL.ConsIsShort(f) then GameTooltip:AddLine(T("Kurzer Pull (unter 20 s)."), 0.62, 0.6, 0.68) end
  if self.dead then
    GameTooltip:AddLine(T("Beim Pull tot - zählt nicht."), 0.62, 0.6, 0.68, true)
  elseif not ev then
    GameTooltip:AddLine(T("Nicht dabei (oder keine Daten)."), 0.62, 0.6, 0.68, true)
  else
    if #ev.m > 0 then
      local l = {}
      for _, d in ipairs(ev.m) do l[#l + 1] = NL.ConsDescName(d) end
      GameTooltip:AddLine(T("Fehlte beim Pull: %s", table.concat(l, ", ")), 1, 0.42, 0.42, true)
    else
      GameTooltip:AddLine(T("Alle Pflicht-Buffs drin."), 0.30, 0.85, 0.40)
    end
    local x = {}
    for d, sec in pairs(ev.x or {}) do x[#x + 1] = T("%s (nach %s)", NL.ConsDescName(d), Dur(sec)) end
    if #x > 0 then
      table.sort(x)
      GameTooltip:AddLine(T("Im Kampf ausgelaufen: %s - nur ein Hinweis, zählt nicht.", table.concat(x, ", ")), 1, 0.63, 0.15, true)
    end
    if ev.ap then GameTooltip:AddLine(T("Ungefähr (älteres NexLoot)"), 0.62, 0.6, 0.68, true) end
    if #ev.m > 0 and name ~= ME then GameTooltip:AddLine(T("Klick: %s anflüstern, was gefehlt hat", name:match("^(%S+)") or name), 0.6, 0.6, 0.7) end
  end
  GameTooltip:Show()
end
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" -- 0.58.0: beim Pull tot
local function FightCell(parent)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(20, 20)
  b:SetBackdrop(FLAT)
  b.ic = b:CreateTexture(nil, "ARTWORK")
  b.ic:SetPoint("TOPLEFT", 2, -2)
  b.ic:SetPoint("BOTTOMRIGHT", -2, 2)
  b.ic:SetTexture(READY)
  b.x = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.x:SetPoint("CENTER", 0, 0)
  b.dot = b:CreateTexture(nil, "OVERLAY")
  b.dot:SetSize(6, 6)
  b.dot:SetPoint("TOPRIGHT", 1, 1)
  b.dot:SetColorTexture(1, 0.62, 0.15, 1)
  b:SetScript("OnEnter", FightTip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(self, btn)
    if btn == "RightButton" then -- 0.58.0: wie auf dem Namen - Spec festlegen
      if self.who and NL.ConsSpecMenu then NL.ConsSpecMenu(self, self.who) end
      return
    end
    if self.ev and #self.ev.m > 0 and self.who and self.who ~= ME then NL.ConsFightWhisper(self.who, self.fight, self.ev) end
  end)
  -- dead: beim Pull tot (0.58.0), size: Kantenlaenge (0.58.0: je nach Anzahl der Pulls, Standard 20)
  function b:Put(fight, who, ev, dead, size)
    self.fight, self.who, self.ev, self.dead = fight, who, ev, dead and true or nil
    size = size or 20
    if self.sz ~= size then
      self.sz = size
      self:SetSize(size, size)
      local i = (size >= 18) and 2 or 1
      self.ic:ClearAllPoints()
      self.ic:SetPoint("TOPLEFT", i, -i)
      self.ic:SetPoint("BOTTOMRIGHT", -i, i)
      local d = (size >= 18) and 6 or 4
      self.dot:SetSize(d, d)
    end
    self.dot:SetShown(not dead and ev ~= nil and next(ev.x or {}) ~= nil)
    if dead then
      self:SetBackdropColor(0.55, 0.53, 0.62, 0.10)
      self:SetBackdropBorderColor(0.55, 0.53, 0.62, 0.40)
      self.ic:SetTexture(SKULL)
      self.ic:SetAlpha(0.8)
      self.ic:Show()
      self.x:SetText("")
    elseif not ev then
      self:SetBackdropColor(0, 0, 0, 0)
      self:SetBackdropBorderColor(0, 0, 0, 0)
      self.ic:Hide()
      self.x:SetText("|cff6d6884·|r")
    elseif #ev.m == 0 then
      self:SetBackdropColor(0.30, 0.85, 0.40, 0.14)
      self:SetBackdropBorderColor(0.30, 0.85, 0.40, 0.75)
      self.ic:SetTexture(READY)
      self.ic:SetAlpha(1)
      self.ic:Show()
      self.x:SetText("")
    else
      self:SetBackdropColor(0.92, 0.30, 0.30, 0.30)
      self:SetBackdropBorderColor(0.92, 0.30, 0.30, 1)
      self.ic:Hide()
      self.x:SetText("|cffffe0e0" .. #ev.m .. "|r")
    end
    self:Show()
  end
  return b
end
NL.ConsFightCell = FightCell
-- Tooltip einer Zeile (Bosskaempfe): die Kaempfe, die nicht voll waren
local function FightsRowTip(row)
  local res = row.res
  if not res then return end
  local o = res.fs
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(ColorName(res.name))
  GameTooltip:AddLine(NL.ConsSpecLine(o, res.prof, true), 0.75, 0.73, 0.82, true) -- 0.58.0: Spec(s) aus den Kaempfen
  if not o then
    GameTooltip:AddLine(T("Keine Bosskämpfe an diesem Abend."), 0.62, 0.6, 0.68)
  elseif o.n > 0 then
    if o.bad > 0 then
      GameTooltip:AddLine(T("%d von %d Bosskämpfen nicht voll", o.bad, o.n), 1, 0.42, 0.42)
      GameTooltip:AddLine(T("Am häufigsten gefehlt: %s", NL.ConsMostText(o.miss, 4, ", ")), 1, 0.82, 0.42, true) -- 0.58.0
    else
      GameTooltip:AddLine(T("In allen %d Bosskämpfen alles drin.", o.n), 0.30, 0.85, 0.40)
    end
    local from = math.max(1, #o.list - 9) -- (die letzten 10)
    if from > 1 then GameTooltip:AddLine(T("... und %d frühere", from - 1), 0.62, 0.6, 0.68) end
    for i = from, #o.list do
      local x = o.list[i]
      local l = {}
      for _, d in ipairs(x.ev.m) do l[#l + 1] = NL.ConsDescShort(d) end
      GameTooltip:AddDoubleLine(date("%H:%M", x.b.t or 0) .. "  " .. NL.Utf8Cut(tostring(x.b.n or "?"), 30) .. " (" .. T(x.b.ok and "Kill" or "Wipe") .. ")",
        table.concat(l, ", "), 0.85, 0.85, 0.9, 1, 0.42, 0.42)
    end
    if next(o.ran) then GameTooltip:AddLine(T("Im Kampf ausgelaufen (nur Hinweis): %s", NL.ConsMostText(o.ran)), 1, 0.63, 0.15, true) end
  end
  local nd = 0
  for _ in pairs(o and o.dead or {}) do nd = nd + 1 end
  if nd > 0 then GameTooltip:AddLine(T("%d× beim Pull tot (zählt nicht)", nd), 0.62, 0.6, 0.68) end
  GameTooltip:AddLine(T("Rechtsklick: Spec für diese Bosskämpfe festlegen"), 0.6, 0.6, 0.7)
  GameTooltip:Show()
end
-- 0.58.0: Spec(s) eines Spielers in den gezeigten Kaempfen ("Schatten -> Disziplin"), long: mit Klasse
function NL.ConsSpecLine(o, prof, long)
  local function N(k) if long then return NL.ConsProfName(k) end return NL.ConsProfName(k, false) end
  local l = {}
  for _, k in ipairs(o and o.specs or {}) do l[#l + 1] = N(k) end
  if #l == 0 then return N(prof) end
  return table.concat(l, " |cffffa026->|r ")
end
local function MakeRow(parent, i)
  local r = CreateFrame("Button", nil, parent, "BackdropTemplate")
  r:SetSize(W - 32, RH)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * RH)
  r:SetBackdrop(FLAT)
  r.cls = r:CreateTexture(nil, "ARTWORK")
  r.cls:SetSize(16, 16)
  r.cls:SetPoint("TOPLEFT", 4, -8)
  r.name = FS(r, "GameFontHighlight", 26, -3, 172)
  r.sub = Dim(FS(r, "GameFontHighlightSmall", 26, -18, 172))
  r.now = CreateFrame("Frame", nil, r)
  r.now:SetAllPoints()
  local n = r.now
  r.flask = Cell(n, 24)
  r.flask:SetPoint("TOPLEFT", X.flask - 10, -4)
  r.flaskT = FS(n, nil, X.flask + 20, -10, 54)
  r.el = {}
  for j = 1, 3 do
    r.el[j] = Cell(n, 22)
    r.el[j]:SetPoint("TOPLEFT", X.elix - 10 + (j - 1) * 25, -5)
  end
  r.elT = FS(n, nil, X.elix + 68, -10, 50)
  r.food = Cell(n, 24)
  r.food:SetPoint("TOPLEFT", X.food - 10, -4)
  r.foodT = FS(n, nil, X.food + 20, -10, 54)
  r.w = {}
  for j = 1, 2 do
    r.w[j] = Cell(n, 22)
    r.w[j]:SetPoint("TOPLEFT", X.weap - 10 + (j - 1) * 25, -5)
  end
  r.wT = FS(n, nil, X.weap + 44, -10, 46)
  r.ex = {}
  for j = 1, 2 do
    r.ex[j] = Cell(n, 22)
    r.ex[j]:SetPoint("TOPLEFT", X.extra - 10 + (j - 1) * 25, -5)
  end
  r.potI = n:CreateTexture(nil, "ARTWORK")
  r.potI:SetSize(18, 18)
  r.potI:SetPoint("TOPLEFT", X.pot - 10, -7)
  r.potI:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.potT = FS(n, nil, X.pot + 20, -10, 34) -- (0.56.2: etwas weiter rechts - im Symbol steht jetzt die Zahl in der Tasche)
  r.potN = n:CreateFontString(nil, "OVERLAY", NUMFONT) -- 0.56.2: in der Tasche
  r.potN:SetPoint("BOTTOMRIGHT", r.potI, "BOTTOMRIGHT", 3, -2)
  r.potN:SetTextColor(1, 1, 1)
  r.xI = n:CreateTexture(nil, "ARTWORK")
  r.xI:SetSize(18, 18)
  r.xI:SetPoint("TOPLEFT", X.expl - 10, -7)
  r.xI:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.xT = FS(n, nil, X.expl + 20, -10, 34)
  r.xN = n:CreateFontString(nil, "OVERLAY", NUMFONT)
  r.xN:SetPoint("BOTTOMRIGHT", r.xI, "BOTTOMRIGHT", 3, -2)
  r.xN:SetTextColor(1, 1, 1)
  r.fN = FS(n, nil, X.up - 10, -4, 86) -- 0.57.0: Bosskaempfe heute: nicht voll / alle
  r.fM = Dim(FS(n, nil, X.up - 10, -17, 86))
  r.sess = CreateFrame("Frame", nil, r) -- 0.57.0: Ansicht Bosskaempfe
  r.sess:SetAllPoints()
  r.sess:Hide()
  r.fCnt = FS(r.sess, "GameFontHighlight", FCNT - 10, -9, 64)
  r.fc = {} -- 0.58.0: Felder je Pull - so viele wie gerade gebraucht (Groesse je nach Anzahl)
  r:SetScript("OnEnter", function(self) if u.view == "sess" then FightsRowTip(self) else RowTip(self) end end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp") -- 0.58.0: Rechtsklick (Bosskaempfe): Spec festlegen
  r:SetScript("OnClick", function(self, btn)
    if btn == "RightButton" and u.view == "sess" and self.res then NL.ConsSpecMenu(self, self.res.name) end
  end)
  return r
end

local function Build()
  if u.w then return u.w end
  local C = NL.C
  local w = Window("NexLootConsFrame", W, H, "NexLoot - Consumables")
  w:SetPoint("CENTER")
  u.w = w
  u.sub = FS(w, "GameFontHighlightSmall", 14, -42, 560)
  u.right = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.right:SetPoint("TOPRIGHT", -14, -42)
  Dim(u.right)
  u.sum = FS(w, "GameFontHighlightSmall", 14, -60, W - 28)
  -- Filter
  u.fAll = FlatButton(w, "Alle", 46, 22)
  u.fAll:SetPoint("TOPLEFT", 14, -80)
  u.fMiss = FlatButton(w, "Fehlt etwas", 104, 22)
  u.fMiss:SetPoint("LEFT", u.fAll, "RIGHT", 4, 0)
  u.fLow = FlatButton(w, "Läuft ab", 88, 22)
  u.fLow:SetPoint("LEFT", u.fMiss, "RIGHT", 4, 0)
  u.fShort = FlatButton(w, "Vorrat knapp", 112, 22) -- 0.56.2
  u.fShort:SetPoint("LEFT", u.fLow, "RIGHT", 4, 0)
  u.fAll:SetScript("OnClick", function() u.filter = "all"; u.off = 0; NL.RefreshCons() end)
  u.fMiss:SetScript("OnClick", function() u.filter = "miss"; u.off = 0; NL.RefreshCons() end)
  u.fLow:SetScript("OnClick", function() u.filter = "low"; u.off = 0; NL.RefreshCons() end)
  u.fShort:SetScript("OnClick", function() u.filter = "short"; u.off = 0; NL.RefreshCons() end)
  u.fShort:Tip("ANCHOR_TOP", function() return "Vorrat knapp", "Weniger in der Tasche als in der Pflichtliste eingestellt („Vorrat knapp“ unter) - nur Pflicht-Plätze, nur wer NexLoot ab 0.56.2 hat." end)
  u.fCls = {}
  local last = u.fShort
  for i, cls in ipairs(NL.CONS_CLASSES) do
    local b = FlatButton(w, "", 24, 22)
    b:SetPoint("LEFT", last, "RIGHT", (i == 1) and 8 or 2, 0)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("CENTER")
    ClassTex(b.icon, cls)
    b.cls = cls
    b:SetScript("OnClick", function(self) u.filter = (u.filter == self.cls) and "all" or self.cls; u.off = 0; NL.RefreshCons() end)
    b:Tip("ANCHOR_TOP", function(self)
      return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[self.cls]) or self.cls, "Nur diese Klasse zeigen (noch mal klicken: alle)."
    end)
    u.fCls[i] = b
    last = b
  end
  u.shortB = FlatButton(w, "Unter 20 s ausblenden", 170, 22) -- 0.58.0: Pulls unter 20 s zaehlen nicht (Klick: an/aus)
  u.shortB:SetPoint("LEFT", last, "RIGHT", 8, 0)
  u.shortB:SetScript("OnClick", function()
    local db = NL.ConsDB()
    if db then db.shortOff = (not db.shortOff) or nil end
    u.fOff = nil
    NL.RefreshCons()
  end)
  u.shortB.tipKeep = true -- (0.61.2: wie viele ausgeblendet sind)
  u.shortB:Tip("ANCHOR_TOP", function()
    if NL.ConsShortOn() then
      return "Pulls unter 20 s: ausgeblendet", T("Kurze Pulls (z. B. aus Versehen angezogen und gleich zurückgesetzt) zählen nicht - auch nicht im Raid-Chat. Gerade ausgeblendet: %d. Klick: zeigen und mitzählen.", u.nShort or 0)
    end
    return "Pulls unter 20 s: werden gezeigt", "Kurze Pulls zählen gerade mit. Klick: ausblenden."
  end)
  u.askB = FlatButton(w, "Jetzt abfragen", 104, 22)
  u.askB:SetPoint("TOPRIGHT", -14, -80)
  u.askB:SetScript("OnClick", function() NL.ConsAsk(); C_Timer.After(4, NL.RefreshCons) end)
  u.askB:Tip("ANCHOR_TOP", function() return "Jetzt abfragen", "Alle im Raid mit NexLoot schicken ihren Stand sofort (sonst bei jeder Änderung und beim Bereitschaftscheck)." end)
  u.sessB = FlatButton(w, "Bosskämpfe", 92, 22)
  u.sessB:SetPoint("RIGHT", u.askB, "LEFT", -10, 0)
  u.nowB = FlatButton(w, "Jetzt", 56, 22)
  u.nowB:SetPoint("RIGHT", u.sessB, "LEFT", -3, 0)
  u.nowB:SetScript("OnClick", function() u.view = "now"; NL.RefreshCons() end)
  u.sessB:SetScript("OnClick", function() u.view = "sess"; u.sessIdx = nil; NL.RefreshCons() end)
  u.sessB:Tip("ANCHOR_TOP", function() return "Bosskämpfe", "Jeder Pull ein Bosskampf (Kill oder Wipe): wer hatte beim Pull nicht alle Pflicht-Buffs drin? Je Raidabend (gespeichert: die letzten 8)." end)
  -- 0.58.0: Raidabend und Boss aus einer Liste (statt blaettern); rechts: wird in diesem Raid aufgezeichnet?
  local function DDButton(wd)
    local b = FlatButton(w, "", wd, 20)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetPoint("RIGHT", -20, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetSize(14, 14)
    b.arrow:SetPoint("RIGHT", -4, 0)
    b.arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    return b
  end
  u.sessDD = DDButton(250)
  u.sessDD:SetPoint("TOPLEFT", 14, -38)
  u.sessDD:SetScript("OnClick", function(self) NL.ConsSessMenu(self) end)
  u.sessDD:Tip("ANCHOR_TOP", function() return "Raidabend", "Gespeichert sind die letzten 8 Raidabende (ein neuer beginnt, wenn der letzte Bosskampf über 4 Stunden her ist)." end)
  u.bossDD = DDButton(230)
  u.bossDD:SetPoint("LEFT", u.sessDD, "RIGHT", 6, 0)
  u.bossDD:SetScript("OnClick", function(self) NL.ConsBossMenu(self) end)
  u.bossDD:Tip("ANCHOR_TOP", function() return "Boss", "Alle Bosse des Abends oder nur einer - mit allen Pulls (Kills und Wipes) und der Uhrzeit." end)
  u.recF = CreateFrame("Frame", nil, w)
  u.recF:SetSize(160, 18)
  u.recF:SetPoint("TOPRIGHT", -14, -39)
  u.recF:EnableMouse(true)
  u.recT = u.recF:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.recT:SetPoint("RIGHT", 0, 0)
  u.recT:SetJustifyH("RIGHT")
  u.recF:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText(T("Aufzeichnung der Bosskämpfe"))
    local by = NL.ConsUseBy and NL.ConsUseBy()
    if by == ME then GameTooltip:AddLine(T("An: du verwendest NexLoot in diesem Raid."), 0.30, 0.85, 0.40, true)
    elseif by then GameTooltip:AddLine(T("An: %s verwendet NexLoot in diesem Raid.", by:match("^[^-]+") or by), 0.30, 0.85, 0.40, true)
    else GameTooltip:AddLine(T("Aus: NexLoot ist in diesem Raid nicht an - es wird nichts aufgezeichnet."), 1, 0.42, 0.42, true) end
    GameTooltip:Show()
  end)
  u.recF:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Kopf der Tabelle
  u.th = Panel(w, C.head, 1)
  u.th:SetPoint("TOPLEFT", 10, -112)
  u.th:SetSize(W - 20, 22)
  NL.Role(u.th, "thead")
  u.hNow = {}
  for _, c in ipairs({ { "Spieler", 14 }, { "Fläschchen", X.flask }, { "Elixiere", X.elix }, { "Essen", X.food }, { "Waffe", X.weap },
    { "Extras", X.extra }, { "Tränke", X.pot }, { "Sprengstoff", X.expl }, { "Bosskämpfe", X.up } }) do
    local h = NL.Label(u.th, "GameFontNormalSmall", c[1], "TOPLEFT", c[2] - 10, -5)
    NL.HeadColor(h)
    u.hNow[#u.hNow + 1] = h
  end
  -- 0.57.0: Kopf der Bosskaempfe: "Nicht voll", je Pull eine Spalte - alle Bosse: Boss darueber, K/W; 0.58.0: ein Boss: Uhrzeit,
  -- Kill/Wipe ("Was fehlte" steht jetzt im Tooltip des Namens). Beschriftungen: so viele wie gebraucht.
  u.hFc = NL.Label(u.th, "GameFontNormalSmall", "Nicht voll", "TOPLEFT", FCNT - 10, -10)
  NL.HeadColor(u.hFc)
  u.hFk, u.hFt, u.hFg, u.hFl = {}, {}, {}, {}
  u.fPrev = FlatButton(u.th, "<", 18, 16)
  u.fNext = FlatButton(u.th, ">", 18, 16)
  u.fNext:SetPoint("TOPRIGHT", -6, -8)
  u.fPrev:SetPoint("RIGHT", u.fNext, "LEFT", -3, 0)
  u.fPrev:SetScript("OnClick", function() u.fOff = math.max(0, (u.fOff or u.fMaxOff or 0) - math.max(1, (u.fV or 4) - 2)); NL.RefreshCons() end)
  u.fNext:SetScript("OnClick", function()
    local x = (u.fOff or u.fMaxOff or 0) + math.max(1, (u.fV or 4) - 2)
    u.fOff = (x < (u.fMaxOff or 0)) and x or nil -- (nil: am Ende - neue Pulls kommen dazu)
    NL.RefreshCons()
  end)
  u.fPrev:Tip("ANCHOR_TOP", function() return "Frühere Bosskämpfe", nil end)
  u.fNext:Tip("ANCHOR_TOP", function() return "Spätere Bosskämpfe", nil end)
  -- Zeilen
  u.list = CreateFrame("Frame", nil, w)
  u.list:SetPoint("TOPLEFT", 10, -136)
  u.list:SetSize(W - 32, NROW * RH)
  u.list:EnableMouseWheel(true)
  u.list:SetScript("OnMouseWheel", function(_, d)
    if NL.WheelScale and NL.WheelScale(w, d) then return end
    u.off = math.max(0, math.min((u.max or 0), u.off - d * 3))
    NL.RefreshCons()
  end)
  for i = 1, NROW do u.rows[i] = MakeRow(u.list, i) end
  u.track = w:CreateTexture(nil, "ARTWORK")
  u.track:SetPoint("TOPLEFT", W - 16, -136)
  u.lt = -136
  u.track:SetSize(3, NROW * RH)
  u.track:SetColorTexture(0.10, 0.09, 0.14, 1)
  u.thumb = w:CreateTexture(nil, "OVERLAY")
  u.thumb:SetWidth(3)
  u.thumb:SetColorTexture(0.33, 0.31, 0.42, 1)
  u.empty = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  u.empty:SetPoint("TOP", 0, -200)
  u.empty:SetWidth(600)
  Dim(u.empty)
  -- Legende
  local ly = -136 - NROW * RH - 10
  u.leg = {}
  local lx = 14
  for _, l in ipairs({ { "ok", "drin" }, { "low", "läuft bald ab" }, { "miss", "fehlt" }, { "unk", "unbekannt (ohne NexLoot)" } }) do
    local c = Cell(w, 16)
    c:SetPoint("TOPLEFT", lx, ly + 1)
    c:Set(l[1], (l[1] == "ok" or l[1] == "low") and 134400 or nil)
    c.ic:Hide()
    local t = Dim(NL.Label(w, "GameFontHighlightSmall", l[2], "TOPLEFT", lx + 22, ly - 1))
    u.leg[#u.leg + 1] = c
    u.leg[#u.leg + 1] = t
    lx = lx + 22 + #T(l[2]) * 5.6 + 18
  end
  do -- 0.56.2: Zahl im Symbol = Vorrat in der Tasche
    local c = Cell(w, 16)
    c:SetPoint("TOPLEFT", lx, ly + 1)
    c:Set("unk")
    c.x:SetText("")
    c:SetCount(3)
    local t = Dim(NL.Label(w, "GameFontHighlightSmall", "Zahl = so viele in der Tasche (orange: knapp)", "TOPLEFT", lx + 22, ly - 1))
    u.leg[#u.leg + 1] = c
    u.leg[#u.leg + 1] = t
  end
  u.legF = {} -- 0.57.0: Legende der Bosskaempfe
  do
    local x, y = 14, ly - 9
    local smp = { { "ok", "voll" }, { "miss", "fehlte beim Pull (Zahl = wie viele)" }, { "ran", "lief im Kampf aus (Hinweis)" },
      { "dead", "tot beim Pull (zählt nicht)" }, { "none", "nicht dabei" } } -- (0.58.0: + tot beim Pull)
    for _, l in ipairs(smp) do
      local c = FightCell(w)
      c:SetPoint("TOPLEFT", x, y + 2)
      c:EnableMouse(false)
      local ev = (l[1] == "ok" and { m = {}, x = {} }) or (l[1] == "miss" and { m = { "S|||", "F|||" }, x = {} })
        or (l[1] == "ran" and { m = {}, x = { ["S|||"] = 60 } }) or nil
      c:Put(nil, nil, ev, l[1] == "dead")
      local t = Dim(NL.Label(w, "GameFontHighlightSmall", l[2], "TOPLEFT", x + 26, y - 2))
      u.legF[#u.legF + 1] = c
      u.legF[#u.legF + 1] = t
      local tw = t.GetStringWidth and t:GetStringWidth() or 0
      x = x + 26 + ((tw > 0) and tw or (#T(l[2]) * 5.6)) + 20
    end
  end
  u.note = Dim(FS(w, "GameFontHighlightSmall", 14, ly - 22, W - 28))
  -- Knoepfe
  u.whB = FlatButton(w, "Fehlende anflüstern", 140, 24)
  u.whB:SetPoint("BOTTOMLEFT", 14, 12)
  u.whB.tint = { 1.00, 0.62, 0.15 }
  u.whB:Paint()
  u.whB:SetScript("OnClick", function() NL.ConsScanOthers(); NL.ConsWhisperMissing() end)
  u.whB:Tip("ANCHOR_TOP", function() return "Fehlende anflüstern", "Jeder, dem eine Pflicht fehlt oder bald abläuft, bekommt eine Nachricht mit dem, was fehlt." end)
  u.rcB = FlatButton(w, "Fehlende in den Raid-Chat", 176, 24)
  u.rcB:SetPoint("LEFT", u.whB, "RIGHT", 6, 0)
  u.rcB:SetScript("OnClick", function()
    if u.view == "sess" then NL.ConsFightsReport(u.curSess, u.boss) else NL.ConsScanOthers(); NL.ConsRaidReport() end -- 0.57.0 (0.58.0: + Boss)
  end)
  u.shB = FlatButton(w, "Knappen Vorrat anflüstern", 172, 24) -- 0.56.2
  u.shB:SetPoint("LEFT", u.rcB, "RIGHT", 6, 0)
  u.shB:SetScript("OnClick", function() NL.ConsWhisperShort() end)
  u.shB:Tip("ANCHOR_TOP", function() return "Knappen Vorrat anflüstern", "Wer von einem Pflicht-Consumable weniger in der Tasche hat als eingestellt (Pflichtliste), bekommt eine Nachricht, was knapp ist. Zählen kann NexLoot nur bei Spielern mit NexLoot ab 0.56.2." end)
  u.listB = FlatButton(w, "Pflichtliste ...", 112, 24)
  u.listB:SetPoint("LEFT", u.shB, "RIGHT", 6, 0)
  u.listB:SetScript("OnClick", function() NL.ShowConsList() end)
  u.foot = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.foot:SetPoint("BOTTOMRIGHT", -14, 18)
  Dim(u.foot)
  NL.SetT(u.foot, "nur für Offiziere und Raidleitung")
  w:SetScript("OnShow", function()
    NL.ConsScanOthers()
    NL.RefreshCons()
    if u.tk then u.tk:Cancel() end
    local n = 0
    u.tk = C_Timer.NewTicker(2, function()
      if not w:IsShown() then if u.tk then u.tk:Cancel(); u.tk = nil end return end
      n = n + 1
      if n % 5 == 0 then NL.ConsScanOthers() end
      NL.RefreshCons()
    end)
  end)
  w:SetScript("OnHide", function() if u.tk then u.tk:Cancel(); u.tk = nil end end)
  return w
end

local function SortRes(a, b)
  local pa, pb = NL.CONS_PROF[a.prof or ""], NL.CONS_PROF[b.prof or ""]
  local ra, rb = pa and NL.CONS_ROLE_ORDER[pa.r] or 9, pb and NL.CONS_ROLE_ORDER[pb.r] or 9
  if ra ~= rb then return ra < rb end
  local ca, cb = NL.CONS_CLASS_ORDER[a.cls or ""] or 99, NL.CONS_CLASS_ORDER[b.cls or ""] or 99
  if ca ~= cb then return ca < cb end
  return a.name < b.name
end
local function PaintNow(r, res)
  local cells = { F = {}, E = {}, S = {}, W = {}, O = {}, J = {} }
  for _, c in ipairs(res.cells) do
    if c.s.on or c.st == "ok" or c.st == "low" then
      local t = cells[c.s.k] or (c.s.k == "A" and cells.J) -- (0.63.0: Munition bei den Extras)
      if t then t[#t + 1] = c end
    end
  end
  local function Put(cell, c) -- Symbol, Rahmen, Vorrat in der Tasche (0.56.2); nil = leer
    if not c then cell:Set(nil); cell:SetCount(nil) return end
    local st = c.st
    if not c.s.on and (st == "ok" or st == "low") then st = "opt" end
    cell:Set(st, SlotIcon(c))
    cell:SetCount(c.n, c.short)
  end
  local function ReqFirst(list) -- Pflicht zuerst, sonst wie in der Liste
    local req, opt = {}, {}
    for _, c in ipairs(list) do if c.s.on then req[#req + 1] = c else opt[#opt + 1] = c end end
    for _, c in ipairs(opt) do req[#req + 1] = c end
    return req
  end
  local function One(cell, txt, c)
    Put(cell, c)
    if not c then txt:SetText("") return end
    if c.st == "ok" or c.st == "low" then
      txt:SetText(c.a.x and Mins(c.a) or (res.nl and "" or T("sichtbar")))
    elseif c.st == "miss" then
      txt:SetText(T("fehlt"))
    elseif c.st == "unk" then
      txt:SetText(T("unbekannt"))
    else
      txt:SetText("")
    end
    local col = TXT[c.st] or TXT.ok
    txt:SetTextColor(col[1], col[2], col[3])
  end
  One(r.flask, r.flaskT, cells.F[1])
  One(r.food, r.foodT, cells.S[1])
  cells.E = ReqFirst(cells.E) -- (0.56.3: mit den Rollen gibt es mehr Plaetze)
  -- Elixiere: bis zu 3, Text = was fehlt oder die kuerzeste Restzeit
  local worst
  for j = 1, 3 do
    local c = cells.E[j]
    Put(r.el[j], c)
    if c and c.s.on and (not worst or c.st == "miss" or (c.st == "low" and worst.st ~= "miss") or
      (c.st == "ok" and worst.st == "ok" and c.a and c.a.x and worst.a and worst.a.x and c.a.x < worst.a.x)) then worst = c end
  end
  local nMiss = 0
  for _, c in ipairs(cells.E) do if c.st == "miss" then nMiss = nMiss + 1 end end
  r.elT:ClearAllPoints()
  r.elT:SetPoint("TOPLEFT", X.elix - 10 + math.max(1, math.min(3, #cells.E)) * 25 + 4, -10)
  if nMiss > 0 then
    r.elT:SetText(T("%d fehlt", nMiss))
    r.elT:SetTextColor(TXT.miss[1], TXT.miss[2], TXT.miss[3])
  elseif worst and worst.a then
    r.elT:SetText(worst.a.x and Mins(worst.a) or (res.nl and "" or T("sichtbar")))
    local col = TXT[worst.st] or TXT.ok
    r.elT:SetTextColor(col[1], col[2], col[3])
  else
    r.elT:SetText((#cells.E > 3) and ("+" .. (#cells.E - 3)) or "")
    Dim(r.elT)
  end
  -- Waffe (Haupthand, Nebenhand)
  local wc = { cells.W[1], cells.O[1] }
  local wt
  for j = 1, 2 do
    local c = wc[j]
    Put(r.w[j], c)
    if c and (not wt or c.st == "miss" or (c.st == "low" and wt.st ~= "miss")) then wt = c end
  end
  r.wT:ClearAllPoints()
  r.wT:SetPoint("TOPLEFT", X.weap - 10 + ((wc[2] and 2) or 1) * 25 + 4, -10)
  if wt then
    if wt.st == "miss" then r.wT:SetText(T("fehlt"))
    elseif wt.st == "unk" then r.wT:SetText("?")
    else r.wT:SetText(wt.a and Mins(wt.a) or "") end
    local col = TXT[wt.st] or TXT.ok
    r.wT:SetTextColor(col[1], col[2], col[3])
  else
    r.wT:SetText("")
  end
  -- Extras: Pflicht zuerst, dann was sonst drin ist
  cells.J = ReqFirst(cells.J)
  for j = 1, 2 do Put(r.ex[j], cells.J[j]) end
  -- benutzt im letzten Boss
  local pot, potN, ex, exN = nil, 0, nil, 0
  for id, n in pairs(res.used or {}) do
    local k = NL.CONS[id] and NL.CONS[id].k
    if k == "X" then
      exN = exN + n
      if not ex then ex = id end
    else
      potN = potN + n
      if not pot or k == "P" then pot = id end
    end
  end
  -- 0.56.2: Symbol = benutzt im letzten Boss, sonst wovon am meisten in der Tasche ist; Zahl im Symbol = alle in der Tasche
  local bag, potB, exB, potTop, exTop = res.bag, 0, 0, nil, nil
  for id, n in pairs(bag or {}) do
    local k = NL.CONS[id] and NL.CONS[id].k
    if k == "X" then
      exB = exB + n
      if not exTop or n > bag[exTop] then exTop = id end
    elseif k == "P" or k == "C" then
      potB = potB + n
      if not potTop or n > bag[potTop] then potTop = id end
    end
  end
  if not res.nl then
    r.potI:Hide(); r.xI:Hide()
    r.potN:SetText(""); r.xN:SetText("")
    r.potT:SetText(res.vis and "?" or ""); r.xT:SetText(res.vis and "?" or "")
    Dim(r.potT, TXT.off); Dim(r.xT, TXT.off)
  else
    local pi, xi = pot or potTop, ex or exTop
    if pi then r.potI:SetTexture(NL.ConsIcon(pi)); r.potI:Show() else r.potI:Hide() end
    if xi then r.xI:SetTexture(NL.ConsIcon(xi)); r.xI:Show() else r.xI:Hide() end
    r.potN:SetText((pi and bag) and tostring(math.min(potB, 999)) or "")
    r.xN:SetText((xi and bag) and tostring(math.min(exB, 999)) or "")
    if pot then r.potT:SetText("×" .. potN); r.potT:SetTextColor(0.85, 0.85, 0.9) else r.potT:SetText("–"); Dim(r.potT, TXT.off) end
    if ex then r.xT:SetText("×" .. exN); r.xT:SetTextColor(0.85, 0.85, 0.9) else r.xT:SetText("–"); Dim(r.xT, TXT.off) end
  end
  -- 0.57.0: Bosskaempfe heute (statt Uptime): nicht voll / alle, was am haeufigsten fehlte
  local o = res.fs
  if o and o.n > 0 then
    local c = (o.bad == 0) and COL.ok or ((o.bad == 1) and COL.low or COL.miss)
    r.fN:SetText(T("%d / %d nicht voll", o.bad, o.n))
    r.fN:SetTextColor(c[1], c[2], c[3])
    r.fM:SetText(o.bad > 0 and NL.ConsMostText(o.miss, 1) or T("immer voll"))
  else
    r.fN:SetText(T("keine Daten"))
    Dim(r.fN, TXT.off)
    r.fM:SetText("")
  end
end
-- 0.57.0: Zeile der Ansicht Bosskaempfe. 0.58.0: lay = { vis = sichtbare Kaempfe, x = linker Rand je Spalte, step, cell }
local function PaintFights(r, res, lay)
  local o = res.fs
  if o and o.n > 0 then
    local c = (o.bad == 0) and COL.ok or ((o.bad == 1) and COL.low or COL.miss)
    r.fCnt:SetText(format("|cff%02x%02x%02x%d|r |cff9a94ab/ %d|r", c[1] * 255, c[2] * 255, c[3] * 255, o.bad, o.n))
  else
    r.fCnt:SetText("|cff6d6884–|r")
  end
  local vis = lay and lay.vis or {}
  for j, b in ipairs(vis) do
    local c = r.fc[j]
    if not c then
      c = FightCell(r.sess)
      r.fc[j] = c
    end
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", lay.x[j] + math.floor((lay.step - lay.cell) / 2), -math.floor((RH - lay.cell) / 2))
    c:Put(b, res.name, o and o.cells[b] or nil, o and o.dead[b] or nil, lay.cell)
  end
  for j = #vis + 1, #r.fc do r.fc[j]:Hide() end
end
function NL.RefreshCons()
  local w = u.w
  if not (w and w:IsShown()) then return end
  local C = NL.C
  local db = NL.ConsDB() or { sess = {} }
  local sessView = (u.view == "sess")
  u.nowB:SetActive(not sessView)
  u.sessB:SetActive(sessView)
  local sess
  if sessView then
    u.sessIdx = u.sessIdx or #db.sess
    sess = db.sess[u.sessIdx]
  else
    sess = NL.ConsSession(false)
  end
  u.curSess = sess
  if sessView and u.boss then -- 0.58.0: gibt es den gewaehlten Boss an diesem Abend (noch)?
    local found = false
    for _, x in ipairs(NL.ConsSessionBosses(sess)) do if x.key == u.boss and x.pulls > 0 then found = true end end
    if not found then u.boss = nil end
  end
  local boss = sessView and u.boss or nil
  local fights, per, nShortP = NL.ConsSessionFights(sess, boss) -- 0.57.0: jeder Pull einzeln, je Spieler (0.58.0: Boss, ohne kurze)
  u.curFights, u.curPer, u.nShort = fights, per, nShortP
  -- wer: alle im Raid (+ in der Ansicht Bosskaempfe alle mit Daten)
  local names, seen = {}, {}
  for _, n in ipairs(NL.ConsRaidNames()) do
    if not seen[n] then seen[n] = true; names[#names + 1] = n end
  end
  if sessView then
    for n in pairs(per) do if not seen[n] then seen[n] = true; names[#names + 1] = n end end
  end
  local all, nMiss, nLow, nNL, nVis, newest, nShort, nBad = {}, 0, 0, 0, 0, nil, 0, 0
  for _, n in ipairs(names) do
    local res = NL.ConsEval(n)
    res.cls = NL.ClassFor(n)
    res.fs = per[n]
    if res.miss > 0 then nMiss = nMiss + 1 end
    nLow = nLow + res.low
    if res.short > 0 then nShort = nShort + 1 end
    if res.fs and res.fs.bad > 0 then nBad = nBad + 1 end
    if res.nl then
      nNL = nNL + 1
      if res.st and res.st.at and n ~= ME and (not newest or res.st.at > newest) then newest = res.st.at end
    elseif res.vis then
      nVis = nVis + 1
    end
    all[#all + 1] = res
  end
  if sessView then
    table.sort(all, function(a, b)
      local x, y = a.fs and a.fs.bad or -1, b.fs and b.fs.bad or -1
      if x ~= y then return x > y end
      return SortRes(a, b)
    end)
  else
    table.sort(all, SortRes)
  end
  local list = {}
  for _, res in ipairs(all) do
    local f = u.filter
    local miss = sessView and (res.fs and res.fs.bad > 0) or (not sessView and res.miss > 0)
    if f == "all" or (f == "miss" and miss) or (f == "low" and res.low > 0) or (f == "short" and res.short > 0) or f == res.cls then
      list[#list + 1] = res
    end
  end
  if sessView and (u.filter == "low" or u.filter == "short") then u.filter = "all"; return NL.RefreshCons() end
  u.fAll:SetActive(u.filter == "all")
  u.fMiss:SetActive(u.filter == "miss")
  u.fLow:SetActive(u.filter == "low")
  u.fShort:SetActive(u.filter == "short")
  u.fLow:SetShown(not sessView)
  u.fShort:SetShown(not sessView)
  u.shortB:SetShown(sessView) -- 0.58.0: Pulls unter 20 s an/aus
  u.shortB:SetActive(NL.ConsShortOn())
  if NL.ConsShortOn() and (nShortP or 0) > 0 then NL.SetT(u.shortB.label, "Unter 20 s ausblenden (%d)", nShortP)
  else NL.SetT(u.shortB.label, "Unter 20 s ausblenden") end
  u.askB:SetShown(not sessView)
  u.sessB:ClearAllPoints()
  if sessView then u.sessB:SetPoint("TOPRIGHT", -14, -80) else u.sessB:SetPoint("RIGHT", u.askB, "LEFT", -10, 0) end
  if sessView then NL.SetT(u.fMiss.label, "Nicht immer voll (%d)", nBad) else NL.SetT(u.fMiss.label, "Fehlt etwas (%d)", nMiss) end
  u.fMiss:SetWidth(sessView and 142 or 104)
  NL.SetT(u.fLow.label, "Läuft ab (%d)", nLow)
  NL.SetT(u.fShort.label, "Vorrat knapp (%d)", nShort)
  u.fCls[1]:ClearAllPoints()
  u.fCls[1]:SetPoint("LEFT", sessView and u.fMiss or u.fShort, "RIGHT", 8, 0)
  for _, b in ipairs(u.fCls) do b:SetActive(u.filter == b.cls) end
  -- Kopf
  local inst = GetInstanceInfo and Plain((GetInstanceInfo())) or nil
  local where = (type(inst) == "string" and inst ~= "" and IsInInstance and select(2, IsInInstance()) == "raid") and inst or T("Raid")
  u.sessDD:SetShown(sessView)
  u.bossDD:SetShown(sessView and sess ~= nil)
  u.recF:SetShown(sessView and IsInRaid and IsInRaid() or false)
  u.right:SetShown(not sessView)
  u.sub:ClearAllPoints()
  if sessView then -- 0.58.0: Raidabend und Boss aus einer Liste, rechts: wird in diesem Raid aufgezeichnet?
    u.sessDD:SetEnabled(sess ~= nil)
    if sess then
      u.sessDD:SetLabel(T("Raidabend %s", date("%d.%m. %H:%M", sess.id)) .. (sess.inst and ("  ·  " .. sess.inst) or ""))
      local bn
      if boss then for _, x in ipairs(NL.ConsSessionBosses(sess)) do if x.key == boss then bn = x.n end end end
      u.bossDD:SetLabel(T("Boss: %s", bn and NL.Utf8Cut(tostring(bn), 34) or T("Alle Bosse")))
      u.bossDD:SetActive(boss ~= nil)
      local kills = 0
      for _, b in ipairs(fights) do if b.ok then kills = kills + 1 end end
      u.sub:SetPoint("LEFT", u.bossDD, "RIGHT", 10, 0)
      u.sub:SetWidth(210)
      u.sub:SetText(NL.ConsPullsText(#fights) .. "  |cff9a94ab(" .. T("%d Kills, %d Wipes", kills, #fights - kills) .. ")|r")
    else
      u.sessDD:SetLabel(T("Noch kein Raidabend"))
      u.sub:SetPoint("LEFT", u.sessDD, "RIGHT", 10, 0)
      u.sub:SetWidth(440)
      u.sub:SetText(T("Die Bosskämpfe werden ab dem ersten Pull im Raid gespeichert."))
    end
    local on = NL.ConsTrackOn and NL.ConsTrackOn()
    u.recT:SetText(on and ("|cff4dd966" .. T("Aufzeichnung: an") .. "|r") or ("|cffff6a6a" .. T("Aufzeichnung: aus") .. "|r"))
  else
    u.sub:SetPoint("TOPLEFT", 14, -42)
    u.sub:SetWidth(560)
    u.right:ClearAllPoints()
    u.right:SetPoint("TOPRIGHT", -14, -42)
    local stand = newest and T("Stand: %s", NL.AgoText(time() - newest)) or T("noch keine Meldung")
    u.sub:SetText("|cffe8e4f4" .. where .. "|r  ·  " .. T("%d Spieler, %d mit NexLoot", #names, nNL) .. "  ·  " .. stand)
    local own = 0
    for _, r in pairs(db.req or {}) do if type(r) == "table" and type(r.slots) == "table" then own = own + 1 end end
    u.right:SetText(own > 0 and T("Pflichtliste: %d Specs geändert · sonst wowsims Forever", own) or T("Pflichtliste: Vorlage wowsims Forever"))
  end
  if sessView then
    local tot, bad, full, players, most = 0, 0, 0, 0, {}
    for _, o in pairs(per) do
      players = players + 1
      tot, bad = tot + o.n, bad + o.bad
      if o.bad == 0 then full = full + 1 end
      for k, v in pairs(o.miss) do most[k] = (most[k] or 0) + v end
    end
    if players == 0 then
      NL.SetT(u.sum, "Jeder Pull ist ein Bosskampf - Kill oder Wipe. Gezählt wird, wer beim Pull nicht alle Pflicht-Buffs drin hatte.")
      Dim(u.sum)
    else
      u.sum:SetText(format("|cff4dd966%s|r   ·   |cffff6a6a%s|r%s", T("%d von %d immer voll", full, players),
        T("%d von %d Spieler-Kämpfen nicht voll", bad, tot), next(most) and ("   ·   |cffffd36b" .. T("am häufigsten gefehlt: %s", NL.ConsMostText(most, 3, ", ")) .. "|r") or ""))
    end
  else
    u.sum:SetText(format("|cffff6a6a%s|r   ·   |cffffa026%s|r   ·   |cffffd36b%s|r   ·   |cff9a94ab%s|r", T("%d Spielern fehlt etwas", nMiss),
      T("%d Buffs laufen in den nächsten %d Min. ab", nLow, (db.warn or 5)), T("%d mit knappem Vorrat", nShort),
      T("%d ohne NexLoot: nur sichtbare Buffs", #names - nNL)))
  end
  -- Kopf der Tabelle, Liste: in der Ansicht Bosskaempfe zwei Zeilen hoch
  local lt = sessView and -146 or -136
  u.th:SetHeight(sessView and 32 or 22)
  if u.lt ~= lt then
    u.lt = lt
    u.list:ClearAllPoints()
    u.list:SetPoint("TOPLEFT", 10, lt)
    u.track:ClearAllPoints()
    u.track:SetPoint("TOPLEFT", W - 16, lt)
    local ly = lt - NROW * RH - 10
    for _, x in ipairs(u.leg) do local p, rel, rp, xx = x:GetPoint(1); x:ClearAllPoints(); x:SetPoint(p, rel, rp, xx, ly + ((x.Set and 1) or -1)) end
    for _, x in ipairs(u.legF) do local p, rel, rp, xx = x:GetPoint(1); x:ClearAllPoints(); x:SetPoint(p, rel, rp, xx, ly - 9 + ((x.Put and 2) or -2)) end
    u.note:ClearAllPoints()
    u.note:SetPoint("TOPLEFT", 14, ly - 22 - (sessView and 12 or 0))
  end
  for _, x in ipairs(u.leg) do x:SetShown(not sessView) end
  for _, x in ipairs(u.legF) do x:SetShown(sessView) end
  for _, h in ipairs(u.hNow) do h:SetShown(not sessView) end
  u.hNow[1]:SetShown(true)
  -- 0.58.0: Spalten der Bosskaempfe - alle Pulls nebeneinander (je mehr, desto schmaler); passen sie nicht: blaettern
  local lay = NL.ConsFightsLayout(sessView and fights or {}, boss ~= nil)
  u.lay = lay
  local bossMode = boss ~= nil
  for j, b in ipairs(lay.vis) do
    local k, t = u.hFk[j], u.hFt[j]
    if not k then
      k = FS(u.th, "GameFontHighlightSmall", 0, -18, 30)
      k:SetJustifyH("CENTER")
      u.hFk[j] = k
      t = FS(u.th, "GameFontHighlightSmall", 0, -4, 30)
      t:SetJustifyH("CENTER")
      u.hFt[j] = t
    end
    local wide = bossMode and lay.step >= 30
    k:ClearAllPoints()
    k:SetPoint("TOPLEFT", lay.x[j] - 2, -18)
    k:SetWidth(lay.step + 4)
    k:SetText((b.ok and "|cff4dd966" or "|cffff6a6a") .. (wide and T(b.ok and "Kill" or "Wipe") or (b.ok and "K" or "W")) .. "|r")
    k:Show()
    if bossMode then -- ein Boss: Uhrzeit (schmal: Nummer des Pulls)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", lay.x[j] - 4, -4)
      t:SetWidth(lay.step + 8)
      t:SetText("|cff9a94ab" .. (wide and date("%H:%M", b.t or 0) or ("#" .. (lay.off + j))) .. "|r")
      t:Show()
    else
      t:Hide()
    end
  end
  for j = #lay.vis + 1, #u.hFk do u.hFk[j]:Hide(); u.hFt[j]:Hide() end
  local gi = 0
  if not bossMode then -- alle Bosse: Boss ueber den Spalten (aufeinanderfolgende Pulls desselben Bosses zusammen)
    local j = 1
    while lay.vis[j] do
      local b = lay.vis[j]
      local key = NL.ConsBossKey(b)
      local j2 = j
      while lay.vis[j2 + 1] and NL.ConsBossKey(lay.vis[j2 + 1]) == key do j2 = j2 + 1 end
      gi = gi + 1
      local g, l = u.hFg[gi], u.hFl[gi]
      if not g then
        g = FS(u.th, "GameFontNormalSmall", 0, -3, 30)
        g:SetJustifyH("CENTER")
        NL.HeadColor(g)
        u.hFg[gi] = g
        l = u.th:CreateTexture(nil, "ARTWORK")
        l:SetHeight(1)
        l:SetColorTexture(0.94, 0.78, 0.35, 0.35)
        u.hFl[gi] = l
      end
      local x0, wdt = lay.x[j] + 1, lay.x[j2] + lay.step - lay.x[j] - 2
      g:ClearAllPoints()
      g:SetPoint("TOPLEFT", x0 - 2, -3)
      g:SetWidth(wdt + 4)
      g:SetText(NL.ConsBossShort(b.n, wdt + 4))
      g:Show()
      l:ClearAllPoints()
      l:SetPoint("TOPLEFT", x0, -15)
      l:SetWidth(wdt)
      l:Show()
      j = j2 + 1
    end
  end
  for i = gi + 1, #u.hFg do u.hFg[i]:Hide(); u.hFl[i]:Hide() end
  u.hFc:SetShown(sessView)
  local paging = sessView and (lay.maxOff or 0) > 0
  u.fPrev:SetShown(paging)
  u.fNext:SetShown(paging)
  u.fPrev:SetEnabled((lay.off or 0) > 0)
  u.fNext:SetEnabled((lay.off or 0) < (lay.maxOff or 0))
  u.rcB:SetLabel(sessView and (bossMode and "Boss in den Raid-Chat" or "Abend in den Raid-Chat") or "Fehlende in den Raid-Chat")
  -- Zeilen
  u.max = math.max(0, #list - NROW)
  u.off = math.min(u.off, u.max)
  for i = 1, NROW do
    local r, res = u.rows[i], list[i + u.off]
    r.res = res
    if not res then
      r:Hide()
    else
      r:Show()
      if (i + u.off) % 2 == 0 then NL.SetBG(r, C.box) else r:SetBackdropColor(0, 0, 0, 0) end
      r:SetBackdropBorderColor(0, 0, 0, 0)
      if res.cls then ClassTex(r.cls, res.cls) else r.cls:Hide() end
      r.name:SetText(ColorName(res.name))
      local sub = NL.ConsProfName(res.prof, false)
      if sessView then sub = NL.ConsSpecLine(res.fs, res.prof) end -- 0.58.0: die Spec(s) aus den Kaempfen
      if not res.nl and not sessView then sub = sub .. "  ·  |cffffa026" .. T("kein NexLoot") .. "|r" end
      r.sub:SetText(sub)
      r.now:SetShown(not sessView)
      r.sess:SetShown(sessView)
      if sessView then PaintFights(r, res, lay) else PaintNow(r, res) end
    end
  end
  -- Scrollbalken
  local total = math.max(#list, 1)
  u.track:SetShown(#list > NROW)
  u.thumb:SetShown(#list > NROW)
  if #list > NROW then
    local hgt = NROW * RH
    u.thumb:SetHeight(math.max(18, hgt * NROW / total))
    u.thumb:ClearAllPoints()
    u.thumb:SetPoint("TOPLEFT", W - 16, lt - (hgt - math.max(18, hgt * NROW / total)) * (u.off / math.max(1, u.max)))
  end
  if #list == 0 then
    u.empty:Show()
    NL.SetT(u.empty, (#all == 0) and "Niemand da - im Raid zeigt das Fenster alle Spieler." or "Niemand passt zum Filter.")
  else
    u.empty:Hide()
  end
  NL.SetT(u.note, sessView and "Jeder Pull ist ein Bosskampf (Kill oder Wipe). Nicht voll = beim Pull fehlte ein Pflicht-Buff der Pflichtliste - für die Spec aus dem Kampf. Maus auf ein Feld: Details, Klick: anflüstern. Rechtsklick auf einen Spieler: Spec festlegen."
    or "Tränke, Sprengstoff: ×n = benutzt im letzten Bosskampf · Bosskämpfe: heute nicht voll / alle (Ansicht „Bosskämpfe“: jeder Pull) · Maus auf eine Zeile: Details")
end
-- 0.58.0: "1 Pull" / "%d Pulls"
function NL.ConsPullsText(n) return (n == 1) and T("1 Pull") or T("%d Pulls", n) end
-- 0.58.0: Spalten fuer die Pulls: alle nebeneinander, je mehr, desto schmaler (alle Bosse 14-36 px, zwischen den Bossen etwas
-- Abstand; ein Boss 26-40 px). Passen sie nicht: die letzten (u.fOff = nil) oder ab u.fOff, Platz fuer < > im Kopf.
function NL.ConsFightsLayout(fights, bossMode)
  local lay = { vis = {}, x = {}, step = 0, cell = 0, off = 0, maxOff = 0 }
  local np = #fights
  local fkey = tostring(u.curSess) .. "|" .. tostring(u.boss) .. "|" .. tostring(NL.ConsShortOn())
  if u.fKey ~= fkey then u.fKey, u.fOff = fkey, nil end
  u.fMaxOff, u.fV = 0, 0
  if np == 0 then return lay end
  local gap = bossMode and 0 or 6
  local K = NL.ConsBossKey
  local groups = 0
  for j = 2, np do if K(fights[j]) ~= K(fights[j - 1]) then groups = groups + 1 end end
  local lo, hi = 14, 36
  if bossMode then lo, hi = 26, 40 end
  local step = math.max(lo, math.min(hi, math.floor((FSW - groups * gap) / np)))
  lay.step = step
  lay.cell = bossMode and math.min(24, step - 6) or math.max(12, math.min(20, step - 3))
  local avail = FSW
  if np * step + groups * gap > FSW then avail = FSW - 46 end -- (Platz fuer die Knoepfe < >)
  local x, first = 0, np + 1 -- vom Ende her: ab welchem Pull passen die letzten?
  for j = np, 1, -1 do
    local add = step + ((j < np and K(fights[j]) ~= K(fights[j + 1])) and gap or 0)
    if x + add > avail then break end
    x = x + add
    first = j
  end
  lay.maxOff = math.max(0, first - 1)
  if u.fOff and u.fOff >= lay.maxOff then u.fOff = nil end
  lay.off = u.fOff and math.max(0, u.fOff) or lay.maxOff
  x = 0
  for j = lay.off + 1, np do
    local b = fights[j]
    local g = (#lay.vis > 0 and K(b) ~= K(lay.vis[#lay.vis])) and gap or 0
    if x + g + step > avail then break end
    x = x + g
    lay.vis[#lay.vis + 1] = b
    lay.x[#lay.vis] = FX - 10 + x
    x = x + step
  end
  u.fMaxOff, u.fV = lay.maxOff, #lay.vis
  return lay
end
function NL.ConsSessMenu(anchor) -- Raidabend waehlen (neueste zuerst)
  local db = NL.ConsDB()
  local list = db and db.sess or {}
  if #list == 0 then return end
  local e = {}
  for i = #list, 1, -1 do
    local s = list[i]
    if type(s) == "table" then
      local f = NL.ConsSessionFights(s)
      e[#e + 1] = { text = date("%d.%m. %H:%M", s.id or 0) .. (s.inst and ("  ·  " .. s.inst) or "") .. "  |cff9a94ab" .. NL.ConsPullsText(#f) .. "|r",
        value = i, active = (i == (u.sessIdx or #list)) }
    end
  end
  NL.Dropdown(anchor, e, function(v)
    if not v then return end
    u.sessIdx, u.boss, u.fOff = v, nil, nil
    NL.RefreshCons()
  end, { width = 300 })
end
function NL.ConsBossMenu(anchor) -- alle Bosse oder einer
  local sess = u.curSess
  if not sess then return end
  local all = NL.ConsSessionFights(sess)
  local e = { { text = T("Alle Bosse") .. "  |cff9a94ab" .. NL.ConsPullsText(#all) .. "|r", value = false, active = u.boss == nil } }
  for _, x in ipairs(NL.ConsSessionBosses(sess)) do
    if x.pulls > 0 then
      e[#e + 1] = { text = NL.Utf8Cut(tostring(x.n or "?"), 30) .. "  |cff9a94ab" .. NL.ConsPullsText(x.pulls) .. "|r" ..
        (x.kill and ("  |cff4dd966" .. T("Kill") .. "|r") or ""), value = x.key, active = u.boss == x.key }
    end
  end
  NL.Dropdown(anchor, e, function(v)
    if v == nil then return end
    u.boss, u.fOff = v or nil, nil
    NL.RefreshCons()
  end, { width = 280 })
end
-- Rechtsklick auf einen Spieler: Spec fuer die gezeigten Kaempfe festlegen (z. B. fuer Abende vor 0.58.0, als die Spec noch nicht
-- mitgeschickt wurde) - oder wieder "wie beim Pull gemeldet"
function NL.ConsSpecMenu(anchor, name)
  local sess, fights = u.curSess, u.curFights
  if not (sess and name and type(fights) == "table" and #fights > 0) then return end
  local o = u.curPer and u.curPer[name]
  local cls = NL.ClassFor(name)
  if not cls and o and o.specs[1] and NL.CONS_PROF[o.specs[1]] then cls = NL.CONS_PROF[o.specs[1]].c end
  local pros, nf = {}, 0
  for _, b in ipairs(fights) do
    local p = type(b.p) == "table" and b.p[name]
    if type(p) == "table" and not p.dead then pros[p.pro or ""] = true; nf = nf + 1 end
  end
  if nf == 0 then say(T("%s: in diesen Bosskämpfen nicht dabei (oder beim Pull tot).", name)) return end
  local cur, cnt = nil, 0
  for k in pairs(pros) do cnt = cnt + 1; cur = k end
  if cnt ~= 1 then cur = nil end
  local e = {}
  for _, p in ipairs(NL.CONS_PROFILES) do
    if not cls or p.c == cls then -- (Klasse bekannt: nur die Spec, sonst mit Klasse)
      e[#e + 1] = { text = cls and NL.ConsProfName(p.key, false) or NL.ConsProfName(p.key), value = p.key, active = cur == p.key }
    end
  end
  e[#e + 1] = { text = T("Wie beim Pull gemeldet"), value = "", active = cur == "" }
  NL.Dropdown(anchor, e, function(v)
    if type(v) ~= "string" then return end
    local n = NL.ConsSetFightSpec(sess, fights, name, (v ~= "") and v or nil)
    if n > 0 then
      say(T("%s: Spec in %d Bosskämpfen: %s", ColorName(name), n, (v ~= "") and NL.ConsProfName(v) or T("wie beim Pull gemeldet")))
    end
    NL.RefreshCons()
  end, { cursor = true, width = 230 })
end
NL.consRefreshWait = false
function NL.ConsRefreshSoon()
  if NL.consRefreshWait or not (u.w and u.w:IsShown()) then return end
  NL.consRefreshWait = true
  C_Timer.After(0.3, function() NL.consRefreshWait = false; NL.RefreshCons() end)
end
function NL.ShowCons()
  if not NL.ConsCanView() then say("Das Fenster Consumables ist für Offiziere und die Raidleitung.") return end
  local w = Build()
  if w:IsShown() then NL.RefreshCons() else w:Show() end
  return w
end

---------------------------------------------------------------
-- Fenster "Consumables-Pflichtliste": links die Specs, rechts ihre Plaetze (Pflicht / optional, erlaubte Items)
---------------------------------------------------------------
local L = { key = nil, off = 0, rows = {}, profs = {} }
NL.consListUI = L
local LW, LH, LR, LN = 800, 692, 34, 11 -- (0.56.15: +28 fuer „Hinweise für alle im Raid“)
local function SlotRow(parent, i)
  local r = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  r:SetSize(LW - 262, LR)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * LR)
  r:SetBackdrop(FLAT)
  -- 0.56.7: Zeile ziehen (am Namen oder daneben) = Platz verschieben
  r:EnableMouse(true)
  r:RegisterForDrag("LeftButton")
  r:SetScript("OnDragStart", function(self) L.DragStart(self) end)
  r:SetScript("OnDragStop", function() L.DragStop() end)
  r.on = FlatButton(r, "Pflicht", 66, 22)
  r.on:SetPoint("TOPLEFT", 2, -6)
  r.name = FS(r, "GameFontHighlight", 76, -5, 196)
  r.sub = Dim(FS(r, "GameFontHighlightSmall", 76, -19, 196))
  -- 0.56.6: eigene Kategorie - Klick auf den Namen: umbenennen (0.56.13: jeder Platz; leer = wieder der Name der Vorlage)
  r.nameB = CreateFrame("Button", nil, r)
  r.nameB:SetPoint("TOPLEFT", 74, -2)
  r.nameB:SetSize(198, 30)
  r.nameB:Hide()
  r.nameB:SetScript("OnEnter", function(self)
    local s = r.slot and NL.ConsReq(L.key)[r.slot]
    if not s then return end
    local custom = NL.ConsCustom(s)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(custom and T("Eigene Kategorie") or NL.ConsSlotName(s))
    GameTooltip:AddLine(T("Klick: umbenennen"), 0.6, 0.6, 0.7)
    if not custom then GameTooltip:AddLine(T("Leer lassen: wieder „%s“", NL.ConsSlotAutoName(s)), 0.6, 0.6, 0.7) end
    GameTooltip:Show()
  end)
  r.nameB:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.nameB:SetScript("OnClick", function() -- (0.56.7: nicht gleich nach dem Ziehen)
    if not (L.drag or (L.dragEnd and GetTime() - L.dragEnd < 0.3)) then L.StartRename(r) end
  end)
  r.nameB:RegisterForDrag("LeftButton") -- (0.56.7: auch am Namen einer eigenen Kategorie ziehen)
  r.nameB:SetScript("OnDragStart", function() L.DragStart(r) end)
  r.nameB:SetScript("OnDragStop", function() L.DragStop() end)
  r.nameE = NL.EditBox(r, 194, 20, "GameFontHighlightSmall", 40)
  r.nameE:SetPoint("TOPLEFT", 76, -4)
  r.nameE:Hide()
  local function EndRename(save)
    if not r.nameE:IsShown() then return end
    local txt = r.nameE:GetText()
    r.nameE:Hide()
    r.name:Show()
    if save and NL.ConsRenameSlot(L.key, r.slot, txt) then NL.RefreshCons() end
    NL.RefreshConsList()
  end
  r.nameE:SetScript("OnEnterPressed", function() EndRename(true) end)
  r.nameE:SetScript("OnEscapePressed", function() EndRename(false) end)
  r.nameE:SetScript("OnEditFocusLost", function() EndRename(true) end)
  r.icons = {}
  for j = 1, 8 do -- 0.56.4: alle passenden Items; hell = zaehlt, grau = zaehlt nicht, Klick = raus/rein, Shift-Klick = nur dieses
    local b = CreateFrame("Button", nil, r, "BackdropTemplate")
    b:SetSize(24, 24)
    b:SetPoint("TOPLEFT", 278 + (j - 1) * 27, -5)
    b:SetBackdrop(FLAT)
    NL.SetBG(b, NL.C.input)
    NL.SetBD(b, NL.C.line2)
    b.t = b:CreateTexture(nil, "ARTWORK")
    b.t:SetPoint("TOPLEFT", 2, -2)
    b.t:SetPoint("BOTTOMRIGHT", -2, 2)
    b.t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript("OnEnter", function(self)
      if not self.id then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. self.id)
      if self.tg then
        GameTooltip:AddLine(self.on and T("Klick: raus (zählt dann nicht mehr)") or T("Klick: wieder rein (zählt dann mit)"), 0.6, 0.6, 0.7)
        GameTooltip:AddLine(T("Shift-Klick: nur dieses"), 0.6, 0.6, 0.7)
      end
      if self.rm then GameTooltip:AddLine(T("Rechtsklick: aus der Kategorie nehmen"), 0.6, 0.6, 0.7) end -- 0.56.6 (0.56.13: jede Kategorie)
      if self.fix then GameTooltip:AddLine(T("Nur bestimmte zählen lassen: unten ein Item mit „in: %s“ dazu", self.fix), 0.6, 0.6, 0.7) end -- 0.56.14
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnClick", function(self, button)
      if not self.id then return end
      if button == "RightButton" and self.rm then -- 0.56.6: Item ganz heraus (0.56.13: auch aus Plaetzen der Vorlage)
        local ok, why = NL.ConsRemoveItem(L.key, self.slot, self.id)
        if not ok and why == "letztes" then say("Eins muss zählen - sonst den Platz mit × entfernen.") end
        if ok and why == "jedes" then say(T("In „%s“ zählt wieder jedes.", NL.ConsSlotName(NL.ConsReq(L.key)[self.slot]))) end -- 0.56.14
        GameTooltip:Hide()
      else
        if not self.tg then return end
        local ok, why = NL.ConsToggleItem(L.key, self.slot, self.id, (IsShiftKeyDown and IsShiftKeyDown()) and true or false)
        if not ok and why == "letztes" then say("Eins muss zählen - sonst den Platz mit × entfernen.") end
      end
      NL.RefreshConsList()
      NL.RefreshCons()
      if self.id and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
    end)
    r.icons[j] = b
  end
  r.more = Dim(FS(r, "GameFontHighlightSmall", 278 + 8 * 27, -10, 30))
  r.del = FlatButton(r, "×", 22, 22)
  r.del:SetPoint("TOPRIGHT", -4, -6)
  r.del.danger = true
  r.del:Paint()
  r.on:SetScript("OnClick", function(self)
    local sl = NL.ConsEditReq(L.key)
    local s = sl and sl[self:GetParent().slot]
    if s then s.on = not s.on end
    NL.RefreshConsList()
  end)
  r.del:SetScript("OnClick", function(self)
    local sl = NL.ConsEditReq(L.key)
    if sl and sl[self:GetParent().slot] then table.remove(sl, self:GetParent().slot) end
    L.tgt, L.hl = nil, nil -- (Plaetze ruecken nach)
    NL.RefreshConsList()
    NL.RefreshCons()
  end)
  r.del:Tip("ANCHOR_TOP", function() return "Platz entfernen", "Nimmt den Platz aus der Pflichtliste dieser Spec." end)
  return r
end
-- 0.56.6: eigene Kategorie umbenennen (Feld statt Name) - 0.56.13: jeden Platz
function L.StartRename(r)
  local s = NL.ConsReq(L.key)[r.slot]
  if not s then return end
  r.name:Hide()
  r.nameE:SetText(NL.ConsSlotName(s))
  r.nameE:Show()
  r.nameE:SetFocus()
  if r.nameE.HighlightText then r.nameE:HighlightText() end
end
local function BuildList()
  if L.w then return L.w end
  local C = NL.C
  local w = Window("NexLootConsListFrame", LW, LH, "NexLoot - Consumables-Pflichtliste")
  w:SetPoint("CENTER", 40, -20)
  L.w = w
  Dim(NL.Label(w, "GameFontHighlightSmall", "Für jede Klasse und Spec: was Pflicht ist und welche Items zählen. Gilt für alle: Änderungen gehen an Gruppe und Gilde.",
    "TOPLEFT", 14, -40))
  L.src = Dim(FS(w, "GameFontHighlightSmall", 14, -56, LW - 28))
  -- links: Specs
  L.side = Panel(w, C.nav, 1)
  L.side:SetPoint("TOPLEFT", 10, -76)
  L.side:SetSize(222, 18 * 24 + 12)
  for i, p in ipairs(NL.CONS_PROFILES) do
    local b = FlatButton(L.side, "", 206, 22)
    b:SetPoint("TOPLEFT", 8, -6 - (i - 1) * 24)
    b.key = p.key
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 6, 0)
    ClassTex(b.icon, p.c)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 28, 0)
    b.label:SetWidth(172)
    b.label:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self) L.key = self.key; L.off, L.tgt, L.hl = 0, nil, nil; NL.RefreshConsList() end)
    L.profs[i] = b
  end
  -- rechts: Plaetze
  L.title = FS(w, "GameFontNormal", 244, -80, LW - 260)
  NL.HeadColor(L.title)
  L.hint = Dim(w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")) -- 0.56.4
  L.hint:SetPoint("TOPRIGHT", -16, -84)
  L.hint:SetJustifyH("RIGHT")
  NL.SetT(L.hint, "Symbol anklicken: zählt / zählt nicht · Zeile ziehen: verschieben")
  L.area = CreateFrame("Frame", nil, w)
  L.area:SetPoint("TOPLEFT", 244, -102)
  L.area:SetSize(LW - 262, LN * LR)
  L.area:EnableMouseWheel(true)
  L.area:SetScript("OnMouseWheel", function(_, d)
    if NL.WheelScale and NL.WheelScale(w, d) then return end
    L.off = math.max(0, math.min(L.max or 0, L.off - d))
    NL.RefreshConsList()
  end)
  for i = 1, LN do L.rows[i] = SlotRow(L.area, i) end
  L.more = Dim(FS(w, "GameFontHighlightSmall", 244, -102 - LN * LR - 2, 300))
  -- Item dazu - 0.56.6: in welche Kategorie ("automatisch" = nach Art des Items, oder eine der Spec, auch eine eigene)
  local ay = -102 - LN * LR - 22
  NL.Label(w, "GameFontHighlightSmall", "Item (Shift-Klick oder ID):", "TOPLEFT", 244, ay - 5)
  L.edit = NL.EditBox(w, 120, 22, "GameFontHighlightSmall", 200)
  L.edit:SetPoint("TOPLEFT", 412, ay)
  NL.Label(w, "GameFontHighlightSmall", "in", "TOPLEFT", 540, ay - 5)
  L.tgtB = FlatButton(w, "automatisch", 160, 22)
  L.tgtB:SetPoint("TOPLEFT", 556, ay)
  L.tgtB.label:SetWordWrap(false)
  L.tgtB.label:SetWidth(148)
  L.addB = FlatButton(w, "Dazu", 54, 22)
  L.addB:SetPoint("LEFT", L.tgtB, "RIGHT", 6, 0)
  local function Flash(idx) -- Platz idx kurz gold umrahmen und sichtbar machen
    L.hl, L.hlAt = idx, GetTime()
    if idx <= L.off then L.off = idx - 1 elseif idx > L.off + LN then L.off = idx - LN end
    C_Timer.After(2.5, function()
      if L.hl == idx and GetTime() - (L.hlAt or 0) >= 2.4 then L.hl = nil; NL.RefreshConsList() end
    end)
  end
  function L.NewCategory()
    local idx = NL.ConsNewCategory(L.key, T("Neue Kategorie"))
    if not idx then return end
    L.tgt, L.renameIdx = idx, idx
    Flash(idx)
    NL.RefreshConsList()
    NL.RefreshCons()
  end
  -- 0.56.7: Plaetze ziehen (hoch/runter): der Name haengt am Mauszeiger, das Ziel ist gold umrahmt, am oberen/unteren Rand
  -- blaettert die Liste weiter; loslassen auf einer Zeile = dorthin verschieben (die anderen ruecken nach)
  L.ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  L.ghost:SetFrameStrata("TOOLTIP")
  L.ghost:SetSize(160, 20)
  L.ghost:SetBackdrop(FLAT)
  NL.SetBG(L.ghost, C.btn)
  L.ghost:SetBackdropBorderColor(1, 0.82, 0, 0.9)
  L.ghost.text = L.ghost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  L.ghost.text:SetPoint("LEFT", 7, 0)
  L.ghost:Hide()
  L.dropHL = CreateFrame("Frame", nil, w, "BackdropTemplate")
  L.dropHL:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
  L.dropHL:SetBackdropBorderColor(1, 0.82, 0, 0.95)
  L.dropHL:SetFrameLevel(w:GetFrameLevel() + 30)
  L.dropHL:Hide()
  local function DropRow() -- Zeile unter dem Mauszeiger
    for _, r in ipairs(L.rows) do if r:IsShown() and r.slot and r:IsMouseOver() then return r end end
  end
  local scrollAt = 0
  L.ghost:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / sc + 14, y / sc - 10)
    local as = L.area:GetEffectiveScale()
    local ax, ay, l, rt, top, bot = x / as, y / as, L.area:GetLeft(), L.area:GetRight(), L.area:GetTop(), L.area:GetBottom()
    if l and rt and top and bot and ax >= l and ax <= rt and GetTime() - scrollAt > 0.15 then
      local d = (ay > top - 8 and L.off > 0) and -1 or (ay < bot + 8 and L.off < (L.max or 0)) and 1 or 0
      if d ~= 0 then L.off = L.off + d; scrollAt = GetTime(); NL.RefreshConsList() end
    end
    local r = DropRow()
    if r and r.slot ~= L.drag then
      L.dropHL:ClearAllPoints()
      L.dropHL:SetPoint("TOPLEFT", r, "TOPLEFT", -2, 2)
      L.dropHL:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 2, -2)
      L.dropHL:Show()
    else
      L.dropHL:Hide()
    end
  end)
  function L.DragStart(r)
    local s = r.slot and NL.ConsReq(L.key)[r.slot]
    if not s or r.nameE:IsShown() then return end
    L.drag = r.slot
    GameTooltip:Hide()
    L.ghost.text:SetText(NL.ConsSlotName(s))
    L.ghost:SetWidth(math.max(80, math.floor((L.ghost.text:GetStringWidth() or 80) + 16)))
    L.ghost:Show()
    NL.RefreshConsList()
  end
  function L.DragStop()
    local from = L.drag
    if not from then return end
    L.dragEnd = GetTime()
    local r = DropRow()
    L.drag = nil
    L.ghost:Hide()
    L.dropHL:Hide()
    local to = r and r.slot
    if to and to ~= from and NL.ConsMoveSlot(L.key, from, to) then
      local t = L.tgt -- Auswahl „in“ wandert mit ihrem Platz
      if t == from then t = to elseif from < to and t and t > from and t <= to then t = t - 1
      elseif from > to and t and t >= to and t < from then t = t + 1 end
      L.tgt = t
      Flash(to)
      NL.RefreshCons()
    end
    NL.RefreshConsList()
  end
  L.tgtB:SetScript("OnClick", function(self)
    local e = { { text = T("automatisch (nach Art des Items)"), value = 0, active = L.tgt == nil } }
    for i, s in ipairs((NL.ConsReq(L.key))) do
      e[#e + 1] = { text = NL.ConsSlotName(s) .. (s.on and "" or ("  |cff8a8a99(" .. T("optional") .. ")|r")), value = i, active = L.tgt == i }
    end
    e[#e + 1] = { text = "|cff66ccff+ " .. T("Neue Kategorie …") .. "|r", value = -1 }
    NL.Dropdown(self, e, function(v)
      if v == -1 then L.NewCategory() return end
      L.tgt = (v and v > 0) and v or nil
      NL.RefreshConsList()
    end, { width = 250, right = true })
  end)
  L.tgtB:Tip("ANCHOR_TOP", function() return "In welche Kategorie?",
    "„automatisch“: nach Art des Items - ein Elixier kommt zu seiner Gruppe, sonst entsteht ein neuer Platz. Oder eine Kategorie wählen, auch eine eigene (+ Neue Kategorie)." end)
  local HINT = { F = "Dort zählt nur ein Fläschchen.", S = "Dort zählt nur Essen.", W = "Dort zählen nur Steine, Öle und Gifte.",
    O = "Dort zählen nur Steine, Öle und Gifte.", A = "Dort zählt nur Munition." } -- (0.56.13: in Elixiere, Extras und eigene passt alles ausser Essen)
  local function Add()
    local txt = L.edit:GetText() or ""
    local id = tonumber(txt:match("item:(%d+)") or txt:match("^%s*(%d+)%s*$"))
    if not id then say("Bitte einen Item-Link oder eine Item-ID eingeben.") return end
    local nm = NL.CONS[id] and NL.ConsName(id) or tostring(id)
    local ok, a, b, how, nowOn = NL.ConsAddItem(L.key, id, L.tgt)
    if ok then -- (a = Platz, b = Index)
      L.edit:SetText("")
      L.edit:ClearFocus()
      local where = NL.ConsSlotName(a)
      local more = nowOn and (" " .. T("Jetzt Pflicht.")) or ""
      if how == "neu" then say(T("„%s“: neuer Platz „%s“ (Pflicht).", nm, where))
      elseif how == "schon" then say(T("„%s“ zählt schon in „%s“.", nm, where) .. more)
      elseif a.k == "S" and how ~= "schon" then say(T("„%s“ ist jetzt der Vorschlag in „%s“ - es zählt weiter jedes Essen (Satt).", nm, where) .. more) -- 0.58.1
      elseif how == "fest" then say(T("„%s“ zählt jetzt in „%s“.", nm, where) .. " " .. T("Dort zählt jetzt nur noch, was in der Zeile steht.") .. more) -- 0.56.14
      else say(T("„%s“ zählt jetzt in „%s“.", nm, where) .. more) end
      Flash(b)
    elseif a == "gezaehlt" then
      say("Tränke, Sprengstoff und Gesundheitssteine zählt NexLoot immer - die brauchen keinen Platz.")
    elseif a == "passt" then -- (b = Platz)
      say(T("„%s“ passt nicht in „%s“.", nm, NL.ConsSlotName(b)) .. " " ..
        T(HINT[b.k] or (NL.CONS[id].k == "A" and "Munition zählt in ihrem eigenen Platz.") or "Essen zählt in seinem eigenen Platz."))
    elseif a == "jaeger" then say("Munition gibt es nur in der Liste der Jäger.") -- 0.63.0
    else
      say(T("Item %d kennt NexLoot nicht als Consumable (Liste aus wowsims Forever).", id))
    end
    NL.RefreshConsList()
    NL.RefreshCons()
  end
  L.addB:SetScript("OnClick", Add)
  L.edit:SetScript("OnEnterPressed", Add)
  -- Shift-Klick auf ein Item (Tasche, Beute, Chat): Link ins Feld, wenn es den Cursor hat oder kein Chat offen ist (0.56.6: auch in
  -- WoW Forever - dort heisst die Funktion ChatFrameUtil.InsertLink)
  NL.OnInsertLink(function(link)
    if L.w:IsShown() and tostring(link):find("item:", 1, true) and (L.edit:HasFocus() or not NL.ChatActive()) then L.edit:SetText(link) end
  end)
  -- Zahlenfeld: Enter oder Fokus weg speichert (set(db, Wert), 0 .. max), dann neu zeichnen
  local function NumBox(width, max, set)
    local e = NL.EditBox(w, width, 20, "GameFontHighlightSmall", 2)
    e:SetNumeric(true)
    local function Save(self)
      local db, v = NL.ConsDB(), tonumber(self:GetText())
      if db and v then set(db, math.max(0, math.min(max, v))) end
      NL.RefreshCons()
    end
    e:SetScript("OnEnterPressed", function(self) Save(self); self:ClearFocus(); NL.RefreshConsList() end)
    e:SetScript("OnEditFocusLost", Save)
    return e
  end
  -- Erinnerungen (unter der Liste der Specs)
  local ey = -76 - (18 * 24 + 12) - 12
  L.secE = NL.Label(w, "GameFontNormalSmall", "ERINNERUNGEN", "TOPLEFT", 14, ey)
  NL.HeadColor(L.secE)
  NL.Label(w, "GameFontHighlightSmall", "„Läuft bald ab“ unter", "TOPLEFT", 14, ey - 22)
  L.warn = NumBox(36, 60, function(db, v) db.warn = v end)
  L.warn:SetPoint("TOPLEFT", 160, ey - 18)
  NL.Label(w, "GameFontHighlightSmall", "Min.", "TOPLEFT", 202, ey - 22)
  L.rcw = FlatButton(w, "aus", 40, 20)
  L.rcw:SetPoint("TOPLEFT", 260, ey - 18)
  L.rcwT = NL.Label(w, "GameFontHighlightSmall", "Beim Bereitschaftscheck Fehlende anflüstern (nur als Raidleiter)", "TOPLEFT", 306, ey - 22)
  L.rcw:SetScript("OnClick", function()
    local db = NL.ConsDB()
    if db then db.rcw = not db.rcw end
    NL.RefreshConsList()
  end)
  -- 0.56.15: als Raidleiter die Hinweise fuer den ganzen Raid aus (Knopf zeigt: Hinweise an/aus)
  L.rlq = FlatButton(w, "an", 40, 20)
  L.rlq:SetPoint("TOPLEFT", 260, ey - 82)
  L.rlqT = NL.Label(w, "GameFontHighlightSmall", "Hinweise für alle im Raid: Erinnerung, Fenster beim Bereitschaftscheck (als Raidleiter)", "TOPLEFT", 306, ey - 86)
  L.rlq:SetScript("OnClick", function()
    local db = NL.ConsDB()
    if db then NL.ConsQuietSet(not db.rlq); NL.ConsQuietSay() end -- (0.56.17: im Chat, was er bewirkt)
    NL.RefreshConsList()
  end)
  L.rlq:Tip("ANCHOR_TOP", function() return "Hinweise für alle im Raid",
    "Aus: Solange du Raidleiter bist (Krone - Assistenten zählen nicht), bekommt niemand im Raid die Erinnerung oder das Fenster beim Bereitschaftscheck - auch du nicht (bei allen mit NexLoot ab 0.56.15). Von Hand (/nex check) geht es weiter, und jeder meldet weiter seinen Stand - deine Übersicht bleibt. Auch: /nex cons raid aus / an" end)
  -- 0.56.2: ab wie vielen Stueck in der Tasche der Vorrat knapp ist (je Art, nur Pflicht-Plaetze)
  L.stockL = NL.Label(w, "GameFontHighlightSmall", "„Vorrat knapp“ unter", "TOPLEFT", 14, ey - 50)
  L.stock = {}
  local prev
  for _, k in ipairs(NL.CONS_STOCK_KINDS) do
    local lab = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if prev then lab:SetPoint("LEFT", prev, "RIGHT", 14, 0) else lab:SetPoint("TOPLEFT", 160, ey - 50) end
    NL.SetT(lab, NL.CONS_KIND[k])
    local e = NumBox(30, 99, function(db, v) db.stock[k] = v end)
    e:SetPoint("LEFT", lab, "RIGHT", 5, 0)
    L.stock[k] = e
    prev = e
  end
  L.stockH = Dim(w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
  L.stockH:SetPoint("LEFT", prev, "RIGHT", 10, 0)
  NL.SetT(L.stockH, "Stück (0 = aus)")
  -- Knoepfe
  L.resetB = FlatButton(w, "Auf Vorlage zurücksetzen", 170, 24)
  L.resetB:SetPoint("BOTTOMLEFT", 14, 12)
  L.resetB:SetScript("OnClick", function() NL.ConsResetReq(L.key); L.tgt, L.hl = nil, nil; NL.RefreshConsList(); NL.RefreshCons() end)
  L.resetB:Tip("ANCHOR_TOP", function() return "Auf Vorlage zurücksetzen", "Diese Spec wieder wie die Vorlage aus wowsims Forever." end)
  L.bestB = FlatButton(w, "Nur die besten", 130, 24) -- 0.56.4
  L.bestB:SetPoint("LEFT", L.resetB, "RIGHT", 6, 0)
  L.bestB:SetScript("OnClick", function() NL.ConsOnlyBest(L.key); NL.RefreshConsList(); NL.RefreshCons() end)
  L.bestB:Tip("ANCHOR_TOP", function() return "Nur die besten", "In jedem Platz dieser Spec zählt nur noch das beste Item (das erste) - die anderen werden grau. Fläschchen, Essen und Waffe bleiben, wie sie sind. Einzeln wieder rein: Symbol anklicken." end)
  L.newB = FlatButton(w, "+ Eigene Kategorie", 150, 24) -- 0.56.6
  L.newB:SetPoint("LEFT", L.bestB, "RIGHT", 6, 0)
  L.newB:SetScript("OnClick", function() L.NewCategory() end)
  L.newB:Tip("ANCHOR_TOP", function() return "Eigene Kategorie",
    "Neuer Platz mit eigenem Namen (z. B. „Beweglichkeit“). Items kommen hinein, wenn du unten beim Hinzufügen „in“ diese Kategorie wählst - eins davon reicht. Name ändern: draufklicken." end)
  L.shareB = FlatButton(w, "An alle senden", 140, 24) -- 0.56.9
  L.shareB:SetPoint("LEFT", L.newB, "RIGHT", 6, 0)
  L.shareB:SetScript("OnClick", function()
    if NL.ConsShareNow() > 0 then say(T("Deine Pflichtliste (alle Specs) geht an alle in der Gruppe und in der Gilde - das dauert etwa %d s.", math.max(5, #lowQueue))) end
    NL.RefreshConsList()
  end)
  L.shareB:Tip("ANCHOR_TOP", function() return "An alle senden",
    "Deine ganze Pflichtliste (alle Specs) wird die von allen mit NexLoot in der Gruppe und in der Gilde - auch die der anderen Offiziere. Änderungen gehen sonst von selbst raus (nur die geänderte Spec). Nur Offiziere." end)
  L.closeB = FlatButton(w, "Fertig", 90, 24)
  L.closeB:SetPoint("BOTTOMRIGHT", -14, 12)
  L.closeB:SetScript("OnClick", function() w:Hide() end)
  w:SetScript("OnShow", function() NL.RefreshConsList() end)
  w:SetScript("OnHide", function() L.drag = nil; L.ghost:Hide(); L.dropHL:Hide(); NL.RefreshCons() end)
  return w
end
function NL.RefreshConsList()
  local w = L.w
  if not (w and w:IsShown()) then return end
  local C = NL.C
  local db = NL.ConsDB() or { req = {} }
  if not NL.CONS_PROF[L.key or ""] then L.key = NL.ConsMyProfile() or NL.CONS_PROFILES[1].key end
  for _, b in ipairs(L.profs) do
    local p = NL.CONS_PROF[b.key]
    local cn = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[p.c] or p.c
    local sp = (NL.lang == "en") and p.en or p.de
    local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.c]
    local cs = col and format("|cff%02x%02x%02x%s|r", col.r * 255, col.g * 255, col.b * 255, cn) or cn
    b.label:SetText(((sp == cn) and cs or (cs .. " " .. sp)) .. (select(2, NL.ConsReq(b.key)) and " |cffffd100*|r" or ""))
    b:SetActive(b.key == L.key)
  end
  local p = NL.CONS_PROF[L.key]
  local slots, own = NL.ConsReq(L.key)
  if L.tgt and not slots[L.tgt] then L.tgt = nil end
  L.title:SetText(NL.ConsProfName(L.key))
  local from = NL.ConsFromText(L.key) -- 0.56.9: wer sie eingestellt hat
  L.src:SetText((own and (from and T("Geändert %s (* in der Liste) · Vorlage: wowsims Forever (%s)", from, p.src or "-")
      or T("Geändert (* in der Liste) · Vorlage: wowsims Forever (%s)", p.src or "-")))
    or (from and T("Vorlage: wowsims Forever (%s) · zurückgesetzt %s", p.src or "-", from)) or T("Vorlage: wowsims Forever (%s)", p.src or "-"))
  L.max = math.max(0, #slots - LN)
  L.off = math.min(L.off, L.max)
  for i = 1, LN do
    local r, idx = L.rows[i], i + L.off
    local s = slots[idx]
    if not s then
      r:Hide()
    else
      r:Show()
      if r.slot ~= idx and r.nameE:IsShown() then r.nameE:Hide(); r.name:Show() end -- (anderer Platz in der Zeile: nicht umbenennen)
      r.slot = idx
      r:SetAlpha((L.drag == idx) and 0.45 or 1) -- 0.56.7: wird gerade gezogen
      if idx % 2 == 0 then NL.SetBG(r, C.box) else r:SetBackdropColor(0, 0, 0, 0) end
      if L.hl == idx then r:SetBackdropBorderColor(1, 0.82, 0, 1) else r:SetBackdropBorderColor(0, 0, 0, 0) end -- 0.56.6: gerade dazu
      r.on:SetLabel(s.on and "Pflicht" or "optional")
      r.on:SetActive(s.on)
      r.name:SetText(NL.ConsSlotName(s))
      r.nameB:SetShown(true) -- (0.56.13: jeder Platz)
      local custom = NL.ConsCustom(s)
      -- 0.56.4: alle passenden Items - hell = zaehlt, grau = zaehlt nicht (Klick: raus/rein); Essen und Waffe: jedes zaehlt
      local any = (#s.i == 0)
      local cands = NL.ConsSlotCands(L.key, s)
      local tg = (s.k ~= "S" and s.k ~= "W" and s.k ~= "O") and #cands > 1
      local rm = custom or (NL.ConsCanRemove(s) and (#cands > 1 or s.k == "S" or s.k == "W" or s.k == "O")) -- 0.56.13: Rechtsklick nimmt heraus (0.56.14: auch Festgelegtes)
      local inSet, nIn = {}, 0
      for _, x in ipairs(any and cands or s.i) do if not inSet[x] then inSet[x] = true; nIn = nIn + 1 end end
      local sub
      if custom and #cands == 0 then
        sub = T("leer - Item unten mit „in: %s“ dazu", NL.ConsSlotName(s))
      elseif any then
        sub = T(({ F = "jedes Fläschchen zählt", S = "jedes Essen zählt (Satt)", W = "jeder Stein, jedes Öl, Gift zählt",
          O = "jeder Stein, jedes Öl, Gift zählt" })[s.k] or "jedes zählt")
      elseif s.k == "S" then
        sub = T("Vorschlag - es zählt jedes Essen (Satt)") -- 0.58.1
      elseif nIn == 1 then
        sub = (#cands > 1 or s.k == "S" or s.k == "W" or s.k == "O") and T("nur dieses zählt") or "" -- (0.56.14: auch festgelegtes Essen / Waffe)
      else
        sub = T("eins davon reicht")
      end
      if tg and nIn < #cands then sub = sub .. " · " .. T("grau = zählt nicht") end
      if custom and #cands > 0 then sub = T("eigene Kategorie") .. ((sub ~= "") and (" · " .. sub) or "")
      elseif not custom and type(s.n) == "string" and s.n ~= "" then sub = NL.ConsSlotAutoName(s) .. ((sub ~= "") and (" · " .. sub) or "") end -- 0.56.13
      r.sub:SetText(sub)
      for j = 1, 8 do
        local b = r.icons[j]
        local id = cands[j]
        if id then
          b.id, b.slot, b.tg, b.on, b.rm = id, idx, tg, inSet[id] and true or false, rm
          b.fix = (any and (s.k == "W" or s.k == "O")) and NL.ConsSlotName(s) or nil -- 0.56.14: Hinweis zum Festlegen (0.58.1: nicht beim Essen)
          b.t:SetTexture(NL.ConsIcon(id))
          b.t:SetDesaturated(not b.on)
          b.t:SetAlpha(b.on and 1 or 0.35)
          NL.SetBD(b, b.on and C.line2 or C.line)
          b:Show()
        else
          b.id = nil
          b:Hide()
        end
      end
      r.more:SetText((#cands > 8) and ("+" .. (#cands - 8)) or "")
    end
  end
  L.more:SetText((L.max > 0) and T("Mausrad: %d weitere", L.max - L.off) or "")
  if not L.warn:HasFocus() then L.warn:SetText(tostring(db.warn or 5)) end
  L.rcw:SetLabel(db.rcw and "an" or "aus")
  L.rcw:SetActive(db.rcw == true)
  L.rlq:SetLabel(db.rlq and "aus" or "an") -- 0.56.15
  L.rlq:SetActive(not db.rlq)
  for k, e in pairs(L.stock) do -- 0.56.2
    if not e:HasFocus() then e:SetText(tostring(NL.ConsStockNeed(k))) end
  end
  L.resetB:SetEnabled(own)
  L.shareB:SetEnabled(CanEditDB(ME) and not TEST.on)
  L.tgtB:SetLabel(L.tgt and NL.ConsSlotName(slots[L.tgt]) or "automatisch") -- 0.56.6
  if L.renameIdx then -- neue Kategorie: gleich den Namen eintippen
    for _, r in ipairs(L.rows) do if r:IsShown() and r.slot == L.renameIdx then L.StartRename(r) end end
    L.renameIdx = nil
  end
end
function NL.ShowConsList(key)
  if not NL.ConsCanView() then say("Die Pflichtliste ändern nur Offiziere und die Raidleitung.") return end
  local w = BuildList()
  if key then L.key = key end
  if w:IsShown() then NL.RefreshConsList() else w:Show() end
  return w
end
