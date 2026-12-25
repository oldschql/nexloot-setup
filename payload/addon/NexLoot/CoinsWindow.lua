-- NexLoot: Session uebernehmen / beenden / starten, Item zur Session, Versionen, Handelszeit-Warnung
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, math, table, format, wipe = pairs, ipairs, type, math, table, format, wipe

-- Laufende Session uebernehmen, wenn der Host weg ist
function NL.AskTakeOver()
  if not NL.CanTakeOver() then
    say("Übernehmen geht nur mit dem Recht „Session übernehmen“ und wenn der Host nicht mehr in der Gruppe oder offline ist.")
    return
  end
  NL.Confirm("take", T("Die Session von %s übernehmen?\n\nDu leitest sie dann weiter. Seine Items bleiben bei ihm, die Gewinner holen sie später bei ihm ab.",
    ColorName(session.host)), function()
    if NL.CanTakeOver() then Send(format("TAKE\t%s\t%d", session.host, session.sid or 0)) end
  end, nil, "NexLoot - Session übernehmen")
end

-- Item in die laufende Session eines anderen Hosts stellen (Recht "Session leiten")
function NL.AskAddToSession(id)
  NL.addAsk = NL.addAsk or {}
  table.insert(NL.addAsk, id)
  local links = {}
  for _, x in ipairs(NL.addAsk) do
    local _, l = GetInfo(x)
    links[#links + 1] = l or ("Item " .. x)
  end
  NL.Confirm("add", T("Gerade läuft die Session von %s.\n\nWirklich in diese Session stellen?\n%s\n\n"
    .. "|cff999999Das Item bleibt in deiner Tasche - der Gewinner holt es bei dir ab.|r",
    ColorName(session.host or "?"), table.concat(links, "\n")),
    function()
      local list = NL.addAsk or {}
      NL.addAsk = nil
      if not session.host or session.host == ME then
        say("Die Session ist inzwischen beendet - nichts eingestellt.")
        return
      end
      NL.addReq = NL.addReq or {}
      for _, x in ipairs(list) do
        NL.addReq[x] = true
        Send("ADDREQ\t" .. x)
      end
      say(T("%d Item(s) an %s geschickt ...", #list, ColorName(session.host)))
      local host = session.host
      C_Timer.After(45, function() -- (0.51.1: ohne das Recht "Session leiten" muss der Host erst zustimmen)
        for _, x in ipairs(list) do
          if NL.addReq and NL.addReq[x] then
            NL.addReq[x] = nil
            local _, l = GetInfo(x)
            say(T("|cffff6060%s wurde (noch) nicht eingestellt|r - %s muss zustimmen und NexLoot %s oder neuer haben.", l or ("Item " .. x), host, VERSION))
          end
        end
      end)
    end,
    function() NL.addAsk = nil end, "NexLoot - Item zur Session")
end

-- 0.51: Vor dem Beenden nachfragen - mit allem, was noch nicht vergeben bzw. noch nicht uebergeben ist (ab der Qualitaet
-- aus den Loot-Einstellungen: Gruenes und Blaues geht oft ohnehin auf die Gildenbank)
function NL.AskEnd()
  local q, open, none, trades = NL.TrackQ(), {}, {}, {}
  local function Q(id) return select(3, GetInfo(id)) or 4 end
  for idx, it in pairs(session.items) do
    if Q(it.id) >= q then
      if it.state ~= "done" then open[#open + 1] = idx
      elseif not it.winner or it.winner == "-" then none[#none + 1] = idx end
    end
  end
  table.sort(open)
  table.sort(none)
  for _, e in ipairs(PendingTrades()) do
    if Q(e.id) >= q then
      for _, it in pairs(session.items) do
        if it.id == e.id and it.winner == e.name then trades[#trades + 1] = e break end
      end
    end
  end
  local lines = { T("Session „%s“ für alle beenden?", session.name or "?") }
  if #open > 0 then
    lines[#lines + 1] = "\n" .. T("|cffffd100Noch nicht vergeben:|r")
    for i, idx in ipairs(open) do
      if i > 6 then lines[#lines + 1] = T("... und %d weitere", #open - 6) break end
      local id = session.items[idx].id
      local _, l = GetInfo(id)
      lines[#lines + 1] = l or ("Item " .. id)
    end
  end
  if #none > 0 then
    lines[#lines + 1] = "\n" .. T("|cff9d9d9dHat niemand genommen (liegt noch beim Plündermeister):|r")
    for i, idx in ipairs(none) do
      if i > 6 then lines[#lines + 1] = T("... und %d weitere", #none - 6) break end
      local id = session.items[idx].id
      local _, l = GetInfo(id)
      lines[#lines + 1] = l or ("Item " .. id)
    end
  end
  if #trades > 0 then
    lines[#lines + 1] = "\n" .. T("|cff8cc2ffNoch nicht übergeben (bleibt unter „Übergaben“):|r")
    for i, e in ipairs(trades) do
      if i > 6 then lines[#lines + 1] = T("... und %d weitere", #trades - 6) break end
      local _, l = GetInfo(e.id)
      lines[#lines + 1] = (l or ("Item " .. e.id)) .. "  ->  " .. NL.ColorName(e.name)
    end
  end
  if #open == 0 and #none == 0 and #trades == 0 then lines[#lines + 1] = "\n" .. T("|cff55ff55Alles vergeben und übergeben.|r") end
  local sid = session.sid
  NL.Confirm("endask", table.concat(lines, "\n"), function()
    if session.host == ME and session.sid == sid then
      NL.ForgetSession()
      SSend("CLR")
    end
  end, nil, "NexLoot - Session beenden", { yes = "Beenden", no = "Abbrechen", cancel = true })
end

-- Session beenden: der Host sofort, mit dem Recht "Session beenden" auch eine fremde Session (nach Ja/Nein)
-- ask (Knopf "Session beenden"): erst nachfragen, mit allem, was noch offen ist
function NL.EndSession(ask)
  if not session.host then say("Es läuft keine Session.") return end
  if session.host == ME then
    if NL.AskEndDE() then return end -- nicht vergebene Items: erst fragen, ob sie zum Entzaubern gehen
    if ask then NL.AskEnd() return end -- 0.51
    NL.ForgetSession()
    SSend("CLR")
    return
  end
  if TEST.on or not NL.Has(ME, "C") then
    say("Nur der Host (oder wer das Recht „Session beenden“ hat) kann die Session beenden.")
    return
  end
  local host = session.host
  NL.Confirm("end", T("Die Session von %s für alle beenden?", ColorName(host)), function()
    if session.host == host then SSend("CLR") end
  end, nil, "NexLoot - Session beenden")
end

-- Versionen aller Spieler (Gruppe + wer in der Gilde geantwortet hat)
do
  local w = NL.Page("NexLootVersionFrame", "ver") -- 0.28: Seite im Hauptfenster
  NL.versionWin = w
  local head = NL.Label(w, "GameFontNormalLarge", "NexLoot-Versionen aller Spieler", "TOPLEFT", 14, -12)
  NL.HeadColor(head)
  local info = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 14, -36)
  info:SetWidth(700)
  info:SetJustifyH("LEFT")
  local box = Panel(w, NL.C.box, 1)
  box:SetPoint("TOPLEFT", 12, -56)
  box:SetPoint("BOTTOMRIGHT", -12, 48)
  local sc = ScrollArea(w, 3)
  sc:SetPoint("TOPLEFT", 13, -57)
  sc:SetPoint("BOTTOMRIGHT", -24, 49)
  local content = CreateFrame("Frame", nil, sc)
  content:SetSize(712, 10)
  sc:SetScrollChild(content)
  local warnBtn = FlatButton(w, "Alte Versionen anschreiben", 180, 22)
  warnBtn:SetPoint("BOTTOMRIGHT", -12, 12)
  local updBtn = FlatButton(w, "Aktualisieren", 100, 22)
  updBtn:SetPoint("RIGHT", warnBtn, "LEFT", -6, 0)
  local rows, ROW_H = {}, 20
  function NL.RefreshVersions()
    if not w:IsShown() then return end
    local list, old = NL.KnownVersions(), 0
    for i, e in ipairs(list) do
      local r = rows[i]
      if not r then
        r = CreateFrame("Frame", nil, content, "BackdropTemplate")
        r:SetSize(712, ROW_H)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r:SetBackdrop({ bgFile = WHITE })
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 6, 0)
        r.name:SetWidth(220)
        r.name:SetJustifyH("LEFT")
        r.ver = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.ver:SetPoint("LEFT", 240, 0)
        r.ver:SetWidth(300)
        r.ver:SetJustifyH("LEFT")
        rows[i] = r
      end
      if e.old then old = old + 1 end
      r.name:SetText(ColorName(e.name))
      r.ver:SetText((e.none and T("|cff888888kein NexLoot / unbekannt|r"))
        or (e.old and ("|cffff6060" .. (e.v or T("vor 0.14")) .. T(" (alt)") .. "|r"))
        or (e.newer and ("|cffffd100" .. e.v .. T(" (neuer)") .. "|r")) or ("|cff55ff55" .. e.v .. "|r"))
      Stripe(r, i)
      r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(10, #list * ROW_H))
    info:SetText(T("Deine Version: |cffffffff%s|r   -   %d Spieler, davon |cffff6060%d mit alter Version|r",
      VERSION, #list, old))
    warnBtn:SetEnabled(old > 0 and not TEST.on)
  end
  warnBtn:SetScript("OnClick", function()
    local n = NL.WarnOldVersions(true)
    say(n > 0 and T("%d Spieler mit alter Version angeschrieben.", n) or "Niemand mit alter Version gefunden.")
  end)
  updBtn:SetScript("OnClick", function()
    NL.QueryVersions(true)
    NL.RefreshVersions()
    C_Timer.After(11, NL.RefreshVersions)
  end)
  w:SetScript("OnShow", function()
    NL.QueryVersions()
    NL.RefreshVersions()
    C_Timer.After(11, NL.RefreshVersions)
  end)
end

-- Warnfenster: Items bald nicht mehr handelbar
do
  local w = Window("NexLootTradeAlertFrame", 480, 150, "NexLoot - Handelszeit läuft ab")
  w:SetPoint("TOP", 0, -140)
  w:SetFrameStrata("FULLSCREEN_DIALOG")
  local txt = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  txt:SetPoint("TOPLEFT", 14, -42)
  txt:SetWidth(452)
  txt:SetJustifyH("LEFT")
  local ok = FlatButton(w, "OK", 80, 24)
  ok:SetPoint("BOTTOMRIGHT", -18, 10)
  ok.active = true
  ok:Paint()
  ok:SetScript("OnClick", function() w:Hide() end)
  local open = FlatButton(w, "Übergaben öffnen", 130, 24)
  open:SetPoint("RIGHT", ok, "LEFT", -6, 0)
  open:SetScript("OnClick", function()
    w:Hide()
    if #PendingTrades() > 0 then NL.ShowPage(NL.tradesWin) else NexLootFrame:Show() end
  end)
  NL.alertWin, NL.alertLines = w, {}
  function NL.ShowTradeAlert(list)
    if not w:IsShown() then NL.alertLines = {} end
    for _, l in ipairs(list) do table.insert(NL.alertLines, l) end
    while #NL.alertLines > 8 do table.remove(NL.alertLines, 1) end
    txt:SetText(T("Diese Items sind bald nicht mehr handelbar:") .. "\n\n" .. table.concat(NL.alertLines, "\n"))
    w:SetHeight(110 + #NL.alertLines * 16)
    NL.ShowNextTo(w, false)
    if SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
    say(T("|cffff6060Achtung:|r %d Item(s) nur noch kurz handelbar.", #list))
  end
end

-- Session-Start: Namen vergeben oder eine alte Session fortsetzen
do
  local w = Window("NexLootStartFrame", 380, 226, "NexLoot - Neue Session")
  w:SetPoint("CENTER", 0, 160)
  NL.startWin = w
  NL.Label(w, "GameFontNormal", "Name der Session:", "TOPLEFT", 14, -42)
  local edit = NL.EditBox(w, 352, 24, "GameFontHighlight", 40)
  edit:SetPoint("TOPLEFT", 14, -60)
  NL.startEdit = edit
  NL.Label(w, "GameFontNormal", "oder eine alte Session fortsetzen:", "TOPLEFT", 14, -94)
  local oldBtn = FlatButton(w, "- neue Session -", 352, 22)
  oldBtn:SetPoint("TOPLEFT", 14, -112)
  oldBtn.label:SetWidth(340)
  oldBtn.label:SetWordWrap(false)
  local count = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  count:SetPoint("BOTTOMLEFT", 14, 44) -- 0.28.2: eigene Zeile ueber den Knoepfen (war darunter abgeschnitten)
  count:SetWidth(352)
  count:SetJustifyH("LEFT")
  count:SetWordWrap(false)
  local goBtn = FlatButton(w, "Starten", 100, 24)
  goBtn:SetPoint("BOTTOMRIGHT", -18, 10)
  goBtn.active = true
  goBtn:Paint()
  local noBtn = FlatButton(w, "Abbrechen", 90, 24)
  noBtn:SetPoint("RIGHT", goBtn, "LEFT", -6, 0)
  local old
  local function SetOld(rec)
    old = rec
    oldBtn:SetLabel(rec and (NL.SessLabel(rec) .. ((rec.host ~= ME) and T("  |cff888888von %s|r", rec.host) or "")) or "- neue Session -")
    oldBtn:SetActive(rec ~= nil)
    if rec and rec.name and rec.name ~= "" then edit:SetText(rec.name) end
  end
  oldBtn:SetScript("OnClick", function()
    local entries = { { text = "- neue Session -", value = false, active = old == nil } }
    local list = NL.Sessions()
    for i = #list, 1, -1 do
      local e = list[i]
      if #entries < 20 then
        entries[#entries + 1] = { text = NL.SessLabel(e) .. ((e.host ~= ME) and T("  |cff888888von %s|r", e.host) or ""),
          value = e, active = old == e }
      end
    end
    NL.Dropdown(oldBtn, entries, function(v) SetOld(v or nil) end)
  end)
  -- 0.21: eingereihte Items mit Symbol und Namen (X: wieder herausnehmen)
  NL.startUI = { rows = {}, asked = {}, max = 8 }
  NL.startUI.more = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  function NL.StartItemRow(i)
    local S = NL.startUI
    if S.rows[i] then return S.rows[i] end
    local r = CreateFrame("Button", nil, w)
    r:SetSize(352, 18)
    r:SetPoint("TOPLEFT", 14, -142 - (i - 1) * 18)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 0, 0)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 22, 0)
    r.text:SetWidth(300)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.del = FlatButton(r, "X", 18, 16)
    r.del:SetPoint("RIGHT", 0, 0)
    r.del:SetScript("OnClick", function()
      if r.qi and NL.queued[r.qi] then table.remove(NL.queued, r.qi) end
      if #NL.queued == 0 then w:Hide() else NL.RefreshStartItems() end
    end)
    r:SetScript("OnEnter", function(self)
      if not self.itemID then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. self.itemID)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    S.rows[i] = r
    return r
  end
  function NL.RefreshStartItems()
    local S, q = NL.startUI, NL.queued
    local shown = math.min(#q, S.max)
    for i = 1, shown do
      local r, id = NL.StartItemRow(i), q[i]
      local _, link = GetInfo(id)
      r.qi, r.itemID = i, id
      r.text:SetText(link or ("Item " .. id))
      r.icon:SetTexture(GetIcon(id))
      r:Show()
      if not link and not S.asked[id] and Item and Item.CreateFromItemID then
        S.asked[id] = true
        Item:CreateFromItemID(id):ContinueOnItemLoad(function() if w:IsShown() then NL.RefreshStartItems() end end)
      end
    end
    for i = shown + 1, #S.rows do S.rows[i]:Hide() end
    S.more:ClearAllPoints()
    S.more:SetPoint("TOPLEFT", 36, -144 - shown * 18)
    S.more:SetText(#q > S.max and T("+ %d weitere", #q - S.max) or "")
    w:SetHeight(math.max(226, 208 + shown * 18 + ((#q > S.max) and 16 or 0)))
    count:SetText(T("%d Item(s) werden nach dem Start eingestellt.", #q))
  end
  function NL.RefreshStart() if w:IsShown() then NL.RefreshStartItems() end end -- (0.27: Sprachwechsel)
  function NL.ShowStartDialog()
    NL.RefreshStartItems()
    if w:IsShown() then return end
    SetOld(nil)
    edit:SetText("Raid " .. date("%d.%m."))
    NL.ShowNextTo(w)
    edit:SetFocus()
    edit:HighlightText()
  end
  local function Go()
    local name = NL.CleanName(edit:GetText() or "")
    if name == "" then name = (old and old.name) or ("Raid " .. date("%d.%m.")) end
    local q = NL.queued
    NL.queued = {}
    edit:ClearFocus()
    w:Hide()
    NL.StartSession(name, old, q)
  end
  goBtn:SetScript("OnClick", Go)
  edit:SetScript("OnEnterPressed", Go)
  noBtn:SetScript("OnClick", function() w:Hide() end)
  w:SetScript("OnHide", function() wipe(NL.queued) end) -- Abbrechen: eingereihte Items verwerfen
end

function NL.StartSession(name, old, q)
  NL.newSid = old and old.sid or NL.NewSid(ME)
  NL.newName = name
  NL.newShost = (old and old.host ~= ME) and old.host or nil -- Session eines anderen Hosts fortsetzen
  if old then -- fortsetzen: Item-Nummern laufen weiter
    for idx in pairs(old.items or {}) do
      if type(idx) == "number" and idx > hostNext then hostNext = idx end
    end
  end
  if NL.CanWrite(ME) then
    Commit({ NL.SessionOp(NL.newSid, old and old.host or ME, old and old.start or time(), 0, name, time()) })
  end
  say(T("Session |cffffd100%s|r %s.", name, old and T("wird fortgesetzt") or T("gestartet")))
  for _, id in ipairs(q or {}) do HostAddItem(id, NL.queuedOwner[id], NL.queuedT[id]) end
  wipe(NL.queuedOwner)
  wipe(NL.queuedT)
end
