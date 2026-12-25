-- NexLoot: Hauptfenster mit Navigation links (Loot Council, Uebergaben, Raid-Setup, Sessions, Datenbank, Berufe, Optionen, Version)
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, math = pairs, ipairs, type, tostring, math

---------------------------------------------------------------
-- 0.28: ein Fenster statt vieler. Links die Navigation, rechts die Seite. Die Seiten sind die frueheren
-- Fenster (gleiche Namen: NexLootFrame = Vergabe, NexLootDBFrame, NexLootTradesFrame, NexLootOptionsFrame,
-- NexLootVersionFrame). Es ist immer nur eine Seite offen; Seite:Show() oeffnet das Hauptfenster mit ihr,
-- Seite:Hide() (die offene) schliesst das Hauptfenster. Escape und X schliessen das Hauptfenster.
---------------------------------------------------------------
NL.pages, NL.pageByKey = {}, {}
NAV_W, MAIN_HEAD = 160, 44
do
  local C = NL.C
  local m = Window("NexLootMainFrame", NAV_W + 750, MAIN_HEAD + 496, "")
  m:SetPoint("CENTER")
  NL.main = m
  m.header:SetHeight(MAIN_HEAD - 1)
  m.logo:SetSize(28, 28)
  m.logo:SetPoint("LEFT", 12, 0)
  m.title:ClearAllPoints()
  m.title:SetPoint("LEFT", m.logo, "RIGHT", 8, 1)
  m.title:SetText("NexLoot")
  if m.title.SetFont then m.title:SetFont("Fonts\\MORPHEUS.TTF", 20, "") end
  NL.HeadColor(m.title)
  m.verText = m.header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  m.verText:SetPoint("LEFT", m.title, "RIGHT", 8, -1)
  m.verText:SetText("v" .. VERSION)
  -- 0.63.0: gibt es eine neuere Version, steht sie daneben (mit Erklaerung beim Draufzeigen)
  m.verTip = CreateFrame("Frame", nil, m.header)
  m.verTip:SetPoint("TOPLEFT", m.verText, "TOPLEFT", -2, 4)
  m.verTip:SetPoint("BOTTOMRIGHT", m.verText, "BOTTOMRIGHT", 2, -4)
  m.verTip:EnableMouse(true)
  m.verTip:SetScript("OnEnter", function(self)
    if not m.newVer then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(T("Neue Version: NexLoot %s", m.newVer))
    GameTooltip:AddLine(T("Du hast %s. Bitte in der CurseForge-App aktualisieren, danach /reload.", VERSION), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  m.verTip:SetScript("OnLeave", function() GameTooltip:Hide() end)
  m.verTip:Hide()
  function NL.RefreshVerText(v)
    m.newVer = v
    m.verText:SetText(v and ("v" .. VERSION .. " |cffffb547-> " .. v .. "|r") or ("v" .. VERSION))
    m.verTip:SetShown(v ~= nil)
  end
  -- Status der Session als Pille (Text = Titel der Vergabe-Seite, siehe Refresh)
  m.pill = CreateFrame("Frame", nil, m.header, "BackdropTemplate")
  m.pill:SetBackdrop(FLAT)
  m.pill:SetSize(110, 18)
  m.pill:SetPoint("LEFT", m.verText, "RIGHT", 10, 0)
  m.state = m.pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  m.state:SetPoint("CENTER", 0, 0)
  m.state:SetWordWrap(false)
  m.close:SetSize(24, 24)
  m.close:ClearAllPoints()
  m.close:SetPoint("RIGHT", -10, 0)
  -- Sprache gleich oben (wie in den Optionen)
  m.langEN = FlatButton(m.header, "EN", 28, 20)
  m.langEN:SetPoint("RIGHT", m.close, "LEFT", -10, 0)
  m.langEN:SetScript("OnClick", function() NL.SetLang("en") end)
  m.langDE = FlatButton(m.header, "DE", 28, 20)
  m.langDE:SetPoint("RIGHT", m.langEN, "LEFT", 1, 0)
  m.langDE:SetScript("OnClick", function() NL.SetLang("de") end)
  m.coins = m.header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  m.coins:SetPoint("RIGHT", m.langDE, "LEFT", -14, 0)
  NL.SetTC(m.coins, C.dim)
  -- 0.56.16: Consumables-Check fuer alle (auch normale Mitglieder): das Fenster von /nex check
  m.chkB = FlatButton(m.header, "Consumables-Check", 130, 20)
  m.chkB:SetPoint("RIGHT", m.coins, "LEFT", -14, 0)
  m.chkB:SetScript("OnClick", function() if NL.RcOpen then NL.RcOpen(nil, true) end end)
  m.chkB:Tip("ANCHOR_BOTTOM", function() return "Consumables-Check",
    "Fenster: was dir laut Pflichtliste fehlt oder bald abläuft - ein Klick nimmt das Item aus deiner Tasche. Wie /nex check, geht auch außerhalb des Raids; im Kampf gesperrt." end)

  -- Navigation
  m.nav = Panel(m, C.nav, 1)
  m.nav:SetPoint("TOPLEFT", 1, -MAIN_HEAD)
  m.nav:SetPoint("BOTTOMLEFT", 1, 1)
  m.nav:SetWidth(NAV_W)
  NL.Role(m.nav, "nav") -- 0.40
  m.body = CreateFrame("Frame", nil, m)
  m.body:SetPoint("TOPLEFT", NAV_W + 1, -MAIN_HEAD)
  m.body:SetPoint("BOTTOMRIGHT", -1, 1)
  m.navItems = {}
  local function Head(text)
    local fs = NL.Label(m.nav, "GameFontNormalSmall", text, "TOPLEFT", 14, 0)
    NL.SetTC(fs, C.faint)
    m.navItems[#m.navItems + 1] = { head = fs }
    return fs
  end
  local function NavBtn(key, text)
    local b = CreateFrame("Button", nil, m.nav, "BackdropTemplate")
    b:SetSize(NAV_W - 16, 26)
    b:SetBackdrop({ bgFile = WHITE })
    b.label = NL.Label(b, "GameFontHighlight", text, "LEFT", 12, 0)
    b.stripe = b:CreateTexture(nil, "OVERLAY")
    b.stripe:SetPoint("TOPLEFT")
    b.stripe:SetPoint("BOTTOMLEFT")
    b.stripe:SetWidth(3)
    b.badge = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.badge:SetBackdrop(FLAT)
    b.badge:SetSize(24, 16)
    b.badge:SetPoint("RIGHT", -6, 0)
    b.badge.text = b.badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.badge.text:SetPoint("CENTER", 0, 0)
    b.badge:Hide()
    b.key, b.active, b.hover = key, false, false
    function b:Paint()
      local cl = NL.Classic() -- 0.40: im Classic-Look goldene Eintraege, der offene weiss auf goldenem Schimmer
      if self.active then
        if cl then self:SetBackdropColor(1, 0.82, 0, 0.16) else NL.SetBG(self, C.sel) end
        self.stripe:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
        self.label:SetTextColor(1, 1, 1)
      else
        if not self.hover then self:SetBackdropColor(0, 0, 0, 0)
        elseif cl then self:SetBackdropColor(1, 0.82, 0, 0.07)
        else NL.SetBG(self, C.btn) end
        self.stripe:SetColorTexture(0, 0, 0, 0)
        if cl then self.label:SetTextColor(NL.GOLD[1], NL.GOLD[2], NL.GOLD[3]) else self.label:SetTextColor(0.725, 0.702, 0.788) end
      end
      if self.badge.red then
        self.badge:SetBackdropColor(C.red[1], C.red[2], C.red[3], 0.18)
        self.badge:SetBackdropBorderColor(C.red[1], C.red[2], C.red[3], 0.5)
        self.badge.text:SetTextColor(1, 0.56, 0.53)
      else
        NL.SetBG(self.badge, C.line2)
        NL.SetBD(self.badge, C.line2)
        NL.SetTC(self.badge.text, C.text)
      end
    end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    b:SetScript("OnClick", function(self) NL.Nav(self.key) end)
    NL.buttons[#NL.buttons + 1] = b
    m.navItems[#m.navItems + 1] = { btn = b }
    b:Paint()
    return b
  end
  Head("RAID")
  m.nLoot = NavBtn("loot", "Loot Council") -- 0.50 (vorher "Vergabe")
  m.nPrio = NavBtn("prio", "Wunschliste") -- 0.50 (Seite in Prio.lua)
  m.nTrades = NavBtn("trades", "Übergaben")
  m.nSetup = NavBtn("setup", "Raid-Setup") -- 0.30 (Seite in RaidSetup.lua)
  m.nSess = NavBtn("sess", "Sessions")
  m.nRec = NavBtn("rec", "Rekorde") -- 0.64 (Seite in Records.lua)
  Head("GILDE")
  m.nGuild = NavBtn("guild", "Mitglieder") -- 0.37 (Seite in Guild.lua)
  m.nDB = NavBtn("db", "Datenbank")
  m.nProf = NavBtn("prof", "Berufe") -- 0.31 (Seite in Recipes.lua)
  Head("ADDON")
  m.nOpt = NavBtn("opt", "Optionen")
  m.nVer = NavBtn("ver", "Version")
  m.nTrades:SetScript("OnEnter", function(self)
    self.hover = true
    self:Paint()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(T("Offene Übergaben: gewonnene Items, die noch gehandelt werden müssen"))
    GameTooltip:Show()
  end)
  m.nTrades:SetScript("OnLeave", function(self) self.hover = false; self:Paint(); GameTooltip:Hide() end)

  -- Kasten unten: laufende / beendete Session
  m.sbox = Panel(m.nav, C.box, 1)
  m.sbox:SetPoint("BOTTOMLEFT", 8, 8)
  m.sbox:SetPoint("BOTTOMRIGHT", -8, 8)
  m.sbox:SetHeight(96)
  m.boxHead = m.sbox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  m.boxHead:SetPoint("TOPLEFT", 10, -9)
  NL.SetTC(m.boxHead, C.faint)
  m.boxName = m.sbox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  m.boxName:SetPoint("TOPLEFT", 10, -25)
  m.boxName:SetWidth(NAV_W - 36)
  m.boxName:SetJustifyH("LEFT")
  m.boxName:SetWordWrap(false)
  m.boxHost = m.sbox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  m.boxHost:SetPoint("TOPLEFT", 10, -44)
  m.boxHost:SetWidth(NAV_W - 36)
  m.boxHost:SetJustifyH("LEFT")
  m.boxHost:SetWordWrap(false)
  NL.SetTC(m.boxHost, C.dim)
  m.boxTrack = NL.Tint(m.sbox:CreateTexture(nil, "ARTWORK"), C.line)
  m.boxTrack:SetPoint("TOPLEFT", 10, -62)
  m.boxTrack:SetSize(NAV_W - 36, 4)
  m.boxFill = m.sbox:CreateTexture(nil, "OVERLAY")
  m.boxFill:SetPoint("TOPLEFT", m.boxTrack, "TOPLEFT")
  m.boxFill:SetHeight(4)
  m.boxCount = m.sbox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  m.boxCount:SetPoint("TOPLEFT", 10, -73)
  m.boxCount:SetWidth(NAV_W - 36)
  m.boxCount:SetJustifyH("LEFT")
  NL.SetTC(m.boxCount, C.dim)

  -- Navigation anordnen (unsichtbare Eintraege ruecken nach)
  function NL.LayoutNav()
    local y, step = -14, 0
    for _, e in ipairs(m.navItems) do if e.btn and e.btn:IsShown() then step = step + 1 end end
    step = (step > 10) and 27 or 28 -- (0.64.0: mit elf Einträgen etwas enger, sonst liegt der letzte unter dem Kasten)
    for _, e in ipairs(m.navItems) do
      if e.head then
        if y < -14 then y = y - 10 end
        e.head:ClearAllPoints()
        e.head:SetPoint("TOPLEFT", 14, y)
        y = y - 18
      elseif e.btn:IsShown() then
        e.btn:ClearAllPoints()
        e.btn:SetPoint("TOPLEFT", 8, y)
        y = y - step
      end
    end
  end
  local function Badge(b, n, red)
    b.badge.red = red
    b.badge.text:SetText(n and tostring(n) or "")
    b.badge:SetShown(n ~= nil and n > 0)
    b:Paint()
  end
  -- Kopf, Navigation und Session-Kasten auf den aktuellen Stand bringen
  function NL.UpdateMain()
    if not NexLootDB then return end
    m.coins:SetText("") -- 0.50: keine Nex-Coins mehr
    m.langDE:SetActive(NL.lang == "de")
    m.langEN:SetActive(NL.lang == "en")
    local st = m.state:GetText() or ""
    m.pill:SetShown(st ~= "")
    if st ~= "" then
      local c = m.stateColor or C.green
      m.pill:SetBackdropColor(c[1], c[2], c[3], 0.10)
      m.pill:SetBackdropBorderColor(c[1], c[2], c[3], 0.45)
      m.state:SetTextColor(c[1], c[2], c[3])
      m.pill:SetWidth(math.max(60, (m.state:GetStringWidth() or 90) + 20))
    end
    local items, viewHost, ended = NL.ViewItems()
    local total, given, open = 0, 0, 0
    for _, it in pairs(items) do
      total = total + 1
      if it.state == "done" then given = given + 1 elseif not ended then open = open + 1 end
    end
    Badge(m.nLoot, open)
    local nt = #PendingTrades()
    m.nTrades:SetShown(session.host == ME or nt > 0 or NL.curPage == NL.pageByKey.trades)
    Badge(m.nTrades, nt, true)
    if NL.UpcomingSetups then -- 0.30: Raid-Setup (nur wenn es Setups gibt oder fuer Offiziere / Raidleitung)
      m.nSetup:SetShown(type(NexLootDB.setups) == "table" or NL.CanWrite(ME) or NL.curPage == NL.pageByKey.setup)
      Badge(m.nSetup, #NL.UpcomingSetups())
    end
    local cur = NL.main:IsShown() and NL.curPage
    for _, e in ipairs(m.navItems) do
      local b = e.btn
      if b then
        local p = NL.pageByKey[b.key == "sess" and "db" or b.key]
        local act = cur ~= nil and cur == p
        if act and p == NL.pageByKey.db then act = (b.key == "sess") == (dbTab == "sess") end
        if b.active ~= act then b.active = act; b:Paint() end
      end
    end
    NL.LayoutNav()
    -- Session-Kasten
    if session.host or ended then
      local e = ended and NL.ended
      m.boxHead:SetText((TEST.on and T("TESTMODUS")) or (e and e.retro and T("NACHTRÄGLICH")) or (ended and T("BEENDETE SESSION"))
        or T("LAUFENDE SESSION"))
      local name = (e and e.name) or session.name
      m.boxName:SetText((name and name ~= "") and name or ((e and e.retro and NL.SessLabel(e.retro)) or T("ohne Namen")))
      local np = 0
      if not ended then for _ in pairs(Roster()) do np = np + 1 end end
      m.boxHost:SetText(T("Host %s · %d Spieler", ColorName(viewHost or "?"), np))
      if ended or (m.boxHost:GetStringWidth() or 0) > NAV_W - 36 then m.boxHost:SetText(T("Host %s", ColorName(viewHost or "?"))) end
      m.boxFill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
      m.boxFill:SetWidth(math.max(1, (NAV_W - 36) * ((total > 0) and (given / total) or 0)))
      m.boxFill:SetShown(given > 0)
      m.boxTrack:Show()
      m.boxCount:SetText(T("%d/%d Items vergeben", given, total))
      m.boxCount:SetPoint("TOPLEFT", 10, -73)
    else
      m.boxHead:SetText(T("KEINE SESSION"))
      m.boxName:SetText("")
      m.boxHost:SetText("")
      m.boxTrack:Hide()
      m.boxFill:Hide()
      m.boxCount:SetText(CanHost(ME) and T("Items einstellen:\n/nex add [Item]")
        or T("Die Abstimmung geht von selbst auf, sobald Items eingestellt werden."))
      m.boxCount:SetPoint("TOPLEFT", 10, -27)
    end
  end
  m:SetScript("OnShow", function() NL.UpdateMain() end)
  m:SetScript("OnHide", function(self)
    if self:IsShown() then return end -- (nur unsichtbar, z. B. Alt+Z blendet die Oberflaeche aus: Seite bleibt)
    for _, p in ipairs(NL.pages) do if p:IsShown() then p.origHide(p) end end
  end)
end

-- Seite anlegen (ersetzt fuer die frueheren Fenster Window(...)): key = Eintrag in der Navigation
function NL.Page(name, key)
  local f = CreateFrame("Frame", nil, NL.main.body)
  f:SetAllPoints(NL.main.body)
  f:Hide()
  _G[name] = f
  f.isPage, f.navKey = true, key
  f.origShow, f.origHide = f.Show, f.Hide
  f.Show = function(self) NL.ShowPage(self) end
  f.Hide = function(self) NL.HidePage(self) end
  NL.pages[#NL.pages + 1] = f
  NL.pageByKey[key] = f
  return f
end
function NL.ShowPage(p)
  local m = NL.main
  NL.switching = true -- (die anderen Seiten werden nur weggeblendet, nicht geschlossen)
  for _, q in ipairs(NL.pages) do if q ~= p and q:IsShown() then q.origHide(q) end end
  NL.switching = false
  NL.curPage = p
  if not m:IsShown() then m:Show() end
  if not p:IsShown() then p.origShow(p) end
  if m.Raise then m:Raise() end
  NL.UpdateMain()
end
function NL.HidePage(p)
  if NL.curPage == p and NL.main:IsShown() then NL.main:Hide() else p.origHide(p) end
end
-- Klick in der Navigation
function NL.Nav(key)
  if key == "sess" or key == "db" then
    if key == "sess" then dbTab = "sess" elseif dbTab == "sess" then dbTab = "coins" end
    local p = NL.pageByKey.db
    if p:IsShown() then RefreshDB() else NL.ShowPage(p) end
    NL.UpdateMain()
    return
  end
  NL.ShowPage(NL.pageByKey[key])
end
-- Hauptfenster auf/zu (Minimap, /nex): mit der zuletzt offenen Seite
function NL.ToggleMain(page)
  if NL.main:IsShown() and (not page or NL.curPage == page) then NL.main:Hide() return end
  NL.ShowPage(page or NL.curPage or NL.pageByKey.loot)
end
