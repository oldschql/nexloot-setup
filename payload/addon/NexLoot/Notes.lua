-- NexLoot: Einteilungen - ein Fenster wie die MRT-Notiz: wer welchen Segen, Fluch, Seelenstein ... macht (aus dem Raid-Setup)
-- und eine Notiz des Raidleiters. Der Raidleiter (oder ein Offizier) teilt es mit "Allen zeigen": bei allen im Raid mit NexLoot
-- geht das Fenster auf, mit genau seinem Stand.
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local ipairs, type, tostring, tonumber, math, table, format, strsplit = ipairs, type, tostring, tonumber, math, table, format, strsplit

---------------------------------------------------------------
-- Nachrichten (an den Raid):
--   NT <nid> <i>/<n> <zeigen 0/1> <Teil>   die Einteilung in Teilen: "N1~Setup~Start~Titel~Von~Zuteilungen~Notiz"
--                                          (Zuteilungen wie im Raid-Setup, NL.EncBuffs; Texte %-kodiert wie dort)
--   NQ                                     nach dem Betreten / Reload: "hat jemand die Einteilung?" - wer sie zuletzt geteilt hat, schickt sie
-- NexLootDB.note = { id = Setup, t = Text, at, by } (eigene Notiz), NexLootDB.noteAuto = false: nicht von selbst oeffnen
---------------------------------------------------------------
NL.NOTE_MAX = 600
NL.noteIn, NL.noteParts, NL.noteSent = nil, {}, nil

function NL.NoteCanSend()
  if not (IsInGroup and IsInGroup()) then return CanEditDB(ME) end
  return (CanEditDB(ME) or CanHost(ME)) and true or false
end
local function Trusted(who)
  if who == ME then return true end
  if not UnitOf(who) then return false end
  return (CanHost(who) or CanEditDB(who)) and true or false
end
-- eigene Einteilung aus dem Raid-Setup: Setup, Kategorie, Eintraege mit Zuteilung
function NL.NoteLocal()
  local e = NL.CurrentSetup and NL.CurrentSetup() or nil
  local k = e and NL.CurrentCat and NL.CurrentCat(e) or nil
  local bf = {}
  if e then
    for _, p in ipairs(NL.SuBfC(e, k)) do
      if p.b.asg and p.x.a and #p.x.a > 0 then bf[#bf + 1] = { id = p.b.id, a = p.x.a } end
    end
  end
  local n = NexLootDB and type(NexLootDB.note) == "table" and NexLootDB.note or nil
  local title = e and (NL.SuTitle and NL.SuTitle(e, k) or e.title) or nil
  return { id = e and e.id or 0, starts = e and e.starts or nil, title = title, by = e and e.by or nil, bf = bf,
    text = n and n.t or "", from = ME, at = n and n.at or time(), loc = true }
end
-- was das Fenster zeigt: als Raidleiter / Offizier die eigene, sonst die geteilte (sonst die eigene aus dem Setup)
function NL.NoteData()
  local inn = NL.noteIn
  if inn and time() - (inn.got or 0) > 8 * 3600 then
    NL.noteIn = nil
    inn = nil
  end
  if NL.NoteCanSend() or not inn then return NL.NoteLocal() end
  return inn
end

---------------------------------------------------------------
-- Verschicken / Empfangen
---------------------------------------------------------------
function NL.NoteEncode(d)
  return table.concat({ "N1", tostring(d.id or 0), tostring(d.starts or ""), NL.SuEnc(d.title or ""), NL.SuEnc(d.by or ""),
    NL.EncBuffs(d.bf or {}), NL.SuEnc(NL.Utf8Cut(d.text or "", NL.NOTE_MAX)) }, "~")
end
function NL.NoteDecode(s)
  local f = NL.Split(s or "", "~")
  if f[1] ~= "N1" or #f < 7 then return nil end
  local bf = {}
  for _, b in ipairs(NL.DecBuffs(f[6])) do
    local id = NL.RB_ALIAS[b.id] or b.id
    if NL.RB_BY[id] and b.a and #b.a > 0 then bf[#bf + 1] = { id = id, a = b.a } end
  end
  local title, by = NL.SuText(NL.SuDec(f[4]), 80) or "", NL.SuName(NL.SuDec(f[5])) or ""
  return { id = tonumber(f[2]) or 0, starts = tonumber(f[3]), title = (title ~= "") and title or nil, by = (by ~= "") and by or nil,
    bf = bf, text = NL.SuDec(f[7]) }
end
function NL.NoteSend(show)
  if not NL.NoteCanSend() then say("Teilen dürfen der Raidleiter, Assistenten und Offiziere.") return false end
  if not (IsInRaid and IsInRaid()) and not (IsInGroup and IsInGroup()) then say("Teilen geht nur in einer Gruppe.") return false end
  local d = NL.NoteLocal()
  local parts = NL.SuParts(NL.NoteEncode(d))
  local nid = tostring(math.random(1000, 9999))
  for i, piece in ipairs(parts) do Send(format("NT\t%s\t%d/%d\t%s\t%s", nid, i, #parts, show and "1" or "0", piece), "mid") end
  NL.noteSent = { at = time() }
  return true
end
function NL.NoteOnPart(who, mine, msg)
  local _, nid, pos, show, piece = strsplit("\t", msg)
  local i, n = tostring(pos or ""):match("^(%d+)/(%d+)$")
  i, n = tonumber(i), tonumber(n)
  if not (i and n and n >= 1 and n <= 40 and i >= 1 and i <= n) or not Trusted(who) then return end
  local p = NL.noteParts[who]
  if not p or p.nid ~= nid then
    p = { nid = nid, n = n, got = {}, count = 0, at = GetTime() }
    NL.noteParts[who] = p
  end
  if not p.got[i] then
    p.got[i] = piece or ""
    p.count = p.count + 1
  end
  if p.count < p.n then return end
  NL.noteParts[who] = nil
  local d = NL.NoteDecode(table.concat(p.got))
  if not d then return end
  if mine then
    if show == "1" then NL.ShowNote() end
    return
  end
  d.from, d.got, d.at = who, time(), time()
  NL.noteIn = d
  if NL.noteSent and NL.noteSent.at < time() then NL.noteSent = nil end -- (jemand anderes hat neu geteilt)
  if show == "1" then
    say(T("%s hat die Einteilungen geteilt (/nex note).", ColorName(who)))
    if not (NexLootDB and NexLootDB.noteAuto == false) then NL.ShowNote() end
  end
  if NL.RefreshNote then NL.RefreshNote() end
end
function NL.NoteOnQuery(who, mine)
  if mine or not NL.noteSent or time() - NL.noteSent.at > 6 * 3600 or not NL.NoteCanSend() then return end
  if NL.noteAnswer then return end
  NL.noteAnswer = true -- (hoechstens alle 30 s: eine Antwort erreicht alle, die gefragt haben)
  local wait = math.max(math.random(10, 40) / 10, 30 - (GetTime() - (NL.noteAnswerAt or -1000)))
  C_Timer.After(wait, function()
    NL.noteAnswer = nil
    NL.noteAnswerAt = GetTime()
    if NL.noteSent and IsInGroup() then NL.NoteSend(false) end
  end)
end
NL.X_MSG = NL.X_MSG or {}
NL.X_MSG.NT = function(who, mine, msg) NL.NoteOnPart(who, mine, msg) end
NL.X_MSG.NQ = function(who, mine) NL.NoteOnQuery(who, mine) end
do
  local f = CreateFrame("Frame")
  pcall(f.RegisterEvent, f, "GROUP_ROSTER_UPDATE")
  pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
  local was = false
  f:SetScript("OnEvent", function(_, event, isLogin, isReload)
    if not NexLootDB then return end
    local now = IsInRaid and IsInRaid() or false
    if now and (not was or (event == "PLAYER_ENTERING_WORLD" and (isLogin or isReload))) and not NL.NoteCanSend() then
      C_Timer.After(8, function() if IsInRaid() and not NL.noteIn then Send("NQ", true) end end)
    end
    if not now and was then NL.noteIn = nil end
    was = now
  end)
end

---------------------------------------------------------------
-- Texte
---------------------------------------------------------------
NL.NOTE_SECS = {
  { key = "b", title = "BUFFS", test = function(b) return b.k == "b" and not b.tgt end },
  { key = "d", title = "FLÜCHE & DEBUFFS", test = function(b) return b.k == "d" end },
  { key = "t", title = "AUF SPIELER", test = function(b) return b.tgt == true end },
}
local function Who(b, a, plain)
  local n = plain and a.n or ColorName(a.n)
  if a.t and b.tgt then return T("%s auf %s", n, plain and a.t or ColorName(a.t)) end
  return n
end
-- { { title, lines = { { icon, label, who, mine } } } }, eigene Aufgaben, "fuer dich"
function NL.NoteSections(d, plain)
  local secs, mine, forMe = {}, {}, {}
  for _, sec in ipairs(NL.NOTE_SECS) do
    local lines = {}
    for _, x in ipairs(d.bf or {}) do
      local b = NL.RB_BY[x.id]
      if b and sec.test(b) then
        local ws, my = {}, false
        for _, a in ipairs(x.a or {}) do
          ws[#ws + 1] = Who(b, a, plain)
          if a.n == ME then
            my = true
            mine[#mine + 1] = NL.RbTask(b, a)
          end
          if a.t == ME and b.tgt then forMe[#forMe + 1] = T("%s von %s", NL.RbName(b), plain and a.n or ColorName(a.n)) end
        end
        lines[#lines + 1] = { icon = b.i, label = NL.RbName(b), who = table.concat(ws, ", "), mine = my }
      end
    end
    if #lines > 0 then secs[#secs + 1] = { title = T(sec.title), lines = lines } end
  end
  return secs, mine, forMe
end
function NL.NoteHead(d)
  local parts = {}
  if d.title then parts[#parts + 1] = "|cffe8e4f4" .. d.title .. "|r" end
  if d.starts and NL.SuWhen then parts[#parts + 1] = NL.SuWhen(d) end
  if d.loc then
    if d.by and d.by ~= "" then parts[#parts + 1] = T("geplant von %s", d.by) end
  else
    parts[#parts + 1] = T("geteilt von %s", ColorName(d.from or "?"))
  end
  return table.concat(parts, "  ·  ")
end
-- als Text (zum Kopieren, z. B. in eine MRT-Notiz oder nach Discord)
function NL.NoteText(d)
  d = d or NL.NoteData()
  local out = {}
  if d.title then out[#out + 1] = d.title .. ((d.starts and NL.SuWhen) and (" - " .. NL.SuWhen(d)) or "") end
  local secs = NL.NoteSections(d, true)
  for _, sec in ipairs(secs) do
    out[#out + 1] = ""
    out[#out + 1] = sec.title
    for _, l in ipairs(sec.lines) do out[#out + 1] = l.label .. ": " .. l.who end
  end
  if d.text and d.text ~= "" then
    out[#out + 1] = ""
    out[#out + 1] = T("NOTIZ VOM RAIDLEITER")
    out[#out + 1] = d.text
  end
  return table.concat(out, "\n")
end

---------------------------------------------------------------
-- Fenster
---------------------------------------------------------------
local NW = 580 -- (0.56.18: breiter, vorher 440)
-- Hoehe eines umgebrochenen Texts: was das Spiel meldet, mindestens die geschaetzte Zahl der Zeilen (je Absatz Zeichen x 6 / Breite)
function NL.NoteTextH(fs, text, width)
  local n = 0
  for para in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do n = n + math.max(1, math.ceil(#para * 6.2 / math.max(60, width))) end
  local h = fs and fs.GetStringHeight and tonumber(fs:GetStringHeight()) or 0
  return math.max(h, n * 15, 14)
end
local v = { pool = {}, used = 0 }
NL.noteUI = v
local function Pool(kind)
  v.used = v.used + 1
  local o = v.pool[v.used]
  if o and o.kind == kind then
    o:Show()
    if kind == "fs" then o:SetTextColor(0.914, 0.902, 0.941) end
    return o
  end
  if o then o:Hide() end
  if kind == "fs" then
    o = v.child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    o:SetJustifyH("LEFT")
    o:SetWordWrap(true)
  elseif kind == "tex" then
    o = v.child:CreateTexture(nil, "ARTWORK")
  else -- Kasten mit eigener Ueberschrift und eigenem Text (ein Rahmen liegt ueber den Texten seines Eltern-Rahmens)
    o = CreateFrame("Frame", nil, v.child, "BackdropTemplate")
    o:SetBackdrop(FLAT)
    o.h = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    o.h:SetPoint("TOPLEFT", 10, -7)
    o.h:SetJustifyH("LEFT")
    o.t = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    o.t:SetJustifyH("LEFT")
    o.t:SetWordWrap(true)
  end
  o.kind = kind
  table.insert(v.pool, v.used, o)
  return o
end
local function BuildNote()
  if v.w then return v.w end
  local w = Window("NexLootNoteFrame", NW, 560, "NexLoot - Einteilungen")
  w:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -140)
  v.w = w
  v.head = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  v.head:SetPoint("TOPLEFT", 14, -40)
  v.head:SetWidth(NW - 28)
  v.head:SetJustifyH("LEFT")
  v.sf = ScrollArea(w, 2)
  v.sf:SetPoint("TOPLEFT", 10, -58)
  v.sf:SetPoint("BOTTOMRIGHT", -14, 66)
  v.child = CreateFrame("Frame", nil, v.sf)
  v.child:SetSize(NW - 26, 100)
  v.sf:SetScrollChild(v.child)
  v.foot = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  v.foot:SetPoint("BOTTOMLEFT", 14, 44)
  v.foot:SetWidth(NW - 28)
  v.foot:SetJustifyH("LEFT")
  NL.SetTC(v.foot, NL.C.faint)
  v.showB = FlatButton(w, "Allen zeigen", 104, 24)
  v.showB:SetPoint("BOTTOMLEFT", 14, 12)
  v.showB.active = true
  v.showB:Paint()
  v.showB:SetScript("OnClick", function() if NL.NoteSend(true) then say("Einteilungen geteilt - bei allen im Raid mit NexLoot geht das Fenster auf.") end end)
  v.showB:Tip("ANCHOR_TOP", function() return "Allen zeigen", "Schickt die Einteilungen und deine Notiz an alle im Raid - bei allen mit NexLoot geht dieses Fenster auf." end)
  v.editB = FlatButton(w, "Notiz bearbeiten ...", 130, 24)
  v.editB:SetPoint("LEFT", v.showB, "RIGHT", 6, 0)
  v.editB:SetScript("OnClick", function() NL.ShowNoteEdit() end)
  v.copyB = FlatButton(w, "Als Text kopieren", 128, 24)
  v.copyB:SetPoint("LEFT", v.editB, "RIGHT", 6, 0)
  v.copyB:SetScript("OnClick", function() NL.ShowNoteCopy() end)
  v.copyB:Tip("ANCHOR_TOP", function() return "Als Text kopieren", "Alles als einfacher Text, z. B. für eine MRT-Notiz oder Discord." end)
  v.autoB = FlatButton(w.header, "", 40, 20)
  v.autoB:SetPoint("RIGHT", w.close, "LEFT", -4, 0)
  v.autoB:SetScript("OnClick", function()
    NexLootDB.noteAuto = (NexLootDB.noteAuto == false) and nil or false
    NL.RefreshNote()
  end)
  v.autoB:Tip("ANCHOR_BOTTOM", function()
    if NexLootDB and NexLootDB.noteAuto == false then return "Nicht von selbst öffnen", "Teilt der Raidleiter die Einteilungen, bleibt das Fenster zu (/nex note öffnet es). Klick: wieder von selbst öffnen." end
    return "Von selbst öffnen", "Teilt der Raidleiter die Einteilungen, geht das Fenster auf. Klick: nicht mehr von selbst öffnen."
  end)
  w:SetScript("OnShow", function() NL.RefreshNote() end)
  return w
end
function NL.RefreshNote()
  local w = v.w
  if not (w and w:IsShown()) then return end
  local C = NL.C
  local d = NL.NoteData()
  for _, o in ipairs(v.pool) do o:Hide() end
  v.used = 0
  v.head:SetText(NL.NoteHead(d))
  local secs, mine, forMe = NL.NoteSections(d)
  local y, cw = -4, NW - 34
  -- eigene Aufgaben
  if #mine > 0 or #forMe > 0 then
    local box = Pool("box")
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 2, y)
    box:SetBackdropColor(ACCENT[1] * 0.22, ACCENT[2] * 0.22, ACCENT[3] * 0.22, 1)
    box:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    box.h:SetText("|cff6fa8ff" .. T("DEINE AUFGABEN") .. "|r")
    box.h:Show()
    local t = box.t
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 10, -23)
    t:SetWidth(cw - 20)
    local lines = {}
    for _, x in ipairs(mine) do lines[#lines + 1] = x end
    for _, x in ipairs(forMe) do lines[#lines + 1] = "|cffb9b4c9" .. T("Für dich:") .. "|r " .. x end
    t:SetText(table.concat(lines, "\n"))
    local th = NL.NoteTextH(t, table.concat(lines, "\n"), cw - 20)
    box:SetSize(cw, th + 32)
    y = y - th - 32 - 12
  end
  -- Abschnitte
  for _, sec in ipairs(secs) do
    local h = Pool("fs")
    h:SetFontObject("GameFontNormalSmall")
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 4, y)
    h:SetWidth(cw)
    h:SetText(sec.title)
    NL.HeadColor(h)
    local ln = Pool("tex")
    ln:ClearAllPoints()
    ln:SetPoint("TOPLEFT", 4, y - 15)
    ln:SetSize(cw - 4, 1)
    ln:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
    ln:SetTexCoord(0, 1, 0, 1)
    y = y - 22
    for _, l in ipairs(sec.lines) do
      local t = Pool("fs")
      t:SetFontObject("GameFontHighlight")
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", 30, y - 2)
      t:SetWidth(cw - 32)
      t:SetText("|cffb9b4c9" .. l.label .. ":|r  " .. l.who)
      local th = math.max(16, NL.NoteTextH(t, l.label .. ":  " .. (l.who:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), cw - 32))
      if l.mine then
        local hl = Pool("tex")
        hl:ClearAllPoints()
        hl:SetPoint("TOPLEFT", 2, y + 2)
        hl:SetSize(cw, th + 6)
        hl:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.20)
        hl:SetTexCoord(0, 1, 0, 1)
      end
      local ic = Pool("tex")
      ic:ClearAllPoints()
      ic:SetPoint("TOPLEFT", 6, y)
      ic:SetSize(16, 16)
      ic:SetTexture("Interface\\Icons\\" .. l.icon)
      ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      y = y - th - 6
    end
    y = y - 8
  end
  -- Notiz
  if d.text and d.text ~= "" then
    local h = Pool("fs")
    h:SetFontObject("GameFontNormalSmall")
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 4, y)
    h:SetWidth(cw)
    h:SetText(T("NOTIZ VOM RAIDLEITER"))
    NL.HeadColor(h)
    y = y - 20
    local box = Pool("box")
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 2, y)
    NL.SetBG(box, C.box)
    NL.SetBD(box, C.line)
    box.h:SetText("")
    box.h:Hide()
    local t = box.t
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 10, -8)
    t:SetWidth(cw - 20)
    t:SetText((d.text:gsub("|", "||")))
    local th = NL.NoteTextH(t, d.text, cw - 20)
    box:SetSize(cw, th + 16)
    y = y - th - 16 - 8
  end
  if #secs == 0 and not (d.text and d.text ~= "") then
    local t = Pool("fs")
    t:SetFontObject("GameFontHighlight")
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 4, y - 20)
    t:SetWidth(cw)
    NL.SetTC(t, C.dim)
    t:SetText(T("Noch keine Einteilungen. Sie kommen aus dem Raid-Setup der Webapp (Zuteilungen); der Raidleiter teilt sie mit „Allen zeigen“."))
    y = y - 80
  end
  local ch = -y + 6
  v.child:SetHeight(ch)
  w:SetHeight(math.max(320, math.min(720, ch + 58 + 70))) -- (0.56.18: mind. 320 statt 240)
  if NL.ScrollUpdate then NL.ScrollUpdate(v.sf) end
  local can = NL.NoteCanSend()
  v.showB:SetShown(can and IsInGroup() and true or false)
  v.editB:SetShown(can)
  v.copyB:ClearAllPoints()
  if can then v.copyB:SetPoint("LEFT", v.editB, "RIGHT", 6, 0) else v.copyB:SetPoint("BOTTOMLEFT", 14, 12) end
  local auto = not (NexLootDB and NexLootDB.noteAuto == false)
  v.autoB:SetLabel("Auto")
  v.autoB:SetActive(auto)
  if d.loc then
    if NL.noteSent and time() - NL.noteSent.at < 8 * 3600 then
      v.foot:SetText(T("Geteilt um %s · bei allen im Raid gleich", date("%H:%M", NL.noteSent.at)))
    elseif can then
      v.foot:SetText(T("Noch nicht geteilt - nur bei dir. „Allen zeigen“ schickt es an den Raid."))
    else
      v.foot:SetText(T("Aus deinem Raid-Setup - der Raidleiter hat noch nichts geteilt."))
    end
  else
    v.foot:SetText(T("Stand %s · bei allen im Raid gleich · ändern kann nur der Raidleiter", date("%H:%M", d.at or time())))
  end
end
function NL.ShowNote()
  local w = BuildNote()
  if w:IsShown() then NL.RefreshNote() else w:Show() end
  return w
end

-- mehrzeiliges Eingabefeld in einem Scrollbereich
local function MultiBox(parent, w, h)
  local sf = ScrollArea(parent, 2)
  sf:SetSize(w, h)
  local e = CreateFrame("EditBox", nil, sf, "BackdropTemplate")
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFontObject("GameFontHighlight")
  e:SetWidth(w)
  e:SetHeight(h)
  e:SetTextInsets(6, 6, 6, 6)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnCursorChanged", function(_, _, y, _, hh)
    local off = sf:GetVerticalScroll() or 0
    if -y < off then sf:SetVerticalScroll(-y) elseif -y + hh > off + h then sf:SetVerticalScroll(-y + hh - h) end
  end)
  sf:SetScrollChild(e)
  local bg = Panel(parent, NL.C.input, 1)
  bg:SetPoint("TOPLEFT", sf, "TOPLEFT", -2, 2)
  bg:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 2, -2)
  bg:SetFrameLevel(math.max(0, (sf:GetFrameLevel() or 1) - 1))
  bg:EnableMouse(true)
  bg:SetScript("OnMouseDown", function() e:SetFocus() end)
  return e, sf
end
local ed = {}
function NL.ShowNoteEdit()
  if not NL.NoteCanSend() then say("Die Notiz schreiben der Raidleiter, Assistenten und Offiziere.") return end
  if not ed.w then
    local w = Window("NexLootNoteEditFrame", 640, 460, "Notiz für den Raid") -- (0.56.18: groesser, vorher 460 x 320)
    w:SetPoint("CENTER")
    ed.w = w
    local hint = NL.Label(w, "GameFontHighlightSmall", "Taktik, Hinweise ... (bis 600 Zeichen). Steht in den Einteilungen bei allen unten.", "TOPLEFT", 14, -40)
    NL.SetTC(hint, NL.C.dim)
    ed.e, ed.sf = MultiBox(w, 600, 330)
    ed.sf:SetPoint("TOPLEFT", 18, -62)
    ed.e:SetMaxLetters(NL.NOTE_MAX)
    ed.n = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ed.n:SetPoint("TOPRIGHT", -20, -398)
    NL.SetTC(ed.n, NL.C.faint)
    ed.e:SetScript("OnTextChanged", function(self) ed.n:SetText(format("%d / %d", #(self:GetText() or ""), NL.NOTE_MAX)) end)
    local function Save(show)
      NexLootDB.note = { t = strtrim(ed.e:GetText() or ""), at = time(), by = ME }
      w:Hide()
      NL.RefreshNote()
      if show then NL.NoteSend(true) elseif NL.noteSent and IsInGroup() then NL.NoteSend(false) end
    end
    ed.saveB = FlatButton(w, "Speichern & allen zeigen", 170, 24)
    ed.saveB:SetPoint("BOTTOMLEFT", 14, 12)
    ed.saveB.active = true
    ed.saveB:Paint()
    ed.saveB:SetScript("OnClick", function() Save(true) end)
    ed.onlyB = FlatButton(w, "Nur speichern", 110, 24)
    ed.onlyB:SetPoint("LEFT", ed.saveB, "RIGHT", 6, 0)
    ed.onlyB:SetScript("OnClick", function() Save(false) end)
    ed.cancelB = FlatButton(w, "Abbrechen", 90, 24)
    ed.cancelB:SetPoint("BOTTOMRIGHT", -14, 12)
    ed.cancelB:SetScript("OnClick", function() w:Hide() end)
  end
  local n = NexLootDB and type(NexLootDB.note) == "table" and NexLootDB.note or nil
  ed.e:SetText(n and n.t or "")
  ed.saveB:SetShown(IsInGroup() and true or false)
  ed.w:Show()
  ed.e:SetFocus()
end
local cp = {}
function NL.ShowNoteCopy()
  if not cp.w then
    local w = Window("NexLootNoteCopyFrame", 640, 460, "Als Text kopieren") -- (0.56.18: groesser)
    w:SetPoint("CENTER")
    cp.w = w
    local hint = NL.Label(w, "GameFontHighlightSmall", "Strg+C kopiert (alles ist markiert). Zum Beispiel in eine MRT-Notiz oder nach Discord.", "TOPLEFT", 14, -40)
    NL.SetTC(hint, NL.C.dim)
    cp.e, cp.sf = MultiBox(w, 600, 350)
    cp.sf:SetPoint("TOPLEFT", 18, -62)
    cp.e:SetScript("OnEscapePressed", function() w:Hide() end)
    cp.closeB = FlatButton(w, "Schließen", 90, 24)
    cp.closeB:SetPoint("BOTTOMRIGHT", -14, 12)
    cp.closeB:SetScript("OnClick", function() w:Hide() end)
  end
  cp.text = NL.NoteText()
  cp.e:SetText(cp.text)
  cp.e:SetScript("OnTextChanged", function(self, user) if user then self:SetText(cp.text); self:HighlightText() end end)
  cp.w:Show()
  cp.e:SetFocus()
  cp.e:HighlightText()
end

---------------------------------------------------------------
-- /nex note
---------------------------------------------------------------
function NL.NoteCmd(rest)
  rest = strtrim((rest or ""):lower())
  if rest == "zeigen" or rest == "teilen" or rest == "show" or rest == "share" then
    if NL.NoteSend(true) then say("Einteilungen geteilt.") end
    return
  end
  if rest == "bearbeiten" or rest == "edit" or rest == "notiz" then return NL.ShowNoteEdit() end
  if rest == "text" or rest == "kopieren" or rest == "copy" then return NL.ShowNoteCopy() end
  if rest == "auto an" or rest == "auto on" then NexLootDB.noteAuto = nil say("Einteilungen gehen wieder von selbst auf.") return end
  if rest == "auto aus" or rest == "auto off" then NexLootDB.noteAuto = false say("Einteilungen gehen nicht mehr von selbst auf (/nex note öffnet sie).") return end
  NL.ShowNote()
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["note"] = NL.NoteCmd
NL.SLASH["notiz"] = NL.NoteCmd
NL.SLASH["einteilung"] = NL.NoteCmd
NL.SLASH["einteilungen"] = NL.NoteCmd
NL.SLASH["assignments"] = NL.NoteCmd
