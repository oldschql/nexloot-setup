-- NexLoot: Abstimmungs-Fenster
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, select, math, table, format, strtrim = pairs, ipairs, type, tostring, select, math, table, format, strtrim

---------------------------------------------------------------
-- UI: Abstimmungs-Fenster (jeder sieht nur die Items und seine eigene Wahl)
---------------------------------------------------------------
VOTE_W, VOTE_ROW_H = 640, 78
vote = Window("NexLootVoteFrame", VOTE_W, 200, "NexLoot - Bedarf melden")
vote:SetPoint("CENTER", 0, 120)

-- 0.28: Restzeit oben in der Kopfzeile, darunter Session/Host links (0.50: ohne Coins)
voteTimer = vote.header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
voteTimer:SetPoint("RIGHT", vote.close, "LEFT", -12, 0)
voteCoins = vote:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
voteCoins:SetPoint("TOPRIGHT", -14, -40)
NL.SetTC(voteCoins, NL.C.dim)
-- 0.56.18: Items, die man nicht tragen kann, sind ausgeblendet - hier einblenden
voteAllBtn = FlatButton(vote, "Alle zeigen", 120, 18)
voteAllBtn:SetPoint("TOPRIGHT", -14, -36)
voteAllBtn:SetScript("OnClick", function()
  NexLootDB.voteAll = not NL.VoteAll() or nil
  RefreshVote()
end)
voteAllBtn.tipKeep = true -- (0.61.2: kurz)
voteAllBtn:Tip("ANCHOR_TOP", function()
  if NL.VoteAwayN() > 0 then -- 0.60.0: auch Items von einem Kill, bei dem man nicht dabei war
    return "Ausgeblendete Items", "Von einem Kill ohne dich oder nicht tragbar. Klick: trotzdem zeigen."
  end
  return "Nicht tragbare Items", "Automatisch „Passen“. Klick: trotzdem zeigen."
end)
voteAllBtn:Hide()
voteHost = vote:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
voteHost:SetPoint("TOPLEFT", 14, -40)
voteHost:SetWidth(VOTE_W - 200)
voteHost:SetJustifyH("LEFT")
voteHost:SetWordWrap(false)
NL.SetTC(voteHost, NL.C.dim)

-- Countdown-Balken unter der Kopfzeile
timerTrack = NL.Tint(vote:CreateTexture(nil, "BACKGROUND"), NL.C.line)
timerTrack:SetPoint("TOPLEFT", 14, -58)
timerTrack:SetSize(VOTE_W - 28, 4)
timerBar = vote:CreateTexture(nil, "ARTWORK")
timerBar:SetPoint("TOPLEFT", 14, -58)
timerBar:SetHeight(4)
timerBar:SetColorTexture(1, 0.82, 0, 0.9)
timerBar:Hide()
function UpdateVoteTimer()
  local name = session.name and session.name ~= "" and (session.name .. " · ") or ""
  local hostTxt = session.host and (name .. T("Host: %s", ColorName(session.host))) or ""
  voteHost:SetText(hostTxt)
  local paused = session.pauseLeft -- 0.56.18: angehalten
  local left = paused or (session.deadline and (session.deadline - GetTime()))
  if not left or #VoteItems() == 0 then
    timerBar:Hide()
    voteTimer:SetText("")
    return
  end
  left = math.max(0, left)
  local total = (session.vt and session.vt > 0 and session.vt) or ((VOTE_TIMEOUT > 0) and VOTE_TIMEOUT or 90)
  timerBar:SetWidth(math.max(1, (VOTE_W - 28) * math.min(1, left / total)))
  if paused then timerBar:SetColorTexture(0.6, 0.6, 0.62, 0.9)
  elseif left <= 15 then timerBar:SetColorTexture(1, 0.3, 0.3, 0.9) else timerBar:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1) end
  timerBar:Show()
  if paused then voteTimer:SetText(T("|cffb0b0b8angehalten · noch %d Sek.|r", math.ceil(left)))
  else voteTimer:SetText((left > 0) and T("|cffffd100noch %d Sek.|r", math.ceil(left)) or T("|cffff6060Zeit abgelaufen|r")) end
end
timerAcc = 0
vote:SetScript("OnUpdate", function(_, elapsed)
  timerAcc = timerAcc + elapsed
  if timerAcc >= 0.2 then
    timerAcc = 0
    UpdateVoteTimer()
  end
end)

voteScroll = ScrollArea(vote, 4)
voteScroll:SetPoint("TOPLEFT", 12, -70)
voteScroll:SetPoint("BOTTOMRIGHT", -24, 48)
voteScroll.step = VOTE_ROW_H
voteContent = CreateFrame("Frame", nil, voteScroll)
voteContent:SetSize(VOTE_W - 36, 10)
voteScroll:SetScrollChild(voteContent)

voteFoot = CreateFrame("Frame", nil, vote)
voteFoot:SetPoint("BOTTOMLEFT", 12, 8)
voteFoot:SetPoint("BOTTOMRIGHT", -12, 8)
voteFoot:SetHeight(32)
voteFoot.line = NL.Tint(vote:CreateTexture(nil, "ARTWORK"), NL.C.line)
voteFoot.line:SetPoint("BOTTOMLEFT", 12, 44)
voteFoot.line:SetPoint("BOTTOMRIGHT", -12, 44)
voteFoot.line:SetHeight(1)
voteStatus = voteFoot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
voteStatus:SetPoint("LEFT", 2, 0)
voteStatus:SetWidth(VOTE_W - 170)
voteStatus:SetJustifyH("LEFT")
voteStatus:SetWordWrap(false)
endVoteBtn = FlatButton(voteFoot, "Antworten beenden", 140, 26)
endVoteBtn:SetPoint("RIGHT", 0, 0)
endVoteBtn:SetScript("OnClick", function() HostEndVoting() end)
-- 0.56.18: Zeit anhalten / weiterlaufen lassen (Host und Raidleiter)
votePauseBtn = FlatButton(voteFoot, "Zeit anhalten", 116, 26)
votePauseBtn:SetScript("OnClick", function() NL.VotePause() end)
votePauseBtn:Tip("ANCHOR_TOP", function()
  if session.pauseLeft then return "Weiter", "Die Zeit zum Antworten läuft weiter - bei allen im Raid." end
  return "Zeit anhalten", "Die Zeit zum Antworten bleibt stehen, bis du auf „Weiter“ klickst - bei allen im Raid (z. B. für eine Erklärung)."
end)
votePauseBtn:Hide()

-- 0.56.18: Kann ich dieses Item tragen oder benutzen? Das entscheidet das Spiel selbst: rote Schrift im Tooltip
-- (Ruestungs- oder Waffenart, "Klassen: ...", Beruf, Ruf, schon bekannt ...) = nein. So gelten genau die Regeln von
-- WoW Forever (z. B. Schurken mit Aexten). true = ja, false = nein, nil = noch nicht bekannt (Item nicht geladen) - dann zeigen.
local tipLink = setfenv(function(link)
  local data = C_TooltipInfo.GetHyperlink(link) -- (wie NL.SlotTradeLeft: ueber _G aufrufen, kein Tail-Call)
  return data
end, _G)
local function Red(r, g, b) return (r and g and b and r > 0.9 and g < 0.3 and b < 0.3) and true or false end
local function RedC(c)
  if type(c) ~= "table" then return false end
  local r, g, b = c.r, c.g, c.b
  if r == nil and c.GetRGB then r, g, b = c:GetRGB() end
  return Red(r, g, b)
end
NL.wearCache = {}
local function WearCheck(link)
  local res
  local ok, data = false, nil
  if C_TooltipInfo and C_TooltipInfo.GetHyperlink then ok, data = pcall(tipLink, link) end
  local colors = false
  if ok and type(data) == "table" and type(data.lines) == "table" and #data.lines > 1 then
    res = true
    for _, l in ipairs(data.lines) do
      if type(l.leftColor) == "table" or type(l.rightColor) == "table" then colors = true end
      if RedC(l.leftColor) or RedC(l.rightColor) then res = false break end
    end
    if not colors then res = nil end -- (keine Farben in den Daten: unten das Tooltip selbst lesen)
  end
  if res == nil and CreateFrame then -- (aeltere Clients oder ohne Farben: verstecktes Tooltip lesen)
    if not NL.scanTip then NL.scanTip = CreateFrame("GameTooltip", "NexLootScanTip", nil, "GameTooltipTemplate") end
    local tip = NL.scanTip
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    tip:ClearLines()
    tip:SetHyperlink(link)
    local n = tip:NumLines() or 0
    if n > 1 then
      res = true
      for i = 1, n do
        for _, side in ipairs({ "Left", "Right" }) do
          local fs = _G["NexLootScanTip" .. "Text" .. side .. i]
          if fs and fs:IsShown() and (fs:GetText() or "") ~= "" and Red(fs:GetTextColor()) then res = false end
        end
      end
    end
    tip:Hide()
  end
  return res
end
function NL.CanWear(itemID)
  if not itemID then return nil end
  local c = NL.wearCache[itemID]
  if c ~= nil then return c end
  local _, link = GetInfo(itemID)
  if not link then return nil end
  local ok, res = pcall(WearCheck, link) -- (geht beim Lesen etwas schief, z. B. "Secret Values": zeigen)
  if not ok then return nil end
  if res ~= nil then NL.wearCache[itemID] = res end
  return res
end
-- alle zeigen (auch, was man nicht tragen kann)? Merkt sich NexLoot.
function NL.VoteAll() return NexLootDB and NexLootDB.voteAll == true end
-- fuer ein Item, das man nicht tragen kann: einmal automatisch "Passen" (mit Notiz), damit niemand darauf wartet
NL.autoPassN = 0
function NL.AutoPass(idx, it)
  if TEST.on or not it or it.autoPass or it.state ~= "vote" or it.responses[ME] then return end
  it.autoPass = true
  it.autoNote = NL.CleanNote(T("kann ich nicht tragen"), NL.VOTE_NOTE_MAX) -- 0.60.2: (nicht ins Notizfeld, siehe NL.OwnNote)
  NL.SendResp(idx, "PASS", it.autoNote)
  NL.autoPassN = NL.autoPassN + 1
  if not NL.autoPassSay then
    NL.autoPassSay = true
    C_Timer.After(1.5, function()
      NL.autoPassSay = nil
      local n = NL.autoPassN
      NL.autoPassN = 0
      if n > 0 then
        say(T("%d Item(s) in der Session kannst du nicht tragen oder benutzen - dafür automatisch „Passen“. Im Abstimmungsfenster blendet „Alle zeigen“ sie ein.", n))
      end
    end)
  end
end
-- welche offenen Items zeige ich? (zeigen, ausgeblendet, noch nicht geladen); fuer ausgeblendete automatisch "Passen"
-- 0.60.0: Items von einem Kill, bei dem ich nicht dabei war: ausgeblendet, unter „Alle zeigen“ nur zum Ansehen (ohne
-- Antwort). 4. Wert: wie viele das sind.
function NL.VoteLists()
  local shown, hidden, unknown, away = {}, {}, 0, 0
  for _, idx in ipairs(VoteItems()) do
    local it = session.items[idx]
    if NL.IsAway(it, ME) then
      away = away + 1
      hidden[#hidden + 1] = idx
      if NL.VoteAll() then shown[#shown + 1] = idx end
    else
      local w = TEST.on or NL.CanWear(it.id)
      if w == nil then unknown = unknown + 1 end
      if w == false then
        hidden[#hidden + 1] = idx
        NL.AutoPass(idx, it)
        if NL.VoteAll() then shown[#shown + 1] = idx end
      else
        shown[#shown + 1] = idx
      end
    end
  end
  return shown, hidden, unknown, away
end
function NL.VoteAwayN()
  local n = 0
  for _, idx in ipairs(VoteItems()) do if NL.IsAway(session.items[idx], ME) then n = n + 1 end end
  return n
end
-- neues Item: Fenster nur aufmachen, wenn etwas fuer mich dabei ist (Items erst laden lassen - hoechstens 3 Sek.)
function NL.VoteAutoShow()
  if NL.voteAutoWait then return end
  local shown, _, unknown, away = NL.VoteLists()
  if unknown > 0 and (NL.voteAutoTries or 0) < 6 then
    NL.voteAutoTries = (NL.voteAutoTries or 0) + 1
    NL.voteAutoWait = true
    for _, idx in ipairs(VoteItems()) do
      local it = session.items[idx]
      if it and not it.requested and Item and Item.CreateFromItemID then
        it.requested = true
        Item:CreateFromItemID(it.id):ContinueOnItemLoad(function() RefreshVote(); Refresh() end)
      end
    end
    C_Timer.After(0.5, function() NL.voteAutoWait = nil; NL.VoteAutoShow() end)
    return
  end
  NL.voteAutoTries = 0
  if #shown - (NL.VoteAll() and away or 0) > 0 or session.host == ME then -- (der Host bekommt es immer: Antworten beenden, Zeit anhalten; 0.60.0: nicht beim Kill: nicht von selbst)
    if NexLootVoteFrame:IsShown() then RefreshVote() else NexLootVoteFrame:Show() end
  end
end

voteRows = {}
-- 0.23: Notiz und getragene Items (gleicher Platz) gehen mit der Stimme mit
NL.SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
  INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
  INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16, 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18, 16 }, INVTYPE_RANGEDRIGHT = { 18, 16 },
  INVTYPE_THROWN = { 18, 16 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 } }
NL.RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
-- 0.56.18: Set-Tokens haben im Spiel keinen Platz ("nicht anlegbar"). Zu welchem Platz sie gehoeren:
-- WoW Forever Tier 1, "Corrupted ... of the Warden / Sentinel / Harbinger" (je drei IDs hintereinander)
NL.TOKEN_LOC = {}
for _, t in ipairs({ { 279024, "INVTYPE_CHEST" }, { 279028, "INVTYPE_SHOULDER" }, { 279031, "INVTYPE_HEAD" },
  { 279034, "INVTYPE_HAND" }, { 279037, "INVTYPE_LEGS" }, { 279040, "INVTYPE_FEET" } }) do
  for i = 0, 2 do NL.TOKEN_LOC[t[1] + i] = t[2] end
end
-- Spaetere Tokens am Namen erkennen (Englisch und Deutsch) - nur bei Items, die man nicht anlegen kann und die unter
-- "Verschiedenes" stehen (so sehen Set-Tokens aus). Handschuhe vor Stiefeln pruefen ("Handschuhe" enthaelt "schuhe").
NL.TOKEN_WORDS = {
  { "INVTYPE_HAND", { "glove", "gauntlet", "handguard", "handschuh", "stulpen" } },
  { "INVTYPE_HEAD", { "helm", "crown", "circlet", "kopf", "krone", "haube" } },
  { "INVTYPE_SHOULDER", { "pauldron", "shoulder", "spaulder", "mantle", "schulter" } },
  { "INVTYPE_CHEST", { "chestguard", "chestpiece", "chestplate", "breastplate", "brust", "harnisch" } },
  { "INVTYPE_LEGS", { "legging", "legplate", "legguard", "pants", "trousers", "beinsch", "beinpl", "beinkl", "beinling", "gamasche", "hose" } },
  { "INVTYPE_FEET", { "boots", "sabaton", "treads", "stiefel", "sandale", "schuhe" } },
  { "INVTYPE_WAIST", { "belt", "girdle", "waist", "gürtel", "gurt" } },
  { "INVTYPE_WRIST", { "bracer", "wrist", "armschiene", "armband", "armbänder" } },
}
NL.TOKEN_NOEQUIP = { [""] = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true }
function NL.TokenLoc(itemID)
  itemID = tonumber(itemID)
  if not itemID then return nil end
  if NL.TOKEN_LOC[itemID] then return NL.TOKEN_LOC[itemID] end
  local name, _, _, _, _, _, _, _, loc, _, _, classID = GetInfo(itemID)
  if type(name) ~= "string" or classID ~= 15 or not NL.TOKEN_NOEQUIP[loc or ""] then return nil end
  local n = name:lower()
  for _, w in ipairs(NL.TOKEN_WORDS) do
    for _, k in ipairs(w[2]) do
      if n:find(k, 1, true) then return w[1] end
    end
  end
  return nil
end
function NL.EquipFor(itemID)
  local loc
  if C_Item and C_Item.GetItemInfoInstant then loc = select(4, C_Item.GetItemInfoInstant(itemID))
  elseif GetItemInfoInstant then loc = select(4, GetItemInfoInstant(itemID)) end
  if not loc or loc == "" then loc = select(9, GetInfo(itemID)) end
  if not (loc and NL.SLOTS[loc]) then loc = NL.TokenLoc(itemID) or loc end -- 0.56.18: Set-Token -> sein Platz
  local slots = loc and NL.SLOTS[loc]
  if not slots or not GetInventoryItemID then return "" end
  local ids = {}
  for _, slot in ipairs(slots) do
    local id = GetInventoryItemID("player", slot)
    if id then
      ids[#ids + 1] = tostring(id)
      if NL.RANGED[loc] then break end -- Fernkampf: das erste, was da ist
    end
  end
  return table.concat(ids, "/")
end
-- 0.60.2: Notiz zur Antwort (Bedarf melden): bis 60 Zeichen (vorher 30 Bytes - mit Umlauten noch weniger)
NL.VOTE_NOTE_MAX = 60
-- hoechstens n Zeichen (UTF-8)
function NL.Utf8CutChars(s, n)
  local cnt = 0
  for pos in s:gmatch("()[%z\1-\127\192-\255][\128-\191]*") do
    cnt = cnt + 1
    if cnt > n then return s:sub(1, pos - 1) end
  end
  return s
end
-- max (0.60.2): Zeichen statt 30 Bytes (Notiz zur Antwort; hoechstens 150 Bytes, damit jede Nachricht unter 255 bleibt)
function NL.CleanNote(t, max)
  t = tostring(t or ""):gsub("[,;:|\t\n\r]", " "):gsub("%s+", " ")
  t = strtrim(t)
  if max then
    t = strtrim(NL.Utf8Cut(NL.Utf8CutChars(t, max), 150))
  elseif #t > 30 then t = t:sub(1, 30):gsub("[\192-\255][\128-\191]*$", "") end
  return t
end
-- 0.60.2: meine Notiz zu einem Item - ohne die automatische („kann ich nicht tragen“), die gehoert nur zum automatischen Passen
function NL.OwnNote(it)
  local n = (it and it.notes and it.notes[ME]) or ""
  if it and it.autoNote and n == it.autoNote then return "" end
  return n
end
function NL.MergeExtra(cur, it, override) -- 0.23: Notizen / getragene Items aus einem Snapshot uebernehmen
  for _, k in ipairs({ "equip", "notes" }) do
    for n, v in pairs(it[k] or {}) do
      cur[k] = cur[k] or {}
      if override or cur[k][n] == nil then cur[k][n] = v end
    end
  end
end
function NL.SetExtra(it, who, equip, note)
  it.equip, it.notes = it.equip or {}, it.notes or {}
  it.equip[who] = (type(equip) == "string" and equip:match("^%d[%d/]*$")) and equip or nil
  note = NL.CleanNote(note, NL.VOTE_NOTE_MAX) -- 0.60.2: bis 60 Zeichen
  it.notes[who] = (note ~= "") and note or nil
end
function NL.SendResp(idx, key, note)
  local it = session.items[idx]
  if not it then return end
  note = NL.CleanNote(note, NL.VOTE_NOTE_MAX) -- 0.60.2: bis 60 Zeichen
  if key ~= "PASS" and it.autoNote and note == it.autoNote then note = "" end -- 0.60.2: automatische Notiz nicht mitnehmen
  local eq = (key ~= "PASS") and NL.EquipFor(it.id) or "" -- (bei "Passen" interessiert nicht, was man traegt)
  -- 0.54.2: sofort anzeigen - die eigene Nachricht kommt erst ueber den Server zurueck (mit Warteschlange und WoWs
  -- Drossel teils Sekunden spaeter); bis dahin "(wird gesendet ...)"
  if it.state == "vote" and RESP_BY_KEY[key] and not TEST.on and GroupChannel() then
    it.responses[ME] = key
    it.acks[ME] = true
    NL.SetExtra(it, ME, eq, note)
    it.sending = key
    RefreshVote()
  end
  SSendLatest(format("RESP\t%d\t%s\t%s\t%s", idx, key, eq, note), format("RESP\t%d\t", idx))
end
NL.eqAsked = {} -- Items, deren Daten schon angefragt sind (Council: "traegt")

-- 0.50: Erklaerung am Knopf (BiS = "das beste Item fuer mich" ...)
function NL.DescTip(b, r)
  b:SetScript("OnEnter", function(self)
    self.hover = true
    self:Paint()
    if r.desc then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(T(r.label))
      GameTooltip:AddLine(T(r.desc), 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self) self.hover = false; self:Paint(); GameTooltip:Hide() end)
end
function CreateVoteRow(i)
  local row = CreateFrame("Frame", nil, voteContent, "BackdropTemplate")
  row:SetSize(VOTE_W - 36, VOTE_ROW_H - 6)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * VOTE_ROW_H)
  row:SetBackdrop(FLAT)
  NL.Skin(row, NL.C.box, 1, NL.C.line)

  row.iconBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
  row.iconBtn:SetSize(44, 44)
  row.iconBtn:SetPoint("TOPLEFT", 8, -8)
  row.iconBtn:SetBackdrop(FLAT)
  row.iconBtn:SetBackdropColor(0.06, 0.055, 0.08, 1)
  row.icon = row.iconBtn:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("TOPLEFT", 2, -2)
  row.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.iconBtn:SetScript("OnEnter", function(self) ItemTooltip(self, row.itemID) end)
  row.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.title:SetPoint("TOPLEFT", 62, -9)
  row.title:SetWidth(VOTE_W - 120)
  row.title:SetJustifyH("LEFT")
  row.title:SetWordWrap(false)
  -- 0.60: steht das Item auf deiner Wunschliste (und hast du es noch nicht)? Oben rechts in Blau, mit deiner Notiz, dazu ein
  -- blauer Balken links an der Zeile
  row.wish = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.wish:SetPoint("TOPRIGHT", -10, -8) -- (ueber dem Notizfeld, das bei -22 beginnt)
  row.wish:SetJustifyH("RIGHT")
  row.wish:SetWordWrap(false)
  row.wish:SetTextColor(0.55, 0.76, 1)
  row.wishBar = row:CreateTexture(nil, "ARTWORK")
  row.wishBar:SetColorTexture(0.55, 0.76, 1, 1)
  row.wishBar:SetPoint("TOPLEFT", 1, -1)
  row.wishBar:SetPoint("BOTTOMLEFT", 1, 1)
  row.wishBar:SetWidth(4)
  row.wishBar:Hide()

  row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.status:SetPoint("TOPLEFT", 62, -27)
  row.status:SetJustifyH("LEFT")
  row.status:SetWidth(346)
  row.status:SetWordWrap(false)
  -- 0.23: Notiz (geht mit der Stimme mit; nachtraeglich geaendert: Enter)
  row.note = NL.EditBox(row, 176, 20, "GameFontHighlightSmall", NL.VOTE_NOTE_MAX) -- 0.60.2: 60 statt 30 Zeichen
  row.note:SetPoint("TOPLEFT", 414, -22)
  row.notePh = NL.Label(row.note, "GameFontDisableSmall", "Notiz (optional), z. B. 2er-Set", "LEFT", 6, 0)
  function row.NoteUpd()
    row.notePh:SetShown((row.note:GetText() or "") == "" and not row.note:HasFocus())
  end
  function row.NoteSend()
    local it = session.items[row.idx or 0]
    local mine = it and it.responses[ME]
    if it and it.state == "vote" and mine and NL.CleanNote(row.note:GetText(), NL.VOTE_NOTE_MAX) ~= NL.OwnNote(it) then
      NL.SendResp(row.idx, mine, row.note:GetText())
    end
  end
  row.note:SetScript("OnEditFocusGained", function() row.NoteUpd() end)
  row.note:SetScript("OnEditFocusLost", function() row.NoteUpd(); row.NoteSend() end)
  row.note:SetScript("OnTextChanged", function() row.NoteUpd() end)
  row.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  row.buttons = {}
  for n, r in ipairs(RESPONSES) do
    local b = FlatButton(row, r.label, 86, 24, "GameFontHighlight")
    b:SetPoint("TOPLEFT", 62 + (n - 1) * 90, -44)
    b.key, b.tint = r.key, r.color -- 0.28: in der Farbe der Stufe, die gewaehlte ausgefuellt
    b:SetScript("OnClick", function() NL.SendResp(row.idx, r.key, row.note:GetText()) end)
    NL.DescTip(b, r)
    row.buttons[n] = b
  end
  voteRows[i] = row
  return row
end

function RefreshVote()
  if not NexLootDB then return end
  vote.title:SetText(TEST.on and T("NexLoot - Bedarf melden |cffff6060(TEST)|r") or T("NexLoot - Bedarf melden"))
  voteCoins:SetText("") -- 0.50: keine Nex-Coins mehr
  UpdateVoteTimer()
  local all = VoteItems()
  local list, hidden, _, awayN = NL.VoteLists() -- 0.56.18: nur, was ich tragen oder benutzen kann (sonst automatisch "Passen")
  voteAllBtn:SetShown(#hidden > 0)
  voteAllBtn:SetLabel(NL.VoteAll() and (awayN > 0 and T("Nur für mich") or T("Nur tragbare")) or T("Alle zeigen (%d)", #hidden))
  voteAllBtn:SetActive(NL.VoteAll())
  local members = Roster()
  local isHost = (session.host == ME)
  local myOpen, missingAll = 0, {}
  for i, idx in ipairs(list) do
    local it = session.items[idx]
    local row = voteRows[i] or CreateVoteRow(i)
    row.idx, row.itemID = idx, it.id
    RememberItem(it.id)
    local _, link = GetInfo(it.id)
    local away = NL.IsAway(it, ME) -- 0.60.0: beim Kill nicht dabei - nur zum Ansehen
    row.title:SetText((link or T("Item %d wird geladen ...", it.id))
      .. (away and T("  |cffff6060(beim Kill nicht dabei)|r") or (NL.CanWear(it.id) == false) and T("  |cffff6060(kannst du nicht tragen)|r") or ""))
    row.icon:SetTexture(GetIcon(it.id))
    if not link and not it.requested and Item and Item.CreateFromItemID then
      it.requested = true
      Item:CreateFromItemID(it.id):ContinueOnItemLoad(function() RefreshVote(); Refresh() end)
    end
    local mine = it.responses[ME]
    if row.noteIdx ~= idx then -- neues Item in dieser Zeile: eigene Notiz zeigen
      row.noteIdx = idx
      row.note:SetText(NL.OwnNote(it)) -- 0.60.2: ohne die automatische Notiz
      if row.note:HasFocus() then row.note:ClearFocus() end
    end
    row.NoteUpd()
    local total, done = 0, 0
    for name in pairs(it.acks) do
      if members[name] then
        total = total + 1
        if it.responses[name] then done = done + 1 end
      end
    end
    local r = mine and RESP_BY_KEY[mine]
    local choice = r and (Hex(r.color) .. T(r.label) .. "|r") or T("|cffff6060noch keine Antwort|r")
    if r and it.sending then choice = choice .. " |cff888888" .. T("(wird gesendet …)") .. "|r" end -- 0.54.2
    local pr = NL.PrioOf and NL.PrioOf(ME, it.id) -- 0.50: steht das Item auf deiner Prio-Liste?
    row.status:SetText(T("Deine Wahl: %s      |cff888888Geantwortet: %d/%d|r", choice, done, math.max(total, done)))
    if away then row.status:SetText(T("|cff888888Nur zum Ansehen - du warst beim Kill nicht dabei, handeln kann man es dir nicht.|r")) end
    row.note:SetShown(not away)
    -- 0.60: deutlich - oben rechts „Auf deiner Wunschliste“ (mit Notiz), blauer Balken und Rand
    local wn = pr and NL.PrioNote and NL.PrioNote(ME, it.id) or nil
    local star = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t "
    row.wish:SetText(pr and (star .. ((wn and wn ~= "") and T("Wunschliste: %s", wn) or T("Auf deiner Wunschliste"))) or "")
    local ww = pr and math.min(240, math.floor((tonumber(row.wish:GetStringWidth()) or 150) + 6)) or 0
    row.wish:SetWidth(math.max(1, ww))
    row.wish:SetShown(pr ~= nil)
    row.wishBar:SetShown(pr ~= nil)
    row.title:SetWidth(VOTE_W - 120 - (pr and (ww + 14) or 0))
    NL.SkinFrame(row)
    if pr then row:SetBackdropBorderColor(0.55, 0.76, 1, 1) end
    local bx = 0
    for _, b in ipairs(row.buttons) do
      local rb = RESP_BY_KEY[b.key]
      b.tint = rb.color
      b:SetActive(mine == b.key)
      if not away and (NL.RespOn(b.key) or mine == b.key) then -- 0.56.18: "Extra DMG" nur, wenn eingeschaltet (0.60.0: nicht beim Kill: keine)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 62 + bx * 90, -44)
        b:Show()
        bx = bx + 1
      else
        b:Hide()
      end
    end
    if not mine and not away then myOpen = myOpen + 1 end
    row:Show()
  end
  for _, idx in ipairs(all) do -- (Host: wer fehlt noch - bei allen Items, auch ausgeblendeten)
    for _, n in ipairs(MissingVoters(session.items[idx], members)) do missingAll[n] = true end
  end
  for i = #list + 1, #voteRows do voteRows[i]:Hide() end
  voteContent:SetHeight(math.max(10, #list * VOTE_ROW_H))
  vote:SetHeight(70 + math.min(math.max(#list, 1), 4) * VOTE_ROW_H + 50)

  endVoteBtn:SetShown(isHost and #all > 0)
  local canPause = #all > 0 and NL.CanPauseVote(ME) and NL.VoteTimed() -- 0.56.18
  votePauseBtn:ClearAllPoints()
  if endVoteBtn:IsShown() then votePauseBtn:SetPoint("RIGHT", endVoteBtn, "LEFT", -8, 0) else votePauseBtn:SetPoint("RIGHT", 0, 0) end
  votePauseBtn:SetLabel(session.pauseLeft and T("Weiter") or T("Zeit anhalten"))
  votePauseBtn:SetActive(session.pauseLeft ~= nil)
  votePauseBtn:SetShown(canPause)
  voteStatus:SetWidth(VOTE_W - 170 - (canPause and 124 or 0))
  if #all == 0 then
    voteStatus:SetText(T("Keine offene Abstimmung."))
  elseif isHost then
    local names = {}
    for n in pairs(missingAll) do names[#names + 1] = n end
    table.sort(names)
    if #names == 0 then
      voteStatus:SetText(T("|cff55ff55Alle haben geantwortet.|r"))
    else
      local shown = {}
      for i = 1, math.min(#names, 6) do
        local u = UnitOf(names[i])
        local off = u and UnitIsConnected and not UnitIsConnected(u)
        shown[i] = names[i] .. (off and T(" |cff888888(offline)|r") or "")
      end
      local more = (#names > 6) and format(" +%d", #names - 6) or ""
      voteStatus:SetText(T("Es fehlen noch: %s", table.concat(shown, ", ") .. more))
    end
  elseif #list == 0 and awayN > 0 and awayN == #hidden then -- 0.60.0
    voteStatus:SetText(T("Du warst beim Kill nicht dabei - handeln kann man dir die Items nicht. „Alle zeigen“: trotzdem ansehen."))
  elseif #list == 0 then
    voteStatus:SetText(T("Nichts für dich dabei - für alle Items automatisch „Passen“."))
  elseif myOpen > 0 then
    voteStatus:SetText(T("Bitte für jedes Item eine Antwort wählen."))
  elseif awayN > 0 and awayN == #all then
    voteStatus:SetText(T("Du warst beim Kill nicht dabei - nur zum Ansehen."))
  else
    voteStatus:SetText(T("|cff55ff55Danke!|r Warte auf die anderen Spieler ..."))
  end
end

vote:SetScript("OnShow", RefreshVote)
