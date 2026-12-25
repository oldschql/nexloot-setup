-- NexLoot: Fenster "Loot" (Auto-Loot, Entzauberer, Item-Regeln)
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, tostring, tonumber, select, math, table, format, strtrim, strlower = pairs, ipairs, tostring, tonumber, select, math, table, format, strtrim, strlower

-- 0.17: Fenster "Loot" - Auto-Loot (Pluendermeister), Entzauberer, Item-Regeln (nur lokal gespeichert)
do
  local w, u = Window("NexLootLootFrame", 560, 660, "NexLoot - Loot-Einstellungen"), {}
  w:SetPoint("CENTER", 40, 40)
  NL.lootWin, NL.lootUI = w, u
  function u.Text(x, y, txt, font)
    local fs = w:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    if txt then NL.SetT(fs, txt) end
    return fs
  end
  function u.Box(width, ph)
    local e = NL.EditBox(w, width, 22, "GameFontHighlightSmall", 120)
    e.ph = e:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") -- Platzhalter
    e.ph:SetPoint("LEFT", 6, 0)
    NL.SetT(e.ph, ph or "")
    function e.Upd() e.ph:SetShown((e:GetText() or "") == "" and not e.focus) end
    e:SetScript("OnEditFocusGained", function() e.focus = true; e.Upd() end)
    e:SetScript("OnEditFocusLost", function() e.focus = false; e.Upd(); if e.commit then e.commit() end end)
    e:SetScript("OnTextChanged", function() e.Upd() end)
    e:SetScript("OnEnterPressed", function(self) if e.enter then e.enter() else self:ClearFocus() end end)
    return e
  end
  -- Name eintippen -> "Vorname Nachname" (wie bei /nex coins), leer = keiner
  function NL.LootSetName(box, set)
    local txt = strtrim(box:GetText() or "")
    if txt == "" then
      set(nil)
    else
      local n, err = ResolveName(txt)
      if not n then u.err:SetText("|cffff6060" .. err .. "|r") return end
      set(n)
      u.err:SetText("")
    end
    NL.RefreshLootWin()
  end
  -- Auswahl aus der Gruppe (none: "- keiner -", de: "Entzauberer")
  function NL.PickPlayer(anchor, onPick, none, de)
    local names = {}
    for n in pairs(Roster()) do names[#names + 1] = n end
    table.sort(names)
    local entries = {}
    if none then entries[#entries + 1] = { text = "- keiner -", value = false } end
    if de then entries[#entries + 1] = { text = T("Entzauberer") .. (NL.DEName() and (" (" .. ColorName(NL.DEName()) .. ")") or ""), value = "DE" } end
    for _, n in ipairs(names) do entries[#entries + 1] = { text = ColorName(n), value = n } end
    NL.Dropdown(anchor, entries, function(v) onPick(v or nil) end)
  end

  u.on = FlatButton(w, "NexLoot: aus", 130, 24)
  u.on:SetPoint("TOPLEFT", 14, -40)
  u.on:SetScript("OnClick", function()
    local L = NL.LootCfg()
    if L.on then -- 0.55: ausschalten (wieder Gruppenpluendern)
      L.on = false
      NL.LootOffRestore()
      NL.RefreshLootWin()
      Refresh()
      if NL.ConsUseSync then NL.ConsUseSync() end -- 0.58.0: dem Raid sagen (keine Consumables-Aufzeichnung mehr)
    else -- 0.55: einschalten nur ueber die Raid-Frage
      NL.RaidAskNow()
    end
  end)
  u.on:Tip("ANCHOR_TOP", function()
    if NL.LootCfg().on then return "NexLoot: an", "Klick: für diesen Raid ausschalten - wieder Gruppenplündern." end
    return "NexLoot: aus", "Klick: die Raid-Frage zeigen. Mit „Ja“ gelten die Einstellungen unten."
  end)
  u.status = u.Text(154, -46, nil, "GameFontHighlightSmall")
  u.status:SetWidth(392)
  u.setML = FlatButton(w, "an", 44, 20)
  u.setML:SetPoint("TOPLEFT", 14, -72)
  u.setML:SetScript("OnClick", function()
    local L = NL.LootCfg()
    L.setML = (L.setML == false) -- an <-> aus (Standard: an)
    if L.setML then NL.ApplyLootSettings() end
    NL.RefreshLootWin()
  end)
  u.setMLText = u.Text(66, -76, nil, "GameFontHighlightSmall")
  -- 0.55: Hinweis statt des Schalters "Beim Betreten eines Raids fragen" (gefragt wird immer)
  u.askText = u.Text(14, -100, "Gilt erst nach „Ja“ bei der Raid-Frage (Raidleiter / Plündermeister) - nach der Gruppe wieder aus.",
    "GameFontHighlightSmall")
  u.askText:SetWidth(532)
  NL.SetTC(u.askText, NL.C.dim)

  u.Text(14, -126, "Beute nach Qualität (beim Plündern):")
  u.rows = {}
  for i, q in ipairs({ 2, 3, 4 }) do
    local y = -146 - (i - 1) * 28
    local r = { q = q }
    r.label = u.Text(24, y - 5)
    NL.SetTF(r.label, function() return (q == 4) and format("|cff%s%s|r", NL.QHEX[4], T("Episch+")) or NL.QLabel(q) end)
    r.btn = FlatButton(w, "", 180, 22)
    r.btn:SetPoint("TOPLEFT", 100, y)
    r.btn.label:SetWidth(170)
    r.btn:SetScript("OnClick", function()
      local cur, entries = NL.QAction(q), {}
      for _, a in ipairs(NL.LOOT_ACTIONS) do entries[#entries + 1] = { text = a[2], value = a[1], active = cur == a[1] } end
      NL.Dropdown(r.btn, entries, function(v)
        NL.LootCfg().q[q] = v
        NL.ApplyLootSettings() -- Schwelle passt sich an (als Gruppenleiter, wenn Auto-Loot an ist)
        NL.RefreshLootWin()
        if v == "player" and not NL.LootCfg().qto[q] then r.name:SetFocus() end
      end)
    end)
    r.name = u.Box(150, "Spieler")
    r.name:SetPoint("TOPLEFT", 288, y)
    r.name.commit = function() NL.LootSetName(r.name, function(n) NL.LootCfg().qto[q] = n end) end
    r.pick = FlatButton(w, "Gruppe ...", 80, 22)
    r.pick:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
    r.pick:SetScript("OnClick", function()
      NL.PickPlayer(r.pick, function(n) NL.LootCfg().qto[q] = n; NL.RefreshLootWin() end)
    end)
    u.rows[i] = r
  end

  u.Text(14, -238, "Entzauberer (bekommt Items, die niemand will):")
  u.de = u.Box(180, "Spieler")
  u.de:SetPoint("TOPLEFT", 24, -258)
  u.de.commit = function() NL.LootSetName(u.de, function(n) local L = NL.LootCfg(); if n ~= L.de then L.de, L.deAt = n, time() end; Refresh() end) end
  u.dePick = FlatButton(w, "Gruppe ...", 80, 22)
  u.dePick:SetPoint("LEFT", u.de, "RIGHT", 4, 0)
  u.dePick:SetScript("OnClick", function()
    NL.PickPlayer(u.dePick, function(n) local L = NL.LootCfg(); L.de, L.deAt = n, time(); NL.RefreshLootWin(); Refresh() end, true)
  end)
  u.deSu = u.Text(296, -262, nil, "GameFontHighlightSmall") -- 0.61.0: Entzauberer aus dem Raid-Setup
  u.deSu:SetWidth(250)
  u.deSu:SetWordWrap(false)
  u.deAuto = FlatButton(w, "aus", 44, 20)
  u.deAuto:SetPoint("TOPLEFT", 24, -288)
  u.Text(76, -292, "„Kein Interesse“ beim Freigeben sofort an den Entzauberer", "GameFontHighlightSmall")
  u.deAuto:SetScript("OnClick", function() local L = NL.LootCfg(); L.deAuto = not L.deAuto; NL.RefreshLootWin() end)
  u.deEnd = FlatButton(w, "an", 44, 20)
  u.deEnd:SetPoint("TOPLEFT", 24, -312)
  u.Text(76, -316, "Beim Session-Ende anbieten, was niemand bekommen hat", "GameFontHighlightSmall")
  u.deEnd:SetScript("OnClick", function() local L = NL.LootCfg(); L.deEnd = not L.deEnd; NL.RefreshLootWin() end)

  -- 0.51: Loot-Tracker und Pruefung beim Session-Ende (ab einer Qualitaet - Gruenes und Blaues geht oft auf die Gildenbank)
  u.trk = FlatButton(w, "an", 44, 20)
  u.trk:SetPoint("TOPLEFT", 24, -336)
  u.Text(76, -340, "Loot-Tracker: was im Raid droppt, gleich für die Session anbieten", "GameFontHighlightSmall")
  u.trk:SetScript("OnClick", function() local L = NL.LootCfg(); L.trk = (L.trk == false); NL.RefreshLootWin() end)
  u.endQ = FlatButton(w, "Episch", 70, 20)
  u.endQ:SetPoint("TOPLEFT", 24, -360)
  u.Text(102, -364, "ab dieser Qualität: Loot-Tracker und Prüfung beim Session-Ende", "GameFontHighlightSmall")
  u.endQ:SetScript("OnClick", function()
    local L = NL.LootCfg()
    local q = NL.TrackQ() + 1
    if q > 5 then q = 2 end
    L.endQ = q
    NL.RefreshLootWin()
  end)
  -- 0.56.18: Zeit zum Antworten (fuer Sessions, die man selbst leitet)
  u.vt = FlatButton(w, "90 Sek.", 90, 20)
  u.vt:SetPoint("TOPLEFT", 24, -384)
  u.vt.active = true
  u.Text(122, -388, "Zeit zum Antworten auf ein Item (anhalten: Knopf „Zeit anhalten“)", "GameFontHighlightSmall")
  u.vt:SetScript("OnClick", function()
    local cur, entries = NL.VoteTime(), {}
    for _, v in ipairs(NL.VOTE_TIMES) do entries[#entries + 1] = { text = NL.VoteTimeText(v), value = v, active = cur == v } end
    NL.Dropdown(u.vt, entries, function(v) NL.SetVoteTime(v) end)
  end)
  u.vt:Tip("ANCHOR_TOP", function() return "Zeit zum Antworten", "So lange können alle Bedarf melden (BiS, Upgrade ...), danach passt, wer nicht geantwortet hat. Gilt für Sessions, die du leitest - ab dem nächsten Item. Auch: /nex zeit 120" end)
  u.Text(14, -418, "Item-Regeln - dieses Item geht immer an ... (vor der Qualität):")
  u.item = u.Box(220, "Item-Name oder Shift-Klick aufs Item")
  u.item:SetPoint("TOPLEFT", 24, -438)
  u.arrow = NL.Label(w, "GameFontHighlight", "->", "LEFT", u.item, "RIGHT", 5, 0)
  u.to = u.Box(140, "Spieler / Entzauberer")
  u.to:SetPoint("LEFT", u.item, "RIGHT", 24, 0)
  u.toPick = FlatButton(w, "v", 22, 22)
  u.toPick:SetPoint("LEFT", u.to, "RIGHT", 2, 0)
  u.toPick:SetScript("OnClick", function()
    NL.PickPlayer(u.toPick, function(n) u.to:SetText((n == "DE") and T("Entzauberer") or (n or "")); u.to.Upd() end, false, true)
  end)
  u.add = FlatButton(w, "Hinzufügen", 86, 22)
  u.add:SetPoint("LEFT", u.toPick, "RIGHT", 6, 0)
  u.add.active = true
  u.add:Paint()
  u.add:SetScript("OnClick", function() NL.AddLootRule(u.item:GetText(), u.to:GetText()) end)
  u.to.enter = function() NL.AddLootRule(u.item:GetText(), u.to:GetText()) end
  u.item.enter = function() u.to:SetFocus() end

  u.sc = ScrollArea(w)
  u.sc:SetPoint("TOPLEFT", 14, -468)
  u.sc:SetPoint("BOTTOMRIGHT", -32, 76)
  u.content = CreateFrame("Frame", nil, u.sc)
  u.content:SetSize(506, 10)
  u.sc:SetScrollChild(u.content)
  u.empty = NL.Label(u.content, "GameFontDisableSmall", "Noch keine Regeln. Beispiel: „Splitter des Nichts“ -> Entzauberer", "TOPLEFT", 6, -4)
  u.ruleRows, u.asked = {}, {}
  function u.Row(i)
    if u.ruleRows[i] then return u.ruleRows[i] end
    local r = CreateFrame("Frame", nil, u.content, "BackdropTemplate")
    r:SetSize(506, 22)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
    r:SetBackdrop({ bgFile = WHITE })
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 6, 0)
    r.text:SetWidth(470)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.del = FlatButton(r, "X", 20, 18)
    r.del:SetPoint("RIGHT", -4, 0)
    r.del:SetScript("OnClick", function()
      local L = NL.LootCfg()
      for k, x in ipairs(L.rules) do if x == r.rule then table.remove(L.rules, k) break end end
      NL.RefreshLootWin()
    end)
    u.ruleRows[i] = r
    return r
  end
  u.hint = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  u.hint:SetPoint("BOTTOMLEFT", 14, 30)
  u.hint:SetWidth(530)
  u.hint:SetJustifyH("LEFT")
  NL.SetT(u.hint, "Verteilt wird nur als Plündermeister (allein zum Ausprobieren auch so). Grüne direkt an Spieler: Plündermeister-"
    .. "Schwelle auf „Grün“ stellen. Geht es nicht direkt, landet das Item bei dir und die Übergabe wird vorgemerkt.")
  u.err = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.err:SetPoint("BOTTOMLEFT", 14, 12)
  u.err:SetWidth(530)
  u.err:SetJustifyH("LEFT")

  function NL.AddLootRule(itemText, toText)
    local raw = tostring(itemText or "")
    local id = tonumber(raw:match("item:(%d+)"))
    local name = raw:match("|h%[(.-)%]|h") or (raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    name = strtrim(name or "")
    if name == "" and not id then
      u.err:SetText(T("|cffff6060Item fehlt: Namen eintippen oder das Item mit Shift-Klick einfügen.|r"))
      return
    end
    if not id then
      local _, l = GetInfo(name)
      id = l and tonumber(l:match("item:(%d+)"))
    end
    if name == "" then name = GetInfo(id) or ("Item " .. id) end
    local to = strtrim(tostring(toText or ""))
    if to == "" then u.err:SetText(T("|cffff6060Spieler fehlt.|r")) return end
    if strlower(to) == "entzauberer" or strlower(to) == "de" or strlower(to) == strlower(T("Entzauberer")) then
      to = "DE"
    else
      local n, err = ResolveName(to)
      if not n then u.err:SetText("|cffff6060" .. err .. "|r") return end
      to = n
    end
    local L = NL.LootCfg()
    for i = #L.rules, 1, -1 do
      local r = L.rules[i]
      if (id and r.id == id) or strlower(r.item or "") == strlower(name) then table.remove(L.rules, i) end
    end
    L.rules[#L.rules + 1] = { item = name, id = id, to = to }
    u.item:SetText("")
    u.to:SetText("")
    u.item:ClearFocus()
    u.to:ClearFocus()
    u.err:SetText("")
    NL.RefreshLootWin()
  end

  function NL.RefreshLootWin()
    if NL.RefreshOptions then NL.RefreshOptions() end -- (0.28: die wichtigsten Schalter stehen auch in den Optionen)
    if not w:IsShown() then return end
    local L = NL.LootCfg()
    u.on:SetLabel(L.on and "NexLoot: an" or "NexLoot: aus")
    u.on:SetActive(L.on == true)
    u.status:SetText(NL.LootStatus())
    u.setML:SetLabel((L.setML ~= false) and "an" or "aus")
    u.setML:SetActive(L.setML ~= false)
    local want = NL.WantThreshold()
    u.setMLText:SetText(want and T("Als Gruppenleiter: mich zum Plündermeister machen und die Schwelle auf %s setzen", NL.QLabel(want))
      or T("Als Gruppenleiter: mich zum Plündermeister machen (alles auf „nichts“: keine Schwelle nötig)"))
    for _, r in ipairs(u.rows) do
      local a = NL.QAction(r.q)
      for _, x in ipairs(NL.LOOT_ACTIONS) do if x[1] == a then r.btn:SetLabel(x[2]) end end
      r.btn:SetActive(a ~= "none")
      r.name:SetShown(a == "player")
      r.pick:SetShown(a == "player")
      if not r.name.focus then r.name:SetText(L.qto[r.q] or "") end
      r.name.Upd()
    end
    if not u.de.focus then u.de:SetText(L.de or "") end
    u.de.Upd()
    local su = NL.SetupDE and NL.SetupDE() -- 0.61.0
    local cur, fromSetup = NL.DEInfo()
    if su and fromSetup then u.deSu:SetText("|cff4ce666" .. T("Heute laut Raid-Setup: %s", ColorName(cur)) .. "|r")
    elseif su then u.deSu:SetText("|cff8a8a8a" .. T("Raid-Setup: %s (du hast selbst einen eingestellt)", su) .. "|r")
    else u.deSu:SetText("") end
    u.deAuto:SetLabel(L.deAuto and "an" or "aus")
    u.deAuto:SetActive(L.deAuto == true)
    u.deEnd:SetLabel(L.deEnd and "an" or "aus")
    u.deEnd:SetActive(L.deEnd == true)
    u.trk:SetLabel(NL.TrackOn() and "an" or "aus")
    u.trk:SetActive(NL.TrackOn())
    u.endQ:SetLabel(NL.QLabel(NL.TrackQ()))
    u.vt:SetLabel(NL.VoteTimeText(NL.VoteTime())) -- 0.56.18
    for i, r in ipairs(L.rules) do
      local row = u.Row(i)
      row.rule = r
      local link = r.id and select(2, GetInfo(r.id))
      if r.id and not link and not u.asked[r.id] and Item and Item.CreateFromItemID then
        u.asked[r.id] = true
        Item:CreateFromItemID(r.id):ContinueOnItemLoad(function() NL.RefreshLootWin() end)
      end
      local de = NL.DEName()
      local to = (r.to == "DE") and (T("Entzauberer") .. (de and (" (" .. ColorName(de) .. ")") or T(" |cffff6060(keiner eingestellt)|r")))
        or ColorName(r.to)
      row.text:SetText(format("%s  ->  %s", link or ("|cffffffff" .. (r.item or "?") .. "|r"), to))
      Stripe(row, i)
      row:Show()
    end
    for i = #L.rules + 1, #u.ruleRows do u.ruleRows[i]:Hide() end
    u.content:SetHeight(math.max(10, #L.rules * 22))
    u.empty:SetShown(#L.rules == 0)
  end
  w:SetScript("OnShow", function()
    if not NL.LootRights() then w:Hide() return end
    u.err:SetText("")
    NL.RefreshLootWin()
  end)
  -- Shift-Klick auf ein Item (Tasche, Beute, Chat) fuegt es ins Feld "Item" ein
  function NL.LootLinkInsert(link)
    if link and w:IsShown() and u.item.focus and tostring(link):find("item:", 1, true) then
      u.item:SetText(link)
      u.item.Upd()
    end
  end
  NL.OnInsertLink(function(link) NL.LootLinkInsert(link) end) -- (0.56.6: Taschen, Beute und Chat - auch in WoW Forever)

end

-- 0.53: Raid-Frage "NexLoot für diesen Raid verwenden?" - eigenes Fenster (die Ja/Nein-Abfrage brauchen andere
-- gleichzeitig). Escape schliesst es nicht, nur Ja, Nein oder das X (zaehlt wie Nein).
do
  local w = Window("NexLootRaidAskFrame", 440, 200, "NexLoot - Raid")
  for i = #UISpecialFrames, 1, -1 do
    if UISpecialFrames[i] == "NexLootRaidAskFrame" then table.remove(UISpecialFrames, i) end
  end
  w:SetPoint("TOP", 0, -140)
  w:SetFrameStrata("FULLSCREEN_DIALOG")
  local txt = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  txt:SetPoint("TOPLEFT", 16, -44)
  txt:SetWidth(408)
  txt:SetJustifyH("LEFT")
  local note = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  note:SetPoint("BOTTOMLEFT", 16, 46)
  note:SetWidth(408)
  note:SetJustifyH("LEFT")
  local yes = FlatButton(w, "Ja, NexLoot verwenden", 170, 26)
  yes:SetPoint("BOTTOMRIGHT", -16, 12)
  yes.active = true
  yes:Paint()
  local no = FlatButton(w, "Nein", 100, 26)
  no:SetPoint("RIGHT", yes, "LEFT", -8, 0)
  local cur -- { key, mode, leader } der offenen Frage
  local function Done(answer)
    local c = cur
    cur = nil
    if w:IsShown() then w:Hide() end
    if c then NL.RaidAnswer(answer, c.key, c.mode, c.leader) end
  end
  yes:SetScript("OnClick", function() Done(true) end)
  no:SetScript("OnClick", function() Done(false) end)
  w:SetScript("OnHide", function() if cur then Done(false) end end) -- das X: wie Nein
  function NL.RaidAskHide() -- ohne Antwort (Instanz oder Gruppe verlassen ...)
    cur = nil
    if w:IsShown() then w:Hide() end
  end
  function NL.RaidAskShow(key, iname, mode, leader)
    local L, want = NL.LootCfg(), NL.WantThreshold()
    local lines = { "|cffffd100" .. ((iname and iname ~= "") and iname or "Raid") .. "|r" }
    if mode == "ml" then lines[#lines + 1] = T("Du bist Plündermeister.") end
    lines[#lines + 1] = T("NexLoot für diesen Raid verwenden?")
    lines[#lines + 1] = ""
    local ja
    if mode == "help" then
      lines[#lines + 1] = T("Raidleiter ist %s - den Plündermeister kann nur er einstellen.", ColorName(leader or "?"))
      ja = T("Auto-Loot an. Sobald dich %s zum Plündermeister macht%s, verteilt NexLoot nach deinen Loot-Einstellungen.",
        ColorName(leader or "?"), want and T(" (Schwelle %s)", NL.QLabel(want)) or "")
    elseif mode == "ml" then
      ja = T("Auto-Loot an - NexLoot verteilt nach deinen Loot-Einstellungen.")
    elseif L.setML == false then
      ja = T("Auto-Loot an. Plündermeister und Schwelle stellst du selbst ein (so in deinen Loot-Einstellungen).")
    elseif not want then
      ja = T("Auto-Loot an. Alle Qualitäten stehen auf „nichts“ - Plündermeister und Schwelle bleiben, wie sie sind.")
    else
      ja = T("Auto-Loot an, du wirst Plündermeister und die Schwelle kommt auf %s - wie in deinen Loot-Einstellungen.",
        NL.QLabel(want))
      local ml = NL.MLName()
      if ml and ml ~= ME then ja = ja .. " " .. T("(Plündermeister ist gerade %s.)", ColorName(ml)) end
    end
    lines[#lines + 1] = T("|cff55ff55Ja:|r %s", ja)
    lines[#lines + 1] = T("|cffff8080Nein:|r Es bleibt alles, wie es ist.")
    txt:SetText(table.concat(lines, "\n"))
    note:SetText(T("Auto-Loot gilt bis zum Ende der Gruppe. Nicht mehr fragen: Loot-Einstellungen (/nex loot)."))
    w:SetHeight(math.max(180, (txt:GetStringHeight() or 100) + 118))
    local again = w:IsShown() and cur ~= nil
    cur = { key = key, mode = mode, leader = leader }
    if not again then
      w:Show()
      if w.Raise then w:Raise() end
      if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPEN) end
    end
  end
  NL.raidAskWin, NL.raidAskYes, NL.raidAskNo, NL.raidAskText = w, yes, no, txt
end
