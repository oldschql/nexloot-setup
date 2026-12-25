-- NexLoot: Wunschlisten (0.50 als Prio-Listen) - jeder setzt bis zu 20 Items (bis 0.59: 10), die er sich wuenscht. 0.51: ohne Plaetze,
-- dafuer je Item eine Notiz (z. B. "+50 DPS"). Alle sehen alle Listen; der Loot Council sieht beim Abstimmen die Notiz.
-- (Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, math, table, format, strtrim = pairs, ipairs, type, tostring, tonumber, math, table, format, strtrim

---------------------------------------------------------------
-- Daten: NexLootDB.prio[Name] = { at = Zeit (Server), by = wer geaendert hat, l = { Item-ID, ... } (hoechstens 20; bis 0.59: 10),
--   h = { [Item-ID] = true } ("habe ich" von Hand), n = { [Item-ID] = "Notiz" } (0.51, hoechstens 30 Zeichen) }
-- Abgleich ueber die Gilde (nur Gilden-Kanal, niedrige Prioritaet):
--   PL  <Name> <Zeit> <von> <ID,ID,...> <ID,...>   eine Liste (vom Besitzer selbst oder von einem Offizier weitergegeben)
--   PLQ <seit>                                     "mir fehlen Listen, die seit <seit> geaendert wurden" (beim Einloggen)
--   PLS <fuer wen>                                 ein Offizier antwortet gerade (die anderen sparen sich das)
--   PLN <Name> <Zeit> <ID> <Notiz>                 0.51: eine Notiz zur Liste mit dieser Zeit (direkt nach PL; aeltere
--                                                  Versionen ignorieren sie - PL allein waere fuer 10 Notizen zu lang)
--   PLH <Name> <Zeit> <ID,...>                     0.60: "habe ich", wenn PL mit allem ueber 250 Zeichen kaeme (20 Items); aeltere
--                                                  Versionen ignorieren sie (und zeigen ohnehin nur die ersten 10 Items)
-- Die neueste Liste gewinnt. Die Webapp aendert Listen ueber die Companion-App eines Offiziers (WebData.lua).
---------------------------------------------------------------
NL.PRIO_MAX = 20 -- 0.60: 20 statt 10 (Webapp 0.58, Companion-App 1.21, nexloot_wunschliste.sql)
NL.PRIO_MSG_MAX = 250 -- Addon-Nachrichten: hoechstens 255 Zeichen
function NL.PrioDB()
  if not NexLootDB then return {} end
  if type(NexLootDB.prio) ~= "table" then NexLootDB.prio = {} end
  return NexLootDB.prio
end
function NL.Now() return (GetServerTime and GetServerTime()) or time() end
-- Liste bereinigen: Zahlen, ohne doppelte, hoechstens NL.PRIO_MAX
function NL.CleanPrio(l)
  local out, seen = {}, {}
  for _, id in ipairs(type(l) == "table" and l or {}) do
    id = tonumber(id)
    if id and id > 0 and not seen[id] and #out < NL.PRIO_MAX then seen[id] = true; out[#out + 1] = math.floor(id) end
  end
  return out
end

-- Hat der Spieler das Item schon? "hand" (von Hand), Zeit (Loot-Verlauf) oder "gear" (angelegt)
NL.haveIdx = nil
function NL.HaveIndex()
  local db = NexLootDB
  if not db then return {} end
  local key = format("%d:%d", #db.history, db.rev or 0)
  if NL.haveIdx and NL.haveIdx.key == key then return NL.haveIdx.by end
  local by = {}
  for _, h in ipairs(db.history) do
    if h.name and h.id and h.id > 0 and not NL.IsCoinKey(h.key) then
      by[h.name] = by[h.name] or {}
      by[h.name][h.id] = math.max(by[h.name][h.id] or 0, h.t or 0)
    end
  end
  NL.haveIdx = { key = key, by = by }
  return by
end
function NL.HasItem(name, id)
  local e = NL.PrioDB()[name]
  if e and type(e.h) == "table" and e.h[id] then return "hand" end
  local t = (NL.HaveIndex()[name] or {})[id]
  if t then return t end
  if name == ME and GetInventoryItemID then
    for _, slot in ipairs(NL.GEAR_SLOTS or {}) do if GetInventoryItemID("player", slot) == id then return "gear" end end
  end
  local g = NL.MemberGear and NL.MemberGear(name)
  if g and type(g.l) == "string" and ("," .. g.l):find("," .. "%d+:" .. id .. ":") then return "gear" end
  return nil
end
-- Platz des Items auf der Liste des Spielers (nil = nicht drauf) und ob er es schon hat
function NL.PrioOf(name, id)
  local e = NL.PrioDB()[name]
  local pos
  if e and type(e.l) == "table" then
    for i, x in ipairs(e.l) do if x == id then pos = i break end end
  end
  local has = NL.HasItem(name, id)
  if has then return nil, has end
  return pos, nil
end

---------------------------------------------------------------
-- Eigene Liste aendern
---------------------------------------------------------------
function NL.MyPrio()
  local db = NL.PrioDB()
  local e = db[ME]
  if type(e) ~= "table" then e = { at = 0, l = {}, h = {} }; db[ME] = e end
  e.l = NL.CleanPrio(e.l)
  if type(e.h) ~= "table" then e.h = {} end
  if type(e.n) ~= "table" then e.n = {} end
  return e
end
-- 0.51: Notiz eines Spielers zu einem Item seiner Wunschliste (nil = keine)
function NL.PrioNote(name, id)
  local e = NL.PrioDB()[name]
  local n = type(e) == "table" and type(e.n) == "table" and e.n[id]
  return (type(n) == "string" and n ~= "") and n or nil
end
function NL.PrioSetNote(id, txt)
  local e = NL.MyPrio()
  local on = false
  for _, x in ipairs(e.l) do if x == id then on = true break end end
  if not on then return end
  txt = NL.CleanNote(txt)
  if txt == "" then txt = nil end
  if e.n[id] == txt then return end
  e.n[id] = txt
  NL.PrioTouch(e)
end
function NL.PrioTouch(e)
  e.at, e.by = math.max(NL.Now(), (e.at or 0) + 1), ME
  NL.prioDirty = true
  if not NL.prioSendSoon then
    NL.prioSendSoon = true
    C_Timer.After(3, function() NL.prioSendSoon = nil; if NL.prioDirty then NL.prioDirty = nil; NL.PrioSend(ME) end end)
  end
  NL.RefreshPrio()
  Refresh()
end
function NL.PrioAdd(id)
  id = tonumber(id)
  if not id or not NexLootDB then return false end
  local e = NL.MyPrio()
  for _, x in ipairs(e.l) do
    if x == id then say("Das Item steht schon auf deiner Wunschliste.") return false end
  end
  if #e.l >= NL.PRIO_MAX then say(T("Deine Wunschliste ist voll (%d Items) - erst eins herausnehmen.", NL.PRIO_MAX)) return false end
  e.l[#e.l + 1] = id
  RememberItem(id)
  NL.PrioTouch(e)
  local _, link = GetInfo(id)
  say(T("Auf deine Wunschliste gesetzt: %s", link or ("Item " .. id)))
  return true
end
function NL.PrioRemove(i)
  local e = NL.MyPrio()
  local id = table.remove(e.l, i)
  if id then e.h[id] = nil; e.n[id] = nil; NL.PrioTouch(e) end
end
function NL.PrioToggleHave(id)
  local e = NL.MyPrio()
  e.h[id] = (not e.h[id]) and true or nil
  NL.PrioTouch(e)
end

---------------------------------------------------------------
-- Abgleich ueber die Gilde
---------------------------------------------------------------
function NL.PrioMsg(name, e, noH)
  local h = {}
  for id in pairs(type(e.h) == "table" and e.h or {}) do if tonumber(id) then h[#h + 1] = tonumber(id) end end
  table.sort(h)
  local l = {}
  for _, id in ipairs(NL.CleanPrio(e.l)) do l[#l + 1] = id end
  return format("PL\t%s\t%d\t%s\t%s\t%s", name, e.at or 0, Canon(e.by) or name, table.concat(l, ","), noH and "" or table.concat(h, ",")), h
end
function NL.PrioSend(name)
  local e = NL.PrioDB()[name]
  if TEST.on or not e or not (IsInGuild and IsInGuild()) then return end
  local msg, h = NL.PrioMsg(name, e)
  local more = nil
  if #msg > NL.PRIO_MSG_MAX then msg = NL.PrioMsg(name, e, true); more = h end -- 0.60: zu lang - „habe ich“ hinterher (PLH)
  Send(msg, true, "GUILD")
  if more then
    local cur = {}
    local function line(l) return format("PLH\t%s\t%d\t%s", name, e.at or 0, table.concat(l, ",")) end
    for _, id in ipairs(more) do
      cur[#cur + 1] = id
      if #line(cur) > NL.PRIO_MSG_MAX then cur[#cur] = nil; Send(line(cur), true, "GUILD"); cur = { id } end
    end
    if #cur > 0 then Send(line(cur), true, "GUILD") end
  end
  -- 0.51: die Notizen einzeln hinterher (gleiche Zeit wie die Liste)
  for _, id in ipairs(NL.CleanPrio(e.l)) do
    local n = type(e.n) == "table" and e.n[id]
    if type(n) == "string" and n ~= "" then
      Send(format("PLN\t%s\t%d\t%d\t%s", name, e.at or 0, id, NL.CleanNote(n)), true, "GUILD")
    end
  end
end
-- Liste uebernehmen, wenn sie neuer ist (vom Besitzer selbst oder von einem Offizier)
function NL.OnPrio(who, msg)
  local _, name, at, by, l, h = strsplit("\t", msg)
  name, at = Canon(name), tonumber(at)
  if not name or not at or not NexLootDB then return end
  if who ~= name and not CanEditDB(who) then return end
  local db = NL.PrioDB()
  local cur = db[name]
  if cur and (cur.at or 0) >= at then return end
  local e = { at = at, by = Canon(by) or name, l = {}, h = {}, n = {} } -- (0.51: die Notizen kommen mit PLN)
  for id in tostring(l or ""):gmatch("%d+") do e.l[#e.l + 1] = tonumber(id) end
  e.l = NL.CleanPrio(e.l)
  for id in tostring(h or ""):gmatch("%d+") do e.h[tonumber(id)] = true end
  db[name] = e
  for _, id in ipairs(e.l) do RememberItem(id) end
  NL.RefreshPrio()
end
-- Einloggen: eigene Liste schicken und nachfragen, was seit der neuesten bekannten Liste geaendert wurde
function NL.PrioLogin()
  if TEST.on or not NexLootDB or not (IsInGuild and IsInGuild()) then return end
  local e = NL.PrioDB()[ME]
  if e and (e.at or 0) > 0 then NL.PrioSend(ME) end
  -- 0.62.11: seit der letzten Antwort eines Offiziers (prioOk). Bisher zaehlte die neueste bekannte Liste, auch die eigene: war beim
  -- Einloggen kein Offizier online und man aenderte danach seine Liste, fehlten die Aenderungen der anderen davor fuer immer
  local since = tonumber(NexLootDB.prioOk)
  if not since then
    since = 0
    for n, x in pairs(NL.PrioDB()) do if n ~= ME then since = math.max(since, tonumber(x.at) or 0) end end
    NexLootDB.prioOk = since
  end
  Send("PLQ\t" .. since, true, "GUILD")
end
NL.plsSeen = {}
function NL.OnPrioQuery(who, since)
  if who == ME or not CanEditDB(ME) or TEST.on then return end
  since = (tonumber(since) or 0) - 3600 -- (eine Stunde Spielraum, falls die Uhren nicht ganz gleich gehen)
  local asked = GetTime()
  C_Timer.After(2 + math.random() * 5, function()
    if (NL.plsSeen[who] or -1000) >= asked then return end -- ein anderer Offizier antwortet schon
    local list = {}
    for name, e in pairs(NL.PrioDB()) do
      if type(e) == "table" and (e.at or 0) > since and name ~= who then list[#list + 1] = name end
    end
    if #list == 0 then return end
    table.sort(list)
    Send("PLS\t" .. who, true, "GUILD")
    for _, name in ipairs(list) do NL.PrioSend(name) end
  end)
end
-- 0.51: Notiz zu einer Liste (nur, wenn die Liste dieselbe Zeit hat; von ihrem Besitzer oder einem Offizier)
-- 0.60: „habe ich“ zu einer langen Liste (nur zur Liste mit genau dieser Zeit, wie die Notizen)
function NL.OnPrioHave(who, msg)
  local _, name, at, ids = strsplit("\t", msg)
  name, at = Canon(name), tonumber(at)
  if not (name and at and NexLootDB) then return end
  if who ~= name and not CanEditDB(who) then return end
  local e = NL.PrioDB()[name]
  if type(e) ~= "table" or (e.at or 0) ~= at or type(e.l) ~= "table" then return end
  local on = {}
  for _, x in ipairs(e.l) do on[x] = true end
  if type(e.h) ~= "table" then e.h = {} end
  for id in tostring(ids or ""):gmatch("%d+") do id = tonumber(id); if on[id] then e.h[id] = true end end
  NL.RefreshPrio()
end
function NL.OnPrioNote(who, msg)
  local _, name, at, id, note = strsplit("\t", msg)
  name, at, id = Canon(name), tonumber(at), tonumber(id)
  if not (name and at and id and NexLootDB) then return end
  if who ~= name and not CanEditDB(who) then return end
  local e = NL.PrioDB()[name]
  if type(e) ~= "table" or (e.at or 0) ~= at or type(e.l) ~= "table" then return end
  local on = false
  for _, x in ipairs(e.l) do if x == id then on = true break end end
  if not on then return end
  note = NL.CleanNote(note)
  if type(e.n) ~= "table" then e.n = {} end
  e.n[id] = (note ~= "") and note or nil
  if not NL.prioNoteSoon then -- (mehrere Notizen hintereinander: einmal neu zeichnen)
    NL.prioNoteSoon = true
    C_Timer.After(0.5, function() NL.prioNoteSoon = nil; NL.RefreshPrio(); Refresh() end)
  end
end
NL.GUILD_MSG.PL = function(who, _, msg) NL.OnPrio(who, msg) end
NL.GUILD_MSG.PLN = function(who, _, msg) NL.OnPrioNote(who, msg) end
NL.GUILD_MSG.PLH = function(who, _, msg) NL.OnPrioHave(who, msg) end -- 0.60
NL.GUILD_MSG.PLQ = function(who, _, _, a) NL.OnPrioQuery(who, a) end
NL.GUILD_MSG.PLS = function(_, _, _, a)
  if not a then return end
  NL.plsSeen[Canon(a)] = GetTime()
  if Canon(a) == ME and NexLootDB then NexLootDB.prioOk = NL.Now() end -- 0.62.11
end
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function() C_Timer.After(35, NL.PrioLogin) end)
end
-- Webapp (Companion-App eines Offiziers, WebData.lua): neuere Listen uebernehmen und an die Gilde weitergeben
function NL.ApplyWebPrio(wp)
  if type(wp) ~= "table" or not NexLootDB then return end
  local db, changed = NL.PrioDB(), {}
  for name, x in pairs(wp) do
    name = Canon(name)
    local at = type(x) == "table" and tonumber(x.at)
    if name and at and (not db[name] or (db[name].at or 0) < at) then
      local e = { at = at, by = Canon(x.by) or name, l = NL.CleanPrio(x.l), h = {}, n = {} }
      for _, id in ipairs(type(x.h) == "table" and x.h or {}) do if tonumber(id) then e.h[tonumber(id)] = true end end
      -- 0.51: Notizen - aus der Webapp, wenn sie welche schickt; sonst die bisherigen behalten (fuer Items, die noch drauf sind)
      local old = type(db[name]) == "table" and type(db[name].n) == "table" and db[name].n or {}
      local src = type(x.n) == "table" and x.n or nil
      for _, id in ipairs(e.l) do
        local v
        if src then v = src[id] or src[tostring(id)] else v = old[id] end
        if type(v) == "string" then v = NL.CleanNote(v); if v ~= "" then e.n[id] = v end end
      end
      db[name] = e
      changed[#changed + 1] = name
    end
  end
  if #changed > 0 and CanEditDB(ME) then
    C_Timer.After(20, function() for _, n in ipairs(changed) do NL.PrioSend(n) end end)
  end
end

---------------------------------------------------------------
-- Shift-Klick auf ein Item (Taschen, Chat, AtlasLoot) setzt es auf die Liste, solange die Seite offen ist
---------------------------------------------------------------
function NL.PrioLinkInsert(link)
  if not (link and NL.prioWin and NL.prioWin:IsShown()) then return end
  if NL.ChatActive() then return end -- (Chat offen: der Link geht in den Chat)
  local id = tonumber(tostring(link):match("item:(%d+)"))
  if id then NL.PrioAdd(id) end
end
NL.OnInsertLink(function(link) NL.PrioLinkInsert(link) end) -- (0.56.6: auch in WoW Forever)

---------------------------------------------------------------
-- Seite "Wunschliste": links die eigene Liste, rechts "Wer will was?" (alle Listen der Gilde)
---------------------------------------------------------------
do
  local C = NL.C
  local w = NL.Page("NexLootPrioFrame", "prio")
  NL.prioWin = w
  local u = { rows = {}, wrows = {}, asked = {} }
  NL.prioUI = u
  local function FS(parent, font, x, y, width, wrap)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, y)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(wrap and true or false)
    return fs
  end
  local LW = 410 -- (0.51: breiter, fuer die Notiz)
  u.head = FS(w, "GameFontNormalSmall", 14, -16)
  NL.SetTC(u.head, C.faint)
  u.who = FS(w, "GameFontHighlight", 14, -32, LW)
  u.info = FS(w, "GameFontHighlightSmall", 14, -52, LW - 4, true)
  NL.SetTC(u.info, C.dim)
  NL.SetT(u.info, "Shift-Klick auf ein Item - in AtlasLoot, in deinen Taschen oder im Chat - setzt es auf deine Liste. In die Notiz kommt, was es dir bringt (z. B. +50 DPS).")
  u.box = Panel(w, C.box, 1)
  u.box:SetPoint("TOPLEFT", 12, -84)
  u.box:SetSize(LW, 10 * 32 + 6)
  -- 0.60: bis zu 20 Items - Platz fuer 10 Zeilen, der Rest scrollt (Mausrad, schmaler Balken rechts im Kasten)
  u.lscroll = ScrollArea(u.box, 2)
  u.lscroll:SetPoint("TOPLEFT", 0, 0)
  u.lscroll:SetPoint("BOTTOMRIGHT", -10, 0)
  u.lscroll.step = 32
  u.lcontent = CreateFrame("Frame", nil, u.lscroll)
  u.lcontent:SetSize(LW - 10, 10)
  u.lscroll:SetScrollChild(u.lcontent)
  u.empty = FS(u.box, "GameFontDisableSmall", 12, -14, LW - 24, true)
  NL.SetT(u.empty, "Noch keine Items. Shift-Klick auf ein Item, oder Item-Link bzw. Nummer unten eingeben.")
  local function Row(i)
    if u.rows[i] then return u.rows[i] end
    local r = CreateFrame("Button", nil, u.lcontent, "BackdropTemplate")
    r:SetSize(LW - 16, 30)
    r:SetPoint("TOPLEFT", 4, -3 - (i - 1) * 32)
    r:SetBackdrop({ bgFile = WHITE })
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(24, 24)
    r.icon:SetPoint("LEFT", 6, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = FS(r, "GameFontHighlight", 36, -2, 158)
    r.sub = FS(r, "GameFontHighlightSmall", 36, -17, 158)
    NL.SetTC(r.sub, C.dim)
    -- 0.51: Notiz (z. B. "+50 DPS") - geht an alle, der Council sieht sie beim Abstimmen
    r.note = NL.EditBox(r, 108, 20, "GameFontHighlightSmall", 30)
    r.note:SetPoint("LEFT", 198, 0)
    r.notePh = NL.Label(r.note, "GameFontDisableSmall", "Notiz, z. B. +50 DPS", "LEFT", 6, 0)
    local function NoteUpd() r.notePh:SetShown((r.note:GetText() or "") == "" and not r.note:HasFocus()) end
    r.note:SetScript("OnTextChanged", NoteUpd)
    r.note:SetScript("OnEditFocusGained", NoteUpd)
    r.note:SetScript("OnEditFocusLost", function(self) NoteUpd(); if r.itemID then NL.PrioSetNote(r.itemID, self:GetText()) end end)
    r.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    r.note:SetScript("OnEscapePressed", function(self) self:SetText(r.itemID and NL.PrioNote(ME, r.itemID) or ""); self:ClearFocus() end)
    r.note:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(T("Notiz, z. B. +50 DPS"))
      GameTooltip:Show()
    end)
    r.note:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.have = FlatButton(r, "habe ich", 62, 20)
    r.have:SetPoint("LEFT", 310, 0)
    r.have:SetScript("OnClick", function(self) if self.itemID then NL.PrioToggleHave(self.itemID) end end)
    r.have:Tip("ANCHOR_TOP", function() return "habe ich", "Von Hand setzen, wenn NexLoot es nicht selbst merkt. NexLoot weiß es sonst aus dem Loot-Verlauf oder wenn du das Item angelegt hast." end)
    r.del = FlatButton(r, "X", 18, 20) -- (0.51: ohne Pfeile - die Reihenfolge zaehlt nicht mehr)
    r.del:SetPoint("LEFT", 334 - 0, 0)
    r.del:ClearAllPoints()
    r.del:SetPoint("RIGHT", -2, 0)
    r.del:SetScript("OnClick", function(self) if self.i then NL.PrioRemove(self.i) end end)
    r:SetScript("OnEnter", function(self) if self.itemID then ItemTooltip(self, self.itemID) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    u.rows[i] = r
    return r
  end
  u.add = NL.EditBox(w, 230, 22, "GameFontHighlightSmall", 200)
  u.add:SetPoint("TOPLEFT", 14, -84 - (10 * 32 + 6) - 8)
  u.addHint = NL.Label(u.add, "GameFontDisableSmall", "Item-Link oder Nummer ...", "LEFT", 7, 0)
  u.add:SetScript("OnTextChanged", function(self) u.addHint:SetShown((self:GetText() or "") == "") end)
  local function AddTyped()
    local txt = strtrim(u.add:GetText() or "")
    local id = tonumber(txt:match("item:(%d+)")) or tonumber(txt:match("^(%d+)$"))
    if not id then say("Bitte einen Item-Link (Shift-Klick) oder die Item-Nummer eingeben.") return end
    if NL.PrioAdd(id) then
      u.add:SetText("")
      if #NL.MyPrio().l < NL.PRIO_MAX then u.add:SetFocus() else u.add:ClearFocus() end -- 0.60: im Feld bleiben (Esc: raus)
    end
  end
  u.add:SetScript("OnEnterPressed", AddTyped)
  u.addBtn = FlatButton(w, "Hinzufügen", 90, 22)
  u.addBtn:SetPoint("LEFT", u.add, "RIGHT", 6, 0)
  u.addBtn:SetScript("OnClick", AddTyped)
  u.foot = FS(w, "GameFontDisableSmall", 14, -84 - (10 * 32 + 6) - 38, LW, true)
  NL.SetT(u.foot, "„habe ich“ setzt NexLoot selbst: aus dem Loot-Verlauf oder wenn du das Item angelegt hast. Dieselbe Liste wie in der Webapp.")

  -- rechts: Wer will was? (alle Listen; Filter: alle / nur wer in der Gruppe ist)
  local RX, RW = 12 + LW + 12, 750 - (12 + LW + 12) - 12
  u.rhead = FS(w, "GameFontNormalSmall", RX + 2, -16)
  NL.SetTC(u.rhead, C.faint)
  NL.SetT(u.rhead, "WER WILL WAS?")
  u.fGroup = FlatButton(w, "In der Gruppe", 100, 18)
  u.fGroup:SetPoint("TOPRIGHT", -12, -12)
  u.fAll = FlatButton(w, "Alle", 44, 18)
  u.fAll:SetPoint("RIGHT", u.fGroup, "LEFT", 1, 0)
  u.fAll:SetScript("OnClick", function() NL.prioGroup = nil; NL.RefreshPrio() end)
  u.fGroup:SetScript("OnClick", function() NL.prioGroup = true; NL.RefreshPrio() end)
  u.rinfo = FS(w, "GameFontHighlightSmall", RX + 2, -34, RW - 4, true)
  NL.SetTC(u.rinfo, C.dim)
  NL.SetT(u.rinfo, "Alle Wunschlisten der Gilde, in Klammern die Notiz. „hat es“ = schon bekommen oder angelegt. Klick auf ein Item: alle mit ganzer Notiz.")
  u.scroll = ScrollArea(w, 3)
  u.scroll:SetPoint("TOPLEFT", RX, -84)
  u.scroll:SetPoint("BOTTOMRIGHT", -12, 12)
  u.scroll.step = 40
  u.content = CreateFrame("Frame", nil, u.scroll)
  u.content:SetSize(RW - 14, 10)
  u.scroll:SetScrollChild(u.content)
  u.rempty = FS(u.content, "GameFontDisableSmall", 8, -10, RW - 30, true)
  u.wopen = {} -- 0.60: aufgeklappte Items (Item-ID -> true)
  local function WhoLine(x) -- 0.60: eine Zeile je Spieler - Name, dahinter die ganze Notiz (bzw. „hat es“)
    return ColorName(x.name) .. (x.has and ("  " .. T("|cff888888hat es|r")) or (x.note and ("  |cff8cc2ff" .. x.note .. "|r") or ""))
  end
  local function WTip(r)
    if not r.itemID then return end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:SetText(r.name:GetText() or "", 1, 1, 1)
    for _, x in ipairs(r.list or {}) do GameTooltip:AddLine(WhoLine(x), 1, 1, 1, true) end
    GameTooltip:AddLine(T(u.wopen[r.itemID] and "Klick: zuklappen · Maus aufs Symbol: das Item" or "Klick: aufklappen · Maus aufs Symbol: das Item"), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end
  local function WToggle(r)
    if not r.itemID then return end
    if IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then -- (Shift-Klick: Link wie ueblich)
      local _, link = GetInfo(r.itemID)
      if link then HandleModifiedItemClick(link) return end
    end
    u.wopen[r.itemID] = (not u.wopen[r.itemID]) or nil
    NL.RefreshPrio()
    if GameTooltip:IsOwned(r) then WTip(r) end
  end
  local function WRow(i)
    if u.wrows[i] then return u.wrows[i] end
    local r = CreateFrame("Button", nil, u.content, "BackdropTemplate")
    r:SetSize(RW - 16, 38)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 40)
    r:SetBackdrop({ bgFile = WHITE })
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(22, 22)
    r.icon:SetPoint("TOPLEFT", 6, -8)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = FS(r, "GameFontHighlight", 34, -3, RW - 90)
    r.cnt = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.cnt:SetPoint("TOPRIGHT", -8, -5)
    r.who = FS(r, "GameFontHighlightSmall", 34, -20, RW - 72)
    r.tog = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight") -- 0.60: „+“ / „–“ (aufklappen)
    r.tog:SetPoint("TOPRIGHT", -10, -18)
    r.tog:SetTextColor(0.55, 0.76, 1)
    r:SetScript("OnClick", WToggle)
    r:SetScript("OnEnter", WTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.ib = CreateFrame("Button", nil, r) -- Symbol: das Item selbst
    r.ib:SetAllPoints(r.icon)
    r.ib:EnableMouse(true)
    r.ib:SetScript("OnEnter", function(self) if r.itemID then ItemTooltip(self, r.itemID) end end)
    r.ib:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.ib:SetScript("OnClick", function() WToggle(r) end)
    u.wrows[i] = r
    return r
  end
  local function ItemText(id)
    local _, link, _, _, _, _, sub, _, loc = GetInfo(id)
    if not link and not u.asked[id] and Item and Item.CreateFromItemID then
      u.asked[id] = true
      Item:CreateFromItemID(id):ContinueOnItemLoad(function() NL.RefreshPrio() end)
    end
    local tl = NL.TokenLoc and NL.TokenLoc(id) -- 0.56.18: Set-Token -> sein Platz
    local where = (tl and _G[tl] and T("%s (Set-Token)", _G[tl])) or (loc and loc ~= "" and _G[loc]) or sub or ""
    return link or T("Item %d wird geladen ...", id), where
  end

  function NL.RefreshPrio()
    if not w:IsShown() or not NexLootDB then return end
    local e = NL.MyPrio()
    u.head:SetText(T("MEINE WUNSCHLISTE · %d/%d", #e.l, NL.PRIO_MAX))
    local cls = UnitClass and UnitClass("player")
    u.who:SetText(ColorName(ME) .. (cls and ("  |cff888888· " .. cls .. "|r") or ""))
    for i, id in ipairs(e.l) do
      local r = Row(i)
      r.itemID, r.i, r.have.itemID, r.del.i = id, i, id, i
      if not r.note:HasFocus() then r.note:SetText(e.n[id] or ""); r.notePh:SetShown(not e.n[id]) end
      r.icon:SetTexture(GetIcon(id))
      local link, where = ItemText(id)
      r.name:SetText(link)
      local has = NL.HasItem(ME, id)
      local st
      if has == "hand" then st = T("|cff888888habe ich|r")
      elseif has == "gear" then st = T("|cff888888habe ich · angelegt|r")
      elseif has then st = T("|cff888888habe ich · %s|r", date("%d.%m.", has))
      else st = T("|cff55ff55brauche|r") end
      r.sub:SetText(((where ~= "") and (where .. "  ·  ") or "") .. st)
      r.have:SetActive(e.h[id] == true)
      r.name:SetAlpha(has and 0.55 or 1)
      Stripe(r, i)
      r:Show()
    end
    for i = #e.l + 1, #u.rows do u.rows[i]:Hide() end
    u.lcontent:SetHeight(math.max(10, #e.l * 32 + 6)) -- 0.60: scrollt ab 11 Items
    NL.ScrollUpdate(u.lscroll)
    if u.lastN and #e.l > u.lastN and #e.l > 10 then u.lscroll:SetVerticalScroll(NL.ScrollMax(u.lscroll)); NL.ScrollUpdate(u.lscroll) end -- (neues Item: nach unten)
    u.lastN = #e.l
    u.empty:SetShown(#e.l == 0)
    u.add:SetShown(#e.l < NL.PRIO_MAX)
    u.addBtn:SetShown(#e.l < NL.PRIO_MAX)
    -- Wer will was?
    u.fAll:SetActive(not NL.prioGroup)
    u.fGroup:SetActive(NL.prioGroup == true)
    local roster = NL.prioGroup and Roster() or nil
    local agg, ids = {}, {}
    for name, x in pairs(NL.PrioDB()) do
      if type(x) == "table" and type(x.l) == "table" and (not roster or roster[name]) then
        for _, id in ipairs(x.l) do
          if not agg[id] then agg[id] = { id = id, list = {}, want = 0 }; ids[#ids + 1] = id end
          local has = NL.HasItem(name, id)
          table.insert(agg[id].list, { name = name, has = has, note = NL.PrioNote(name, id) })
          if not has then agg[id].want = agg[id].want + 1 end
        end
      end
    end
    table.sort(ids, function(a, b)
      local x, y = agg[a], agg[b]
      if x.want ~= y.want then return x.want > y.want end
      return a < b
    end)
    local n, y = math.min(#ids, 60), 0
    for i = 1, n do
      local a = agg[ids[i]]
      table.sort(a.list, function(x, y)
        if (x.has and 1 or 0) ~= (y.has and 1 or 0) then return not x.has end
        return x.name < y.name
      end)
      local r = WRow(i)
      r.itemID, r.list = a.id, a.list
      r.icon:SetTexture(GetIcon(a.id))
      r.name:SetText((ItemText(a.id)))
      r.cnt:SetText(T("|cff888888%d wollen es|r", a.want))
      local open, parts = u.wopen[a.id], {}
      for _, x in ipairs(a.list) do
        if open then parts[#parts + 1] = WhoLine(x)
        else parts[#parts + 1] = ColorName(x.name) .. (x.has and (" " .. T("|cff888888hat es|r")) or (x.note and (" |cff8cc2ff(" .. x.note .. ")|r") or "")) end
      end
      r.who:SetWordWrap(open and true or false) -- (zu: eine Zeile, rechts abgeschnitten; auf: jeder eine Zeile)
      r.who:SetText(table.concat(parts, open and "\n" or "  "))
      r.tog:SetText(open and "–" or "+")
      local h = open and math.max(38, math.ceil(26 + (r.who:GetStringHeight() or 12))) or 38
      r:SetHeight(h)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -y)
      y = y + h + 2
      Stripe(r, i)
      r:Show()
    end
    for i = n + 1, #u.wrows do u.wrows[i]:Hide() end
    u.rempty:SetShown(n == 0)
    u.rempty:SetText(NL.prioGroup and T("Niemand in der Gruppe hat eine Wunschliste.") or T("Noch hat niemand eine Wunschliste."))
    u.content:SetHeight(math.max(10, y))
    NL.UpdateMain()
  end
  w:SetScript("OnShow", function() NL.RefreshPrio() end)
end

---------------------------------------------------------------
-- 0.50: Item-Tooltip - wer das Item auf seiner Wunschliste hat ("NexLoot: Wunschliste im Raid: Lyria (+50 DPS), Kael"). Wer es
-- schon hat, faellt weg. In einer Gruppe nur, wer dabei ist (die anderen als Zahl). Vornamen in Klassenfarbe, ausser zwei
-- heissen gleich. Aufgerufen von NL.AddItemHistory (Slash.lua).
---------------------------------------------------------------
NL.TIP_PRIO_MAX = 8
function NL.PrioHolders(id)
  local out = {}
  if not id then return out end
  for name, e in pairs(NL.PrioDB()) do
    if type(name) == "string" and type(e) == "table" and type(e.l) == "table" then
      for i, x in ipairs(e.l) do
        if x == id then
          if not NL.HasItem(name, id) then out[#out + 1] = { name = name, pos = i, note = NL.PrioNote(name, id) } end
          break
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end) -- (0.51: ohne Plaetze)
  return out
end
local function ColorAs(name, show)
  local s = ColorName(name)
  if s == name then return show end
  return (s:gsub(name:gsub("%p", "%%%0"), (show:gsub("%%", "%%%%")), 1))
end
function NL.AddItemPrio(tt, id)
  local all = NL.PrioHolders(id)
  if #all == 0 then return false end
  local where = (IsInRaid and IsInRaid() and "raid") or (IsInGroup and IsInGroup() and "group") or nil
  local list, others = all, 0
  if where then
    local grp = Roster()
    list = {}
    for _, x in ipairs(all) do if grp[x.name] then list[#list + 1] = x else others = others + 1 end end
  end
  local first = {}
  for _, x in ipairs(list) do local f = x.name:match("^(%S+)") or x.name; first[f] = (first[f] or 0) + 1 end
  local parts = {}
  for i, x in ipairs(list) do
    if i > NL.TIP_PRIO_MAX then parts[#parts + 1] = T("|cff999999+%d weitere|r", #list - NL.TIP_PRIO_MAX) break end
    local f = x.name:match("^(%S+)") or x.name
    parts[#parts + 1] = ColorAs(x.name, first[f] == 1 and f or x.name) .. (x.note and (" |cff8cc2ff(" .. x.note .. ")|r") or "")
  end
  local head = (where == "raid" and T("Wunschliste im Raid:")) or (where == "group" and T("Wunschliste in der Gruppe:")) or T("Wunschliste:")
  local txt = #parts > 0 and table.concat(parts, ", ") or T("|cff999999niemand|r")
  if others > 0 then txt = txt .. T(" |cff999999(+%d nicht dabei)|r", others) end
  tt:AddLine("|cff66ccffNexLoot:|r " .. head .. " " .. txt, 1, 1, 1, true)
  return true
end
