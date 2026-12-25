-- NexLoot: Fenster nebeneinander, Auswahllisten, Rechte, Session-Start
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, math, table, format, strtrim, strlower, strfind = pairs, ipairs, type, tostring, tonumber, math, table, format, strtrim, strlower, strfind

---------------------------------------------------------------
-- UI 0.13: Fenster nebeneinander, Auswahllisten, Datenbank-Filter, Rechte, Session-Start
---------------------------------------------------------------
-- Fenster neben ein offenes NexLoot-Fenster legen (statt dahinter) und nach vorne holen.
-- 0.28: Seiten des Hauptfensters (Datenbank, Optionen ...) werden dort geoeffnet; Anker auf einer Seite = Hauptfenster.
function NL.ShowNextTo(win, anchor)
  if win.isPage then NL.ShowPage(win) return end
  if anchor == false then anchor = nil elseif anchor == nil then
    anchor = (NL.main:IsShown() and NL.main) or (NexLootVoteFrame:IsShown() and NexLootVoteFrame) or nil
  end
  if anchor and anchor.isPage then anchor = NL.main end
  if anchor and anchor ~= win and anchor:IsShown() then
    local right, aEff, wEff = anchor:GetRight(), anchor:GetEffectiveScale(), win:GetEffectiveScale()
    local screenW = (UIParent:GetWidth() or 0) * UIParent:GetEffectiveScale()
    win:ClearAllPoints()
    if right and right * aEff + (8 + win:GetWidth()) * wEff <= screenW then
      win:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    else
      win:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -8, 0)
    end
  end
  win:Show()
  if win.Raise then win:Raise() end
end
function NL.Toggle(win, anchor)
  if win:IsShown() then win:Hide() else NL.ShowNextTo(win, anchor) end
end
function NL.ShowDB(tab, anchor)
  if dbf:IsShown() and dbTab == tab then dbf:Hide() return end
  dbTab = tab
  if dbf:IsShown() then RefreshDB(); NL.UpdateMain() else NL.ShowNextTo(dbf, anchor) end
end

-- Auswahlliste (Dropdown): entries = { {text=, value=, active=}, ... }, onPick(value)
do
  local dd = Panel(UIParent, 0.08, 0.08, 0.10, 0.98)
  dd:SetFrameStrata("FULLSCREEN_DIALOG")
  dd:SetSize(200, 100)
  dd:Hide()
  local catch = CreateFrame("Button", nil, UIParent)
  catch:SetAllPoints(UIParent)
  catch:SetFrameStrata("FULLSCREEN")
  catch:Hide()
  local function Close() dd:Hide(); catch:Hide() end
  catch:SetScript("OnClick", Close)
  local sc = ScrollArea(dd)
  sc:SetPoint("TOPLEFT", 4, -4)
  sc:SetPoint("BOTTOMRIGHT", -24, 4)
  local content = CreateFrame("Frame", nil, sc)
  content:SetSize(180, 10)
  sc:SetScrollChild(content)
  local btns = {}
  NL.ddFrame = dd
  function NL.Dropdown(anchor, entries, onPick, opts)
    local w = (opts and opts.width) or math.max(anchor:GetWidth() or 160, 180)
    for i, en in ipairs(entries) do
      local b = btns[i]
      if not b then
        b = FlatButton(content, "", w, 20)
        b.nlk = "item" -- 0.40: im Classic-Look ein Listeneintrag
        b.label:SetWordWrap(false)
        btns[i] = b
      end
      b:SetSize(w, 20)
      b.label:SetWidth(w - 10)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 0, -(i - 1) * 21)
      b:SetLabel(en.text)
      b:SetActive(en.active and true or false)
      b:SetScript("OnClick", function() Close(); onPick(en.value) end)
      b:Show()
    end
    for i = #entries + 1, #btns do btns[i]:Hide() end
    content:SetSize(w, math.max(10, #entries * 21))
    dd:SetSize(w + 30, math.min(#entries, 14) * 21 + 8)
    local top = NL.TopWindow(anchor)
    dd:SetScale(top and top:GetScale() or 1)
    dd:ClearAllPoints()
    if opts and opts.cursor then
      local x, y = GetCursorPosition()
      local es = dd:GetEffectiveScale() or 1
      dd:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / es + 2, y / es - 2)
    elseif opts and opts.right then
      dd:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2) -- 0.36: rechtsbuendig (Knopf am rechten Rand)
    else
      dd:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    end
    catch:Show()
    dd:Show()
    if dd.Raise then dd:Raise() end
  end
end

-- Datenbank-Filter: Freitext (Spieler, Item, Wahl) + Spieler-Auswahl + Session-Auswahl
function NL.MatchName(name, filter)
  if NL.fPlayer and name ~= NL.fPlayer then return false end
  return filter == "" or strfind(strlower(name), filter, 1, true) ~= nil
end
function NL.MatchHist(h, filter)
  if NL.IsCoinKey(h.key) then return false end -- 0.61.2: ohne Coins (Nex-Coins gibt es seit 0.50 nicht mehr)
  if NL.fType == "main" and not NL.MainLoot(h.key) then return false end -- 0.56.18: nur BiS und Upgrade
  if NL.fPlayer and not NL.HistHas(h, NL.fPlayer) and not (h.key == "V" and NL.dv and NL.dv[h]) then return false end
  if NL.fSession and not NL.InSession(h, NL.fSession) then return false end
  if filter == "" or strfind(strlower(h.name), filter, 1, true) then return true end
  for _, n in ipairs(type(h.p) == "table" and h.p or {}) do if strfind(strlower(n), filter, 1, true) then return true end end
  if h.why and (strfind(strlower(h.why), filter, 1, true) or strfind(strlower(NL.DT(h.why)), filter, 1, true)) then return true end
  local iname = GetInfo(h.id)
  if iname and strfind(strlower(iname), filter, 1, true) then return true end
  return strfind(strlower(KeyLabel(h.key)), filter, 1, true) ~= nil or strfind(strlower(KeyText(h.key)), filter, 1, true) ~= nil
end
-- Historie-Zeile fuer Coin-Aenderungen, Verfall und geloeschte Spieler
function NL.CoinHistText(idx, e)
  local d = -(e.cost or 0)
  local amt = (d > 0 and format("|cff55ff55+%d|r", d)) or (d < 0 and format("|cffff6060%d|r", d)) or "0"
  local who = (e.name == "*") and ((e.key == "V") and T("|cffffffffAlle|r") or T("|cffffffffGruppe|r")) or ColorName(e.name)
  local mine = e.key == "CG" and NL.fPlayer and NL.HistHas(e, NL.fPlayer) -- (0.22.2) Spieler-Filter: sein Eintrag
  if mine then who = ColorName(NL.fPlayer) .. T(" |cff888888(Gruppe)|r") end
  local dv = e.key == "V" and NL.fPlayer and NL.dv and NL.dv[e] -- (0.28.1) Spieler-Filter: was ihm abgezogen wurde
  if dv then who = ColorName(NL.fPlayer) end
  local head = format("|cff888888#%d|r  %s  %s", idx, date("%d.%m.%y", e.t), who)
  if dv then
    local loss = dv.before - dv.after
    local la = (loss > 0) and format("|cffff6060-%d|r", loss) or "0"
    if dv.exact then return T("%s  |cffaaaaaaVerfall %s|r  %s Coins  |cff888888(%d -> %d)|r", head, NL.DT(e.why or ""), la, dv.before, dv.after) end
    return T("%s  |cffaaaaaaVerfall %s|r  ca. %s Coins  |cff888888(danach %d)|r", head, NL.DT(e.why or ""), la, dv.after)
  end
  if e.key == "V" then return T("%s  |cffaaaaaaVerfall %s|r", head, NL.DT(e.why or "")) end
  if e.key == "CD" then return T("%s  |cffff6060aus der Datenbank gelöscht|r |cff888888(hatte %d Coins)|r", head, e.cost or 0) end
  return format("%s  %s Coins%s  |cff888888%s|r%s", head, amt, (e.key == "CG" and not mine) and T(" je Spieler") or "", e.why and ("(" .. NL.DT(e.why) .. ")") or "",
    (e.key == "CG" and type(e.p) == "table" and #e.p > 0) and T("  |cff66ccff[Spieler]|r") or "")
end
-- 0.28.1: Verfall in der Historie eines Spielers mit den Coins, die ihm abgezogen wurden. Gespeichert ist nur
-- "Verfall -10%" fuer alle; pro Spieler wird es aus seiner Historie berechnet: vorwaerts ab 0 (genau, wenn das
-- Ergebnis den heutigen Stand trifft), sonst rueckwaerts vom heutigen Stand (genau, ausser das Abrunden laesst
-- zwei Staende vorher zu - dann "ca."). -> { [Verfall-Eintrag] = { before =, after =, exact = } }
function NL.DecayParams(h)
  local w = tostring(h.why or "")
  return 100 - (tonumber(w:match("^%-(%d+)%%")) or DECAY_PERCENT), tonumber(w:match("%((%d+) Wochen%)")) or 1
end
function NL.DecayApply(v, keep, weeks)
  if v <= 0 then return v end -- Minus-Staende bleiben
  for _ = 1, weeks do v = math.floor(v * keep / 100) end
  return v
end
function NL.DecayInv(a, keep) -- alle Staende, aus denen eine Woche Verfall a macht
  local out = {}
  if a <= 0 then out[1] = a end
  for x = math.max(1, math.floor(a * 100 / keep)), math.max(1, math.floor(a * 100 / keep)) + 3 do
    if math.floor(x * keep / 100) == a then out[#out + 1] = x end
  end
  return out
end
function NL.PlayerDecays(name)
  local H, out = NexLootDB.history, {}
  local order = {}
  for i = 1, #H do order[i] = i end
  table.sort(order, function(a, b)
    local ta, tb = tonumber(H[a].t) or 0, tonumber(H[b].t) or 0
    if ta ~= tb then return ta < tb end
    return a < b
  end)
  local function delta(h) -- Aenderung fuer den Spieler, "del" = aus der Datenbank geloescht, nil = betrifft ihn nicht
    if h.key == "V" or not NL.HistHas(h, name) then return nil end
    if h.key == "CD" then return "del" end
    return -(tonumber(h.cost) or 0)
  end
  local resets = {} -- Wipe "Coins, Alles": alle auf 0
  for _, m in ipairs(NL.Wipes()) do if tostring(m.what or ""):find("C", 1, true) and m.r == "all" then resets[#resets + 1] = m.at end end
  table.sort(resets)
  -- vorwaerts ab 0
  local fwd, bal, first, ri = {}, 0, nil, 1
  for _, i in ipairs(order) do
    local h = H[i]
    local t = tonumber(h.t) or 0
    while resets[ri] and resets[ri] <= t do bal = 0; ri = ri + 1 end
    if h.key == "V" then
      if first then
        local keep, weeks = NL.DecayParams(h)
        local a = NL.DecayApply(bal, keep, weeks)
        fwd[h] = { before = bal, after = a, t = t }
        bal = a
      end
    else
      local d = delta(h)
      if d then first = first or t; bal = (d == "del") and 0 or (bal + d) end
    end
  end
  if resets[ri] then bal = 0 end
  local cur = NexLootDB.coins[name] or 0
  if bal == cur then
    for h, x in pairs(fwd) do out[h] = { before = x.before, after = x.after, exact = true } end
    return out
  end
  -- rueckwaerts vom heutigen Stand ("Coins fuer die Gruppe" ohne Spielerliste, vor 0.22: ab da nur noch "ca.")
  local sure = true
  ri = #resets
  for k = #order, 1, -1 do
    local h = H[order[k]]
    local t = tonumber(h.t) or 0
    while resets[ri] and resets[ri] > t do cur = nil; ri = ri - 1 end -- vor dem Wipe: Stand unbekannt
    if cur == nil then break end
    if h.key == "V" then
      local keep, weeks = NL.DecayParams(h)
      local set = { cur }
      for _ = 1, weeks do
        local nxt, seen = {}, {}
        for _, a in ipairs(set) do
          for _, b in ipairs(NL.DecayInv(a, keep)) do if not seen[b] then seen[b] = true; nxt[#nxt + 1] = b end end
        end
        set = nxt
      end
      table.sort(set)
      if fwd[h] then out[h] = { before = set[1] or cur, after = cur, exact = sure and #set == 1 } end
      cur = set[1] or cur
    else
      if h.key == "CG" and type(h.p) ~= "table" then sure = false end
      local d = delta(h)
      if d == "del" then cur = tonumber(h.cost) or 0 elseif d then cur = cur - d end
    end
  end
  return out
end

-- 0.22: wer hat "Coins fuer die Gruppe" bekommen? (Auswahlliste am Mauszeiger)
function NL.ShowCGPlayers(anchor, e)
  local entries = {}
  if type(e.p) == "table" and #e.p > 0 then
    entries[1] = { text = T("|cffffd100%d Spieler:|r", #e.p), value = false }
    for _, n in ipairs(e.p) do entries[#entries + 1] = { text = ColorName(n), value = n } end
  else
    entries[1] = { text = "|cff888888Keine Spielerliste (vor NexLoot 0.22)|r", value = false }
  end
  NL.Dropdown(anchor, entries, function(v)
    if v then NL.fPlayer = v; RefreshDB() end -- Klick auf einen Namen: Historie dieses Spielers
  end, { cursor = true, width = 200 })
end

-- Klick auf einen Spieler im Reiter Spieler (0.50: immer seine Historie - Coins aendert man nicht mehr)
function NL.CoinClick(name)
  NL.fPlayer = name
  NL.ShowDB("hist")
end
function NL.AskDeletePlayer(name)
  if not RequireOfficer() then return end
  local nh = NL.HistCount(name)
  if NexLootDB.coins[name] == nil and nh == 0 then say(T("%s steht nicht in der Datenbank.", name)) return end
  NL.Confirm("del", T("%s komplett aus der Datenbank löschen?\n\nEinträge in der Historie: %d.\n"
    .. "Alles wird gelöscht - bei allen.", ColorName(name), nh), function()
    if NL.DeletePlayer(name) then say(T("%s wurde komplett aus der Datenbank gelöscht.", name)) end
  end, nil, "NexLoot - Spieler löschen", { yes = "Löschen", no = "Abbrechen" })
end
do
  search:SetWidth(120)
  local pBtn = FlatButton(dbf, "Alle Spieler", 120, 22)
  pBtn:SetPoint("LEFT", search, "RIGHT", 8, 0)
  pBtn.label:SetWidth(110)
  pBtn.label:SetWordWrap(false)
  local sBtn = FlatButton(dbf, "Alle Sessions", 130, 22)
  sBtn:SetPoint("LEFT", pBtn, "RIGHT", 6, 0)
  sBtn.label:SetWidth(120)
  sBtn.label:SetWordWrap(false)
  local tBtn = FlatButton(dbf, "Alles", 100, 22) -- Historie: Auswahl Alles / Nur Items / Nur Coins (0.56.18: / Nur BiS & Upgrade)
  tBtn.label:SetWidth(92)
  tBtn.label:SetWordWrap(false)
  NL.fType = "main" -- 0.56.18: Standard - in der Historie nur, was jemand als BiS oder Upgrade bekommen hat
  tBtn:SetPoint("LEFT", sBtn, "RIGHT", 6, 0)
  tBtn:SetScript("OnClick", function()
    NL.Dropdown(tBtn, { -- (0.61.2: ohne die alte Coins-Auswahl und „Alles“)
      { text = "Nur BiS & Upgrade", value = "main", active = NL.fType == "main" },
      { text = "Alle Items", value = "loot", active = NL.fType ~= "main" },
    }, function(v)
      NL.fType = v or nil
      if NL.fType and dbTab ~= "hist" then dbTab = "hist" end
      RefreshDB()
    end, { width = 150 })
  end)
  local xBtn = FlatButton(dbf, "X", 22, 22)
  xBtn:SetPoint("LEFT", tBtn, "RIGHT", 6, 0)
  pBtn:SetScript("OnClick", function()
    local set, names = {}, {}
    for n in pairs(NexLootDB.coins) do set[n] = true end
    for _, h in ipairs(NexLootDB.history) do set[h.name] = true end
    set["*"] = nil
    for n in pairs(set) do names[#names + 1] = n end
    table.sort(names)
    local entries = { { text = "Alle Spieler", value = false, active = NL.fPlayer == nil } }
    for _, n in ipairs(names) do entries[#entries + 1] = { text = ColorName(n), value = n, active = NL.fPlayer == n } end
    NL.Dropdown(pBtn, entries, function(v) NL.fPlayer = v or nil; RefreshDB() end)
  end)
  sBtn:SetScript("OnClick", function()
    local entries = { { text = "Alle Sessions", value = false, active = NL.fSession == nil } }
    local list = NL.Sessions()
    for i = #list, 1, -1 do
      entries[#entries + 1] = { text = NL.SessLabel(list[i]), value = list[i], active = NL.fSession == list[i] }
    end
    NL.Dropdown(sBtn, entries, function(v)
      NL.fSession = v or nil
      if NL.fSession and dbTab == "coins" then dbTab = "hist" end
      RefreshDB()
    end)
  end)
  xBtn:SetScript("OnClick", function()
    NL.fPlayer, NL.fSession, NL.fType = nil, nil, "main" -- (0.56.18: Standard bleibt "Nur BiS & Upgrade")
    search:SetText("")
    RefreshDB()
  end)
  function NL.UpdateFilterButtons()
    pBtn:SetLabel(NL.fPlayer and ColorName(NL.fPlayer) or "Alle Spieler")
    pBtn:SetActive(NL.fPlayer ~= nil)
    sBtn:SetLabel(NL.fSession and NL.SessLabel(NL.fSession) or "Alle Sessions")
    sBtn:SetActive(NL.fSession ~= nil)
    tBtn:SetLabel((NL.fType == "main" and "BiS & Upgrade") or "Alle Items")
    tBtn:SetActive(NL.fType ~= nil)
  end
end

-- 0.26: Berechtigungen mit Rollen: jeder Gildenrang bekommt eine Rolle, einzelne Spieler zusaetzlich eine hoehere.
-- "Erweitert": Rechte einzeln (wie bis 0.25). Eigene Funktion: Luas Grenze von 200 lokalen Variablen.
;(function()
  local W = 940
  local w = Window("NexLootRightsFrame", W, 640, "NexLoot - Berechtigungen")
  w:SetPoint("CENTER")
  NL.rightsWin = w
  local function Text(parent, x, y, font, width, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, y)
    if width then fs:SetWidth(width); fs:SetJustifyH("LEFT") end
    if text then NL.SetT(fs, text) end
    return fs
  end
  local function Box(parent, x, y, width, title, sub)
    local b = Panel(parent, 0.10, 0.10, 0.13, 1)
    b:SetPoint("TOPLEFT", x, y)
    b:SetWidth(width)
    b.head = Text(b, 10, -8, "GameFontNormal", nil, title)
    if sub then b.sub = Text(b, 0, 0, "GameFontDisableSmall", nil, sub); b.sub:ClearAllPoints(); b.sub:SetPoint("LEFT", b.head, "RIGHT", 8, 0) end
    return b
  end
  local function RoleText(r) return r and ("|cff" .. r.hex .. T(r.label) .. "|r") or T("|cffddddddEigene|r") end
  Text(w, 14, -40, "GameFontHighlightSmall", W - 28,
    "Jeder Gildenrang bekommt eine Rolle. Einzelne Spieler können zusätzlich eine höhere Rolle bekommen, ohne dass du sie in der "
    .. "Gilde beförderst. Der Gildenmeister hat immer alle Rechte, Raidleiter und Assistenten dürfen immer eine Session leiten.")
  local edit -- { r = { [1..9] = Rechte }, u = { [Name] = Rechte } }
  local function Can() return NL.CanSetRights() and not TEST.on end
  local function Copy()
    local p = NexLootDB and NexLootDB.perm
    local e = { r = {}, u = {} }
    for i = 1, 9 do e.r[i] = NL.CanonFlags(NL.RankFlags(i)) end
    for n, f in pairs(p and type(p.u) == "table" and p.u or {}) do e.u[n] = NL.CanonFlags(f) end
    return e
  end
  -- wirksame Rechte eines Spielers mit der (noch nicht gespeicherten) Einstellung
  local function EffFlags(name)
    if IsAlwaysAllowed(name) then return NL.ALL end
    local rank = NL.rankOf[name]
    if name == ME and IsGuildLeader and IsGuildLeader() then rank = 0 end
    local f = (rank == 0 and NL.ALL) or (rank and edit.r[rank]) or ""
    return NL.CanonFlags(f .. (edit.u[name] or ""))
  end
  local function RankName(i)
    return (GuildControlGetRankName and GuildControlGetRankName(i + 1)) or NL.rankNames[i] or T("Rang %d", i)
  end
  local function NumRanks()
    local n = (GuildControlGetNumRanks and GuildControlGetNumRanks()) or 0
    for rank in pairs(NL.rankNames) do n = math.max(n, rank + 1) end
    return math.min(math.max(n, 2), 10)
  end
  local function RoleMenu(anchor, withMember, onPick)
    local entries = {}
    for _, r in ipairs(NL.ROLES) do
      if withMember or r.flags ~= "" then
        entries[#entries + 1] = { text = RoleText(r) .. "  |cff888888" .. T(r.desc) .. "|r", value = r }
      end
    end
    entries[#entries + 1] = { text = "|cffddddddEigene ...|r  |cff888888Rechte einzeln wählen (Erweitert)|r", value = false }
    NL.Dropdown(anchor, entries, onPick, { width = 400 })
  end

  ------------------------------------------------------------------ Ansicht "Rollen"
  local view = CreateFrame("Frame", nil, w)
  view:SetPoint("TOPLEFT", 0, -72)
  view:SetPoint("BOTTOMRIGHT", 0, 80)
  local LW, RW = 452, W - 452 - 36
  local rankBox = Box(view, 12, 0, LW, "Rollen nach Gildenrang")
  local rankRows = {}
  local function RankRow(i)
    if rankRows[i] then return rankRows[i] end
    local r = CreateFrame("Frame", nil, rankBox, "BackdropTemplate")
    r:SetSize(LW - 2, 26)
    r:SetPoint("TOPLEFT", 1, -30 - i * 27)
    r:SetBackdrop({ bgFile = WHITE })
    r.num = Text(r, 8, -7, "GameFontDisableSmall")
    r.name = Text(r, 24, -6, "GameFontHighlight", 112)
    r.role = FlatButton(r, "", 150, 20)
    r.role:SetPoint("LEFT", 140, 0)
    r.role.rank = i
    r.role:SetScript("OnClick", function(self)
      if not Can() or self.rank == 0 then return end
      RoleMenu(self, true, function(v)
        if v == false then NL.rightsAdv = true elseif v then edit.r[self.rank] = v.flags .. (((edit.r[self.rank] or ""):find("V", 1, true)) and "V" or "") end
        NL.RefreshRights()
      end)
    end)
    r.sum = Text(r, 298, -7, "GameFontDisableSmall", LW - 306)
    rankRows[i] = r
    return r
  end
  local userBox = Box(view, 12, 0, LW, "Einzelne Spieler", "– zusätzlich zum Rang")
  local userRows = {}
  local function UserRow(i)
    if userRows[i] then return userRows[i] end
    local r = CreateFrame("Frame", nil, userBox, "BackdropTemplate")
    r:SetSize(LW - 2, 26)
    r:SetPoint("TOPLEFT", 1, -30 - (i - 1) * 27)
    r:SetBackdrop({ bgFile = WHITE })
    r.name = Text(r, 10, -6, "GameFontHighlight", 250)
    r.role = FlatButton(r, "", 150, 20)
    r.role:SetPoint("LEFT", 262, 0)
    r.role:SetScript("OnClick", function(self)
      if not Can() or not self.user then return end
      RoleMenu(self, false, function(v)
        if v == false then NL.rightsAdv = true elseif v then edit.u[self.user] = v.flags .. (((edit.u[self.user] or ""):find("V", 1, true)) and "V" or "") end
        NL.RefreshRights()
      end)
    end)
    r.del = FlatButton(r, "X", 22, 20)
    r.del:SetPoint("LEFT", 420, 0)
    r.del:SetScript("OnClick", function(self)
      if not Can() or not self.user then return end
      edit.u[self.user] = ((edit.u[self.user] or ""):find("V", 1, true)) and "V" or nil -- (Loot Council bleibt: rechts im Kasten)
      NL.RefreshRights()
    end)
    userRows[i] = r
    return r
  end
  local addBox = NL.EditBox(userBox, 200, 22, "GameFontHighlight", 40)
  local addHint = Text(addBox, 0, 0, "GameFontDisableSmall", nil, "Name eingeben ...")
  addHint:ClearAllPoints()
  addHint:SetPoint("LEFT", 7, 0)
  addBox:SetScript("OnTextChanged", function(self) addHint:SetShown((self:GetText() or "") == "") end)
  local addRole = FlatButton(userBox, "", 150, 20)
  NL.rightsAddRole = NL.ROLES[2]
  addRole:SetScript("OnClick", function(self)
    if not Can() then return end
    RoleMenu(self, false, function(v) if v then NL.rightsAddRole = v end; NL.RefreshRights() end)
  end)
  local addBtn = FlatButton(userBox, "Hinzufügen", 76, 22)
  local function AddUser()
    if not Can() then return end
    local txt = strtrim(addBox:GetText() or "")
    if txt == "" then addBox:SetFocus() return end
    local name, err = ResolveName(txt)
    if not name then say(err) return end
    local n = 0
    for _ in pairs(edit.u) do n = n + 1 end
    if not edit.u[name] and n >= NL.MAX_USERS then say(T("Höchstens %d einzelne Spieler.", NL.MAX_USERS)) return end
    edit.u[name] = NL.rightsAddRole.flags .. (((edit.u[name] or ""):find("V", 1, true)) and "V" or "")
    addBox:SetText("")
    addBox:ClearFocus()
    NL.RefreshRights()
  end
  addBtn:SetScript("OnClick", AddUser)
  addBox:SetScript("OnEnterPressed", AddUser)
  NL.rightsAddBox = addBox
  addBox.nexUserAdd = true -- (Tests)

  -- rechts: was darf welche Rolle (zum Nachlesen, Maus drauf: Erklaerung)
  local mx = Box(view, 12 + LW + 12, 0, RW, "Was darf welche Rolle?", "– Maus drauf: Erklärung")
  local COLW, COL0 = 58, RW - 4 * 58 - 6
  local mh = Panel(mx, 0.12, 0.12, 0.16, 1)
  mh:SetPoint("TOPLEFT", 1, -30)
  mh:SetPoint("TOPRIGHT", -1, -30)
  mh:SetHeight(30)
  NL.Role(mh, "thead") -- 0.40
  Text(mh, 10, -9, "GameFontNormalSmall", nil, "Recht")
  for k, r in ipairs(NL.ROLES) do
    local fs = Text(mh, COL0 + (k - 1) * COLW, -4, "GameFontNormalSmall", COLW)
    NL.SetTF(fs, function() return "|cff" .. r.hex .. T(r.short) .. "|r" end)
    fs:SetJustifyH("CENTER")
  end
  local MX = {
    { grp = "Im Raid" },
    { t = "Bedarf melden, Ergebnis sehen", f = "", tip = "Bei jedem Item Bedarf melden (BiS, Upgrade, Offspec ...) mit Notiz - und sehen, wer es bekommen hat." },
    { t = "Session leiten", f = "H", tip = "Mit /nex add Items einstellen und eine Session führen - auch ohne Raidleiter oder Assistent zu sein. Raidleiter und Assistenten dürfen das immer." },
    { t = "Antworten der anderen sehen", f = "S", tip = "Sieht auf der Seite „Loot Council“, was die anderen gemeldet haben (sonst erst, wenn das Item vergeben ist). Der Loot Council sieht die Antworten immer." },
    { t = "Zuteilen (Plündermeister)", f = "F", tip = "Als Host Items zuteilen (der Mehrheit des Council oder per Rechtsklick), Antworten korrigieren, neu öffnen und neu abstimmen lassen." },
    { t = "Fremde Session beenden / übernehmen", f = "CT", tip = "Die Session eines anderen beenden bzw. weiterleiten, wenn der Host weg ist (Disconnect)." },
    { grp = "Verwaltung" },
    { t = "Historie bearbeiten, alte Sessions", f = "E", tip = "Historie bearbeiten, Spieler löschen, alte Sessions nachträglich öffnen und Items zuteilen." },
    { t = "Loot-Einstellungen", f = "E", tip = "Auto-Loot als Plündermeister, Entzauberer und Item-Regeln." },
    { t = "Daten löschen (Wipe)", f = "E", tip = "Historie oder Sessions löschen - zusätzlich mit dem Wipe-Passwort." },
    { t = "Namen + Farben der Auswahl", f = "R", tip = "Wie die Knöpfe beim Bedarf melden heißen und welche Farbe sie haben (gilt für alle)." },
    { t = "Berechtigungen ändern", f = "R", tip = "Dieses Fenster: Rollen und Rechte für alle festlegen." },
  }
  local y = -62
  for _, m in ipairs(MX) do
    local r = CreateFrame("Frame", nil, mx, "BackdropTemplate")
    r:SetPoint("TOPLEFT", 1, y)
    r:SetSize(RW - 2, m.grp and 20 or 23)
    r:SetBackdrop({ bgFile = WHITE })
    if m.grp then
      r:SetBackdropColor(0, 0, 0, 0.25)
      Text(r, 10, -5, "GameFontNormalSmall", nil, m.grp)
      y = y - 21
    else
      r:SetBackdropColor(1, 1, 1, 0)
      Text(r, 10, -6, "GameFontHighlightSmall", COL0 - 14, m.t)
      for k, role in ipairs(NL.ROLES) do
        local has = true
        for c in m.f:gmatch(".") do if not role.flags:find(c, 1, true) then has = false end end
        if has then
          local t = r:CreateTexture(nil, "OVERLAY")
          t:SetSize(16, 16)
          t:SetPoint("TOPLEFT", COL0 + (k - 1) * COLW + COLW / 2 - 8, -3)
          t:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        else
          local fs = Text(r, COL0 + (k - 1) * COLW, -6, "GameFontDisableSmall", COLW, "-")
          fs:SetJustifyH("CENTER")
        end
      end
      r:EnableMouse(true)
      r.tip, r.title = m.tip, m.t
      r:SetScript("OnEnter", function(self)
        self:SetBackdropColor(1, 1, 1, 0.06)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(T(self.title))
        GameTooltip:AddLine(T(self.tip), 1, 1, 1, true)
        GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function(self) self:SetBackdropColor(1, 1, 1, 0); GameTooltip:Hide() end)
      y = y - 24
    end
  end
  mx:SetHeight(-y + 6)

  -- 0.50: Loot Council - wer bei jedem Item abstimmt (einzelne Spieler; ein ganzer Rang ueber "Erweitert", Recht "Loot Council")
  local cBox = Box(view, 12 + LW + 12, 0, RW, "Loot Council", "– stimmt bei jedem Item ab")
  local cRows = {}
  local function CRow(i)
    if cRows[i] then return cRows[i] end
    local r = CreateFrame("Frame", nil, cBox, "BackdropTemplate")
    r:SetSize(RW - 2, 26)
    r:SetPoint("TOPLEFT", 1, -30 - (i - 1) * 27)
    r:SetBackdrop({ bgFile = WHITE })
    r.name = Text(r, 10, -6, "GameFontHighlight", RW - 60)
    r.del = FlatButton(r, "X", 22, 20)
    r.del:SetPoint("RIGHT", -8, 0)
    r.del:SetScript("OnClick", function(self)
      if not Can() then return end
      if self.user then
        local f = (edit.u[self.user] or ""):gsub("V", "")
        edit.u[self.user] = (f ~= "") and f or nil
      elseif self.rank then
        edit.r[self.rank] = ((edit.r[self.rank] or ""):gsub("V", ""))
      end
      NL.RefreshRights()
    end)
    cRows[i] = r
    return r
  end
  local cAdd = NL.EditBox(cBox, 200, 22, "GameFontHighlight", 40)
  local cHint = Text(cAdd, 0, 0, "GameFontDisableSmall", nil, "Name eingeben ...")
  cHint:ClearAllPoints()
  cHint:SetPoint("LEFT", 7, 0)
  cAdd:SetScript("OnTextChanged", function(self) cHint:SetShown((self:GetText() or "") == "") end)
  local cBtn = FlatButton(cBox, "Hinzufügen", 76, 22)
  local function AddCouncil()
    if not Can() then return end
    local txt = strtrim(cAdd:GetText() or "")
    if txt == "" then cAdd:SetFocus() return end
    local name, err = ResolveName(txt)
    if not name then say(err) return end
    local n = 0
    for _ in pairs(edit.u) do n = n + 1 end
    if not edit.u[name] and n >= NL.MAX_USERS then say(T("Höchstens %d einzelne Spieler.", NL.MAX_USERS)) return end
    edit.u[name] = NL.CanonFlags((edit.u[name] or "") .. "V")
    cAdd:SetText("")
    cAdd:ClearFocus()
    NL.RefreshRights()
  end
  cBtn:SetScript("OnClick", AddCouncil)
  cAdd:SetScript("OnEnterPressed", AddCouncil)
  NL.rightsCouncilAdd = cAdd
  function NL.RefreshCouncilBox(can, n, allUsers)
    cBox:ClearAllPoints()
    cBox:SetPoint("TOPLEFT", mx, "BOTTOMLEFT", 0, -12)
    local cl = { { rank = 0, fixed = true } } -- der Gildenmeister hat immer alle Rechte
    for i = 1, n - 1 do if (edit.r[i] or ""):find("V", 1, true) then cl[#cl + 1] = { rank = i } end end
    for _, name in ipairs(allUsers) do if (edit.u[name] or ""):find("V", 1, true) then cl[#cl + 1] = { user = name } end end
    for i, e in ipairs(cl) do
      local r = CRow(i)
      if e.fixed then r.name:SetText(T("%s |cff888888(Gildenmeister, immer)|r", RankName(0)))
      elseif e.rank then r.name:SetText(T("Alle im Rang „%s“", RankName(e.rank)))
      else r.name:SetText(NL.ColorName(e.user)) end
      r.del.user, r.del.rank = e.user, e.rank
      r.del:SetShown(can and not e.fixed)
      Stripe(r, i)
      r:Show()
    end
    for i, r in pairs(cRows) do if i > #cl then r:Hide() end end
    local cy = -30 - #cl * 27 - 4
    cAdd:ClearAllPoints(); cAdd:SetPoint("TOPLEFT", 10, cy)
    cBtn:ClearAllPoints(); cBtn:SetPoint("TOPLEFT", 216, cy)
    cAdd:SetShown(can); cBtn:SetShown(can)
    local ch = 30 + #cl * 27 + (can and 32 or 6)
    cBox:SetHeight(ch)
    return ch
  end

  ------------------------------------------------------------------ Ansicht "Erweitert": Rechte einzeln
  local adv = CreateFrame("Frame", nil, w)
  adv:SetPoint("TOPLEFT", 0, -72)
  adv:SetPoint("BOTTOMRIGHT", 0, 80)
  adv:Hide()
  local ah = Panel(adv, 0.12, 0.12, 0.16, 1)
  ah:SetPoint("TOPLEFT", 12, 0)
  ah:SetPoint("TOPRIGHT", -12, 0)
  ah:SetHeight(30)
  NL.Role(ah, "thead") -- 0.40
  local AX0, AXW = 210, 86
  Text(ah, 8, -9, "GameFontNormalSmall", nil, "Rang / Spieler")
  for k, fl in ipairs(NL.FLAGS) do
    local fs = Text(ah, AX0 + (k - 1) * AXW, -3, "GameFontNormalSmall", AXW - 4, fl.short)
    fs:SetJustifyH("CENTER")
  end
  local advRows = {}
  local function AdvRow(i)
    if advRows[i] then return advRows[i] end
    local r = CreateFrame("Frame", nil, adv, "BackdropTemplate")
    r:SetSize(W - 24, 24)
    r:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 25)
    r:SetBackdrop({ bgFile = WHITE })
    r.name = Text(r, 8, -6, "GameFontHighlight", AX0 - 14)
    r.toggles = {}
    for k, fl in ipairs(NL.FLAGS) do
      local b = FlatButton(r, "aus", AXW - 12, 20)
      b:SetPoint("LEFT", AX0 + (k - 1) * AXW + 2, 0)
      b.flag = fl.key
      b:SetScript("OnClick", function(self)
        if not Can() then return end
        local cur
        if self.user then cur = edit.u[self.user] or "" else cur = edit.r[self.rank] or "" end
        if cur:find(self.flag, 1, true) then cur = cur:gsub(self.flag, "") else cur = cur .. self.flag end
        cur = NL.CanonFlags(cur)
        if self.user then edit.u[self.user] = cur else edit.r[self.rank] = cur end
        NL.RefreshRights()
      end)
      r.toggles[k] = b
    end
    advRows[i] = r
    return r
  end
  local advNote = Text(adv, 14, 0, "GameFontDisableSmall", W - 28,
    "„an“ = darf. Einzelne Spieler bekommen ihre Rechte zusätzlich zu denen ihres Rangs. Spieler ohne Rechte werden beim Speichern entfernt.")

  ------------------------------------------------------------------ unten: wer in der Gruppe was darf, Status, Knoepfe
  local grp = Panel(w, 0.10, 0.10, 0.13, 1)
  grp:SetPoint("BOTTOMLEFT", 12, 48)
  grp:SetPoint("BOTTOMRIGHT", -12, 48)
  grp:SetHeight(26)
  local grpText = Text(grp, 10, -7, "GameFontHighlightSmall", W - 44)
  grpText:SetWordWrap(false)
  local advBtn = FlatButton(w, "Erweitert: Rechte einzeln", 190, 24)
  advBtn:SetPoint("BOTTOMLEFT", 12, 12)
  advBtn:SetScript("OnClick", function() NL.rightsAdv = not NL.rightsAdv; NL.RefreshRights() end)
  local status = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  status:SetPoint("LEFT", advBtn, "RIGHT", 12, 0)
  status:SetWidth(470)
  status:SetJustifyH("LEFT")
  local saveBtn = FlatButton(w, "Speichern", 100, 24)
  saveBtn:SetPoint("BOTTOMRIGHT", -14, 12)
  saveBtn.active = true
  saveBtn:Paint()
  local defBtn = FlatButton(w, "Standard", 90, 24)
  defBtn:SetPoint("RIGHT", saveBtn, "LEFT", -6, 0)

  function NL.RefreshRights()
    if not w:IsShown() or not NexLootDB then return end
    edit = edit or Copy()
    NL.permEdit = edit
    local can = Can()
    local n = NumRanks()
    local advOn = NL.rightsAdv == true
    view:SetShown(not advOn)
    adv:SetShown(advOn)
    advBtn:SetLabel(advOn and "Zurück zu den Rollen" or "Erweitert: Rechte einzeln")
    advBtn:SetActive(advOn)
    local users, allUsers = {}, {}
    for name in pairs(edit.u) do
      allUsers[#allUsers + 1] = name
      if advOn or (edit.u[name] or ""):gsub("V", "") ~= "" then users[#users + 1] = name end -- (nur Council: rechts im Kasten)
    end
    table.sort(users)
    table.sort(allUsers)
    local contentH
    if not advOn then
      for i = 0, n - 1 do
        local r = RankRow(i)
        local f = (i == 0) and NL.ALL or (edit.r[i] or "")
        local role = NL.RoleOf(f)
        r.num:SetText(i)
        r.name:SetText(RankName(i))
        r.role:SetLabel(RoleText(role) .. ((i == 0) and T("  |cff888888fest|r") or ""))
        r.role:SetEnabled(can and i ~= 0)
        r.sum:SetText((i == 0) and T("immer alle Rechte") or (role and T(role.sum)) or NL.FlagsText(f))
        Stripe(r, i + 1)
        r:Show()
      end
      for i, r in pairs(rankRows) do if i >= n then r:Hide() end end
      rankBox:SetHeight(30 + n * 27 + 6)
      userBox:ClearAllPoints()
      userBox:SetPoint("TOPLEFT", rankBox, "BOTTOMLEFT", 0, -12)
      for i, name in ipairs(users) do
        local r = UserRow(i)
        local rank = NL.rankOf[name]
        r.name:SetText(NL.ColorName(name) .. "  |cff888888" .. (rank and T("Rang: %s", RankName(rank)) or T("nicht in der Gilde")) .. "|r")
        r.role.user, r.del.user = name, name
        r.role:SetLabel(RoleText(NL.RoleOf(edit.u[name])))
        r.role:SetEnabled(can)
        r.del:SetEnabled(can)
        Stripe(r, i)
        r:Show()
      end
      for i, r in pairs(userRows) do if i > #users then r:Hide() end end
      local ay = -30 - #users * 27 - 4
      addBox:ClearAllPoints(); addBox:SetPoint("TOPLEFT", 10, ay)
      addRole:ClearAllPoints(); addRole:SetPoint("TOPLEFT", 216, ay - 1)
      addBtn:ClearAllPoints(); addBtn:SetPoint("TOPLEFT", 370, ay)
      addRole:SetLabel(RoleText(NL.rightsAddRole))
      addBox:SetShown(can); addRole:SetShown(can); addBtn:SetShown(can)
      if not can and #users == 0 then
        local r = UserRow(1)
        r.name:SetText(T("|cff888888(niemand)|r"))
        r.role:Hide(); r.del:Hide()
        r:Show()
      else
        for _, r in pairs(userRows) do r.role:Show(); r.del:Show() end
      end
      local uh = 30 + math.max(#users, can and 0 or 1) * 27 + (can and 32 or 6)
      userBox:SetHeight(uh)
      local ch = NL.RefreshCouncilBox(can, n, allUsers)
      contentH = math.max(30 + n * 27 + 6 + 12 + uh, (mx:GetHeight() or 0) + 12 + ch)
    else
      local rows = 0
      for i = 0, n - 1 do
        rows = rows + 1
        local r = AdvRow(rows)
        r.name:SetText(format("|cff888888%d|r  %s", i, RankName(i)))
        local f = (i == 0) and NL.ALL or (edit.r[i] or "")
        for _, b in ipairs(r.toggles) do
          b.rank, b.user = i, nil
          local on = f:find(b.flag, 1, true) ~= nil
          b:SetLabel(on and "an" or "aus")
          b:SetEnabled(can and i ~= 0)
          b:SetActive(on)
        end
        Stripe(r, rows)
        r:Show()
      end
      for _, name in ipairs(users) do
        rows = rows + 1
        local r = AdvRow(rows)
        r.name:SetText(NL.ColorName(name) .. T(" |cff888888(einzeln)|r"))
        local f = edit.u[name] or ""
        for _, b in ipairs(r.toggles) do
          b.rank, b.user = nil, name
          local on = f:find(b.flag, 1, true) ~= nil
          b:SetLabel(on and "an" or "aus")
          b:SetEnabled(can)
          b:SetActive(on)
        end
        Stripe(r, rows)
        r:Show()
      end
      for i, r in pairs(advRows) do if i > rows then r:Hide() end end
      advNote:ClearAllPoints()
      advNote:SetPoint("TOPLEFT", 14, -32 - rows * 25 - 8)
      contentH = 32 + rows * 25 + 40
    end
    -- wer in der Gruppe was darf (mit der Einstellung im Fenster)
    local parts, members = {}, 0
    local names = {}
    for name in pairs(Roster()) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local f = EffFlags(name)
      if f == "" then members = members + 1
      else parts[#parts + 1] = NL.ColorName(name) .. " " .. RoleText(NL.RoleOf(f)) .. (f:find("V", 1, true) and T(" |cffffd100· Council|r") or "") end
    end
    local txt = T("|cffffd100Jetzt in der Gruppe:|r") .. "  " .. ((#parts > 0) and table.concat(parts, "   ") or "")
    if members > 0 then txt = txt .. T("   |cff888888%s%d: Mitglied|r", (#parts > 0) and "+ " or "", members) end
    if not IsInGroup() and not TEST.on then txt = txt .. T("   |cff888888(du bist in keiner Gruppe)|r") end
    grpText:SetText(txt)
    saveBtn:SetEnabled(can)
    defBtn:SetEnabled(can)
    local p = NexLootDB.perm
    local who = p and T("Stand: geändert von %s am %s", p.by or "?", date("%d.%m.%y %H:%M", p.at or 0))
      or T("Stand: Standard (Gildenmeister + Offiziere: alle Rechte)")
    status:SetText(can and who or (T("|cffff6060Ändern kann nur, wer das Recht „Berechtigungen ändern“ hat.|r") .. "  " .. who))
    w:SetHeight(72 + contentH + 92)
  end
  saveBtn:SetScript("OnClick", function()
    if not edit then return end
    NL.SaveRights(edit)
    edit = nil
    NL.RefreshRights()
    Refresh()
    RefreshDB()
  end)
  defBtn:SetScript("OnClick", function()
    edit = { r = {}, u = {} }
    for i = 1, 9 do edit.r[i] = NL.DefaultFlags(i) end
    NL.RefreshRights()
  end)
  w:SetScript("OnShow", function() edit = nil; NL.rightsAdv = false; NL.RefreshRights() end)
end)()

;(function() -- 0.25: Namen und Farben der Auswahl beim Loot (gilt fuer alle). Eigene Funktion: Luas Grenze von 200 lokalen Variablen
  local w = Window("NexLootChoicesFrame", 470, 290, "NexLoot - Loot-Auswahl")
  w:SetPoint("CENTER", 40, 100)
  NL.choiceWin = w
  local info = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 14, -38)
  info:SetWidth(442)
  info:SetJustifyH("LEFT")
  NL.SetT(info, "Namen und Farben der Knöpfe beim Bedarf melden - gilt für alle in der Gilde. Die Reihenfolge bleibt: weiter oben steht im Council-Fenster oben. „Extra DMG“ lässt sich an- und ausschalten.")
  local status = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  status:SetPoint("BOTTOMLEFT", 14, 12)
  status:SetWidth(240)
  status:SetJustifyH("LEFT")
  local save = FlatButton(w, "Speichern", 100, 24)
  save:SetPoint("BOTTOMRIGHT", -18, 10)
  save.active = true
  save:Paint()
  local def = FlatButton(w, "Standard", 90, 24)
  def:SetPoint("RIGHT", save, "LEFT", -6, 0)
  local rows = {}
  for i, r in ipairs(RESPONSES) do
    local row = CreateFrame("Frame", nil, w)
    row:SetSize(442, 26)
    row:SetPoint("TOPLEFT", 14, -74 - (i - 1) * 30)
    row.key = r.key
    row.num = NL.Label(row, "GameFontDisableSmall", i .. ".", "LEFT", 0, 0)
    row.box = NL.EditBox(row, r.opt and 104 or 150, 22, "GameFontHighlight", 20)
    row.box:SetPoint("LEFT", 18, 0)
    if r.opt then -- 0.56.18: an/aus
      row.on = FlatButton(row, "aus", 42, 22)
      row.on:SetPoint("LEFT", 126, 0)
      row.on:SetScript("OnClick", function()
        if not NL.chEdit or not NL.chEdit[row.key] or not NL.CanSetRights() then return end
        NL.chEdit[row.key].on = not NL.chEdit[row.key].on
        NL.RefreshChoices()
      end)
      row.on:Tip("ANCHOR_TOP", function() return T(r.label), "An: Beim Bedarf melden gibt es diesen Knopf (für alle mit NexLoot ab 0.56.18). Danach „Speichern“." end)
    end
    row.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    row.box:SetScript("OnTextChanged", function(self, user)
      if user and NL.chEdit and NL.chEdit[row.key] then NL.chEdit[row.key].l = self:GetText() end
    end)
    row.sw = {}
    for j, hex in ipairs(NL.CHOICE_COLORS) do
      local b = CreateFrame("Button", nil, row, "BackdropTemplate")
      b:SetSize(18, 18)
      b:SetPoint("LEFT", 180 + (j - 1) * 23, 0)
      b:SetBackdrop(FLAT)
      local c = NL.HexRGB(hex)
      b:SetBackdropColor(c[1], c[2], c[3], 1)
      b:SetBackdropBorderColor(0, 0, 0, 1)
      b.hex = hex
      b:SetScript("OnClick", function(self)
        if not NL.chEdit or not NL.chEdit[row.key] or not NL.CanSetRights() then return end
        NL.chEdit[row.key].c = self.hex
        NL.RefreshChoices()
      end)
      row.sw[j] = b
    end
    rows[i] = row
  end
  w:SetHeight(74 + #RESPONSES * 30 + 44)
  local function Load()
    NL.chEdit = {}
    for _, r in ipairs(RESPONSES) do NL.chEdit[r.key] = { l = T(r.label), c = NL.RGBHex(r.color), on = NL.RespOn(r.key) } end
  end
  function NL.RefreshChoices()
    if not w:IsShown() or not NL.chEdit then return end
    local can = NL.CanSetRights() and not TEST.on
    for _, row in ipairs(rows) do
      local e = NL.chEdit[row.key] or {}
      if not row.box:HasFocus() then row.box:SetText(e.l or "") end
      local c = NL.HexRGB(e.c) or { 1, 1, 1 }
      row.box:SetTextColor(c[1], c[2], c[3])
      row.box:SetEnabled(can)
      if row.on then
        row.on:SetLabel(e.on and T("an") or T("aus"))
        row.on:SetActive(e.on == true)
        row.on:SetEnabled(can)
      end
      for _, b in ipairs(row.sw) do
        local on = (b.hex == e.c) and 1 or 0
        b:SetBackdropBorderColor(on, on, on, 1)
        b:SetEnabled(can)
      end
    end
    save:SetEnabled(can)
    def:SetEnabled(can)
    local ch = NexLootDB and NexLootDB.choices
    local who = (type(ch) == "table" and ch.by) and T("Stand: geändert von %s am %s", ch.by, date("%d.%m.%y %H:%M", ch.at or 0))
      or T("Stand: Standard")
    status:SetText(can and who or (T("|cffff6060Ändern kann nur, wer „Berechtigungen ändern“ darf.|r") .. "\n" .. who))
  end
  save:SetScript("OnClick", function()
    local ok, err = NL.SaveChoices(NL.chEdit)
    if ok then say("Loot-Auswahl gespeichert und an alle gesendet.") Load() else say(err) end
    NL.RefreshChoices()
  end)
  def:SetScript("OnClick", function()
    if not NL.chEdit then return end
    for _, r in ipairs(RESPONSES) do NL.chEdit[r.key] = { l = T(NL.RESP_DEF[r.key].label), c = NL.RGBHex(NL.RESP_DEF[r.key].color), on = false } end
    NL.RefreshChoices()
  end)
  w:SetScript("OnShow", function() Load(); NL.RefreshChoices() end)
  -- nach einer Aenderung: alle Knoepfe neu beschriften
  function NL.RefreshChoiceUI()
    for _, row in ipairs(voteRows) do
      for n, b in ipairs(row.buttons or {}) do if RESPONSES[n] then b:SetLabel(RESPONSES[n].label) end end
    end
    for i, b in ipairs(pop.buttons) do
      local r = RESPONSES[i]
      if r then
        b:SetLabel(r.label)
        if b:IsEnabled() then b.label:SetTextColor(r.color[1], r.color[2], r.color[3]) end
      end
    end
    if w:IsShown() then Load(); NL.RefreshChoices() end
    if NexLootDB then RefreshVote(); Refresh(); RefreshDB() end
  end
end)()

-- Ja/Nein-Abfrage. key: gleiche Abfrage nochmal = nur Text aktualisieren
do
  local w = Window("NexLootConfirmFrame", 400, 150, "NexLoot")
  w:SetPoint("CENTER", 0, 140)
  w:SetFrameStrata("FULLSCREEN_DIALOG")
  local txt = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  txt:SetPoint("TOPLEFT", 14, -42)
  txt:SetWidth(372)
  txt:SetJustifyH("LEFT")
  local yes = FlatButton(w, "Ja", 90, 24)
  yes:SetPoint("BOTTOMRIGHT", -18, 10)
  yes.active = true
  yes:Paint()
  local no = FlatButton(w, "Nein", 90, 24)
  no:SetPoint("RIGHT", yes, "LEFT", -6, 0)
  local onYes, onNo, curKey, cancelable
  yes:SetScript("OnClick", function()
    local f = onYes
    onYes, onNo, curKey = nil, nil, nil
    w:Hide()
    if f then f() end
  end)
  no:SetScript("OnClick", function()
    local f = onNo
    onYes, onNo, curKey = nil, nil, nil
    w:Hide()
    if f then f() end
  end)
  w:SetScript("OnHide", function() -- X oder Escape: wie "Nein" (bei opts.cancel: abbrechen, nichts tun)
    local f = (not cancelable) and onNo or nil
    onYes, onNo, curKey = nil, nil, nil
    if f then f() end
  end)
  NL.confirmWin, NL.confirmYes, NL.confirmNo = w, yes, no
  -- opts = { yes = "Text", no = "Text", cancel = true }  (cancel: X/Escape bricht ab statt "Nein")
  function NL.Confirm(key, text, y, n, title, opts)
    if w:IsShown() and curKey ~= key then
      local f = (not cancelable) and onNo or nil
      onNo = nil
      if f then f() end
    end
    onYes, onNo, curKey, cancelable = y, n, key, (opts and opts.cancel) and true or false
    yes:SetLabel((opts and opts.yes) or "Ja")
    no:SetLabel((opts and opts.no) or "Nein")
    yes:SetWidth((opts and opts.yes) and 150 or 90)
    no:SetWidth((opts and opts.no) and 110 or 90)
    w.title:SetText(T(title or "NexLoot"))
    txt:SetText(T(text))
    w:SetHeight(math.max(140, (txt:GetStringHeight() or 60) + 96))
    NL.ShowNextTo(w, false)
  end
end
