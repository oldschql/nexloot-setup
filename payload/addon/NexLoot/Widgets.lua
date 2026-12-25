-- NexLoot: UI-Bausteine und Fenstergroesse
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local ipairs, pairs, type, tonumber, select, math, table, format = ipairs, pairs, type, tonumber, select, math, table, format

---------------------------------------------------------------
-- UI-Bausteine (flacher, dunkler Stil wie RCLootCouncil / Gargul)
---------------------------------------------------------------
WHITE = "Interface\\Buttons\\WHITE8x8"
FLAT = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
ACCENT = { 0.20, 0.55, 0.95 }
-- 0.28: Grundfarben (Hauptfenster mit Navigation). Andere Farbschemata faerben sie ueber NL.TC ein.
NL.C = {
  win = { 0.090, 0.082, 0.122 }, head = { 0.114, 0.102, 0.157 }, nav = { 0.078, 0.071, 0.106 },
  box = { 0.102, 0.094, 0.137 }, btn = { 0.129, 0.118, 0.173 }, hover = { 0.180, 0.165, 0.235 },
  sel = { 0.149, 0.133, 0.184 }, line = { 0.184, 0.169, 0.251 }, line2 = { 0.231, 0.212, 0.314 },
  input = { 0.063, 0.059, 0.086 }, text = { 0.914, 0.902, 0.941 }, dim = { 0.604, 0.580, 0.671 },
  faint = { 0.435, 0.416, 0.502 }, red = { 0.88, 0.38, 0.35 }, green = { 0.30, 0.90, 0.40 },
}
NL.LOGO = "Interface\\AddOns\\NexLoot\\NexLoot-Icon"

-- 0.18: Farbschemata (Optionen / Zahnrad). Die Grautoene des Standard-Schemas werden eingefaerbt (gleiche
-- Helligkeit), dazu eine eigene Akzentfarbe (aktive Knoepfe, ausgewaehltes Item). Gespeichert: NexLootDB.theme
-- (nur eine Abweichung vom Standard = dem ersten Schema; 0.38: Standard "Modern", vorher "Nacht")
NL.THEMES = {
  -- 0.28.2: wie Nacht, aber Flaechen und Raender deutlich dunkler (dark = Exponent auf die Helligkeit dunkler Toene),
  -- Akzent ein tieferes Blau. Gleicht Clients aus, in denen dunkle Farben heller erscheinen (Gamma/Helligkeit, HDR).
  { key = "modern", label = "Modern (Standard)", dark = 1.5, accent = { 0.09, 0.41, 0.93 } },
  -- 0.40: wie im Spiel - Marmor, goldener Dialograhmen, Tooltip-Raender, rote Blizzard-Knoepfe, goldene Ueberschriften
  -- 0.62.0: Obsidian - sehr dunkles, leicht blaues Glas, blauer Akzent, leuchtender Fensterrand (glow), Akzentlinie im Kopf
  { key = "obsidian", label = "Obsidian", dark = 1.7, hue = { 0.82, 0.90, 1.00 }, accent = { 0.29, 0.66, 1.00 }, glow = true },
  { key = "classic", label = "WoW Classic", classic = true, hue = { 1.00, 1.00, 1.00 }, accent = { 1.00, 0.82, 0.00 } },
  { key = "nacht", label = "Nacht", accent = { 0.20, 0.55, 0.95 } },
  { key = "gold", label = "Gold", hue = { 1.00, 0.78, 0.40 }, accent = { 0.80, 0.58, 0.12 } },
  { key = "smaragd", label = "Smaragd", hue = { 0.45, 1.00, 0.62 }, accent = { 0.13, 0.62, 0.36 } },
  { key = "blut", label = "Blutrot", hue = { 1.00, 0.42, 0.42 }, accent = { 0.75, 0.16, 0.16 } },
  { key = "violett", label = "Violett", hue = { 0.78, 0.55, 1.00 }, accent = { 0.55, 0.30, 0.88 } },
  { key = "eis", label = "Eis", hue = { 0.55, 0.88, 1.00 }, accent = { 0.18, 0.62, 0.78 } },
  { key = "grau", label = "Grau", hue = { 1.00, 1.00, 1.00 }, accent = { 0.45, 0.45, 0.50 } },
}
function NL.Theme()
  local k = NexLootDB and NexLootDB.theme
  for _, t in ipairs(NL.THEMES) do if t.key == k then return t end end
  return NL.THEMES[1]
end
function NL.ThemeLabel(t)
  return format("|cff%02x%02x%02x%s|r", t.accent[1] * 255, t.accent[2] * 255, t.accent[3] * 255, T(t.label))
end
function NL.TC(r, g, b) -- Grauton des Standard-Schemas -> Farbe im gewaehlten Schema
  local t = NL.Theme()
  local h, d = t.hue, t.dark
  if d then -- nur dunkle Toene (Flaechen, Raender); Schrift bleibt hell
    local l = (r + g + b) / 3
    if l > 0 and l < 0.4 then
      local f = (l ^ d) / l
      r, g, b = r * f, g * f, b * f
    end
  end
  if not h then return r, g, b end
  local l, k, sat = (r + g + b) / 3, 3 / (h[1] + h[2] + h[3]), 0.8
  return r * (1 - sat) + l * h[1] * k * sat, g * (1 - sat) + l * h[2] * k * sat, b * (1 - sat) + l * h[3] * k * sat
end
function NL.SetBG(f, r, g, b, a)
  if type(r) == "table" then r, g, b, a = r[1], r[2], r[3], g end
  local x, y, z = NL.TC(r, g, b)
  f:SetBackdropColor(x, y, z, a or 1)
end
function NL.SetBD(f, c, a) -- Randfarbe (Farbe aus NL.C, im gewaehlten Schema)
  local x, y, z = NL.TC(c[1], c[2], c[3])
  f:SetBackdropBorderColor(x, y, z, a or 1)
end
-- 0.40: Farbschema "WoW Classic" mit den Texturen des Spiels. Jede Flaeche hat eine Rolle (f.nlk): win = Fenster (Marmor,
-- goldener Rahmen aussen herum), head = Kopfzeile, nav = Navigation, thead = Tabellenkopf, input = Eingabefeld, plain = bleibt
-- flach (Scrollbalken); ohne Rolle: Kasten mit Tooltip-Rand. Knoepfe: rot wie UIPanelButtonTemplate, close = das rote X,
-- item = Eintrag einer Auswahlliste. Die anderen Farbschemata zeichnen wie bisher flach.
NL.BD_MARBLE = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", tile = true, tileSize = 64 }
NL.BD_GOLD = { edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 32 }
NL.BD_TIP = { bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
NL.GOLD = { 1.00, 0.82, 0.00 }
function NL.Classic() return NL.Theme().classic == true end
local function FontName(fs)
  local fo = fs.GetFontObject and fs:GetFontObject()
  local n = type(fo) == "table" and fo.GetName and fo:GetName()
  return type(n) == "string" and n or ""
end
-- Schriftfarbe einer Farbe aus NL.C im gewaehlten Schema. "WoW Classic": gedaempfte Ueberschriften (GameFontNormal...) gold,
-- gedaempfter Text warmes Grau, grosse Ueberschriften (GameFont...Large) leuchtend gold
function NL.TextRGB(fs, c)
  local C = NL.C
  if NL.Classic() then
    if c == C.dim or c == C.faint then
      if FontName(fs):find("Normal", 1, true) then return 0.88, 0.71, 0.25 end
      if c == C.dim then return 0.74, 0.72, 0.67 end
      return 0.60, 0.58, 0.54
    elseif c == C.text and FontName(fs):find("Large", 1, true) then
      return NL.GOLD[1], NL.GOLD[2], NL.GOLD[3]
    end
  end
  return NL.TC(c[1], c[2], c[3])
end
-- (gemerkt, damit ein neues Farbschema die Schrift gleich umfaerbt - nur, wenn sie seitdem niemand anders gefaerbt hat)
NL.tcMem, NL.headMem = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
function NL.SetTC(fs, c) -- Schriftfarbe aus NL.C
  local r, g, b = NL.TextRGB(fs, c)
  fs:SetTextColor(r, g, b)
  NL.tcMem[fs] = { r, g, b, c = c }
end
function NL.HeadColor(fs) -- Fenstertitel / Ueberschrift einer Seite: hell, im Classic-Look gold
  local r, g, b = 0.965, 0.953, 0.918
  if NL.Classic() then r, g, b = NL.GOLD[1], NL.GOLD[2], NL.GOLD[3] end
  fs:SetTextColor(r, g, b)
  NL.headMem[fs] = { r, g, b }
end
local function SameColor(fs, v)
  local r, g, b = fs:GetTextColor()
  return r and math.abs(r - v[1]) < 0.02 and math.abs(g - v[2]) < 0.02 and math.abs(b - v[3]) < 0.02
end
NL.skinned, NL.buttons, NL.tinted = {}, {}, {}
-- Flaeche im gewaehlten Schema zeichnen: flach (Farben aus NL.C) oder "WoW Classic" (je nach Rolle f.nlk)
function NL.SkinFrame(f)
  local cl, k = NL.Classic(), f.nlk
  local bd = cl and ((k == "win" and NL.BD_MARBLE) or (k == nil and NL.BD_TIP)) or nil -- (nil = der flache Hintergrund)
  if f.nlbd ~= bd then
    f:SetBackdrop(bd or f.nlflat or FLAT)
    f.nlbd = bd
    if not bd and not f.nlb then f:SetBackdropBorderColor(0, 0, 0, 0) end
  end
  if not cl or k == "plain" then
    NL.SetBG(f, f.nlc[1], f.nlc[2], f.nlc[3], f.nlc[4])
    if f.nlb then NL.SetBD(f, f.nlb) end
  elseif k == "win" then
    f:SetBackdropColor(1, 1, 1, 1)
  elseif k == "nav" then
    f:SetBackdropColor(0, 0, 0, 0.38)
    f:SetBackdropBorderColor(0, 0, 0, 0)
  elseif k == "head" or k == "thead" or k == "input" then
    f:SetBackdropColor(0, 0, 0, 0)
    f:SetBackdropBorderColor(0, 0, 0, 0)
  else -- Kasten mit Tooltip-Rand; Auswahllisten und kleine Fenster direkt auf UIParent fast deckend
    f:SetBackdropColor(0.024, 0.024, 0.04, (f:GetParent() == UIParent) and 0.97 or 0.62)
    f:SetBackdropBorderColor(1, 1, 1, 0.9)
  end
  if f.cf then f.cf:SetShown(cl) end
  if f.cline then f.cline:SetShown(cl) end
  NL.GlowFrame(f, k) -- 0.62.0: Obsidian
  if f.it then for _, x in pairs(f.it) do x:SetShown(cl) end end
  if k == "win" and f.SetClampRectInsets then -- (der goldene Rahmen bleibt auf dem Bildschirm)
    if cl then f:SetClampRectInsets(-11, 11, 11, -11) else f:SetClampRectInsets(0, 0, 0, 0) end
  end
end
-- 0.62.0: „Obsidian“ - Fenster: zwei feine Kanten in der Akzentfarbe aussen (Glow), Kopfzeile: Akzentlinie, die nach
-- rechts auslaeuft. Andere Schemata: ausgeblendet. Faengt keine Klicks, liegt hinter dem Fenster.
function NL.GlowFrame(f, k)
  local t = NL.Theme()
  local on = t.glow == true
  local a = t.accent
  if k == "win" then
    if on and not f.gf then
      f.gf = {}
      for i, d in ipairs({ 1, 4 }) do
        local e = CreateFrame("Frame", nil, f, "BackdropTemplate")
        e:SetPoint("TOPLEFT", -d, d)
        e:SetPoint("BOTTOMRIGHT", d, -d)
        e:SetBackdrop({ edgeFile = WHITE, edgeSize = d })
        e:SetFrameLevel(math.max(0, (f:GetFrameLevel() or 1) - 1))
        e:EnableMouse(false)
        f.gf[i] = e
      end
    end
    if f.gf then
      for i, e in ipairs(f.gf) do
        e:SetShown(on)
        if on then e:SetBackdropBorderColor(a[1], a[2], a[3], (i == 1) and 0.55 or 0.14) end
      end
    end
    if on and f.SetBackdropBorderColor then f:SetBackdropBorderColor(a[1], a[2], a[3], 0.35) end
  elseif k == "head" then
    if on and not f.gl then
      local l = f:CreateTexture(nil, "ARTWORK")
      l:SetHeight(2)
      l:SetPoint("BOTTOMLEFT", 0, 0)
      l:SetPoint("BOTTOMRIGHT", 0, 0)
      f.gl = l
    end
    if f.gl then
      f.gl:SetShown(on)
      if on then
        f.gl:SetColorTexture(1, 1, 1, 1)
        local ok = f.gl.SetGradient and CreateColor and pcall(f.gl.SetGradient, f.gl, "HORIZONTAL",
          CreateColor(a[1], a[2], a[3], 0.9), CreateColor(a[1], a[2], a[3], 0))
        if not ok then f.gl:SetColorTexture(a[1], a[2], a[3], 0.6) end
      end
    end
  end
end
-- 0.62.1: Glanz - ein heller Streifen laeuft alle paar Sekunden ueber eine Flaeche (nur Obsidian; sonst aus)
function NL.Shine(p, on)
  on = on and NL.Theme().glow == true
  if not on then
    if p.nlsh then p.nlsh:Hide(); if p.nlsh.ag then p.nlsh.ag:Stop() end end
    return
  end
  if not p.nlsh then
    if p.SetClipsChildren then p:SetClipsChildren(true) end
    local f = CreateFrame("Frame", nil, p)
    f:SetSize(18, 40)
    f:EnableMouse(false)
    local a, b = f:CreateTexture(nil, "OVERLAY"), f:CreateTexture(nil, "OVERLAY")
    for i, t in ipairs({ a, b }) do
      t:SetColorTexture(1, 1, 1, 1)
      if t.SetBlendMode then t:SetBlendMode("ADD") end
      t:SetSize(9, 40)
      t:SetPoint((i == 1) and "LEFT" or "RIGHT")
      local lo, hi = CreateColor and CreateColor(1, 0.95, 0.75, 0), CreateColor and CreateColor(1, 0.95, 0.75, 0.55)
      local ok = t.SetGradient and lo and pcall(t.SetGradient, t, "HORIZONTAL", (i == 1) and lo or hi, (i == 1) and hi or lo)
      if not ok then t:SetColorTexture(1, 0.95, 0.75, 0.25) end
    end
    if f.SetRotation then pcall(f.SetRotation, f, 0) end
    if f.CreateAnimationGroup then
      local ok, ag = pcall(f.CreateAnimationGroup, f)
      if ok and ag then
        ag:SetLooping("REPEAT")
        local m = ag:CreateAnimation("Translation")
        m:SetDuration(0.9)
        m:SetStartDelay(1.8)
        f.ag, f.mv = ag, m
      end
    end
    p.nlsh = f
  end
  local f, w = p.nlsh, (p:GetWidth() or 64)
  f:ClearAllPoints()
  f:SetPoint("CENTER", p, "LEFT", -12, 0)
  if f.mv then f.mv:SetOffset(w + 24, 0) end
  f:Show()
  if f.ag and not f.ag:IsPlaying() then f.ag:Play() end
end
-- Fenster kurz einblenden (nur Obsidian)
function NL.GlowShow(f)
  if NL.Theme().glow and UIFrameFadeIn then pcall(UIFrameFadeIn, f, 0.15, 0, 1) end
end
-- Rolle setzen und das Zubehoer fuer "WoW Classic" anlegen (goldener Rahmen, goldene Linie, Rand des Eingabefelds)
function NL.Role(f, k)
  f.nlk = k
  if k == "win" and not f.cf then
    -- Rahmen aussen um das Fenster, hinter dem Fenster (verdeckt nichts vom Inhalt, faengt keine Klicks)
    f.cf = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.cf:SetPoint("TOPLEFT", -11, 11)
    f.cf:SetPoint("BOTTOMRIGHT", 11, -11)
    f.cf:SetBackdrop(NL.BD_GOLD)
    f.cf:SetFrameLevel(math.max(0, (f:GetFrameLevel() or 1) - 1))
    f.cf:EnableMouse(false)
  elseif (k == "head" or k == "nav" or k == "thead") and not f.cline then
    local l = f:CreateTexture(nil, "ARTWORK")
    if k == "nav" then
      l:SetWidth(1)
      l:SetPoint("TOPRIGHT")
      l:SetPoint("BOTTOMRIGHT")
      l:SetColorTexture(0.79, 0.64, 0.29, 0.35)
    else
      l:SetHeight((k == "head") and 2 or 1)
      l:SetPoint("BOTTOMLEFT", 6, 0)
      l:SetPoint("BOTTOMRIGHT", -6, 0)
      l:SetColorTexture(0.79, 0.64, 0.29, (k == "head") and 0.75 or 0.3)
    end
    f.cline = l
  elseif k == "input" and not f.it then -- wie InputBoxTemplate: links, Mitte, rechts
    local it = {}
    for _, p in ipairs({ "l", "m", "r" }) do
      it[p] = f:CreateTexture(nil, "BACKGROUND")
      it[p]:SetTexture("Interface\\Common\\Common-Input-Border")
    end
    it.l:SetPoint("TOPLEFT")
    it.l:SetPoint("BOTTOMLEFT")
    it.l:SetWidth(8)
    it.l:SetTexCoord(0, 0.0625, 0, 0.625)
    it.r:SetPoint("TOPRIGHT")
    it.r:SetPoint("BOTTOMRIGHT")
    it.r:SetWidth(8)
    it.r:SetTexCoord(0.9375, 1, 0, 0.625)
    it.m:SetPoint("TOPLEFT", it.l, "TOPRIGHT")
    it.m:SetPoint("BOTTOMRIGHT", it.r, "BOTTOMLEFT")
    it.m:SetTexCoord(0.0625, 0.9375, 0, 0.625)
    f.it = it
  end
  if f.nlc then NL.SkinFrame(f) end
end
-- Hintergrund (und Rand) merken, damit ein neues Farbschema ihn umfaerben kann. r kann auch eine Farbe aus NL.C sein.
function NL.Skin(f, r, g, b, a, border)
  if type(r) == "table" then r, g, b, a, border = r[1], r[2], r[3], g, b end
  f.nlc = { r, g, b, a or 1 }
  f.nlb = border
  NL.skinned[#NL.skinned + 1] = f
  NL.SkinFrame(f)
end
-- Knopf mit eigener Paint-Funktion (bleibt flach): die Classic-Texturen weg
function NL.FlatLook(b)
  if b.ct then for _, x in pairs(b.ct) do x:Hide() end end
  b.label:SetAlpha(1)
end
function NL.Tint(t, c) -- Textur in einer Farbe aus NL.C (folgt dem Farbschema)
  t.nlc = c
  NL.tinted[#NL.tinted + 1] = t
  t:SetColorTexture(NL.TC(c[1], c[2], c[3]))
  return t
end
function NL.ApplyTheme(quiet)
  local t = NL.Theme()
  ACCENT[1], ACCENT[2], ACCENT[3] = t.accent[1], t.accent[2], t.accent[3]
  for _, f in ipairs(NL.skinned) do NL.SkinFrame(f) end
  for _, x in ipairs(NL.tinted) do x:SetColorTexture(NL.TC(x.nlc[1], x.nlc[2], x.nlc[3])) end
  for _, b in ipairs(NL.buttons) do b:Paint() end
  for fs, v in pairs(NL.tcMem) do if SameColor(fs, v) then NL.SetTC(fs, v.c) end end -- 0.40: Schrift gleich mit
  for fs, v in pairs(NL.headMem) do if SameColor(fs, v) then NL.HeadColor(fs) end end
  if NL.UpdateMain then NL.UpdateMain() end
  if quiet then return end
  Refresh()
  RefreshVote()
  RefreshDB()
  if NL.RefreshTrades then NL.RefreshTrades() end
  if NL.RefreshLootWin then NL.RefreshLootWin() end
  if NL.RefreshOptions then NL.RefreshOptions() end
  if NL.RefreshSetup then NL.RefreshSetup() end
end
function NL.SetTheme(key)
  if not NexLootDB then return end
  NexLootDB.theme = (key and key ~= NL.THEMES[1].key) and key or nil
  NL.ApplyTheme()
  say(T("Farbschema: %s", NL.ThemeLabel(NL.Theme())))
end

-- Flaeche mit Hintergrund und feinem Rand (0.28: Rand in NL.C.line statt schwarz). r kann eine Farbe aus NL.C sein.
function Panel(parent, r, g, b, a)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetBackdrop(FLAT)
  if type(r) == "table" then r, g, b, a = r[1], r[2], r[3], g end
  NL.Skin(f, r, g, b, a, NL.C.line)
  return f
end
-- dunkle oder helle Schrift auf einer Farbe?
function NL.DarkOn(c) return (c[1] * 0.299 + c[2] * 0.587 + c[3] * 0.114) > 0.55 end

-- Knopf. Stile (0.28): active = Akzentfarbe, tint = {r,g,b} Stufenfarbe (gewaehlt: ausgefuellt), danger = rot umrandet
-- 0.61.2: zeigt der Tooltip nur die Beschriftung des Knopfs? (ohne Farben, „...“ und Doppelpunkt; Groß/klein egal; auch
-- „Rotation“ auf dem Knopf „Rotation (3 Bosse)“)
function NL.TipSame(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  local function n(s)
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%.%.%.", ""):gsub("…", ""):gsub("[:%s]+$", ""):gsub("^%s+", "")
    return strlower(s)
  end
  a, b = n(a), n(b)
  return a == b or (b ~= "" and a:sub(1, #b + 2) == b .. " (")
end
function FlatButton(parent, text, w, h, font, template) -- (0.50.1: template z. B. "SecureActionButtonTemplate")
  local b = CreateFrame("Button", nil, parent, template and (template .. ",BackdropTemplate") or "BackdropTemplate")
  b:SetSize(w, h)
  b:SetBackdrop(FLAT)
  b.label = NL.Label(b, font or "GameFontHighlightSmall", text, "CENTER")
  b.active, b.hover = false, false
  NL.buttons[#NL.buttons + 1] = b
  function b:Paint()
    if NL.Classic() then return self:PaintClassic() end
    if self.ct then NL.FlatLook(self) end -- (zurueck vom Classic-Look)
    local C, t = NL.C, self.tint
    if not self:IsEnabled() then
      NL.SetBG(self, C.box)
      NL.SetBD(self, C.line)
      self.label:SetTextColor(0.42, 0.40, 0.48)
    elseif t then
      if self.active then
        self:SetBackdropColor(t[1], t[2], t[3], 1)
        self:SetBackdropBorderColor(t[1], t[2], t[3], 1)
        if NL.DarkOn(t) then self.label:SetTextColor(0.08, 0.07, 0.10) else self.label:SetTextColor(1, 1, 1) end
      else
        self:SetBackdropColor(t[1], t[2], t[3], self.hover and 0.26 or 0.10)
        self:SetBackdropBorderColor(t[1], t[2], t[3], self.hover and 0.85 or 0.45)
        self.label:SetTextColor(t[1], t[2], t[3])
      end
    elseif self.danger then
      self:SetBackdropColor(C.red[1], C.red[2], C.red[3], self.hover and 0.22 or 0.06)
      self:SetBackdropBorderColor(C.red[1], C.red[2], C.red[3], 0.7)
      self.label:SetTextColor(1, 0.56, 0.53)
    elseif self.active then
      self:SetBackdropColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
      self:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
      if NL.DarkOn(ACCENT) then self.label:SetTextColor(0.08, 0.07, 0.10) else self.label:SetTextColor(1, 1, 1) end
    elseif self.hover then
      NL.SetBG(self, C.hover)
      NL.SetBD(self, C.line2)
      self.label:SetTextColor(1, 1, 1)
    else
      NL.SetBG(self, C.btn)
      NL.SetBD(self, C.line2)
      self.label:SetTextColor(C.text[1], C.text[2], C.text[3])
    end
  end
  -- 0.40 "WoW Classic": rote Blizzard-Knoepfe (wie UIPanelButtonTemplate: links / Mitte / rechts), goldene Schrift,
  -- Maus drauf oder aktiv: Glanz und weisse Schrift, gedrueckt: eingedrueckt. close = das rote X, item = Listeneintrag.
  function b:PaintClassic()
    local ct, en, k = self.ct, self:IsEnabled(), self.nlk
    if not ct then
      ct = {}
      for _, p in ipairs({ "l", "m", "r" }) do ct[p] = self:CreateTexture(nil, "BACKGROUND") end
      ct.l:SetPoint("TOPLEFT")
      ct.l:SetPoint("BOTTOMLEFT")
      ct.r:SetPoint("TOPRIGHT")
      ct.r:SetPoint("BOTTOMRIGHT")
      ct.m:SetPoint("TOPLEFT", ct.l, "TOPRIGHT")
      ct.m:SetPoint("BOTTOMRIGHT", ct.r, "BOTTOMLEFT")
      ct.l:SetTexCoord(0, 0.09375, 0, 0.6875)
      ct.m:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
      ct.r:SetTexCoord(0.53125, 0.625, 0, 0.6875)
      ct.hl = self:CreateTexture(nil, "ARTWORK")
      ct.hl:SetAllPoints()
      ct.hl:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
      ct.hl:SetTexCoord(0, 0.625, 0, 0.6875)
      ct.hl:SetBlendMode("ADD")
      ct.x = self:CreateTexture(nil, "BACKGROUND") -- (das X ist etwas groesser als der Knopf, wie im Spiel 32 x 32)
      ct.x:SetPoint("TOPLEFT", -4, 4)
      ct.x:SetPoint("BOTTOMRIGHT", 4, -4)
      ct.xh = self:CreateTexture(nil, "ARTWORK")
      ct.xh:SetAllPoints(ct.x)
      ct.xh:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
      ct.xh:SetBlendMode("ADD")
      self.ct = ct
    end
    for _, x in pairs(ct) do x:Hide() end
    self.label:SetAlpha(1)
    self:SetBackdropBorderColor(0, 0, 0, 0)
    if k == "item" then -- Eintrag einer Auswahlliste: nur Text, Maus drauf hell hinterlegt, der gewaehlte gold
      if en and self.active then self:SetBackdropColor(1, 0.82, 0, 0.16)
      elseif en and self.hover then self:SetBackdropColor(1, 1, 1, 0.10)
      else self:SetBackdropColor(0, 0, 0, 0) end
      if not en then self.label:SetTextColor(0.5, 0.5, 0.5)
      elseif self.active then self.label:SetTextColor(NL.GOLD[1], NL.GOLD[2], NL.GOLD[3])
      else self.label:SetTextColor(0.94, 0.94, 0.94) end
      return
    end
    self:SetBackdropColor(0, 0, 0, 0)
    local state = (not en and "Disabled") or (self.pressed and "Down") or "Up"
    if k == "close" then
      ct.x:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-" .. state)
      ct.x:Show()
      if en and self.hover then ct.xh:Show() end
      self.label:SetAlpha(0)
      return
    end
    local bw = self:GetWidth()
    if not bw or bw < 4 then bw = 40 end
    local cw = math.min(12, math.floor(bw / 2)) -- (schmale Knoepfe: kuerzere Enden)
    ct.l:SetWidth(cw)
    ct.r:SetWidth(cw)
    for _, p in ipairs({ "l", "m", "r" }) do
      ct[p]:SetTexture("Interface\\Buttons\\UI-Panel-Button-" .. state)
      ct[p]:Show()
    end
    if en and (self.active or self.hover) then
      ct.hl:SetAlpha(self.active and 0.9 or 0.6)
      ct.hl:Show()
    end
    local t = self.tint
    if not en then self.label:SetTextColor(0.5, 0.5, 0.5)
    elseif t then self.label:SetTextColor(t[1], t[2], t[3])
    elseif self.danger then self.label:SetTextColor(1, 0.56, 0.53)
    elseif self.active or self.hover then self.label:SetTextColor(1, 1, 1)
    else self.label:SetTextColor(NL.GOLD[1], NL.GOLD[2], NL.GOLD[3]) end
  end
  function b:SetLabel(t, ...) NL.SetT(self.label, t, ...) end
  -- Tooltip: fn(self) gibt Titel und optional eine Zeile zurueck (nil = keiner). 0.61.2: aufgeraeumt - nur der Titel; die Zeile darunter
  -- nur bei self.tipKeep (Stand oder ein Hinweis, den man braucht). Steht im Titel nur, was ohnehin auf dem Knopf steht: kein Tooltip.
  function b:Tip(anchor, fn)
    self:SetScript("OnEnter", function(me)
      me.hover = true
      me:Paint()
      local t, x = fn(me)
      if not t then return end
      if not me.tipKeep then
        x = nil
        local lab = me.label and me.label.GetText and me.label:GetText()
        if NL.TipSame(lab, T(t)) then return end
      end
      GameTooltip:SetOwner(me, anchor)
      GameTooltip:SetText(T(t))
      if x then GameTooltip:AddLine(T(x), 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    self:SetScript("OnLeave", function(me) me.hover = false; me:Paint(); GameTooltip:Hide() end)
  end
  function b:SetActive(v) self.active = v and true or false; self:Paint() end
  b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
  b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
  b:SetScript("OnEnable", function(self) self:Paint() end)
  b:SetScript("OnDisable", function(self) self.pressed = nil; self:Paint() end)
  if b.HookScript then -- 0.40: gedrueckt = im Classic-Look der eingedrueckte Knopf; neue Groesse = Enden neu
    b:HookScript("OnMouseDown", function(self) if self:IsEnabled() and NL.Classic() then self.pressed = true; self:Paint() end end)
    b:HookScript("OnMouseUp", function(self) if self.pressed then self.pressed = nil; self:Paint() end end)
    b:HookScript("OnHide", function(self) self.pressed = nil end)
    b:HookScript("OnSizeChanged", function(self) if self.ct and NL.Classic() then self:Paint() end end)
  end
  b:Paint()
  return b
end
-- Eingabefeld im NexLoot-Stil (dunkel, schmaler Rand); max = hoechstens so viele Zeichen
function NL.EditBox(parent, w, h, font, max)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(w, h)
  e:SetBackdrop(FLAT)
  e.nlk = "input" -- 0.40: im Classic-Look wie die Eingabefelder des Spiels
  NL.Skin(e, NL.C.input, 1, NL.C.line2)
  NL.Role(e, "input")
  e:SetFontObject(font)
  e:SetTextInsets(6, 6, 0, 0)
  e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end) -- 0.56.5: fuer alle Felder (vorher in jedem einzeln)
  if max then e:SetMaxLetters(max) end
  return e
end

-- 0.56.6: Chat-Fenster und Links. WoW Forever hat diese Funktionen in ChatFrameUtil; die alten Namen (ChatEdit_InsertLink,
-- ChatEdit_GetActiveWindow, ChatFrame_SendTell, ChatFrame_OpenChat) gibt es dort nur mit "loadDeprecationFallbacks".
local function ChatFn(new, old) return (ChatFrameUtil and ChatFrameUtil[new]) or _G[old] end
function NL.ChatActive() local f = ChatFn("GetActiveWindow", "ChatEdit_GetActiveWindow") return f and f() or nil end
function NL.ChatInsert(link) local f = ChatFn("InsertLink", "ChatEdit_InsertLink") if f and link then return f(link) end end
function NL.ChatTell(name)
  local f = ChatFn("SendTell", "ChatFrame_SendTell")
  if f then f(name) return end
  f = ChatFn("OpenChat", "ChatFrame_OpenChat")
  if f then f("/w " .. name .. " ") end
end
-- Shift-Klick auf ein Item (Tasche, Ausruestung, Beute, Chat) -> fn(link), damit der Link auch in NexLoot-Felder kommt
local linkFns, lastLink, lastAt = {}, nil, nil
function NL.OnInsertLink(fn) linkFns[#linkFns + 1] = fn end
local function FireLink(link)
  if type(link) ~= "string" then return end
  local now = GetTime()
  if link == lastLink and now == lastAt then return end -- (alter und neuer Name im selben Aufruf: nur einmal)
  lastLink, lastAt = link, now
  for _, fn in ipairs(linkFns) do
    local ok, err = pcall(fn, link)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end
if hooksecurefunc then
  if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then hooksecurefunc(ChatFrameUtil, "InsertLink", FireLink) end
  if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", FireLink) end
end
---------------------------------------------------------------
-- Fenstergroesse: Strg + Mausrad oder die Ecke unten rechts ziehen (Rechtsklick = Originalgroesse).
-- Die Groesse wird pro Fenster gespeichert (NexLootDB.ui, nur lokal).
---------------------------------------------------------------
NL.windows = {}
function NL.TopWindow(f)
  while f do
    if f.nexKey then return f end
    f = f.GetParent and f:GetParent() or nil
  end
end
-- Jedes NexLoot-Fenster hat seine eigene Groesse (NexLootDB.ui[Fenstername]): Faktor auf die Skalierung des
-- Spiels (UIParent). 100 % = genau wie die Spiel-Oberflaeche; aendert man dort die Skalierung, zieht NexLoot mit.
function NL.ScaleOne(f, scale)
  local old = f:GetScale() or 1
  if math.abs(old - scale) < 0.001 then return end
  local left, top = f:GetLeft(), f:GetTop()
  f:SetScale(scale)
  if left and top then -- obere linke Ecke bleibt, wo sie ist
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / scale, top * old / scale)
  end
end
function NL.SetWindowScale(f, scale)
  scale = math.max(0.5, math.min(2, math.floor(scale * 100 + 0.5) / 100))
  NL.ScaleOne(f, scale)
  if NexLootDB and f.nexKey then
    NexLootDB.ui = NexLootDB.ui or {}
    NexLootDB.ui[f.nexKey] = (scale ~= 1) and scale or nil
  end
end
function NL.SetAllScales(scale)
  for _, w in ipairs(NL.windows) do NL.SetWindowScale(w, scale) end
end
function NL.WheelScale(self, delta)
  if not (IsControlKeyDown and IsControlKeyDown()) then return false end
  local f = NL.TopWindow(self)
  if not f then return false end
  NL.SetWindowScale(f, (f:GetScale() or 1) + ((delta > 0) and 0.05 or -0.05))
  return true
end
function NL.GripUpdate(self)
  local d, f = self.drag, self:GetParent()
  if not d then return end
  local x, y = GetCursorPosition()
  local w0, h0 = d.cx - d.x0, d.y0 - d.cy
  if w0 < 20 or h0 < 20 then return end
  NL.SetWindowScale(f, d.scale * ((x - d.x0) / w0 + (d.y0 - y) / h0) / 2)
end
function NL.MakeScalable(f, key)
  f.nexKey = key
  NL.windows[#NL.windows + 1] = f
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(self, delta) NL.WheelScale(self, delta) end)
  local g = CreateFrame("Button", nil, f)
  g:SetSize(14, 14)
  g:SetPoint("BOTTOMRIGHT", -1, 1)
  g:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  g:RegisterForClicks("RightButtonUp")
  g:SetScript("OnClick", function() NL.SetWindowScale(f, 1) end)
  g:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    local l, t, eff = f:GetLeft(), f:GetTop(), f:GetEffectiveScale()
    if not (l and t and eff) then return end
    local cx, cy = GetCursorPosition()
    self.drag = { cx = cx, cy = cy, scale = f:GetScale() or 1, x0 = l * eff, y0 = t * eff }
    self:SetScript("OnUpdate", NL.GripUpdate)
  end)
  g:SetScript("OnMouseUp", function(self)
    self.drag = nil
    self:SetScript("OnUpdate", nil)
  end)
  g:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(T("Ziehen: dieses Fenster größer/kleiner (jetzt %d %%)\nStrg + Mausrad geht auch\nRechtsklick: 100 %% = wie die Spiel-Oberfläche", math.floor(NL.Scale(f) * 100 + 0.5)))
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.grip = g
end
function NL.ApplyScales()
  local ui = NexLootDB and NexLootDB.ui
  if type(ui) ~= "table" then return end
  local old = tonumber(ui.scale) -- 0.15 - 0.17: eine Groesse fuer alle -> Startwert fuer jedes Fenster
  ui.scale = nil
  -- 0.28: Vergabe, Datenbank, Optionen ... sind Seiten im Hauptfenster; es bekommt die Groesse der frueheren Vergabe
  if ui.NexLootMainFrame == nil and tonumber(ui.NexLootFrame) then ui.NexLootMainFrame = tonumber(ui.NexLootFrame) end
  for _, k in ipairs({ "NexLootFrame", "NexLootDBFrame", "NexLootTradesFrame", "NexLootOptionsFrame", "NexLootVersionFrame" }) do ui[k] = nil end
  for _, f in ipairs(NL.windows) do
    local sc = tonumber(ui[f.nexKey]) or old or 1
    if sc < 0.5 or sc > 2 then sc = 1 end
    ui[f.nexKey] = (sc ~= 1) and sc or nil
    f:SetScale(sc)
  end
end
function NL.Scale(f) return (f and f.GetScale and f:GetScale()) or 1 end

function Window(name, w, h, title)
  local f = Panel(UIParent, NL.C.win, 1) -- 0.28: deckend
  f.nlb = NL.C.line2
  f:SetSize(w, h)
  f:SetFrameStrata("DIALOG")
  f:HookScript("OnShow", function(self) NL.GlowShow(self) end) -- 0.62.0
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  if f.SetToplevel then f:SetToplevel(true) end -- angeklicktes Fenster kommt nach vorne
  f:Hide()
  _G[name] = f
  table.insert(UISpecialFrames, name)
  NL.Role(f, "win") -- 0.40: im Classic-Look Marmor mit goldenem Rahmen

  f.header = Panel(f, NL.C.head, 1)
  f.header:SetPoint("TOPLEFT", 1, -1)
  f.header:SetPoint("TOPRIGHT", -1, -1)
  f.header:SetHeight(30)
  NL.Role(f.header, "head")
  f.header:EnableMouse(true)
  f.header:RegisterForDrag("LeftButton")
  f.header:SetScript("OnDragStart", function() f:StartMoving() end)
  f.header:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

  f.logo = f.header:CreateTexture(nil, "ARTWORK") -- 0.28: NexLoot-Zeichen vor dem Titel
  f.logo:SetTexture(NL.LOGO)
  f.logo:SetSize(20, 20)
  f.logo:SetPoint("LEFT", 8, 0)
  f.title = NL.Label(f.header, "GameFontNormal", title, "LEFT", 34, 0)
  NL.HeadColor(f.title)

  f.close = FlatButton(f.header, "X", 22, 22)
  f.close:SetPoint("RIGHT", -4, 0)
  f.close:SetScript("OnClick", function() f:Hide() end)
  f.close.nlk = "close"
  f.close:Paint()
  NL.MakeScalable(f, name)
  return f
end

-- Scrollbereich mit schmalem Scrollbalken im NexLoot-Stil (0.28, vorher Blizzard-Template mit Pfeilen).
-- Mausrad: sf.step Pixel pro Raste (Strg + Mausrad skaliert das Fenster). gap: Abstand des Balkens rechts daneben.
function NL.ScrollMax(sf)
  local r = sf.GetVerticalScrollRange and sf:GetVerticalScrollRange()
  if not r then
    local child = sf:GetScrollChild()
    r = (child and child:GetHeight() or 0) - (sf:GetHeight() or 0)
  end
  return math.max(0, r or 0)
end
function NL.ScrollUpdate(sf)
  local bar, max, h = sf.bar, NL.ScrollMax(sf), sf:GetHeight() or 0
  bar:SetMinMaxValues(0, max)
  bar:SetShown(max > 0.5)
  if h > 0 then sf.thumb:SetHeight(math.max(18, h * h / (h + max))) end
  if (sf:GetVerticalScroll() or 0) > max then sf:SetVerticalScroll(max) end
  bar:SetValue(sf:GetVerticalScroll() or 0)
end
function NL.ScrollBy(sf, delta)
  sf:SetVerticalScroll(math.min(NL.ScrollMax(sf), math.max(0, (sf:GetVerticalScroll() or 0) - delta * (sf.step or 40))))
end
function ScrollArea(parent, gap)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local bar = CreateFrame("Slider", nil, sf, "BackdropTemplate")
  bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", gap or 8, 0)
  bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", gap or 8, 0)
  bar:SetWidth(6)
  bar:SetBackdrop({ bgFile = WHITE })
  bar.nlk = "plain" -- (0.40: bleibt auch im Classic-Look ein schmaler flacher Balken)
  NL.Skin(bar, NL.C.box, 1)
  bar:SetOrientation("VERTICAL")
  bar:SetMinMaxValues(0, 0)
  bar:SetValueStep(1)
  bar:EnableMouse(true)
  sf.thumb = NL.Tint(bar:CreateTexture(nil, "OVERLAY"), { 0.29, 0.27, 0.38 })
  sf.thumb:SetSize(6, 40)
  bar:SetThumbTexture(sf.thumb)
  bar:Hide()
  sf.bar = bar
  bar:SetScript("OnValueChanged", function(_, v) if math.abs((sf:GetVerticalScroll() or 0) - v) > 0.5 then sf:SetVerticalScroll(v) end end)
  sf:SetScript("OnScrollRangeChanged", function(self) NL.ScrollUpdate(self) end)
  sf:SetScript("OnVerticalScroll", function(self, off) self.bar:SetValue(off) end)
  sf:SetScript("OnSizeChanged", function(self) NL.ScrollUpdate(self) end)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta) if not NL.WheelScale(self, delta) then NL.ScrollBy(self, delta) end end)
  return sf
end

-- Klasse eines Spielers: aus der Gruppe (dann auch gemerkt), sonst Gildenliste, sonst zuletzt gemerkt
function NL.ClassFor(name)
  local u = UnitOf(name)
  local class = (TEST.on and TEST.classes[name]) or (u and select(2, UnitClass(u)))
  if class and u and NexLootDB and NexLootDB.classes then NexLootDB.classes[name] = class end
  return class or NL.classOf[name] or (NexLootDB and NexLootDB.classes and NexLootDB.classes[name]) or nil
end
function ColorName(name)
  local class = NL.ClassFor(name)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c then return format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) end
  return name
end
NL.ColorName = ColorName

function ItemTooltip(self, id)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink("item:" .. id)
  GameTooltip:Show()
end
