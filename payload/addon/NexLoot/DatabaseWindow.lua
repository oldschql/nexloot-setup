-- NexLoot: Datenbank-Fenster und offene Uebergaben
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, math, table, format, strtrim, wipe, strlower, strfind = pairs, ipairs, type, tostring, math, table, format, strtrim, wipe, strlower, strfind

---------------------------------------------------------------
-- UI: Datenbank-Fenster (0.50: Spieler = Loot-Uebersicht statt Coins, Historie, Sessions)
---------------------------------------------------------------
dbf = NL.Page("NexLootDBFrame", "db") -- 0.28: Seite im Hauptfenster (Navigation: Datenbank, Sessions)

dbTab = "coins"

tabC = FlatButton(dbf, "Spieler", 90, 22) -- 0.50: Loot-Uebersicht (Reiter-Schluessel bleibt "coins")
tabC:SetPoint("TOPLEFT", 12, -12)
tabH = FlatButton(dbf, "Historie", 90, 22)
tabH:SetPoint("LEFT", tabC, "RIGHT", 4, 0)
NL.tabS = FlatButton(dbf, "Sessions", 90, 22)
NL.tabS:SetPoint("LEFT", tabH, "RIGHT", 4, 0)

search = NL.EditBox(dbf, 150, 22, "GameFontHighlightSmall")
search:SetPoint("TOPLEFT", 56, -44)
search:SetScript("OnTextChanged", function() RefreshDB() end)

NL.Label(dbf, "GameFontNormalSmall", "Suche:", "RIGHT", search, "LEFT", -6, 0)

DB_W = 750 - 12 - 26 -- Breite der Zeilen
NL.dbBox = Panel(dbf, NL.C.box, 1)
NL.dbBox:SetPoint("TOPLEFT", 12, -76)
NL.dbBox:SetPoint("BOTTOMRIGHT", -12, 34)
dbScroll = ScrollArea(dbf, 3)
dbScroll:SetPoint("TOPLEFT", 13, -77)
dbScroll:SetPoint("BOTTOMRIGHT", -24, 35)
dbScroll.step = 60
decayText = dbf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
decayText:SetPoint("BOTTOMLEFT", 14, 14)
NL.dbSum = dbf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- 0.28: Summe (Reiter Spieler)
NL.dbSum:SetPoint("BOTTOMRIGHT", -14, 14)
NL.SetTC(NL.dbSum, NL.C.dim)
-- 0.28: Reiter als Tabelle. 0.50: #, Spieler, Items in 4 Wochen, Dabei, Items gesamt, zuletzt bekommen
DBC = { name = 6, coins = 236, bar = 290, att = 316, items = 380, last = 450 }
NL.dbHead = Panel(NL.dbBox, NL.C.btn, 1)
NL.dbHead:SetPoint("TOPLEFT", 1, -1)
NL.dbHead:SetPoint("TOPRIGHT", -1, -1)
NL.dbHead:SetHeight(22)
NL.Role(NL.dbHead, "thead") -- 0.40
for _, x in ipairs({ { "#", DBC.name }, { "SPIELER", DBC.name + 26 }, { "4 WOCHEN", DBC.coins - 66, true }, { "DABEI", DBC.att - 66, true },
  { "GESAMT", DBC.items - 20, true }, { "ZULETZT BEKOMMEN", DBC.last } }) do
  local fs = NL.Label(NL.dbHead, "GameFontNormalSmall", x[1], "LEFT", x[2] + 1, 0)
  NL.SetTC(fs, NL.C.dim)
  if x[3] then fs:SetWidth(80); fs:SetJustifyH("RIGHT") end
end
dbContent = CreateFrame("Frame", nil, dbScroll)
dbContent:SetSize(DB_W, 10)
dbScroll:SetScrollChild(dbContent)

DB_LINE_H = 20
dbLines = {}
requested = {}

function GetLine(i)
  local l = dbLines[i]
  if l then return l end
  l = CreateFrame("Button", nil, dbContent, "BackdropTemplate")
  l:SetSize(DB_W, DB_LINE_H)
  l:SetPoint("TOPLEFT", 0, -(i - 1) * DB_LINE_H)
  l:SetBackdrop({ bgFile = WHITE })
  l.hl = l:CreateTexture(nil, "HIGHLIGHT")
  l.hl:SetAllPoints()
  l.hl:SetColorTexture(1, 1, 1, 0.08)
  l.text = l:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  l.text:SetPoint("LEFT", 6, 0)
  l.text:SetWidth(DB_W - 10)
  l.text:SetJustifyH("LEFT")
  l.text:SetWordWrap(false)
  local function Col(x, w, right)
    local fs = l:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", x, 0)
    fs:SetWidth(w)
    fs:SetJustifyH(right and "RIGHT" or "LEFT")
    fs:SetWordWrap(false)
    fs:Hide()
    return fs
  end
  l.cCoins, l.cItems, l.cLast = Col(DBC.coins - 66, 80, true), Col(DBC.items - 20, 80, true), Col(DBC.last, DB_W - DBC.last - 34)
  l.cAtt = Col(DBC.att - 66, 80, true) -- 0.50: Anwesenheit
  l.cBar = l:CreateTexture(nil, "ARTWORK")
  l.cBar:SetPoint("LEFT", DBC.bar - 34, 0)
  l.cBar:SetHeight(4)
  l.cBar:Hide()
  l:SetScript("OnEnter", function(self)
    if self.itemID then ItemTooltip(self, self.itemID)
    elseif self.cgEntry then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(T(type(self.cgEntry.p) == "table" and "Klicken: wer die Coins bekommen hat" or "Keine Spielerliste (vor NexLoot 0.22)"))
      GameTooltip:Show()
    elseif self.sessKey then -- 0.56.18
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(NL.SessLabel(self.sessKey))
      GameTooltip:AddLine(T("Klick: aufklappen · Rechtsklick: wieder öffnen oder löschen"), 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    elseif self.coinName then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ColorName(self.coinName))
      NL.AddAttTip(self.coinName) -- 0.50: Dabei, Ersatzbank, ab dem Beitritt
      GameTooltip:AddLine(T("Klicken: Historie anzeigen · Rechtsklick: Anwesenheit, Charakter übertragen"), 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end
  end)
  l:SetScript("OnLeave", function() GameTooltip:Hide() end)
  if l.RegisterForClicks then l:RegisterForClicks("LeftButtonUp", "RightButtonUp") end -- 0.50: Rechtsklick auf Spieler
  l:SetScript("OnClick", function(self, button) -- Session auf-/zuklappen bzw. Historie, Rechtsklick: Menue (Spieler)
    if self.sessKey and button == "RightButton" then -- 0.56.18: wieder oeffnen oder loeschen
      NL.SessionMenu(self, self.sessKey)
    elseif self.sessKey then
      NL.openSession = (NL.openSession ~= self.sessKey) and self.sessKey or nil
      RefreshDB()
    elseif self.cgEntry then
      NL.ShowCGPlayers(self, self.cgEntry)
    elseif self.coinName then
      if button == "RightButton" and NL.PlayerMenu then NL.PlayerMenu(self, self.coinName) else NL.CoinClick(self.coinName) end
    end
  end)
  dbLines[i] = l
  return l
end

function Stripe(l, i)
  if i % 2 == 0 then l:SetBackdropColor(1, 1, 1, 0.04) else l:SetBackdropColor(0, 0, 0, 0) end
end

function RefreshDB()
  if not dbf:IsShown() or not NexLootDB then return end
  for _, l in ipairs(dbLines) do l.cgEntry = nil end
  NL.dv = NL.fPlayer and NL.PlayerDecays(NL.fPlayer) or nil -- (0.28.1) Verfall pro Spieler
  local filter = strlower(strtrim(search:GetText() or ""))
  local n = 0

  tabC:SetActive(dbTab == "coins")
  tabH:SetActive(dbTab == "hist")
  NL.tabS:SetActive(dbTab == "sess")
  if NL.UpdateFilterButtons then NL.UpdateFilterButtons() end
  decayText:SetText("") -- (0.61.2: ohne Legende)

  for _, l in ipairs(dbLines) do
    l.coinName = nil
    if l.del then l.del:Hide() end
    l.text:SetWidth(DB_W - 10)
    l.cCoins:Hide(); l.cItems:Hide(); l.cLast:Hide(); l.cBar:Hide(); l.cAtt:Hide()
  end
  local isCoins = dbTab == "coins"
  NL.dbHead:SetShown(isCoins)
  NL.dbSum:SetShown(isCoins)
  dbScroll:SetPoint("TOPLEFT", 13, isCoins and -99 or -77)
  if isCoins then
    -- 0.50: Loot-Uebersicht - alle aus der Gilde (bzw. mit Coins-Eintrag, Loot oder Anwesenheit), wer am wenigsten bekam zuerst
    local names, set = {}, {}
    local canEdit = CanEditDB(ME) and not TEST.on
    local guild = next(NL.rankOf) ~= nil
    local loot4, att = NL.LootIndex(), NL.AttIndex()
    for name in pairs(NexLootDB.coins) do set[name] = true end
    for name in pairs(loot4) do set[name] = true end
    for name in pairs(att.by) do set[name] = true end
    if guild then for name in pairs(NL.rankOf) do set[name] = true end end
    set["*"] = nil
    for name in pairs(set) do if NL.MainOf(name) ~= name then set[name] = nil end end -- 0.50: Reroll - zaehlt beim neuen
    for name in pairs(set) do
      if (not guild or NL.rankOf[name] ~= nil or loot4[name] or att.by[name]) and NL.MatchName(name, filter) then names[#names + 1] = name end
    end
    local won, last, sum4 = {}, {}, 0 -- gewonnene Items je Spieler (insgesamt), das letzte davon
    for _, e in ipairs(NexLootDB.history) do
      if e.id and e.id > 0 and NL.MainLoot(e.key) then -- (0.56.18: nur BiS und Upgrade)
        local k = NL.MainOf(e.name) -- 0.50: Reroll
        won[k] = (won[k] or 0) + 1
        if not last[k] or (e.t or 0) >= (last[k].t or 0) then last[k] = e end
      end
    end
    local pctOf = {}
    for _, name in ipairs(names) do pctOf[name] = NL.Attendance(name) or -1 end
    table.sort(names, function(a, b)
      local la, lb = #(loot4[a] or {}), #(loot4[b] or {})
      if la ~= lb then return la < lb end
      if pctOf[a] ~= pctOf[b] then return pctOf[a] > pctOf[b] end
      return a < b
    end)
    for _, name in ipairs(names) do sum4 = sum4 + #(loot4[name] or {}) end
    NL.dbSum:SetText(T("%d Spieler · %d Items (BiS & Upgrade) in 4 Wochen", #names, sum4))
    for i, name in ipairs(names) do
      local l = GetLine(i)
      l.itemID, l.sessKey, l.coinName = nil, nil, name
      local n4, pct = #(loot4[name] or {}), pctOf[name]
      l.text:SetText(format("|cff888888%d.|r  %s", i, ColorName(name)))
      l.text:SetWidth(DBC.coins - 76)
      l.cCoins:SetText((n4 > 0) and ("|cffffd100" .. n4 .. "|r") or "|cff6f6a800|r")
      l.cAtt:SetText((pct >= 0) and (pct .. " %") or "|cff6f6a80-|r")
      l.cItems:SetText(won[name] and tostring(won[name]) or "|cff6f6a80-|r")
      local le = last[name]
      if le then
        RememberItem(le.id)
        local _, link = GetInfo(le.id)
        if not link and not requested[le.id] and Item and Item.CreateFromItemID then
          requested[le.id] = true
          Item:CreateFromItemID(le.id):ContinueOnItemLoad(RefreshDB)
        end
        l.cLast:SetText((link or ("Item " .. le.id)) .. "  |cff6f6a80" .. date("%d.%m.", le.t or 0) .. "|r")
      else
        l.cLast:SetText("")
      end
      l.cCoins:Show(); l.cItems:Show(); l.cLast:Show(); l.cAtt:Show()
      if canEdit then
        if not l.del then
          l.del = FlatButton(l, "X", 20, 16)
          l.del:SetPoint("RIGHT", -4, 0)
          l.del:SetScript("OnClick", function(self) local p = self:GetParent(); if p.coinName then NL.AskDeletePlayer(p.coinName) end end)
        end
        l.del:Show()
      end
      Stripe(l, i)
      l:Show()
      n = i
    end
  elseif dbTab == "sess" then
    n = NL.FillSessions(filter)
  else
    local h = NexLootDB.history
    local more = 0
    for idx = #h, 1, -1 do
      local e = h[idx]
      local ok = NL.MatchHist(e, filter)
      if ok and n >= 200 then -- mehr Zeilen bremsen nur; aeltere findet die Suche
        more = more + 1
      elseif ok then
        n = n + 1
        local l = GetLine(n)
        if NL.IsCoinKey(e.key) then
          l.itemID, l.sessKey = nil, nil
          l.cgEntry = (e.key == "CG") and e or nil
          l.text:SetText(NL.CoinHistText(idx, e))
          Stripe(l, n)
          l:Show()
        else
        l.itemID, l.sessKey = e.id, nil
        RememberItem(e.id)
        local name, link = GetInfo(e.id)
        local itemText = link
        if not name then
          itemText = "Item " .. e.id
          if not requested[e.id] and Item and Item.CreateFromItemID then
            requested[e.id] = true
            Item:CreateFromItemID(e.id):ContinueOnItemLoad(RefreshDB)
          end
        end
        l.text:SetText(format("|cff888888#%d|r  %s  %s  %s  |cff888888(%s%s)|r%s", idx, date("%d.%m.%y", e.t), ColorName(e.name), itemText,
          KeyText(e.key), e.why and (", " .. NL.DT(e.why)) or "", ((e.cost or 0) > 0) and format("  |cffffd100%d C|r", e.cost) or ""))
        Stripe(l, n)
        l:Show()
        end
      end
    end
    if more > 0 then
      n = n + 1
      local l = GetLine(n)
      l.itemID, l.sessKey = nil, nil
      l.text:SetText(T("|cff888888... und %d ältere Einträge - Spielername ins Suchfeld eingeben, um sie zu finden.|r", more))
      Stripe(l, n)
      l:Show()
    end
  end

  for i = n + 1, #dbLines do dbLines[i]:Hide() end
  dbContent:SetHeight(math.max(10, n * DB_LINE_H))
end

-- Reiter "Sessions": eine Zeile pro Session (Name, Datum, Host, Status), Klick klappt Items und Gewinner auf
function NL.FillSessions(filter)
  local n = 0
  local list = NL.Sessions()
  for si = #list, 1, -1 do
    local e = list[si]
    if not NL.fSession or NL.fSession == e then
      local rows = NL.SessionRows(e)
      local given, hasPlayer = 0, (NL.fPlayer == nil) or (e.host == NL.fPlayer)
      local match = (filter == "") or strfind(strlower((e.name or "") .. " " .. (e.host or "")), filter, 1, true) ~= nil
      for _, x in ipairs(rows) do
        if x.w and x.w ~= "-" then given = given + 1 end
        if NL.fPlayer and x.w == NL.fPlayer then hasPlayer = true end
        if not match and ((x.w and strfind(strlower(x.w), filter, 1, true))
          or strfind(strlower((GetInfo(x.id)) or ""), filter, 1, true)) then
          match = true
        end
      end
      if match and hasPlayer then
        local st = NL.SessionStatus(e)
        local stTxt = (st == "aktiv" and T("|cff55ff55aktiv|r")) or (st == "geschlossen" and T("|cff888888geschlossen|r"))
          or T("|cffffa040offen|r")
        local open = (NL.openSession == e) or (NL.fSession == e)
        n = n + 1
        local l = GetLine(n)
        l.itemID, l.sessKey = nil, e
        l.text:SetText(T("|cffffd100%s|r  |cffffffff%s|r  %s   Host: %s   %d Items, %d vergeben   [%s]", open and "-" or "+",
          (e.name and e.name ~= "") and e.name or T("ohne Namen"), date("%d.%m.%y %H:%M", e.start or 0),
          ColorName(e.host or "?"), #rows, given, stTxt))
        Stripe(l, n)
        l:Show()
        if open then
          for _, x in ipairs(rows) do
            n = n + 1
            local li = GetLine(n)
            li.itemID, li.sessKey = x.id, nil
            local _, link = GetInfo(x.id)
            if not link and not requested[x.id] and Item and Item.CreateFromItemID then
              requested[x.id] = true
              Item:CreateFromItemID(x.id):ContinueOnItemLoad(RefreshDB)
            end
            local res
            if x.w == "-" then
              res = T("|cff888888Kein Interesse|r")
            elseif x.w then
              res = ColorName(x.w)
              if x.r and x.r:sub(1, #x.w) == x.w then res = res .. NL.DT(x.r:sub(#x.w + 1)) end
            else
              res = T("|cffffd100noch offen|r")
            end
            li.text:SetText(format("        %s  ->  %s", link or ("Item " .. x.id), res))
            li:SetBackdropColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.08)
            li:Show()
          end
        end
      end
    end
  end
  if n == 0 then
    n = 1
    local l = GetLine(1)
    l.itemID, l.sessKey = nil, nil
    l.text:SetText(T((filter ~= "" or NL.fPlayer or NL.fSession) and "|cff888888Keine passende Session.|r"
      or "|cff888888Noch keine Sessions aufgezeichnet - sie erscheinen hier, sobald Items eingestellt werden.|r"))
    Stripe(l, 1)
    l:Show()
  end
  return n
end

tabC:SetScript("OnClick", function() dbTab = "coins"; RefreshDB(); NL.UpdateMain() end)
tabH:SetScript("OnClick", function() dbTab = "hist"; RefreshDB(); NL.UpdateMain() end)
NL.tabS:SetScript("OnClick", function() dbTab = "sess"; RefreshDB(); NL.UpdateMain() end)
dbf:SetScript("OnShow", RefreshDB)

---------------------------------------------------------------
-- UI: Offene Uebergaben (/nex trades) + Knopf "Uebergaben" im Vergabe-Fenster
---------------------------------------------------------------
do
  local w = NL.Page("NexLootTradesFrame", "trades") -- 0.28: Seite im Hauptfenster
  NL.tradesWin = w
  local TW = 750 - 12 - 26
  local head = NL.Label(w, "GameFontNormalLarge", "Offene Übergaben", "TOPLEFT", 14, -14)
  NL.HeadColor(head)
  local box = Panel(w, NL.C.box, 1)
  box:SetPoint("TOPLEFT", 12, -40)
  box:SetPoint("BOTTOMRIGHT", -12, 48)
  local th = Panel(box, NL.C.btn, 1)
  th:SetPoint("TOPLEFT", 1, -1)
  th:SetPoint("TOPRIGHT", -1, -1)
  th:SetHeight(22)
  NL.Role(th, "thead") -- 0.40
  local TCOL = { { "SPIELER", 6 }, { "ITEM", 170 }, { "NOCH HANDELBAR", 430 }, { "GEWONNEN", 560 } }
  for _, col in ipairs(TCOL) do
    local fs = NL.Label(th, "GameFontNormalSmall", col[1], "LEFT", 4 + col[2], 0)
    NL.SetTC(fs, NL.C.dim)
  end
  local sc = ScrollArea(w, 3)
  sc:SetPoint("TOPLEFT", 13, -64)
  sc:SetPoint("BOTTOMRIGHT", -24, 49)
  local content = CreateFrame("Frame", nil, sc)
  content:SetSize(TW, 10)
  sc:SetScrollChild(content)
  local empty = NL.Label(w, "GameFontDisable", "Keine offenen Übergaben.", "TOP", 0, -110)
  local foot = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  foot:SetPoint("BOTTOMLEFT", 14, 18)
  foot:SetWidth(420)
  foot:SetJustifyH("LEFT")
  NL.SetT(foot, "Handelt dich ein Gewinner an, legt NexLoot seine Items automatisch ins Handelsfenster.")
  local clearBtn = FlatButton(w, "Alle entfernen", 110, 22)
  clearBtn:SetPoint("BOTTOMRIGHT", -12, 12)
  clearBtn:SetScript("OnClick", function()
    wipe(PendingTrades())
    Refresh()
  end)
  -- allen Gewinnern mit offenem Loot fluestern
  local callBtn = FlatButton(w, "Alle anschreiben", 120, 22)
  callBtn:SetPoint("RIGHT", clearBtn, "LEFT", -6, 0)
  callBtn:SetScript("OnClick", function()
    local n = NL.WhisperAllPending()
    say(n > 0 and T("%d Spieler angeschrieben: Loot abholen.", n) or "Keine offenen Übergaben.")
  end)
  NL.callBtn = callBtn
  local rows, asked, ROW_H = {}, {}, 24
  local function Row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Frame", nil, content, "BackdropTemplate")
    r:SetSize(TW, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetBackdrop({ bgFile = WHITE })
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- Spieler
    r.text:SetPoint("LEFT", 6, 0)
    r.text:SetWidth(156)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    -- Item: Tooltip nur, wenn die Maus ueber dem Item ist
    r.item = CreateFrame("Button", nil, r)
    r.item:SetSize(250, ROW_H - 4)
    r.item:SetPoint("LEFT", 170, 0)
    r.item.fs = r.item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.item.fs:SetPoint("LEFT")
    r.item.fs:SetWidth(250)
    r.item.fs:SetJustifyH("LEFT")
    r.item.fs:SetWordWrap(false)
    r.item:SetScript("OnEnter", function(self) if r.entry then ItemTooltip(self, r.entry.id) end end)
    r.item:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.left = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- Restzeit
    r.left:SetPoint("LEFT", 430, 0)
    r.left:SetWidth(112)
    r.left:SetJustifyH("LEFT")
    r.age = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") -- gewonnen vor ...
    r.age:SetPoint("LEFT", 560, 0)
    r.age:SetWidth(100)
    r.age:SetJustifyH("LEFT")
    r.del = FlatButton(r, "X", 20, 18)
    r.del:SetPoint("RIGHT", -4, 0)
    r.del:SetScript("OnClick", function()
      local e = r.entry
      if e then RemovePendingTrade(e.name, e.id, e.t) end
      Refresh()
    end)
    rows[i] = r
    return r
  end
  NL.RefreshTrades = function()
    if not w:IsShown() or not NexLootDB then return end
    PrunePendingTrades()
    local list = PendingTrades()
    for i, e in ipairs(list) do
      local r = Row(i)
      r.entry = e
      local _, link = GetInfo(e.id)
      if not link and not asked[e.id] and Item and Item.CreateFromItemID then
        asked[e.id] = true
        Item:CreateFromItemID(e.id):ContinueOnItemLoad(function() NL.RefreshTrades() end)
      end
      local mins = math.max(0, math.floor((time() - (e.t or time())) / 60))
      local age = (mins < 60) and T("vor %d Min.", mins) or T("vor %d Std.", math.floor(mins / 60))
      r.text:SetText(ColorName(e.name))
      r.item.fs:SetText(link or ("Item " .. e.id))
      local left = NL.CachedLeft(e.id)
      r.left:SetText(not left and T("|cff888888kein Timer|r")
        or (left <= 900 and T("|cffff6060noch %s|r", NL.FmtLeft(left))) or T("noch %s", NL.FmtLeft(left)))
      r.age:SetText(age)
      Stripe(r, i)
      r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(10, #list * ROW_H))
    empty:SetShown(#list == 0)
    clearBtn:SetEnabled(#list > 0)
    callBtn:SetEnabled(#list > 0)
  end
  w:SetScript("OnShow", function() NL.UpdateTradeTimes(); NL.RefreshTrades() end)

  -- (bis 0.17 gab es hier noch "Sessions" - das ist die Datenbank im Reiter Sessions)
  -- 0.21: alte Session nachtraeglich oeffnen (ohne Item), z. B. fuer Nex-Coins an alle, die dabei waren.
  -- 0.28: Knopf unten auf der Seite Vergabe (Offiziere, wenn keine Session laeuft)
  NL.sessBtn = FlatButton(bar, "Session wieder öffnen ...", 160, 28, "GameFontHighlight") -- (0.50.1: vorher "Alte Session ...")
  NL.sessBtn:SetScript("OnClick", function(self)
    if session.host then say("Gerade läuft eine Session - eine alte kannst du danach öffnen.") return end
    local entries, list = {}, NL.Sessions()
    for i = #list, 1, -1 do
      local e = list[i]
      if #entries < 20 then
        entries[#entries + 1] = { text = NL.SessLabel(e) .. ((e.host ~= ME) and T("  |cff888888von %s|r", e.host) or ""), value = e,
          active = NL.ended ~= nil and NL.ended.retro == e }
      end
    end
    if #entries == 0 then say("Noch keine Sessions in der Datenbank.") return end
    NL.Dropdown(self, entries, function(v) NL.OpenOldSession(v) end, { width = 260 })
  end)
  NL.sessBtn:Tip("ANCHOR_TOP", function() return "Session wieder öffnen", "Eine beendete Session wieder öffnen: Antworten korrigieren, Items nachträglich zuteilen oder umverteilen (dann auch unter „Übergaben“)." end)
  NL.sessBtn:Hide()
  function NL.CloseView()
    if session.host then return end
    NL.ended = nil
    sel = nil
    Refresh()
  end
  function NL.OpenOldSession(e)
    if not e or session.host then return false end
    local items = {}
    for i, r in ipairs(NL.SessionRows(e)) do
      items[i] = NL.LoadDetail({ id = r.id, state = r.w and "done" or "vote", winner = r.w, result = r.r or r.w, acks = {}, ridx = r.idx,
        retro = true }, r.x) -- 0.25.1: mit Antworten und Wuerfen
    end
    NL.ended = { items = items, host = e.host, name = e.name, sid = e.sid, retro = e }
    sel = nil
    if not frame:IsShown() then NL.ShowPage(frame) end
    Refresh()
    return true
  end
end

-- 0.56.18: Session (Reiter Sessions, Rechtsklick): wieder oeffnen oder loeschen. Loeschen mit dem Wipe-Passwort (wie
-- "Daten loeschen" in den Optionen) - es gilt fuer alle.
function NL.SessionMenu(anchor, e)
  local entries = { { text = NL.SessLabel(e), value = false } }
  if not session.host then entries[#entries + 1] = { text = T("Wieder öffnen …"), value = "open" } end
  if CanEditDB(ME) and not TEST.on then entries[#entries + 1] = { text = T("|cffff6060Session löschen …|r"), value = "del" } end
  NL.Dropdown(anchor, entries, function(v)
    if v == "open" then NL.OpenOldSession(e)
    elseif v == "del" then NL.AskDeleteSession(e) end
  end, { width = 230, cursor = true })
end
local sd = {}
function NL.AskDeleteSession(e)
  if not CanEditDB(ME) then say("Sessions löschen können nur Gildenmeister und Offiziere (Recht „Verwaltung“).") return end
  if TEST.on then say("Im Testmodus nicht möglich.") return end
  if NL.SessActive(e.host, e.sid) then say("Die laufende Session kann man nicht löschen - erst beenden.") return end
  if not sd.w then
    local w = Window("NexLootSessDelFrame", 400, 230, "NexLoot - Session löschen")
    w:SetPoint("CENTER", 0, 60)
    w:SetFrameStrata("FULLSCREEN_DIALOG")
    sd.w = w
    sd.info = NL.Label(w, "GameFontHighlight", "", "TOPLEFT", 14, -42)
    sd.info:SetWidth(372)
    sd.info:SetJustifyH("LEFT")
    NL.Label(w, "GameFontNormalSmall", "Wipe-Passwort:", "TOPLEFT", 14, -150)
    sd.pw = NL.EditBox(w, 150, 22, "GameFontHighlight", 40)
    sd.pw:SetPoint("TOPLEFT", 116, -145)
    if sd.pw.SetPassword then sd.pw:SetPassword(true) end -- (Eingabe als Sternchen)
    sd.err = NL.Label(w, "GameFontHighlightSmall", "", "TOPLEFT", 14, -174)
    sd.err:SetWidth(372)
    sd.err:SetJustifyH("LEFT")
    sd.go = FlatButton(w, "Löschen", 100, 24)
    sd.go:SetPoint("BOTTOMLEFT", 14, 12)
    sd.go.danger = true
    sd.go:Paint()
    sd.no = FlatButton(w, "Abbrechen", 100, 24)
    sd.no:SetPoint("BOTTOMRIGHT", -14, 12)
    sd.no:SetScript("OnClick", function() w:Hide() end)
    local function Go()
      local pw = strtrim(sd.pw:GetText() or "")
      sd.pw:SetText("")
      if NL.PwHash(pw) ~= NL.WipeHash() then sd.err:SetText(T("|cffff6060Falsches Passwort.|r")) return end
      local e, nh = sd.e, sd.nh or 0
      w:Hide()
      -- noch einmal fragen (0.56.18)
      NL.Confirm("delsess", T("Session „%s“ wirklich löschen?\n\nBei allen, dazu %d Einträge in der Historie.\n|cffff6060Das kann man nicht rückgängig machen.|r",
        NL.SessLabel(e), nh), function()
        local ok, msg = NL.DeleteSession(e)
        if not ok then say(msg) end
      end, nil, "NexLoot - Session löschen", { yes = "Ja, löschen", no = "Abbrechen", cancel = true })
    end
    sd.go:SetScript("OnClick", Go)
    sd.pw:SetScript("OnEnterPressed", Go)
  end
  sd.e = e
  local rows, given, nh = NL.SessionRows(e), 0, 0
  sd.nh = 0
  for _, x in ipairs(rows) do if x.w and x.w ~= "-" then given = given + 1 end end
  for _, h in ipairs(NexLootDB.history) do if not NL.IsCoinKey(h.key) and NL.InSession(h, e) then nh = nh + 1 end end
  sd.nh = nh
  sd.info:SetText(T("%s - Host: %s, %d Items, %d vergeben.\n\nWird bei allen gelöscht (Addon, Companion-App, Webapp), dazu %d Einträge in der Historie.\n|cffff6060Das kann man nicht rückgängig machen.|r",
    NL.SessLabel(e), ColorName(e.host or "?"), #rows, given, nh))
  sd.err:SetText("")
  sd.pw:SetText("")
  sd.w:Show()
  sd.pw:SetFocus()
end
