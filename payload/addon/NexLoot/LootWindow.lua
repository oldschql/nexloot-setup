-- NexLoot: Seite "Loot Council" im Hauptfenster (bis 0.41: "Vergabe")
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, math, string, table, format, strsub = pairs, ipairs, type, tostring, tonumber, math, string, table, format, strsub

---------------------------------------------------------------
-- UI: Vergabe (0.28: Seite im Hauptfenster - links die Items der Session mit Namen, rechts das gewaehlte Item,
-- unten die Aktionen). Der Titel der Seite ist die Status-Pille oben im Hauptfenster.
---------------------------------------------------------------
frame = NL.Page("NexLootFrame", "loot")
frame.title = NL.main.state
local C = NL.C
SIDE_W, SIDE_ROW, DX = 186, 44, 226

-- Items der Session (links): Liste mit Scrollbalken, Filter Alle / Offen
NL.sideHead = NL.Label(frame, "GameFontNormalSmall", "", "TOPLEFT", 14, -16)
NL.SetTC(NL.sideHead, C.faint)
NL.fOpen = FlatButton(frame, "Offen", 54, 18)
NL.fOpen:SetPoint("TOPLEFT", 12 + SIDE_W + 14 - 54, -12)
NL.fAll = FlatButton(frame, "Alle", 40, 18)
NL.fAll:SetPoint("RIGHT", NL.fOpen, "LEFT", 1, 0)
NL.fAll:SetScript("OnClick", function() NL.sideOpen = nil; Refresh() end)
NL.fOpen:SetScript("OnClick", function() NL.sideOpen = true; Refresh() end)
NL.fOpen:Tip("ANCHOR_TOP", function() return "Nur Items, die noch nicht vergeben sind" end)
sideScroll = ScrollArea(frame)
sideScroll:SetPoint("TOPLEFT", 12, -38)
sideScroll:SetPoint("BOTTOMLEFT", 12, 76)
sideScroll:SetWidth(SIDE_W)
sideScroll.step = SIDE_ROW -- ein Item pro Raste
sideContent = CreateFrame("Frame", nil, sideScroll)
sideContent:SetSize(SIDE_W, 10)
sideScroll:SetScrollChild(sideContent)
NL.sideHint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
NL.sideHint:SetPoint("BOTTOMLEFT", 14, 58)
NL.sideHint:SetWidth(SIDE_W + 10)
NL.sideHint:SetJustifyH("LEFT")
NL.SetT(NL.sideHint, "Mehr Items: Alt + Klick aufs Item oder /nex add")

sideBtns = {}
function NL.PaintSide(b)
  if b.isSel then
    NL.SetBG(b, C.sel)
    b.ring:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
  elseif b.hover then
    NL.SetBG(b, C.btn)
  else
    NL.SetBG(b, C.box)
  end
  NL.SetBD(b, C.line)
end
function CreateSideBtn(i)
  local b = CreateFrame("Button", nil, sideContent, "BackdropTemplate")
  b:SetSize(SIDE_W, SIDE_ROW - 4)
  b:SetPoint("TOPLEFT", 0, -(i - 1) * SIDE_ROW)
  b:SetBackdrop(FLAT)
  b.iconBg = CreateFrame("Frame", nil, b, "BackdropTemplate")
  b.iconBg:SetSize(30, 30)
  b.iconBg:SetPoint("LEFT", 5, 0)
  b.iconBg:SetBackdrop(FLAT)
  b.iconBg:SetBackdropColor(0.06, 0.055, 0.08, 1)
  b.icon = b.iconBg:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.check = b.iconBg:CreateTexture(nil, "OVERLAY") -- vergeben
  b.check:SetSize(16, 16)
  b.check:SetPoint("BOTTOMRIGHT", 4, -4)
  b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.name:SetPoint("TOPLEFT", b.iconBg, "TOPRIGHT", 8, -1)
  b.name:SetWidth(SIDE_W - 50)
  b.name:SetJustifyH("LEFT")
  b.name:SetWordWrap(false)
  b.state = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.state:SetPoint("BOTTOMLEFT", b.iconBg, "BOTTOMRIGHT", 8, 1)
  b.state:SetWidth(SIDE_W - 50)
  b.state:SetJustifyH("LEFT")
  b.state:SetWordWrap(false)
  b.ring = CreateFrame("Frame", nil, b, "BackdropTemplate") -- Rahmen in der Akzentfarbe: das gewaehlte Item
  b.ring:SetAllPoints()
  b.ring:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
  b.ring:Hide()
  b.vring = CreateFrame("Frame", nil, b, "BackdropTemplate") -- 0.60.1: gruener Rand - hier habe ich (Council) schon abgestimmt
  b.vring:SetAllPoints()
  b.vring:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
  b.vring:SetBackdropBorderColor(0.30, 0.90, 0.40, 1)
  b.vring:Hide()
  b.voted = b:CreateTexture(nil, "OVERLAY") -- 0.60.1: gruener Haken oben rechts
  b.voted:SetSize(14, 14)
  b.voted:SetPoint("TOPRIGHT", -4, -4)
  b.voted:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  b.voted:Hide()
  b:SetScript("OnClick", function(self) sel = self.idx; Refresh() end)
  b:SetScript("OnEnter", function(self)
    self.hover = true
    NL.PaintSide(self)
    ItemTooltip(self, self.itemID)
    if self.myVote then -- 0.60.1
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(T("Deine Stimme: %s", ColorName(self.myVote)), 0.30, 0.90, 0.40)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self) self.hover = false; NL.PaintSide(self); GameTooltip:Hide() end)
  sideBtns[i] = b
  return b
end
-- Zustand eines Items in der Liste: Text und Farbe
function NL.SideState(it, ended)
  if it.state == "done" then
    if it.winner and it.winner ~= "-" then return T("Vergeben an %s", ColorName(it.winner)), C.green end
    return T("Kein Interesse"), C.dim
  elseif it.state == "rolled" then return T("Ausgewürfelt"), { 1, 0.82, 0 }
  elseif ended then return T("Nicht vergeben"), C.faint
  elseif it.state == "ready" then return T("Council stimmt ab"), { 1, 0.82, 0 } end
  return T("Bedarf wird gemeldet ..."), C.dim
end

-- gewaehltes Item (rechts)
bigIcon = CreateFrame("Button", nil, frame, "BackdropTemplate")
bigIcon:SetSize(38, 38)
bigIcon:SetPoint("TOPLEFT", DX, -12)
bigIcon:SetBackdrop(FLAT)
bigIcon:SetBackdropColor(0.06, 0.055, 0.08, 1)
bigIcon:SetBackdropBorderColor(0, 0, 0, 1)
bigIcon.tex = bigIcon:CreateTexture(nil, "ARTWORK")
bigIcon.tex:SetPoint("TOPLEFT", 2, -2)
bigIcon.tex:SetPoint("BOTTOMRIGHT", -2, 2)
bigIcon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
bigIcon:SetScript("OnEnter", function(self)
  local items = NL.ViewItems()
  if sel and items[sel] then ItemTooltip(self, items[sel].id) end
end)
bigIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)

itemTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
itemTitle:SetPoint("TOPLEFT", bigIcon, "TOPRIGHT", 10, -1)
itemTitle:SetWidth(750 - DX - 60)
itemTitle:SetJustifyH("LEFT")
itemTitle:SetWordWrap(false) -- zu lang -> "..."
subTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
subTitle:SetPoint("TOPLEFT", itemTitle, "BOTTOMLEFT", 0, -5)
subTitle:SetWidth(750 - DX - 60)
subTitle:SetJustifyH("LEFT")
subTitle:SetWordWrap(false)
-- 0.28.2: zweite Zeile fuer den Zusatz zum Ergebnis (Coins abgezogen, von Hand ...), sonst zu lang fuer eine Zeile
subNote = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
subNote:SetPoint("TOPLEFT", subTitle, "BOTTOMLEFT", 0, -3)
subNote:SetWidth(750 - DX - 60)
subNote:SetJustifyH("LEFT")
subNote:SetWordWrap(false)
NL.SetTC(subNote, C.dim)

-- Kasten mit dem Stand (Vorschlag, vergeben, wartet ...)
NL.statusBox = CreateFrame("Frame", nil, frame, "BackdropTemplate")
NL.statusBox:SetBackdrop(FLAT)
NL.statusBox:SetPoint("TOPLEFT", DX, -66)
NL.statusBox:SetPoint("TOPRIGHT", -12, -66)
NL.statusBox:SetHeight(26)
barText = NL.statusBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
barText:SetPoint("LEFT", 10, 0)
barText:SetPoint("RIGHT", -10, 0)
barText:SetJustifyH("LEFT")
barText:SetWordWrap(false)
NL.TONES = { good = { 0.30, 0.90, 0.40 }, wait = { 1, 0.82, 0 }, bad = { 0.88, 0.38, 0.35 } }
function NL.StatusTone(kind)
  local c = NL.TONES[kind]
  if c then
    NL.statusBox:SetBackdropColor(c[1], c[2], c[3], 0.08)
    NL.statusBox:SetBackdropBorderColor(c[1], c[2], c[3], 0.4)
  else
    NL.SetBG(NL.statusBox, C.box)
    NL.SetBD(NL.statusBox, C.line)
  end
end

-- Tabelle der Spieler (0.50: Loot Council - Antwort, Prio-Liste, Loot der letzten 4 Wochen, Anwesenheit, Stimmen;
-- in der zweiten Zeile getragenes Item und Notiz)
COLS = { name = 10, resp = 122, prio = 190, loot = 222, att = 264, votes = 314, vote = 424 }
CAND_W, CAND_H, CAND_H1 = 497, 36, 30 -- (0.50.1: ohne zweite Zeile 30)
NL.table = Panel(frame, C.box, 1)
NL.table:SetPoint("TOPLEFT", DX, -100)
NL.table:SetPoint("BOTTOMRIGHT", -12, 56)
head = Panel(NL.table, C.btn, 1)
head:SetPoint("TOPLEFT", 1, -1)
head:SetPoint("TOPRIGHT", -1, -1)
head:SetHeight(22)
head:SetBackdropBorderColor(0, 0, 0, 0)
head.nlb = nil
NL.Role(head, "thead") -- 0.40
function HeadText(txt, x, w, just)
  local fs = NL.Label(head, "GameFontNormalSmall", txt, "LEFT", x, 0)
  NL.SetTC(fs, C.dim)
  if w then fs:SetWidth(w); fs:SetJustifyH(just or "LEFT") end
  return fs
end
HeadText("SPIELER", COLS.name)
HeadText("ANTWORT", COLS.resp)
HeadText("WUNSCH", COLS.prio - 8, 44, "CENTER") -- (0.50.1: Wunschliste)
HeadText("LOOT", COLS.loot, 40, "CENTER")
HeadText("DABEI", COLS.att, 44, "CENTER")
NL.hVotes = HeadText("STIMMEN", COLS.votes)

candScroll = ScrollArea(NL.table, 3)
candScroll:SetPoint("TOPLEFT", 1, -24)
candScroll:SetPoint("BOTTOMRIGHT", -12, 30)
candScroll.step = CAND_H * 2
candContent = CreateFrame("Frame", nil, candScroll)
candContent:SetSize(CAND_W, 10)
candScroll:SetScrollChild(candContent)

hint = NL.table:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hint:SetPoint("BOTTOMLEFT", 10, 4)
hint:SetPoint("BOTTOMRIGHT", -10, 4)
hint:SetHeight(26)
hint:SetJustifyH("LEFT")
hint:SetJustifyV("MIDDLE")
if hint.SetMaxLines then hint:SetMaxLines(2) end

-- Override-Popup (Host: Antwort eines Spielers aendern)
catcher = CreateFrame("Button", nil, UIParent)
catcher:SetAllPoints(UIParent)
catcher:SetFrameStrata("FULLSCREEN")
catcher:Hide()

pop = Panel(UIParent, C.win, 1)
pop:SetFrameStrata("FULLSCREEN_DIALOG")
pop:SetSize(170, 30 + (#RESPONSES + 1) * 26 + 6)
pop:Hide()
pop.title = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
pop.title:SetPoint("TOP", 0, -8)
pop.buttons = {}
function PopSet(key)
  local it = sel and session.items[sel]
  if pop.target and NL.RetroItem(sel) then -- 0.25.1: nachtraeglich
    NL.RetroCorrect(sel, pop.target, key)
  elseif it and pop.target then
    if it.state == "done" or it.state == "rolled" then
      HostCorrect(sel, pop.target, key) -- schon ausgewuerfelt: korrigieren + neu auswuerfeln (zugeteilt wird danach von Hand)
    else
      SSend(format("SET\t%d\t%s\t%s", sel, pop.target, key))
    end
  end
  pop:Hide()
  catcher:Hide()
end
for i, r in ipairs(RESPONSES) do
  local b = FlatButton(pop, r.label, 150, 22)
  b:SetPoint("TOP", 0, -26 - (i - 1) * 26)
  b.key, b.tint = r.key, r.color -- 0.28: in der Farbe der Stufe
  b:Paint()
  b:SetScript("OnClick", function() PopSet(r.key) end)
  pop.buttons[i] = b
end
popClear = FlatButton(pop, "Antwort entfernen", 150, 22)
popClear:SetPoint("TOP", 0, -26 - #RESPONSES * 26)
popClear:SetScript("OnClick", function() PopSet("NONE") end)
catcher:SetScript("OnClick", function() pop:Hide(); catcher:Hide() end)

function OpenOverride(name)
  local rit = NL.RetroItem(sel) -- 0.25.1: nachtraeglich geoeffnet bzw. frueherer Teil
  local it = rit or (sel and session.items[sel])
  if not it or it.resolving or (not rit and session.host ~= ME) then return end
  if (it.state == "done" or rit) and not TEST.on and not ((rit and CanEditDB(ME)) or (not rit and NL.Has(ME, "F"))) then
    say(rit and "Nachträglich korrigieren können nur Gildenmeister und Offiziere (Recht „Verwaltung“)."
      or "Ergebnisse korrigieren darf nur, wer das Recht „Zuteilen“ hat (Rolle Raidleitung oder höher).")
    return
  end
  if rit and TEST.on then return end
  pop.target = name
  pop.title:SetText(ColorName(name))
  local n = 0
  for i in ipairs(RESPONSES) do
    local b = pop.buttons[i]
    b.tint = RESP_BY_KEY[b.key].color
    b:Paint()
    if NL.RespOn(b.key) then -- 0.56.18: "Extra DMG" nur, wenn eingeschaltet
      b:ClearAllPoints()
      b:SetPoint("TOP", 0, -26 - n * 26)
      b:Show()
      n = n + 1
    else
      b:Hide()
    end
  end
  popClear:ClearAllPoints()
  popClear:SetPoint("TOP", 0, -26 - n * 26)
  pop:SetHeight(30 + (n + 1) * 26 + 6)
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  pop:ClearAllPoints()
  pop:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s + 4, y / s - 4)
  catcher:Show()
  pop:Show()
end

-- Kandidaten-Zeilen (0.50: zwei Zeilen - oben Antwort, Prio, Loot, Dabei, Stimmen; unten getragenes Item und Notiz)
cands = {}
function CreateCand(i)
  local r = CreateFrame("Button", nil, candContent, "BackdropTemplate")
  r:SetSize(CAND_W, CAND_H)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * CAND_H)
  r:SetBackdrop({ bgFile = WHITE })
  r.hl = r:CreateTexture(nil, "HIGHLIGHT")
  r.hl:SetAllPoints()
  r.hl:SetColorTexture(1, 1, 1, 0.08)
  local function FS(x, y, w, just, font)
    local fs = r:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetWidth(w)
    fs:SetJustifyH(just or "LEFT")
    fs:SetWordWrap(false)
    return fs
  end
  r.name = FS(COLS.name, -5, COLS.resp - COLS.name - 6)
  -- Antwort als Pille in der Farbe der Stufe
  r.pill = CreateFrame("Frame", nil, r, "BackdropTemplate")
  r.pill:SetBackdrop(FLAT)
  r.pill:SetPoint("TOPLEFT", COLS.resp, -4)
  r.pill:SetSize(64, 16)
  r.resp = r.pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.resp:SetPoint("CENTER", 0, 0)
  r.resp:SetWordWrap(false)
  r.prio = FS(COLS.prio, -7, 28, "CENTER", "GameFontHighlightSmall")
  r.loot = FS(COLS.loot, -7, 40, "CENTER", "GameFontHighlightSmall")
  r.att = FS(COLS.att, -7, 44, "CENTER", "GameFontHighlightSmall")
  r.votes = FS(COLS.votes, -7, COLS.vote - COLS.votes - 6, "LEFT", "GameFontHighlightSmall")
  r.extra = FS(COLS.name, -22, COLS.vote - COLS.name - 8, "LEFT", "GameFontHighlightSmall") -- 0.23: Notiz (0.50.1: nur noch sie)
  NL.SetTC(r.extra, C.dim)
  -- 0.50.1: aufgeraeumt - zweite Zeile: Hinweise als kleine Marken ("+1" = heute schon ein Item, "neu"), das getragene
  -- Item als Symbol (Maus drueber: Tooltip), danach die Notiz. Alles ausfuehrlich im Tooltip der Zeile.
  r.tags = {}
  for k = 1, 2 do
    local t = CreateFrame("Frame", nil, r, "BackdropTemplate")
    t:SetBackdrop(FLAT)
    t:SetSize(20, 14)
    t.fs = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.fs:SetPoint("CENTER", 0, 0)
    t:Hide()
    r.tags[k] = t
  end
  r.eq = {}
  for k = 1, 2 do
    local b = CreateFrame("Button", nil, r, "BackdropTemplate")
    b:SetSize(15, 15)
    b:SetBackdrop(FLAT)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetPoint("TOPLEFT", COLS.name + (k - 1) * 18, -20)
    if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end -- (Klicks gehen an die Zeile)
    b:SetScript("OnEnter", function(self)
      if not self.id then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. self.id)
      GameTooltip:AddLine(T("Trägt %s gerade.", ColorName(r.candName or "")), 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    r.eq[k] = b
  end
  r.voteBtn = FlatButton(r, "Stimme", 64, 22)
  r.voteBtn:SetPoint("TOPLEFT", COLS.vote, -7)
  r.voteBtn:SetScript("OnClick", function(self)
    local name = self:GetParent().candName
    if type(sel) == "number" and name then NL.CastVote(sel, name) end
  end)
  r.voteBtn.tipKeep = true -- (0.61.2: nur bei der eigenen Stimme, wie man sie zuruecknimmt)
  r.voteBtn:Tip("ANCHOR_TOP", function()
    local name = r.candName
    local it = type(sel) == "number" and session.items[sel]
    if not (it and name) then return nil end
    if type(it.votes) == "table" and it.votes[ME] == name then return T("Deine Stimme: %s", ColorName(name)), T("Nochmal klicken: Stimme zurücknehmen") end
    return T("Stimme für %s", ColorName(name))
  end)
  if r.SetHyperlinksEnabled then -- Tooltip fuer das getragene Item
    r:SetHyperlinksEnabled(true)
    r:SetScript("OnHyperlinkEnter", function(self, link)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(link)
      GameTooltip:Show()
    end)
    r:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
  end
  if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  r:SetScript("OnClick", function(self, button)
    if self.away then return end -- 0.61.3: beim Kill nicht dabei - nichts zu ändern, nichts zuzuteilen
    if button == "RightButton" then NL.CandMenu(self) else OpenOverride(self.candName) end
  end)
  r:SetScript("OnEnter", function(self) NL.CandTip(self) end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cands[i] = r
  return r
end
-- Tooltip einer Zeile: Notiz, Prio-Liste, Loot der letzten 4 Wochen, Anwesenheit, Stimmen, was der Host tun kann
function NL.CandTip(self)
  local items = NL.ViewItems()
  local it = sel and items and items[sel]
  local name = self.candName
  if not (it and name) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(ColorName(name))
  for _, g in ipairs(NL.CandTags(it, name, true)) do GameTooltip:AddLine(g.long, g.c[1], g.c[2], g.c[3]) end -- 0.50.1
  local links = {}
  for _, id in ipairs(NL.CandEquipIds(it, name)) do
    local _, l = GetInfo(id)
    links[#links + 1] = l or ("Item " .. id)
  end
  if #links > 0 then GameTooltip:AddLine(T("|cff888888trägt:|r %s", table.concat(links, " ")), 1, 1, 1, true) end
  local extra = self.extra:IsShown() and self.extra:GetText() or ""
  if extra ~= "" then GameTooltip:AddLine(extra, 1, 1, 1, true) end
  local pr, has = nil, nil
  if NL.PrioOf then pr, has = NL.PrioOf(name, it.id) end
  if pr then GameTooltip:AddLine(T("Auf der Wunschliste"), 0.55, 0.76, 1) end
  local wn = NL.PrioNote and NL.PrioNote(name, it.id)
  if wn then GameTooltip:AddLine(T("Notiz auf der Wunschliste: %s", wn), 0.55, 0.76, 1, true) end
  if has then GameTooltip:AddLine(T("Hat das Item schon."), 0.6, 0.6, 0.6) end
  local loot = NL.LootOf(name)
  GameTooltip:AddLine(T("Loot der letzten 4 Wochen (BiS & Upgrade): %d", #loot), 1, 0.82, 0)
  for i = #loot, math.max(1, #loot - 5), -1 do
    local h = loot[i]
    local _, l = GetInfo(h.id)
    GameTooltip:AddLine(format("%s  %s  |cff888888(%s)|r", date("%d.%m.", h.t or 0), l or ("Item " .. h.id), KeyText(h.key)), 1, 1, 1)
  end
  NL.AddAttTip(name) -- Dabei (0.50: mit Ersatzbank, ab dem Beitritt)
  if NL.SeesVotes() and type(it.votes) == "table" then
    local v = {}
    for voter, cn in pairs(it.votes) do if cn == name then v[#v + 1] = voter end end
    table.sort(v)
    if #v > 0 then GameTooltip:AddLine(T("Stimmen: %s", table.concat(v, ", ")), 0.73, 0.55, 1, true) end
  end
  if self.away then -- 0.61.3
    GameTooltip:AddLine(T("Beim Kill nicht dabei - sieht das Item nicht, handeln kann man es ihm nicht."), 1, 0.38, 0.38, true)
  elseif (session.host == ME and not it.old and it.state ~= "vote") or (CanEditDB(ME) and NL.RetroItem(sel)) then
    GameTooltip:AddLine(((it.state == "ready") and T("Linksklick: Antwort ändern") or T("Linksklick: Antwort korrigieren"))
      .. (NL.CanAssign(it) and T("\nRechtsklick: Zuteilen") or ""), 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

-- Rechtsklick auf einen Spieler: Menue mit "Zuteilen an ..." und "Antwort aendern"
function NL.CandMenu(row)
  local rit = NL.RetroItem(sel) -- 0.25.1: nachtraeglich
  local it = rit or (sel and session.items[sel])
  if not it or not row.candName or (not rit and session.host ~= ME) or it.resolving or it.state == "vote" or (rit and TEST.on) then return end
  if not TEST.on and not ((rit and CanEditDB(ME)) or (not rit and NL.Has(ME, "F"))) then
    say(rit and "Nachträglich zuteilen können nur Gildenmeister und Offiziere (Recht „Verwaltung“)."
      or "Zuteilen darf nur, wer das Recht „Zuteilen“ hat (Rolle Raidleitung oder höher).")
    return
  end
  local name, idx = row.candName, sel
  local entries = {}
  if NL.CanAssign(it) then
    entries[#entries + 1] = { text = T("Zuteilen an %s", ColorName(name)) .. "  |cff888888(" .. NL.PlanShort(NL.AssignPlan(it, name)) .. ")|r",
      value = "assign" }
  end
  local de = NL.DEName()
  if de and NL.CanAssign(it) then entries[#entries + 1] = { text = T("Zum Entzaubern an %s", ColorName(de)), value = "de" } end
  if rit and it.state == "done" and it.winner and it.winner ~= "-" then -- 0.56.18: schon vergeben - direkt umverteilen
    if name ~= it.winner then entries[#entries + 1] = { text = T("Stattdessen an %s", ColorName(name)), value = "re" } end
    if de then entries[#entries + 1] = { text = T("Stattdessen zum Entzaubern an %s", ColorName(de)), value = "rede" }
    else entries[#entries + 1] = { text = T("|cff888888Zum Entzaubern: erst einen Entzauberer eintragen|r"), value = "node" } end
  end
  entries[#entries + 1] = { text = (it.state == "ready") and T("Antwort ändern ...") or T("Antwort korrigieren ..."), value = "answer" }
  NL.Dropdown(row, entries, function(v)
    if v == "assign" then if rit then NL.RetroAssign(idx, name) else NL.AskAssign(idx, name) end
    elseif v == "de" then if rit then NL.RetroAssign(idx, de, "DE") else NL.AskAssign(idx, de, "DE") end
    elseif v == "re" then NL.RetroReassign(idx, name)
    elseif v == "rede" then NL.RetroReassign(idx, de, "DE")
    elseif v == "node" then say("Erst in den Loot-Einstellungen (/nex loot) einen Entzauberer eintragen.")
    elseif v == "answer" then OpenOverride(name) end
  end, { width = 250, cursor = true })
end

-- Untere Leiste: Aktionen (links fuer das Item, rechts fuer die Session)
bar = CreateFrame("Frame", nil, frame)
bar:SetPoint("BOTTOMLEFT", 12, 10)
bar:SetPoint("BOTTOMRIGHT", -12, 10)
bar:SetHeight(28)
bar.line = NL.Tint(frame:CreateTexture(nil, "ARTWORK"), C.line)
bar.line:SetPoint("BOTTOMLEFT", 12, 46)
bar.line:SetPoint("BOTTOMRIGHT", -12, 46)
bar.line:SetHeight(1)
local function BarBtn(text, w)
  local b = FlatButton(bar, text, w, 28, "GameFontHighlight")
  b:Hide()
  return b
end
rollBtn = BarBtn("Freigeben", 110)
rollBtn:SetScript("OnClick", function() if sel then HostResolve(sel) end end)
rollBtn.active = true
rollBtn:Paint()
NL.assignBtn = BarBtn("Zuteilen", 150) -- 0.50: "An <Name> zuteilen" - die Mehrheit des Council
NL.assignBtn.active = true
NL.assignBtn:Paint()
NL.assignBtn:SetScript("OnClick", function()
  if GetTime() - (NL.barShownAt or -10) < 1 then return end -- (Doppelklick teilt nicht aus Versehen zu)
  local it = type(sel) == "number" and session.items[sel]
  local m = it and NL.Majority(it)
  if m then NL.AskAssign(sel, m) end
end)
NL.assignBtn.tipKeep = true -- (0.61.2: an wen und wie - bleibt)
NL.assignBtn:Tip("ANCHOR_TOP", function()
  local it = type(sel) == "number" and session.items[sel]
  local m = it and NL.Majority(it)
  if not m then return nil end
  return T("Zuteilen an %s", ColorName(m)), NL.PlanText(NL.AssignPlan(it, m))
end)
NL.deBtn = BarBtn("Entzaubern", 110) -- Item ohne Interesse an den Entzauberer (Loot-Einstellungen)
NL.deBtn:SetScript("OnClick", function()
  if GetTime() - (NL.barShownAt or -10) < 1 or not sel then return end
  local de = NL.DEName()
  if not de then say(T("Erst einen Entzauberer einstellen: /nex entzauberer Name (oder /nex loot).")) return end -- 0.60.1
  if NL.RetroItem(sel) then NL.RetroAssign(sel, de, "DE") else NL.AskDE(sel, de) end
end)
NL.deBtn.tipKeep = true -- (0.61.2: ohne Entzauberer der Hinweis, wie man einen einstellt)
NL.deBtn:Tip("ANCHOR_TOP", function()
  local de = NL.DEName()
  if not de then return "Entzaubern", "Erst einen Entzauberer einstellen: /nex entzauberer Name (oder /nex loot)." end
  local it = type(sel) == "number" and session.items[sel]
  if it and it.state ~= "done" then -- 0.60.1: waehrend der Council abstimmt
    return T("Zum Entzaubern an %s", ColorName(de)), T("Ohne Abstimmung - gleich zuteilen. Hat jemand Bedarf gemeldet, fragt NexLoot vorher.")
  end
  return T("Zum Entzaubern an %s", ColorName(de))
end)
-- 0.60.1: zum Entzaubern, waehrend der Council noch abstimmt - hat jemand Bedarf gemeldet (BiS, Upgrade ...), erst fragen
function NL.AskDE(idx, de)
  local it = session.items[idx]
  if not it then return end
  local want = {}
  if it.state ~= "done" then
    for n, key in pairs(it.responses or {}) do
      local r = RESP_BY_KEY[key]
      if r and r.prio > 0 then want[#want + 1] = { n = n, r = r } end
    end
  end
  if #want == 0 then NL.AskAssign(idx, de, "DE") return end
  table.sort(want, function(a, b)
    if a.r.prio ~= b.r.prio then return a.r.prio > b.r.prio end
    return a.n < b.n
  end)
  local shown = {}
  for i = 1, math.min(#want, 6) do shown[i] = format("%s (%s)", ColorName(want[i].n), T(want[i].r.label)) end
  if #want > 6 then shown[#shown + 1] = T("+%d weitere", #want - 6) end
  local _, link = GetInfo(it.id)
  NL.Confirm("de", T("Bedarf für %s: %s\n\nTrotzdem ohne Abstimmung zum Entzaubern an %s geben?", link or ("Item " .. it.id),
    table.concat(shown, ", "), ColorName(de)), function()
    local cur = session.items[idx]
    if cur == it and NL.CanAssign(cur) then NL.AskAssign(idx, de, "DE") end
  end, nil, "NexLoot - Entzaubern", { yes = "Zum Entzaubern", no = "Abbrechen", cancel = true })
end
reopenBtn = BarBtn("Neu öffnen", 110)
reopenBtn:SetScript("OnClick", function()
  if type(sel) == "string" then NL.ReopenOld(sel) elseif sel then HostReopen(sel) end -- "o1": frueherer Teil (0.25)
end)
reopenBtn:Tip("ANCHOR_TOP", function() return "Neu öffnen", "Alle melden für dieses Item noch einmal Bedarf, der Council stimmt neu ab." end)
NL.pauseBtn = BarBtn("Zeit anhalten", 110) -- 0.56.18: Zeit zum Antworten anhalten / weiterlaufen lassen
NL.pauseBtn:SetScript("OnClick", function() NL.VotePause() end)
NL.pauseBtn:Tip("ANCHOR_TOP", function()
  if session.pauseLeft then return "Weiter", "Die Zeit zum Antworten läuft weiter - bei allen im Raid." end
  return "Zeit anhalten", "Die Zeit zum Antworten bleibt stehen, bis du auf „Weiter“ klickst - bei allen im Raid."
end)
function NL.PausePaint(ended) -- (gilt fuer alle offenen Abstimmungen der Session, nicht fuer das gewaehlte Item)
  NL.pauseBtn:SetLabel(session.pauseLeft and T("Weiter") or T("Zeit anhalten"))
  NL.pauseBtn:SetActive(session.pauseLeft ~= nil)
  NL.pauseBtn:SetShown((not ended and #VoteItems() > 0 and NL.CanPauseVote(ME) and NL.VoteTimed()) and true or false)
end
NL.revoteBtn = BarBtn("Neu abstimmen", 110) -- 0.50: Stimmen des Council fuer dieses Item zuruecksetzen
NL.revoteBtn:SetScript("OnClick", function() if type(sel) == "number" then NL.ResetVotes(sel) end end)
NL.revoteBtn:Tip("ANCHOR_TOP", function() return "Neu abstimmen", "Alle Stimmen des Council für dieses Item zurücksetzen." end)
-- rechts: Session
endBtn = BarBtn("Session beenden", 120)
endBtn.danger = true
endBtn:Paint()
endBtn:SetScript("OnClick", function() NL.EndSession(true) end)
NL.closeBtn = BarBtn("Session schließen", 120) -- 0.22: Ansicht einer beendeten / nachtraeglich geoeffneten Session schliessen
NL.closeBtn:SetScript("OnClick", function() NL.CloseView() end)
NL.takeBtn = BarBtn("Übernehmen", 96)
NL.takeBtn:SetScript("OnClick", function() NL.AskTakeOver() end)
-- sichtbare Knoepfe aneinanderreihen: links fuer das Item, rechts fuer die Session
function NL.LayoutBar()
  local prev
  for _, b in ipairs({ rollBtn, NL.assignBtn, NL.revoteBtn, NL.deBtn, reopenBtn }) do
    if b:IsShown() then
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("LEFT", 0, 0) end
      prev = b
    end
  end
  prev = nil
  for _, b in ipairs({ endBtn, NL.closeBtn, NL.takeBtn, NL.sessBtn or false, NL.pauseBtn }) do -- (0.56.18: Zeit anhalten)
    if b and b:IsShown() then
      b:ClearAllPoints()
      if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0) else b:SetPoint("RIGHT", 0, 0) end
      prev = b
    end
  end
end

function Refresh()
  local items, viewHost, ended = NL.ViewItems()
  local retro = ended and NL.ended and NL.ended.retro
  local ovOn = not session.host and not ended -- 0.50: ohne Session die Uebersicht (Council heute, letzte Entscheidungen)
  if NL.ShowOv then NL.ShowOv(ovOn) end
  -- Titel = Status-Pille oben im Hauptfenster
  frame.title:SetText((TEST.on and T("TESTMODUS"))
    or (retro and T("Nachträglich: %s", strsub((NL.ended.name and NL.ended.name ~= "") and NL.ended.name or NL.SessLabel(retro), 1, 24)))
    or (ended and T("Session beendet")) or (session.host and T("Session aktiv")) or "")
  NL.main.stateColor = (TEST.on and C.red) or (ended and C.dim) or C.green
  local isHost = (session.host == ME)
  endBtn:SetShown(isHost or (session.host ~= nil and not ended and not TEST.on and NL.Has(ME, "C")))
  NL.takeBtn:SetShown(not ended and NL.CanTakeOver())
  NL.closeBtn:SetShown(ended and not session.host and NL.ended ~= nil)
  if NL.sessBtn then -- 0.21: alte Session oeffnen (Offiziere)
    NL.sessBtn:SetShown(CanEditDB(ME) and not TEST.on and not session.host)
    NL.sessBtn:SetActive(retro and true or false)
  end
  if NL.RefreshTrades then NL.RefreshTrades() end

  local keys = OpenItems()
  if not ended then -- 0.22.1: fruehere Items der fortgesetzten Session hinten anfuegen
    for i = 1, 500 do if items["o" .. i] then keys[#keys + 1] = "o" .. i else break end end
  end
  if ended then
    keys = {}
    for idx in pairs(items) do keys[#keys + 1] = idx end
    table.sort(keys, function(a, b) -- (Zahlen vor "o1", "o2" ...)
      if type(a) ~= type(b) then return type(a) == "number" end
      return a < b
    end)
  end
  local nOpen, shownKeys = 0, {}
  for _, idx in ipairs(keys) do
    if items[idx].state ~= "done" then nOpen = nOpen + 1 end
    if not NL.sideOpen or items[idx].state ~= "done" then shownKeys[#shownKeys + 1] = idx end
  end
  if not (sel and items[sel] and (ended or items[sel].state ~= "vote")) then
    sel = (ended or type(keys[1]) == "number") and keys[1] or nil -- fruehere Items nur per Klick
    for _, idx in ipairs(keys) do
      if not ended and items[idx].state == "ready" then sel = idx; break end
    end
  end

  -- Liste links (das gewaehlte Item hat einen Rahmen in der Akzentfarbe)
  NL.sideHead:SetText(T("ITEMS · %d", #keys))
  NL.sideHint:SetShown((CanHost(ME) or isHost) and not ovOn)
  NL.fAll:SetActive(not NL.sideOpen)
  NL.fOpen:SetActive(NL.sideOpen == true)
  NL.fOpen:SetLabel(nOpen > 0 and T("Offen %d", nOpen) or T("Offen"))
  for i, idx in ipairs(shownKeys) do
    local it = items[idx]
    local b = sideBtns[i] or CreateSideBtn(i)
    b.idx, b.itemID = idx, it.id
    b.icon:SetTexture(GetIcon(it.id))
    b.check:SetShown(it.state == "done")
    local name, _, q = GetInfo(it.id)
    local qc = NL.QHEX[q or 1] or "ffffff"
    b.name:SetText(name and format("|cff%s%s|r", qc, name) or T("Item %d wird geladen ...", it.id))
    b.iconBg:SetBackdropBorderColor(tonumber(qc:sub(1, 2), 16) / 255, tonumber(qc:sub(3, 4), 16) / 255, tonumber(qc:sub(5, 6), 16) / 255, 1)
    local st, sc = NL.SideState(it, ended)
    b.state:SetText(st)
    b.state:SetTextColor(sc[1], sc[2], sc[3])
    b.isSel = (idx == sel)
    b.ring:SetShown(b.isSel)
    -- 0.60.1: schon abgestimmt (ich, Council): gruener Haken, gruener Rand (beim gewaehlten Item der Rahmen in der Akzentfarbe)
    local mv = (not ended and it.state ~= "done" and NL.CanVote(ME) and type(it.votes) == "table") and it.votes[ME] or nil
    b.myVote = mv
    b.voted:SetShown(mv ~= nil)
    b.vring:SetShown(mv ~= nil and not b.isSel)
    b.name:SetWidth(SIDE_W - 50 - (mv and 14 or 0))
    NL.PaintSide(b)
    b:Show()
    if not it.requested and not name and Item and Item.CreateFromItemID then
      it.requested = true
      Item:CreateFromItemID(it.id):ContinueOnItemLoad(Refresh)
    end
  end
  for i = #shownKeys + 1, #sideBtns do sideBtns[i]:Hide() end
  sideContent:SetHeight(math.max(10, #shownKeys * SIDE_ROW))
  NL.UpdateMain()

  local it = sel and items[sel]
  subNote:SetText("")
  if not it then
    if #VoteItems() > 0 then
      itemTitle:SetText(T("Bedarf wird gemeldet ..."))
      subTitle:SetText(T("Diese Seite füllt sich, sobald alle geantwortet haben."))
    elseif ended and NL.ended and NL.ended.retro then
      itemTitle:SetText(NL.SessLabel(NL.ended.retro))
      subTitle:SetText(T("Keine Items in dieser Session."))
    else
      itemTitle:SetText(T("Keine aktive Session"))
      subTitle:SetText(T("Ein Raidleiter/Assistent stellt Items mit /nex add [Item] ein."))
      if NL.RefreshOverview then NL.RefreshOverview() end
    end
    bigIcon.tex:SetTexture(nil)
    bigIcon:Hide()
    for _, c in ipairs(cands) do c:Hide() end
    rollBtn:Hide()
    reopenBtn:Hide()
    NL.revoteBtn:Hide()
    NL.PausePaint(ended) -- 0.56.18: waehrend Bedarf gemeldet wird: Zeit anhalten / weiterlaufen lassen
    NL.assignBtn:Hide()
    NL.deBtn:Hide()
    barText:SetText("")
    NL.statusBox:Hide()
    hint:SetText("")
    NL.LayoutBar()
    return
  end

  -- Item-Kopf
  RememberItem(it.id)
  local _, link = GetInfo(it.id)
  itemTitle:SetText(link or T("Item %d wird geladen ...", it.id))
  bigIcon.tex:SetTexture(GetIcon(it.id))
  bigIcon:Show()
  local sub = T("Host: %s", viewHost or "?")
  if it.state == "done" then
    -- Ergebnis "Name (Auswahl, Wurf) - Zusatz": oben Name und Klammer, der Zusatz in die zweite Zeile
    local res = NL.DT(it.result or "?")
    local head, note = res:match("^([^%(]*%b())(.*)$")
    if not head then head, note = res, "" end
    note = note:gsub("^%s*%-%s*", ""):gsub(" %- ", " · "):gsub("^%l", string.upper)
    sub = sub .. T("   |   |cff55ff55Ergebnis: %s|r", head)
    subNote:SetText(((note .. (it.old and T("  |cff888888(früherer Teil der Session)|r") or "")):gsub("^%s+", "")))
  elseif it.state == "rolled" and (not ended or it.retro) then
    sub = sub .. T("   |   |cffffd100Ausgewürfelt - wird von Hand zugeteilt|r")
  elseif ended then
    sub = sub .. T("   |   |cff888888Nicht vergeben - Session beendet|r")
  else
    sub = sub .. T("   |   |cffffd100Der Council stimmt ab|r")
  end
  subTitle:SetText(sub)
  -- (0.61.3: wer beim Kill nicht dabei war, steht jetzt ganz oben in der Liste - „Passen“, Notiz „war nicht dabei“)

  -- Kandidaten sammeln (frueheres Item: nur der Gewinner)
  local set = it.old and {} or Roster()
  for n in pairs(type(it.away) == "table" and it.away or {}) do set[n] = nil end -- 0.60.0: beim Kill nicht dabei (sehen es nicht)
  if it.old and it.winner and it.winner ~= "-" then set[it.winner] = true end
  for n in pairs(it.responses) do set[n] = true end
  local seeVotes = NL.SeesVotes() and not it.old
  local cnt = NL.Tally(it)
  local maj = (it.state ~= "done") and NL.Majority(it) or nil
  local myVote = type(it.votes) == "table" and it.votes[ME] or nil
  local list = {}
  for n in pairs(set) do
    local key = it.responses[n]
    local r = key and RESP_BY_KEY[key]
    list[#list + 1] = { name = n, key = key, r = r, prio = r and r.prio or -1, votes = cnt[n] or 0, winner = (it.winner == n), maj = (maj == n) }
  end
  -- 0.61.3: wer jetzt im Raid ist, beim Kill aber nicht dabei war (0.60.0, sieht das Item nicht): ganz oben, damit man es sofort
  -- sieht - „Passen“ mit der Notiz „war nicht dabei“. Abstimmen und zuteilen geht für sie nicht (gebunden: handeln geht nicht).
  if it.state ~= "done" and not it.old and type(it.away) == "table" then
    local ro = Roster()
    for n in pairs(it.away) do
      if ro[n] and not set[n] then
        list[#list + 1] = { name = n, key = "PASS", r = RESP_BY_KEY.PASS, prio = -0.5, votes = 0, winner = false, maj = false, away = true }
      end
    end
  end
  -- Antworten der anderen erst nach der Zuteilung zeigen (ausser Host, Council und Raenge mit Recht "Antworten sehen")
  local hide = it.state ~= "done" and it.state ~= "rolled" and not (isHost or TEST.on or NL.Has(ME, "S"))
  table.sort(list, function(x, y)
    if (x.away or false) ~= (y.away or false) then return x.away == true end -- 0.61.3: wer nicht dabei war, ganz oben
    if hide then return x.name < y.name end
    if x.winner ~= y.winner then return x.winner end
    if x.prio ~= y.prio then return x.prio > y.prio end
    if seeVotes and x.votes ~= y.votes then return x.votes > y.votes end
    return x.name < y.name
  end)
  NL.hVotes:SetShown(seeVotes)
  -- abstimmen: der Council, sobald alle geantwortet haben (bis zugeteilt ist)
  local canVote = NL.CanVote(ME) and not ended and not it.old and it.state == "ready" and type(sel) == "number"
  local candY = 0
  for i, e in ipairs(list) do
    local c = cands[i] or CreateCand(i)
    c.candName, c.away = e.name, e.away -- (0.61.3: away = beim Kill nicht dabei)
    c.name:SetText(ColorName(e.name))
    local pc
    local shown = not (hide and e.name ~= ME) or e.away == true -- (0.61.3: „nicht dabei“ ist kein Geheimnis)
    -- 0.50.1: Marken ("+1" = heute schon ein Item, "neu") - am Anfang der zweiten Zeile
    local tags, tw = shown and NL.CandTags(it, e.name) or {}, 0
    for k, t in ipairs(c.tags) do
      local g = tags[k]
      if g then
        t.fs:SetText(g.short)
        t.fs:SetTextColor(g.c[1], g.c[2], g.c[3])
        t:SetBackdropColor(g.c[1], g.c[2], g.c[3], 0.14)
        t:SetBackdropBorderColor(g.c[1], g.c[2], g.c[3], 0.55)
        t:SetWidth(math.max(18, (t.fs:GetStringWidth() or 12) + 8))
        tw = tw + t:GetWidth() + 4
      end
      t:SetShown(g ~= nil)
    end
    c.name:SetWidth(COLS.resp - COLS.name - 6)
    local tags2 = #tags > 0 -- (Marken am Anfang der zweiten Zeile: die erste Zeile bleibt eine ruhige Tabelle)
    local tx, ty = COLS.name, -20
    for k, t in ipairs(c.tags) do
      if tags[k] then
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", tx, ty)
        tx = tx + t:GetWidth() + 4
      end
    end
    local x2 = tags2 and (COLS.name + tw) or COLS.name -- (zweite Zeile beginnt hinter den Marken)
    if e.r and not shown then
      c.resp:SetText(T("|cff888888geantwortet|r"))
    elseif e.r then
      c.resp:SetText(Hex(e.r.color) .. T(e.r.label) .. "|r")
      pc = e.r.color
    else
      c.resp:SetText(T("|cff996666keine Antwort|r"))
    end
    if pc then -- Pille in der Farbe der Antwort
      c.pill:SetBackdropColor(pc[1], pc[2], pc[3], 0.13)
      c.pill:SetBackdropBorderColor(pc[1], pc[2], pc[3], 0.5)
    else
      c.pill:SetBackdropColor(0, 0, 0, 0)
      c.pill:SetBackdropBorderColor(0, 0, 0, 0)
    end
    c.pill:SetWidth(math.min(COLS.prio - COLS.resp - 4, (c.resp:GetStringWidth() or 60) + 14))
    NL.Shine(c.pill, shown and e.r ~= nil and e.r.key == "BIS" and not e.away) -- 0.62.1: Glanz (nur Obsidian)
    -- Prio-Liste, Loot der letzten 4 Wochen, Anwesenheit (fuer alle sichtbar)
    local pr, has = nil, nil
    if NL.PrioOf then pr, has = NL.PrioOf(e.name, it.id) end
    c.prio:SetText((pr and T("|cff8cc2ffja|r")) or (has and T("|cff888888hat|r")) or "|cff6f6a80-|r") -- (0.51: ohne Platz)
    local loot = NL.LootOf(e.name)
    c.loot:SetText((#loot > 0) and tostring(#loot) or "|cff6f6a800|r")
    local pct = NL.Attendance(e.name)
    c.att:SetText(pct and (pct .. " %") or "|cff6f6a80-|r")
    -- Stimmen: Anzahl und Kuerzel (nur Council, Host und Raidleitung)
    if seeVotes and e.votes > 0 then
      local ini = {}
      for v, cn in pairs(it.votes) do if cn == e.name then ini[#ini + 1] = NL.Initials(v) end end
      table.sort(ini)
      c.votes:SetText(format("|cffffffff%d|r  |cffb98cff%s|r", e.votes, table.concat(ini, " ")))
    else
      c.votes:SetText(seeVotes and "|cff6f6a800|r" or "")
    end
    local mine = (myVote ~= nil and myVote == e.name)
    c.voteBtn:SetShown(canVote and e.r ~= nil and e.r.prio > 0)
    c.voteBtn:SetLabel(mine and T("Gewählt") or T("Stimme"))
    c.voteBtn:SetActive(mine)
    if e.winner then c:SetBackdropColor(0.30, 0.90, 0.40, 0.14)
    elseif e.maj and seeVotes then c:SetBackdropColor(1, 0.82, 0, 0.12) -- Mehrheit des Council
    elseif i % 2 == 0 then c:SetBackdropColor(1, 1, 1, 0.025)
    else c:SetBackdropColor(0, 0, 0, 0) end
    -- 0.50.1: zweite Zeile - getragenes Item als Symbol, dann die Notiz; ohne beides ist die Zeile niedriger
    local ids = shown and NL.CandEquipIds(it, e.name) or {}
    for k, b in ipairs(c.eq) do
      local id = ids[k]
      b.id = id
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", x2 + (k - 1) * 18, -20)
      if id then
        local _, _, q, _, _, _, _, _, _, tex = GetInfo(id)
        if not tex and C_Item and C_Item.GetItemIconByID then tex = C_Item.GetItemIconByID(id) end
        b.icon:SetTexture(tex or 134400)
        local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        if qc then b:SetBackdropBorderColor(qc.r, qc.g, qc.b, 0.9) else b:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9) end
        b:SetBackdropColor(0, 0, 0, 0.6)
      end
      b:SetShown(id ~= nil)
    end
    local note = shown and it.notes and it.notes[e.name] or nil
    if e.away then note = nil end
    local wnote = shown and NL.PrioNote and NL.PrioNote(e.name, it.id) or nil -- 0.51: Notiz auf der Wunschliste (blau)
    if wnote == note then wnote = nil end
    local nIco = math.min(#ids, 2)
    local nx = x2 + ((nIco > 0) and (nIco * 18 + 3) or 0)
    c.extra:ClearAllPoints()
    c.extra:SetPoint("TOPLEFT", nx, -22)
    c.extra:SetWidth(COLS.vote - 8 - nx)
    local nt = {}
    if note then nt[#nt + 1] = "|cffffd100„" .. note .. "“|r" end
    if wnote then nt[#nt + 1] = "|cff8cc2ff„" .. wnote .. "“|r" end
    if e.away then nt = { "|cffff7070„" .. T("war nicht dabei") .. "“|r" } end -- 0.61.3 (rot: fällt sofort auf)
    c.extra:SetText(table.concat(nt, "  "))
    c.extra:SetShown(#nt > 0)
    local rowH = (nIco > 0 or #nt > 0 or tags2) and CAND_H or CAND_H1
    c:SetHeight(rowH)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", 0, -candY)
    candY = candY + rowH
    c:Show()
  end
  for i = #list + 1, #cands do cands[i]:Hide() end
  candContent:SetHeight(math.max(10, candY))

  -- Knoepfe und Stand
  local retroEdit = NL.RetroItem(sel) ~= nil and CanEditDB(ME) and not TEST.on -- 0.25.1: nachtraeglich bearbeiten
  local canAssign = (isHost and (TEST.on or NL.Has(ME, "F") or not RESTRICT_TO_OFFICERS)) or retroEdit
  rollBtn:Hide()
  local open = (it.state == "ready" or it.state == "rolled") and (not ended or retroEdit)
  local m, mn, sn, total = NL.Majority(it)
  local showA = canAssign and open and m ~= nil and not it.resolving and not retroEdit
  local noWin = it.state == "done" and (not it.winner or it.winner == "-")
  -- 0.60.1: auch waehrend der Council abstimmt (fuer Items, bei denen man nicht abstimmen muss); ohne Entzauberer sagt der Knopf,
  -- wie man ihn einstellt (nur nachtraeglich braucht es ihn vorher)
  local preDE = not retroEdit and not ended and not it.old and (it.state == "ready" or it.state == "rolled")
  local showD = canAssign and (not ended or retroEdit) and (noWin or preDE) and not it.resolving and (not it.old or retroEdit)
    and (NL.DEName() ~= nil or not retroEdit)
  if (showA and not NL.assignBtn:IsShown()) or (showD and not NL.deBtn:IsShown()) then NL.barShownAt = GetTime() end
  if showA then NL.assignBtn:SetLabel(T("An %s zuteilen", m:match("^(%S+)") or m)) end
  NL.assignBtn:SetShown(showA)
  NL.deBtn:SetShown(showD)
  NL.revoteBtn:SetShown(isHost and canAssign and not ended and it.state == "ready" and total > 0 and not it.resolving)
  reopenBtn:SetShown(canAssign and not ended and (it.state == "done" or it.state == "rolled") and not it.resolving)
  NL.PausePaint(ended) -- 0.56.18
  NL.LayoutBar()
  local tone
  if it.state ~= "done" and ended and not open then
    barText:SetText(T("|cff888888Nicht vergeben - die Session wurde beendet.|r"))
  elseif it.state == "done" then
    local txt = it.winner and it.winner ~= "-" and T("Vergeben an %s", ColorName(it.winner)) or T("Kein Interesse")
    if it.old then
      txt = txt .. T("   |cff888888(früherer Teil der Session)|r")
    elseif isHost and it.winner and HasPendingTrade(it.winner, it.id) then
      txt = txt .. T("   |cff888888(wird beim Handeln automatisch eingelegt)|r")
    elseif canAssign and (not it.winner or it.winner == "-") then
      txt = txt .. (NL.DEName() and T("   |cff888888(Entzauberer: %s)|r", NL.DEName())
        or T("   |cff888888(Rechtsklick auf einen Spieler: trotzdem zuteilen)|r"))
    end
    barText:SetText(txt)
    tone = (it.winner and it.winner ~= "-") and "good" or nil
  elseif it.resolving then
    barText:SetText(T("Wird zugeteilt ..."))
  elseif retroEdit then
    barText:SetText(T("Nachträglich: Rechtsklick auf einen Spieler = zuteilen"))
    tone = "wait"
  elseif seeVotes then
    local here = 0
    for _, n in ipairs(NL.CouncilList()) do if set[n] or Roster()[n] then here = here + 1 end end
    local txt
    if m then
      txt, tone = T("Mehrheit: %s - %d von %d Stimmen", ColorName(m), mn, total), "good"
    elseif total > 0 then
      txt, tone = T("Gleichstand (%d:%d) - der Plündermeister entscheidet", mn, sn), "wait"
    elseif here == 0 and not TEST.on then
      txt, tone = T("Kein Council in der Gruppe - der Plündermeister entscheidet"), "wait"
    else
      txt, tone = T("Noch keine Stimmen"), "wait"
    end
    if NL.CanVote(ME) and not isHost then
      txt = txt .. (myVote and T("   |cff888888Deine Stimme: %s|r", ColorName(myVote)) or T("   |cffff6060Du hast noch nicht abgestimmt.|r"))
    elseif not canAssign then
      txt = txt .. T("   |cff888888(teilt zu: %s)|r", ColorName(session.host or "?"))
    end
    barText:SetText(txt)
  else
    barText:SetText(T("Der Council stimmt ab - zugeteilt wird von %s", ColorName(session.host or "?")))
    tone = "wait"
  end
  NL.StatusTone(tone)
  NL.statusBox:Show()
  if retroEdit then
    hint:SetText(T("Rechtsklick auf einen Spieler: zuteilen · Linksklick: Antwort korrigieren")) -- (0.61.2: kurz)
  elseif it.old then
    hint:SetText(T("Aus dem früheren Teil dieser Session - schon vergeben."))
  elseif isHost then
    hint:SetText(it.state == "done" and "" or T("Rechtsklick auf einen Spieler: zuteilen · Linksklick: Antwort korrigieren")) -- (0.61.2: kurz)
  elseif canVote then
    hint:SetText("") -- (0.61.2: ohne Bedienhinweis)
  else
    hint:SetText(hide and T("Die Antworten der anderen siehst du, sobald das Item vergeben ist.") or "")
  end
end

frame:SetScript("OnShow", Refresh)
-- Hauptfenster zu: Ansicht der beendeten Session schliessen (nicht beim Seitenwechsel und nicht bei Alt+Z)
frame:SetScript("OnHide", function() if not NL.switching and not NL.main:IsShown() then NL.ended = nil end end)
