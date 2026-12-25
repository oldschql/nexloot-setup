-- NexLoot: Boss-Rekorde (0.64.0) - nach jedem Kill im Raid eure Zeit gross eingeblendet: erster Kill, neuer Gildenrekord oder wie weit
-- weg. Dazu die Seite "Rekorde" (/nex rekorde) mit der Bestzeit jedes Bosses.
-- (Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, math, table, format, strtrim, wipe = pairs, ipairs, type, tostring, tonumber, math, table, format, strtrim, wipe

---------------------------------------------------------------
-- Daten: NexLootDB.rec = { b = { [Boss-ID] = { n = Name, d = Bestzeit (Sekunden), t = wann (Pull, Serverzeit), ld / lt = letzter Kill,
--   x = geloescht (Kills bis dahin zaehlen nicht) } }, off = true (keine Einblendung), pos = { x, y } (verschoben) }
-- Woher: eigene Kills; beim ersten Mal die Bosskaempfe der letzten Raidabende (NexLootDB.cons.sess); was Offiziere im Raid schicken:
--   BR <1> <e:d:t:ld:lt:x:Name;...>   Zeiten zur Basis 36, d und ld in Sekunden (aeltere Versionen ignorieren sie)
-- Die kuerzere Zeit gewinnt, ein geloeschter Rekord bleibt geloescht - egal, in welcher Reihenfolge die Nachrichten kommen.
-- Gezaehlt wird nur im Schlachtzug mit mindestens 8 Spielern und nur, wenn NexLoot in diesem Raid verwendet wird (wie die Consumables).
---------------------------------------------------------------
NL.REC_MIN, NL.REC_MAX, NL.REC_SAME = 10, 3600, 120 -- (Kills desselben Bosses innerhalb von 2 Minuten: derselbe, andere Uhr)
function NL.RecDB()
  if not NexLootDB then return nil end
  local r = NexLootDB.rec
  if type(r) ~= "table" then r = {}; NexLootDB.rec = r end
  if type(r.b) ~= "table" then r.b = {} end
  return r
end
function NL.RecOf(e)
  local db = NL.RecDB()
  local r = db and db.b[tonumber(e) or 0]
  return type(r) == "table" and r.d and r or nil
end
local function Name(n)
  if type(n) ~= "string" then return nil end
  n = strtrim((n:gsub("[|%c]", "")))
  return n ~= "" and n or nil
end
-- Ein Kill: -> "first" (noch nie), "new" (Rekord war geloescht), "record", "same" (genauso schnell), "kill"; dazu bisherige Bestzeit und
-- wann. nil: zaehlt nicht oder schon bekannt.
function NL.RecAdd(e, n, t, d)
  local db = NL.RecDB()
  e, t, d = tonumber(e), tonumber(t), tonumber(d)
  if not (db and e and e > 0 and t and d) then return nil end
  t, d = math.floor(t), math.floor(d + 0.5)
  if d < NL.REC_MIN or d > NL.REC_MAX then return nil end
  local r = type(db.b[e]) == "table" and db.b[e] or {}
  db.b[e] = r
  r.n = Name(n) or r.n
  if r.x and t <= r.x then return nil end
  if not r.d then
    r.d, r.t, r.ld, r.lt = d, t, d, t
    return r.x and "new" or "first"
  end
  if math.abs(t - (r.t or 0)) <= NL.REC_SAME or math.abs(t - (r.lt or 0)) <= NL.REC_SAME then return nil end
  local od, ot = r.d, r.t
  if not r.lt or t > r.lt then r.ld, r.lt = d, t end
  if d < od then r.d, r.t = d, t return "record", od, ot end
  return d == od and "same" or "kill", od, ot
end
-- Zeiten aus einer Nachricht: Unsinn wird nil
function NL.RecClean(d, t, ld, lt, x)
  local now = NL.Now()
  local function ok(dd, tt) return dd and tt and dd >= NL.REC_MIN and dd <= NL.REC_MAX and tt > 1e9 and tt < now + 600 end
  if not ok(d, t) then d, t = nil, nil end
  if not ok(ld, lt) then ld, lt = nil, nil end
  if not (x and x > 1e9 and x < now + 600) then x = nil end
  return d, t, ld, lt, x
end
-- Stand eines anderen dazunehmen -> true, wenn sich etwas geaendert hat
function NL.RecMerge(e, n, d, t, ld, lt, x)
  local db = NL.RecDB()
  e = tonumber(e)
  if not (db and e and e > 0) then return false end
  d, t, ld, lt, x = NL.RecClean(d, t, ld, lt, x)
  local r = type(db.b[e]) == "table" and db.b[e] or {}
  local ch = false
  if x and x > (r.x or 0) then
    r.x = x
    if r.t and r.t <= x then r.d, r.t = nil, nil end
    if r.lt and r.lt <= x then r.ld, r.lt = nil, nil end
    ch = true
  end
  local x0 = r.x or 0
  if lt and lt > x0 and (not r.lt or lt > r.lt + NL.REC_SAME) then r.ld, r.lt = ld, lt; ch = true end
  if t and t > x0 and (not r.d or d < r.d) then r.d, r.t = d, t; ch = true end
  if not r.d and r.ld then r.d, r.t = r.ld, r.lt end
  if not r.lt and r.d then r.ld, r.lt = r.d, r.t end
  if not r.n and Name(n) then r.n = Name(n); ch = true end
  if r.d or r.x then db.b[e] = r end
  return ch
end
-- Webapp (Companion-App ab 1.22.4): Bestzeiten aus allen Logs und den Bosskaempfen aller Spieler - { { e, n, d, t, ld, lt }, ... }.
-- Damit kennt dieser PC den Stand der Gilde auch von Abenden, an denen er nicht dabei war.
function NL.ApplyWebRec(l)
  if type(l) ~= "table" or not NL.RecDB() then return 0 end
  local n = 0
  for _, r in ipairs(l) do
    if type(r) == "table" and NL.RecMerge(r.e, r.n, tonumber(r.d), tonumber(r.t), tonumber(r.ld), tonumber(r.lt)) then n = n + 1 end
  end
  if l[1] then NL.recWeb = true end
  return n
end
-- Die gespeicherten Bosskaempfe der letzten Raidabende (jeder hat seine eigenen). Nur Raid-Bosse: die Dungeons aus Classic haben
-- Boss-IDs unter 610 (Schwarzfelsspitze zaehlt also nicht).
function NL.RecSeed()
  local c = NexLootDB and NexLootDB.cons
  if not (c and type(c.sess) == "table" and NL.RecDB()) then return 0 end
  local l, n = {}, 0
  for _, s in ipairs(c.sess) do
    for _, b in ipairs(type(s) == "table" and type(s.b) == "table" and s.b or {}) do
      if type(b) == "table" and b.ok and (tonumber(b.e) or 0) >= 610 and (tonumber(b.d) or 0) > 0 then l[#l + 1] = b end
    end
  end
  table.sort(l, function(a, b) return (tonumber(a.st or a.t) or 0) < (tonumber(b.st or b.t) or 0) end)
  for _, b in ipairs(l) do if NL.RecAdd(b.e, b.n, b.st or b.t, b.d) then n = n + 1 end end
  return n
end
-- Wipes an diesem Boss, die hier gespeichert sind (fuer "erster Kill nach 15 Wipes")
function NL.RecWipes(e)
  local n, c = 0, NexLootDB and NexLootDB.cons
  for _, s in ipairs(c and type(c.sess) == "table" and c.sess or {}) do
    for _, b in ipairs(type(s) == "table" and type(s.b) == "table" and s.b or {}) do
      if type(b) == "table" and b.e == e and not b.ok and (tonumber(b.d) or 0) >= 20 then n = n + 1 end
    end
  end
  return n
end

---------------------------------------------------------------
-- Texte
---------------------------------------------------------------
function NL.RecTime(d) d = math.max(0, math.floor(tonumber(d) or 0)) return format("%d:%02d", math.floor(d / 60), d % 60) end
function NL.RecDay(t) return date((NL.Now() - (t or 0) > 300 * 86400) and "%d.%m.%Y" or "%d.%m.", t or 0) end
local function Diff(s)
  if s >= 60 then return T("%s Minuten", NL.RecTime(s)) end
  return s == 1 and T("1 Sekunde") or T("%d Sekunden", s)
end
-- Ueberschrift, Zeile darunter, Zeile im Chat (endet mit dem Datum, das schon einen Punkt hat). sure = der Stand der Gilde ist bekannt (sonst nur "Bestzeit")
function NL.RecText(st, n, d, od, ot, sure, wipes)
  local tm = NL.RecTime(d)
  if st == "first" and sure then
    if (wipes or 0) > 1 then return T("ERSTER KILL"), T("nach %d Wipes", wipes), T("%s besiegt in %s – der erste Kill nach %d Wipes!", n, tm, wipes), true end
    if wipes == 1 then return T("ERSTER KILL"), T("nach 1 Wipe"), T("%s besiegt in %s – der erste Kill nach 1 Wipe!", n, tm), true end
    return T("ERSTER KILL"), T("gleich beim ersten Versuch"), T("%s besiegt in %s – gleich beim ersten Versuch!", n, tm), true
  elseif st == "new" and sure then
    return T("NEUER GILDENREKORD"), "", T("%s besiegt in %s – neuer Gildenrekord!", n, tm), true
  elseif st == "record" then
    local df, day = Diff(od - d), NL.RecDay(ot)
    return T(sure and "NEUER GILDENREKORD" or "NEUE BESTZEIT"), T("%s schneller als am %s", df, day),
      T(sure and "%s besiegt in %s – neuer Gildenrekord! %s schneller als am %s" or "%s besiegt in %s – neue Bestzeit! %s schneller als am %s", n, tm, df, day), true
  elseif st == "same" then
    return T(sure and "GILDENREKORD EINGESTELLT" or "BESTZEIT EINGESTELLT"), T("genauso schnell wie am %s", NL.RecDay(ot)),
      T("%s besiegt in %s – genauso schnell wie am %s", n, tm, NL.RecDay(ot)), true
  elseif st == "kill" then
    return T("BOSS BESIEGT"), T(sure and "Gildenrekord: %s vom %s" or "Bestzeit: %s vom %s", NL.RecTime(od), NL.RecDay(ot)),
      T(sure and "%s besiegt in %s. Gildenrekord: %s vom %s" or "%s besiegt in %s. Bestzeit: %s vom %s", n, tm, NL.RecTime(od), NL.RecDay(ot)), false
  end
  return T("BOSS BESIEGT"), "", T("%s besiegt in %s.", n, tm), false
end

---------------------------------------------------------------
-- Einblendung: oben in der Mitte, faengt keine Klicks. Rekord und erster Kill: goldener Glanz und ein Ton.
---------------------------------------------------------------
NL.REC_SOUNDS = { "UI_LEGENDARY_LOOT_TOAST", "UI_EPICLOOT_TOAST", "IG_QUEST_LIST_COMPLETE" }
local function Fade(t, r, g, b, a1, a2)
  t:SetColorTexture(1, 1, 1, 1)
  local ok = t.SetGradient and CreateColor and pcall(t.SetGradient, t, "HORIZONTAL", CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
  if not ok and t.SetGradientAlpha then ok = pcall(t.SetGradientAlpha, t, "HORIZONTAL", r, g, b, a1, r, g, b, a2) end
  if not ok then t:SetColorTexture(r, g, b, math.max(a1, a2) * 0.6) end
end
local function Halves(f, layer, h, y, r, g, b, a) -- ein Streifen, der nach beiden Seiten auslaeuft
  local l, m = f:CreateTexture(nil, layer), f:CreateTexture(nil, layer)
  l:SetPoint("TOPLEFT", f, "TOPLEFT", 0, y)
  l:SetPoint("TOPRIGHT", f, "TOP", 0, y)
  l:SetHeight(h)
  m:SetPoint("TOPLEFT", f, "TOP", 0, y)
  m:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, y)
  m:SetHeight(h)
  Fade(l, r, g, b, 0, a)
  Fade(m, r, g, b, a, 0)
  return { l, m }
end
function NL.RecPlace(f)
  local p = (NL.RecDB() or {}).pos
  f:ClearAllPoints()
  f:SetPoint("TOP", UIParent, "TOP", type(p) == "table" and tonumber(p.x) or 0, type(p) == "table" and tonumber(p.y) or -285) -- (unter der Boss-Meldung des Spiels: BossBanner, 120 bis 276 vom oberen Rand)
end
local function Build()
  local f = CreateFrame("Frame", "NexLootRecordFrame", UIParent)
  NL.recWin = f
  local W, H = 480, 116
  f:SetSize(W, H)
  f:SetFrameStrata("HIGH")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(false)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) if self.test then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local db, x, top, px, ptop = NL.RecDB(), self:GetCenter(), self:GetTop(), UIParent:GetCenter(), UIParent:GetTop()
    if db and x and top and px and ptop then db.pos = { x = math.floor(x - px + 0.5), y = math.floor(top - ptop + 0.5) } end
    NL.RecPlace(self)
    if self.test then self.tm = 0.4 end -- (beim Verschieben nicht verschwinden)
  end)
  f.bg = Halves(f, "BACKGROUND", H, 0, 0.02, 0.02, 0.04, 0.82)
  f.l1 = Halves(f, "BORDER", 2, 0, 1, 0.82, 0, 0.95)
  f.l2 = Halves(f, "BORDER", 2, -(H - 2), 1, 0.82, 0, 0.95)
  f.glow = Halves(f, "BORDER", H - 4, -2, 1, 0.72, 0.10, 0.16)
  f.shine = f:CreateTexture(nil, "ARTWORK")
  f.shine:SetSize(110, H - 4)
  f.shine:SetColorTexture(1, 0.95, 0.75, 0.22)
  if f.shine.SetBlendMode then f.shine:SetBlendMode("ADD") end
  f.shine:Hide()
  local function FS(font, y, path, size)
    local s = f:CreateFontString(nil, "OVERLAY", font)
    s:SetPoint("TOP", 0, y)
    s:SetWidth(W - 20)
    s:SetWordWrap(false)
    if path and s.SetFont then pcall(s.SetFont, s, path, size, "OUTLINE") end
    return s
  end
  f.title = FS("GameFontNormal", -11)
  f.name = FS("GameFontHighlightLarge", -28, "Fonts\\MORPHEUS.TTF", 22)
  f.time = FS("GameFontHighlightHuge", -54, "Fonts\\FRIZQT__.TTF", 28)
  f.sub = FS("GameFontHighlight", -90)
  f.hint = FS("GameFontNormalSmall", -(H + 4))
  f:SetScript("OnUpdate", function(self, el)
    local t = (self.tm or 0) + (el or 0)
    self.tm = t
    local hold = self.hold or 7
    if t < 0.35 then self:SetAlpha(t / 0.35)
    elseif t < hold then self:SetAlpha(1)
    elseif t < hold + 1 then self:SetAlpha(1 - (t - hold))
    else self:Hide() return end
    local p = self.gold and (t - 0.3) / 1.2 or -1
    if p > 0 and p < 1 then
      self.shine:ClearAllPoints()
      self.shine:SetPoint("TOPLEFT", self, "TOPLEFT", p * (W - 110), -2)
      self.shine:SetAlpha(math.sin(p * math.pi))
      self.shine:Show()
    elseif self.shine:IsShown() then self.shine:Hide() end
  end)
  f:SetScript("OnHide", function(self) self:EnableMouse(false); self.test = nil end)
  f:Hide()
  return f
end
-- o = { title, name, d, sub, gold, test }
function NL.RecBanner(o)
  local f = NL.recWin or Build()
  f.test, f.gold = o.test or nil, o.gold or nil
  f.tm, f.hold = 0, o.test and 20 or 7
  f.title:SetText(o.title or "")
  f.name:SetText(o.name or "")
  f.time:SetText(NL.RecTime(o.d))
  f.sub:SetText(o.sub or "")
  f.hint:SetText(o.test and T("Vorschau – zum Verschieben mit der Maus ziehen") or "")
  if o.gold then f.title:SetTextColor(1, 0.82, 0); f.time:SetTextColor(1, 0.86, 0.35) else f.title:SetTextColor(0.72, 0.70, 0.78); f.time:SetTextColor(1, 1, 1) end
  for _, x in ipairs({ f.l1, f.l2 }) do for _, t in ipairs(x) do t:SetAlpha(o.gold and 1 or 0.35) end end
  for _, t in ipairs(f.glow) do t:SetShown(o.gold and true or false) end
  f.shine:Hide()
  NL.RecPlace(f)
  f:SetAlpha(0)
  f:EnableMouse(o.test and true or false)
  f:Show()
  if o.gold and PlaySound and SOUNDKIT then
    for _, k in ipairs(NL.REC_SOUNDS) do if SOUNDKIT[k] then pcall(PlaySound, SOUNDKIT[k]) break end end
  end
end
function NL.RecTest()
  local e, r
  for k, v in pairs((NL.RecDB() or { b = {} }).b) do if type(v) == "table" and v.d and v.n and (not r or (v.lt or 0) > (r.lt or 0)) then e, r = k, v end end
  local n, d = r and r.n or "Onyxia", r and r.d or 391
  local title, sub = NL.RecText("record", n, d, d + 41, NL.Now() - 7 * 86400, true)
  NL.RecBanner({ title = title, name = n, d = d, sub = sub, gold = true, test = true })
  return e
end
function NL.RecOn() local db = NL.RecDB() return db ~= nil and not db.off end
function NL.RecSet(on)
  local db = NL.RecDB()
  if not db then return end
  db.off = (not on) or nil
  say(on and "Boss-Rekorde: Die Einblendung nach einem Kill ist an." or "Boss-Rekorde: Die Einblendung nach einem Kill ist aus. Die Zeiten werden weiter gemerkt.")
  if NL.RefreshRec then NL.RefreshRec() end
end

---------------------------------------------------------------
-- Kill im Raid. Die Dauer kommt aus GetTime() von Pull bis Ende (auf die Sekunde gerundet).
---------------------------------------------------------------
function NL.RecCounts()
  if not (IsInRaid and IsInRaid()) or (TEST and TEST.on) then return false end
  if (GetNumGroupMembers and GetNumGroupMembers() or 0) < 8 then return false end
  local inst, kind
  if IsInInstance then inst, kind = IsInInstance() end
  if not (inst and kind == "raid") then return false end
  return NL.ConsTrackOn() and true or false
end
-- Kennt dieser PC den Stand der Gilde? Offizier mit eigenen Zeiten, die Webapp, oder ein Offizier hat sie in diesem Raid geschickt
function NL.RecSure()
  if NL.recHeard or NL.recWeb then return true end
  if not CanEditDB(ME) then return false end
  for _, r in pairs(NL.RecDB().b) do if type(r) == "table" and r.d then return true end end
  return false
end
function NL.RecKill(run)
  if not (run and NexLootDB and run.e and run.e > 0 and run.d) or not NL.RecCounts() then return nil end
  local n = Name(run.n) or T("Boss")
  local st, od, ot = NL.RecAdd(run.e, run.n, run.t, run.d)
  if not st then return nil end
  local title, sub, line, gold = NL.RecText(st, n, math.floor(run.d + 0.5), od, ot, NL.RecSure(), st == "first" and NL.RecWipes(run.e) or 0)
  say(line)
  if NL.RecOn() then NL.RecBanner({ title = title, name = n, d = math.floor(run.d + 0.5), sub = sub, gold = gold }) end
  if NL.RefreshRec then NL.RefreshRec() end
  NL.RecSoon(6 + math.random(0, 100) / 10)
  return st
end

---------------------------------------------------------------
-- Abgleich im Raid: Offiziere und der Raidleiter schicken, was in diesem Raid noch niemand gesagt hat (BR). Alle hoeren zu.
---------------------------------------------------------------
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function To36(n)
  n = math.floor(tonumber(n) or 0)
  if n <= 0 then return "" end
  local s = ""
  while n > 0 do local d = n % 36; s = B36:sub(d + 1, d + 1) .. s; n = (n - d) / 36 end
  return s
end
NL.recSaid, NL.recPend, NL.recAskAt = {}, {}, -1000
local function CanTell(who)
  if CanEditDB(who) then return true end
  local u = UnitOf(who)
  return u and UnitIsGroupLeader and UnitIsGroupLeader(u) and true or false
end
local function Said(e, r)
  local s = NL.recSaid[e]
  if not s then s = {}; NL.recSaid[e] = s end
  if r.d and (not s.d or r.d < s.d) then s.d = r.d end
  if r.lt and r.lt > (s.lt or 0) then s.lt = r.lt end
  if r.x and r.x > (s.x or 0) then s.x = r.x; s.d = r.d end
end
function NL.RecNews() -- Bosse, zu denen ich etwas weiss, das hier noch niemand gesagt hat
  local l = {}
  for e, r in pairs((NL.RecDB() or { b = {} }).b) do
    if type(r) == "table" then
      local s = NL.recSaid[e]
      if (r.d and (not s or not s.d or r.d < s.d)) or (r.lt and r.lt > ((s and s.lt) or 0) + NL.REC_SAME) or (r.x and r.x > ((s and s.x) or 0)) then l[#l + 1] = e end
    end
  end
  table.sort(l)
  return l
end
function NL.RecSend()
  if not (IsInRaid and IsInRaid()) or (TEST and TEST.on) or not CanTell(ME) then return 0 end
  local db, cur, n = NL.RecDB(), "", 0
  for _, e in ipairs(NL.RecNews()) do
    local r = db.b[e]
    local x = table.concat({ e, r.d or "", To36(r.t), r.ld or "", To36(r.lt), To36(r.x), (NL.Utf8Cut(NL.SuEnc(r.n or ""), 60):gsub("%%%x?$", "")) }, ":")
    if cur ~= "" and #cur + 1 + #x > 240 then Send("BR\t1\t" .. cur, true); cur = "" end
    cur = (cur == "") and x or (cur .. ";" .. x)
    Said(e, r)
    n = n + 1
  end
  if cur ~= "" then Send("BR\t1\t" .. cur, true) end
  return n
end
function NL.RecSoon(sec) -- nach ein paar Sekunden schicken (nie mitten im Bosskampf)
  if NL.recWait or not (IsInRaid and IsInRaid()) then return end
  NL.recWait = true
  C_Timer.After(sec, function()
    NL.recWait = nil
    if NL.EncounterOn() or NL.recRun then return NL.RecSoon(20) end
    NL.RecSend()
  end)
end
function NL.RecOnMsg(who, mine, msg)
  if mine then return end
  local _, v, body = strsplit("\t", msg)
  if tonumber(v) ~= 1 or not body then return end
  if not CanTell(who) then
    if not next(NL.rankOf) and #NL.recPend < 20 then NL.recPend[#NL.recPend + 1] = { who, msg } end -- (Gildenliste noch nicht da)
    return
  end
  local ch = false
  for _, x in ipairs(NL.Split(body, ";")) do
    local f = NL.Split(x, ":")
    local e = tonumber(f[1])
    if e and e > 0 and e < 1e7 then
      local d, t, ld, lt, xt = NL.RecClean(tonumber(f[2]), tonumber(f[3] or "", 36), tonumber(f[4]), tonumber(f[5] or "", 36), tonumber(f[6] or "", 36))
      if NL.RecMerge(e, NL.SuDec(f[7] or ""), d, t, ld, lt, xt) then ch = true end
      Said(e, { d = d, lt = lt, x = xt })
    end
  end
  NL.recHeard = true
  if ch and NL.RefreshRec then NL.RefreshRec() end
end
NL.X_MSG = NL.X_MSG or {}
NL.X_MSG.BR = function(who, mine, msg) NL.RecOnMsg(who, mine, msg) end
function NL.RecDelete(e)
  local r = NL.RecDB() and NL.RecDB().b[e]
  if not (r and CanEditDB(ME)) then return false end
  r.x, r.d, r.t, r.ld, r.lt = math.max(NL.Now(), (r.x or 0) + 1), nil, nil, nil, nil
  say(T("Rekord gelöscht: %s", r.n or ("#" .. e)))
  NL.RecSoon(2)
  if NL.RefreshRec then NL.RefreshRec() end
  return true
end

do
  local f, inRaid, n0 = CreateFrame("Frame"), false, 0
  for _, e in ipairs({ "PLAYER_LOGIN", "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "GUILD_ROSTER_UPDATE" }) do pcall(f.RegisterEvent, f, e) end
  local function Done(run)
    NL.recRun = nil
    run.d = run.d or (GetTime() - run.g)
    local ok, err = pcall(NL.RecKill, run)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
  f:SetScript("OnEvent", function(_, event, a1, a2, _, _, a5)
    if not NexLootDB then return end
    if event == "PLAYER_LOGIN" then
      C_Timer.After(5, function() pcall(NL.RecSeed) end)
    elseif event == "ENCOUNTER_START" then
      NL.recRun = { e = tonumber(Plain(a1)) or 0, n = Plain(a2), g = GetTime(), t = NL.Now() }
    elseif event == "ENCOUNTER_END" then
      local run = NL.recRun
      if not run then return end
      if run.e == 0 then run.e = tonumber(Plain(a1)) or 0 end
      if not Name(run.n) then run.n = Plain(a2) end
      run.d = GetTime() - run.g
      local ok = Plain(a5)
      if ok == 1 or ok == true then Done(run)
      elseif ok ~= nil then NL.recRun = nil -- (Wipe)
      else C_Timer.After(5, function() if NL.recRun == run then NL.recRun = nil end end) end -- (noch geheim: dann sagt es BOSS_KILL)
    elseif event == "BOSS_KILL" then
      local run, e = NL.recRun, tonumber(Plain(a1))
      if run and (not e or run.e == 0 or run.e == e) then
        if run.e == 0 then run.e = e or 0 end
        if not Name(run.n) then run.n = Plain(a2) end
        Done(run)
      end
    elseif event == "GUILD_ROSTER_UPDATE" then
      if #NL.recPend > 0 and next(NL.rankOf) then
        local l = NL.recPend
        NL.recPend = {}
        for _, x in ipairs(l) do pcall(NL.RecOnMsg, x[1], false, x[2]) end
      end
    else -- Gruppe
      local now = IsInRaid and IsInRaid() or false
      local n = now and GetNumGroupMembers and GetNumGroupMembers() or 0
      if now and not inRaid then
        NL.recSaid, NL.recHeard, NL.recAskAt = {}, nil, GetTime()
        NL.RecSoon(15 + math.random(0, 150) / 10)
      elseif now and n > n0 and GetTime() - NL.recAskAt >= 120 then -- jemand ist dazugekommen: noch einmal alles
        NL.recSaid, NL.recAskAt = {}, GetTime()
        NL.RecSoon(20 + math.random(0, 150) / 10)
      elseif not now and inRaid then
        NL.recSaid, NL.recHeard, NL.recPend = {}, nil, {}
      end
      inRaid, n0 = now, n
    end
  end)
end

---------------------------------------------------------------
-- Seite "Rekorde" im Hauptfenster
---------------------------------------------------------------
do
  local C = NL.C
  local w = NL.Page("NexLootRecordsFrame", "rec")
  local u = { rows = {} }
  NL.recPage, NL.recUI = w, u
  local X = { 14, 330, 424, 520 } -- Boss, Rekord, am, letzter Kill
  local function FS(parent, font, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, y)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
  end
  u.head = FS(w, "GameFontNormalSmall", 14, -16, 300)
  NL.SetTC(u.head, C.faint)
  NL.SetT(u.head, "BOSS-REKORDE")
  u.th = {}
  for i, t in ipairs({ "Boss", "Rekord", "am", "Letzter Kill" }) do
    u.th[i] = FS(w, "GameFontNormalSmall", X[i] + (i == 1 and 8 or 0), -40, (X[i + 1] or 730) - X[i] - 10)
    NL.SetTC(u.th[i], C.dim)
    NL.SetT(u.th[i], t)
  end
  u.box = Panel(w, C.box, 1)
  u.box:SetPoint("TOPLEFT", 12, -58)
  u.box:SetPoint("BOTTOMRIGHT", -12, 52)
  u.scroll = ScrollArea(u.box, 2)
  u.scroll:SetPoint("TOPLEFT", 0, -3)
  u.scroll:SetPoint("BOTTOMRIGHT", -10, 3)
  u.scroll.step = 26
  u.content = CreateFrame("Frame", nil, u.scroll)
  u.content:SetSize(712, 10)
  u.scroll:SetScrollChild(u.content)
  u.empty = FS(u.box, "GameFontDisable", 12, -14, 690)
  u.empty:SetWordWrap(true)
  NL.SetT(u.empty, "Noch keine Boss-Zeiten. NexLoot merkt sich ab jetzt jeden Kill in euren Raids.")
  local function Row(i)
    if u.rows[i] then return u.rows[i] end
    local r = CreateFrame("Frame", nil, u.content, "BackdropTemplate")
    r:SetSize(712, 25)
    r:SetPoint("TOPLEFT", 4, -(i - 1) * 26)
    r:SetBackdrop({ bgFile = WHITE })
    r:SetBackdropColor(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
    r.name = FS(r, "GameFontHighlight", 6, -6, 300)
    r.time = FS(r, "GameFontNormal", X[2] - 16, -6, 80)
    r.day = FS(r, "GameFontHighlightSmall", X[3] - 16, -7, 90)
    NL.SetTC(r.day, C.dim)
    r.last = FS(r, "GameFontHighlightSmall", X[4] - 16, -7, 170)
    r.del = FlatButton(r, "X", 18, 18)
    r.del:SetPoint("RIGHT", -10, 0)
    r.del:SetScript("OnClick", function(self)
      local e, x = self.e, NL.RecOf(self.e)
      if not x then return end
      NL.Confirm("recdel", T("Rekord von %s löschen?\n\nGilt für alle. Der nächste Kill ist dann der neue Rekord.", x.n or "?"), function() NL.RecDelete(e) end, nil,
        "NexLoot - Rekorde", { yes = "Löschen", no = "Abbrechen", cancel = true })
    end)
    r.del:Tip("ANCHOR_RIGHT", function() return "Rekord löschen" end)
    u.rows[i] = r
    return r
  end
  u.onL = FS(w, "GameFontHighlight", 14, 0, 240)
  u.onL:ClearAllPoints()
  u.onL:SetPoint("BOTTOMLEFT", 14, 22)
  NL.SetT(u.onL, "Nach dem Kill einblenden")
  u.on = FlatButton(w, "an", 44, 22)
  u.on:SetPoint("BOTTOMLEFT", 236, 17)
  u.on:SetScript("OnClick", function() NL.RecSet(not NL.RecOn()) end)
  u.test = FlatButton(w, "Vorschau", 90, 22)
  u.test:SetPoint("LEFT", u.on, "RIGHT", 8, 0)
  u.test:SetScript("OnClick", function() NL.RecTest() end)
  u.test.tipKeep = true
  u.test:Tip("ANCHOR_TOP", function() return "Vorschau", "Zeigt die Einblendung. Mit der Maus kannst du sie dabei an eine andere Stelle ziehen." end)
  function NL.RefreshRec()
    if not w:IsShown() then return end
    local l, off = {}, CanEditDB(ME)
    for e, r in pairs((NL.RecDB() or { b = {} }).b) do if type(r) == "table" and r.d then l[#l + 1] = { e = e, r = r } end end
    table.sort(l, function(a, b) -- die Reihenfolge des letzten Raidabends
      local x, y = a.r.lt or 0, b.r.lt or 0
      if x ~= y then return x < y end
      return a.e < b.e
    end)
    for i, x in ipairs(l) do
      local row, r = Row(i), x.r
      row.name:SetText(r.n or ("#" .. x.e))
      row.time:SetText(NL.RecTime(r.d))
      row.day:SetText(NL.RecDay(r.t))
      if r.lt == r.t then row.last:SetText("|cffffd100" .. T("der Rekord") .. "|r")
      else row.last:SetText(T("%s am %s", NL.RecTime(r.ld), NL.RecDay(r.lt))) end
      row.del.e = x.e
      row.del:SetShown(off and true or false)
      row:Show()
    end
    for i = #l + 1, #u.rows do u.rows[i]:Hide() end
    u.content:SetHeight(math.max(10, #l * 26))
    u.empty:SetShown(#l == 0)
    NL.ScrollUpdate(u.scroll)
    u.on:SetLabel(NL.RecOn() and "an" or "aus")
    u.on:SetActive(NL.RecOn())
  end
  w:SetScript("OnShow", function() NL.RefreshRec() end)
end

function NL.RecCmd(rest)
  rest = strtrim((rest or ""):lower())
  if rest == "test" or rest == "vorschau" or rest == "preview" then NL.RecTest() return end
  if rest == "an" or rest == "on" then return NL.RecSet(true) end
  if rest == "aus" or rest == "off" then return NL.RecSet(false) end
  NL.ShowPage(NL.recPage)
end
NL.SLASH = NL.SLASH or {}
for _, k in ipairs({ "rekorde", "rekord", "records", "record" }) do NL.SLASH[k] = NL.RecCmd end
