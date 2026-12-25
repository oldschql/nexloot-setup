using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace NexLootSetup
{
    public class Step { public string Id, Name, State = "wait", Info = ""; public Action<Step> Do; }

    // Der ganze Ablauf: was schon eingegeben ist, welcher Schritt dran ist und die Einrichtung selbst
    public partial class Flow
    {
        readonly object lk = new object();
        readonly Payload p; readonly Program.Host host;
        string mode = "", page = "start", lang = Program.En ? "en" : "de";
        // Deine Gilde
        string guild = "", ch = "", region = "eu", server = "normal"; WowDir wow; List<WowDir> found = new List<WowDir>(); bool searched;
        // Datenbank
        string sbKey = "", org = "", pr = "", anon = "", sbErr = "", sbBusy = ""; List<object> orgs = new List<object>();
        // Webseite
        string nlKey = "", siteId = "", siteUrl = "", siteName = "", nlErr = "", nlBusy = "", nlUser = "", freeName = ""; string freeState = "";
        // Discord
        string dcId = "", dcSecret = "", dcErr = "", dcBusy = ""; bool dcOk;
        // Rest
        string pw = "", first = "", codeErr = ""; object codeJ; bool takeOver;
        List<Step> steps = new List<Step>(); bool running, done; string runErr = "";
        readonly Dictionary<string, string> xs = new Dictionary<string, string>(), xErr = new Dictionary<string, string>(), xv = new Dictionary<string, string>(); string xOpen = "";
        List<object> inst = new List<object>(); // Aktualisieren: gefundene Einrichtungen
        string update = "";

        static string T(string de, string en) { return Program.T(de, en); }
        public Flow(Payload p, Program.Host host) { this.p = p; this.host = host; Load(); }
        public bool Busy { get { lock (lk) return running; } }

        // ---- Zwischenstand auf diesem PC (Schlüssel verschlüsselt), damit man nach einem Abbruch weitermachen kann
        static string DirP { get { return Path.Combine(Program.Dir(Environment.SpecialFolder.LocalApplicationData), "NexLoot Setup"); } }
        static string StandP { get { return Path.Combine(DirP, "stand.json"); } }
        static string InfoP { get { return Path.Combine(DirP, "einrichtung.json"); } }
        object saved;
        void Load()
        {
            try { if (File.Exists(StandP)) saved = Json.Parse(File.ReadAllText(StandP, Files.Utf8)); } catch (Exception e) { Program.Log("Zwischenstand unlesbar: " + e.Message); }
            if (saved != null && (Json.Str(saved, "guild") == "" || Json.Str(saved, "page") == "")) saved = null;
        }
        void Save()
        {
            if (mode != "new" || guild == "") return;
            try
            {
                Directory.CreateDirectory(DirP);
                Files.Atomic(StandP, Files.Utf8.GetBytes(Json.Write(Json.Obj("v", 1, "page", page == "run" ? "discord" : page, "lang", lang, "guild", guild, "char", ch, "region", region, "server", server, "dir", wow == null ? "" : wow.Dir, "account", wow == null ? "" : wow.Account,
                    "org", org, "pr", pr, "anon", anon, "siteId", siteId, "siteUrl", siteUrl, "siteName", siteName, "dcId", dcId, "done", done, "x", Json.Obj("rh", X("rh"), "wcl", X("wcl"), "hook", X("hook")),
                    "s", Json.Obj("sb", Vault.Lock(sbKey), "nl", Vault.Lock(nlKey), "dc", Vault.Lock(dcSecret), "pw", Vault.Lock(pw), "first", Vault.Lock(first))))));
            }
            catch (Exception e) { Program.Log("Zwischenstand: " + e.Message); }
        }
        void Resume()
        {
            var j = saved; if (j == null) return; mode = "new"; guild = Json.Str(j, "guild"); ch = Json.Str(j, "char"); region = Json.Str(j, "region"); server = Json.Str(j, "server"); lang = Json.Str(j, "lang") == "en" ? "en" : "de";
            org = Json.Str(j, "org"); pr = Json.Str(j, "pr"); anon = Json.Str(j, "anon"); siteId = Json.Str(j, "siteId"); siteUrl = Json.Str(j, "siteUrl"); siteName = Json.Str(j, "siteName"); dcId = Json.Str(j, "dcId"); done = Json.Bool(j, "done");
            sbKey = Vault.Open(Json.Str(j, "s", "sb")); nlKey = Vault.Open(Json.Str(j, "s", "nl")); dcSecret = Vault.Open(Json.Str(j, "s", "dc")); pw = Vault.Open(Json.Str(j, "s", "pw")); first = Vault.Open(Json.Str(j, "s", "first"));
            foreach (string k in new[] { "rh", "wcl", "hook" }) if (Json.Bool(j, "x", k)) xs[k] = "ok";
            Search(); foreach (var w in found) if (w.Dir == Json.Str(j, "dir") && w.Account == Json.Str(j, "account")) wow = w;
            page = Json.Str(j, "page"); dcOk = dcId != "" && dcSecret != ""; companionOn = done && Companion.Config() != null && Companion.Other(Url(), guild) == "";
            if (sbKey == "" && page != "gilde") page = "db"; else if (nlKey == "" && page != "gilde" && page != "db") page = "web"; else if (!dcOk && (page == "extras" || page == "fertig")) page = done ? page : "discord";
            if (sbKey != "" && orgs.Count == 0) Bg(() => CheckSb(sbKey)); if (nlKey != "") Bg(() => CheckNl(nlKey));
        }
        void Again() { steps.Clear(); done = false; runErr = ""; }
        bool X(string k) { string v; return xs.TryGetValue(k, out v) && v == "ok"; }
        void Bg(Action a) { ThreadPool.QueueUserWorkItem(delegate { try { a(); } catch (Exception e) { Program.Log("Hintergrund: " + e); } }); }

        // ---- Zustand für die Oberfläche (ohne Geheimnisse; Verbindungscode und Einmal-Link erst am Ende)
        static string Mask(string s) { return s.Length < 12 ? "" : s.Substring(0, 6) + "••••••••••••" + s.Substring(s.Length - 4); }
        public object State()
        {
            lock (lk)
            {
                string other = pr == "" && codeJ == null ? "" : Companion.Other(Url(), guild);
                var o = Json.Obj("v", Program.Version, "ui", Program.En ? "en" : "de", "page", page, "mode", mode, "update", update,
                    "saved", saved == null ? null : Json.Obj("guild", Json.Str(saved, "guild"), "done", Json.Bool(saved, "done")),
                    "wow", Json.Obj("searched", searched, "sel", wow == null ? null : wow.Json(), "list", found.Take(8).Select(w => (object)w.Json()).ToList(), "addonNew", p.AddonVersion, "newer", wow != null && wow.Addon != "" && Wow.Newer(p.AddonVersion, wow.Addon)),
                    "g", Json.Obj("guild", guild, "char", ch, "region", region, "server", server, "lang", lang),
                    "db", Json.Obj("key", sbKey == "" ? null : Mask(sbKey), "orgs", orgs.Select(x => (object)Json.Obj("id", Supabase.Slug(x), "name", Json.Str(x, "name"), "plan", Json.Str(x, "plan"))).ToList(), "org", org, "pr", pr, "busy", sbBusy, "err", sbErr),
                    "web", Json.Obj("key", nlKey == "" ? null : Mask(nlKey), "user", nlUser, "name", siteName, "url", siteUrl, "busy", nlBusy, "err", nlErr, "free", freeState, "freeName", freeName),
                    "dc", Json.Obj("redirect", pr == "" ? "" : Url() + "/auth/v1/callback", "id", dcId, "secret", dcSecret != "", "ok", dcOk, "busy", dcBusy, "err", dcErr),
                    "code", Json.Obj("ok", codeJ != null, "guild", codeJ == null ? "" : guild, "err", codeErr), "other", other, "takeOver", takeOver, "inst", inst,
                    "run", Json.Obj("steps", steps.Select(s => (object)Json.Obj("id", s.Id, "name", s.Name, "state", s.State, "info", s.Info)).ToList(), "on", running, "done", done, "err", runErr),
                    "x", Json.Obj("open", xOpen, "rh", XJ("rh"), "wcl", XJ("wcl"), "hook", XJ("hook")));
                if (page == "fertig") o["end"] = Json.Obj("url", siteUrl, "first", first != "" && mode != "code", "code", pw != "" && mode == "new" ? Code.Make(Url(), anon, guild, pw, siteUrl) : "", "companion", companionOn);
                return o;
            }
        }
        object XJ(string k)
        {
            string s, e; xs.TryGetValue(k, out s); xErr.TryGetValue(k, out e); Func<string, string> v = n => { string t; return xv.TryGetValue(n, out t) ? t : ""; };
            var o = Json.Obj("state", s ?? "", "err", e ?? "");
            if (k == "rh") { o["a"] = v("rh_server"); o["b"] = v("rh_key") != ""; }
            if (k == "wcl") { o["a"] = Mask(v("wcl_id")); o["b"] = v("wcl_secret") != ""; }
            if (k == "hook") o["a"] = v("hook") != "";
            return o;
        }
        string Url() { return codeJ != null ? Json.Str(codeJ, "u").TrimEnd('/') : Supabase.Url(pr); }

        // ---- Klicks aus der Oberfläche
        static readonly string[] Order = { "start", "gilde", "db", "web", "discord", "run", "extras", "fertig" };
        public object Api(string what, object a)
        {
            switch (what)
            {
                case "state": host.Met(); return State();
                case "bye": host.Bye(); return null;
                case "lang": Program.En = Json.Str(a, "lang") == "en"; lock (lk) if (page == "start") lang = Program.En ? "en" : "de"; return State();
                case "start": Start(Json.Str(a, "mode")); break;
                case "back": lock (lk) { if (!running) { int i = Array.IndexOf(Order, page); page = mode == "new" && i > 1 ? Order[i - 1] : "start"; if (page == "run") page = "discord"; if (page == "start" && mode != "new") { mode = ""; codeJ = null; update = ""; } } } break;
                case "browse": Browse(); break;
                case "wow": lock (lk) { int i; if (int.TryParse(Json.Str(a, "i"), out i) && i >= 0 && i < found.Count) TakeWow(found[i], false); } break;
                case "guild": Guild(a); break;
                case "open": host.Open(Link(Json.Str(a, "what"))); break;
                case "paste": Clip(Json.Str(a, "text"), true); break;
                case "forget": lock (lk) { string k = Json.Str(a, "what"); if (k == "sb") { sbKey = ""; orgs.Clear(); sbErr = ""; } if (k == "nl") { nlKey = ""; nlErr = ""; } if (k == "dcid") { dcId = ""; dcOk = false; dcErr = ""; } if (k == "dcsec") { dcSecret = ""; dcOk = false; dcErr = ""; } } break;
                case "org": lock (lk) if (pr == "") org = Json.Str(a, "id"); break;
                case "dbnext": DbNext(); break;
                case "free": Free(Json.Str(a, "name")); break;
                case "webnext": WebNext(Json.Str(a, "name")); break;
                case "takeover": lock (lk) takeOver = Json.Bool(a, "on"); break;
                case "run": lock (lk) { if (!dcOk && mode == "new") throw new UserEx(T("Client ID und Client Secret fehlen noch.", "Client ID and client secret are still missing.")); page = "run"; if (!done) Run(); } break;
                case "retry": Run(); break;
                case "xopen": lock (lk) { xOpen = xOpen == Json.Str(a, "k") ? "" : Json.Str(a, "k"); skip = true; } break;
                case "xsave": Extra(Json.Str(a, "k")); break;
                case "next": lock (lk) { if (page == "run" && done) page = mode == "new" ? "extras" : "fertig"; else if (page == "extras") page = "fertig"; } break;
                case "codenext": CodeNext(Json.Str(a, "name")); break;
                case "updnext": UpdNext(Json.Str(a, "id")); break;
                case "newfirst": NewFirst(); break;
                case "finish": Finish(); break;
                case "quit": host.Quit(); return Json.Obj("ok", true);
                default: throw new UserEx("?");
            }
            Save(); host.Recheck(); return State();
        }
        static string Link(string w)
        {
            switch (w)
            {
                case "sb": return "https://supabase.com/dashboard/sign-up";
                case "sbkey": return "https://supabase.com/dashboard/account/tokens";
                case "nl": return "https://app.netlify.com/signup";
                case "nlkey": return "https://app.netlify.com/user/applications#personal-access-tokens";
                case "dc": return "https://discord.com/developers/applications";
                case "wcl": return "https://www.warcraftlogs.com/api/clients/";
                case "rh": return "https://raid-helper.xyz/";
                case "curse": return "https://www.curseforge.com/wow/addons/nexloot";
                case "site": case "first": return w;
            }
            throw new UserEx("?");
        }
        // „first“ und „site“ kennt nur dieses Programm
        public string Resolve(string link) { lock (lk) { if (link == "site") return siteUrl + "/"; if (link == "first") return siteUrl + "/" + (first == "" ? "" : "#einrichten=" + first); return link; } }

        void Start(string m)
        {
            lock (lk)
            {
                if (running) return;
                if (m == "resume") { Resume(); return; }
                if (m != "new" && m != "code" && m != "update") throw new UserEx("?");
                mode = m; codeJ = null; codeErr = ""; steps.Clear(); done = false; runErr = ""; update = m == "update" ? "sb" : ""; inst.Clear();
                if (m == "new")
                { // ganz von vorn (ein alter Zwischenstand wird überschrieben)
                    if (saved != null) { guild = ch = org = pr = anon = siteId = siteUrl = siteName = dcId = dcSecret = pw = first = ""; dcOk = false; saved = null; xs.Clear(); }
                    page = "gilde";
                }
                else page = m == "code" ? "code" : "db";
            }
            Bg(Search);
        }
        void Search()
        {
            List<WowDir> l; try { l = Wow.Find(); } catch (Exception e) { Program.Log("WoW suchen: " + e.Message); l = new List<WowDir>(); }
            lock (lk) { found = l; searched = true; if (wow == null && l.Count > 0) TakeWow(l[0], true); }
        }
        void TakeWow(WowDir w, bool auto)
        {
            wow = w; if (mode == "code") return;
            if (!auto || ch == "") ch = w.Char; if (w.Portal != "" && Regex.IsMatch(w.Portal, "^(eu|us|kr|tw|cn)$")) region = w.Portal; string s = Wow.ServerSlug(w.Realm); if (s != "") server = s;
        }
        void Browse()
        {
            string d = host.Folder(T("Den Ordner „World of Warcraft“ auswählen", "Select the “World of Warcraft” folder")); if (string.IsNullOrEmpty(d)) return;
            var l = Wow.Find(d); if (l.Count == 0) throw new UserEx(T("Dort liegt kein WoW mit einem Charakter. Wähle den Ordner, in dem „WTF“ und „Interface“ liegen, oder starte das Spiel einmal.", "There is no WoW with a character in that folder. Choose the folder that contains “WTF” and “Interface”, or start the game once."));
            lock (lk) { found = l.Concat(found.Where(x => !l.Any(y => y.Sv == x.Sv))).ToList(); searched = true; TakeWow(l[0], false); }
        }
        void Guild(object a)
        {
            string g = Json.Str(a, "guild").Trim(), c = Json.Str(a, "char").Trim(), r = Json.Str(a, "region"), s = Wow.ServerSlug(Json.Str(a, "server"));
            if (g.Length < 2 || g.Length > 48 || Regex.IsMatch(g, "[\\x00-\\x1f<>\"\\\\]")) throw new UserEx(T("Bitte gib den Namen eurer Gilde ein, so wie er im Spiel steht.", "Please enter your guild’s name as it appears in game."), "guild");
            if (c.Length > 64 || Regex.IsMatch(c, "[\\x00-\\x1f<>\"\\\\]")) throw new UserEx(T("Bitte gib deinen Charakter so ein, wie er im Spiel heißt.", "Please enter your character’s name as it appears in game."), "char");
            if (!Regex.IsMatch(r, "^(eu|us|kr|tw|cn)$")) throw new UserEx(T("Bitte wähle deine Region.", "Please choose your region."), "region");
            if (!Regex.IsMatch(s, "^[a-z0-9][a-z0-9-]{0,39}$")) throw new UserEx(T("Bitte wähle deinen Server.", "Please choose your server."), "server");
            lock (lk)
            {
                if (g != guild || c != ch || region != r || server != s || lang != (Json.Str(a, "lang") == "en" ? "en" : "de")) Again();
                if (pr != "" && guild != "" && g != guild) { pw = ""; first = ""; } // anderer Name nach „Zurück“: eigenes Schreib-Passwort
                guild = g; ch = c; region = r; server = s; lang = Json.Str(a, "lang") == "en" ? "en" : "de"; page = "db"; if (siteUrl == "" && (siteName == "" || freeState != "free")) siteName = NameFor(g);
            }
        }
        static string NameFor(string g)
        {
            string s = g.ToLowerInvariant().Replace("ä", "ae").Replace("ö", "oe").Replace("ü", "ue").Replace("ß", "ss").Normalize(NormalizationForm.FormD);
            s = Regex.Replace(Regex.Replace(s, "[\\u0300-\\u036f']", ""), "[^a-z0-9]+", "-").Trim('-'); if (s.Length > 40) s = s.Substring(0, 40).Trim('-');
            return s.Length < 3 ? (s == "" ? "nexloot" : s) + "-gilde-" + Program.Random(4).ToLowerInvariant() : s;
        }

        // ---- Zwischenablage: nimmt nur, was genau hier gebraucht wird
        public bool Waiting { get { lock (lk) return !running && (page == "db" && sbKey == "" || page == "web" && nlKey == "" || page == "discord" && !dcOk || page == "code" && codeJ == null || page == "extras" && xOpen != ""); } }
        string lastClip = ""; bool skip; // skip: was beim Aufklappen eines Extras schon in der Zwischenablage liegt, gehört nicht dazu
        public void Clip(string t, bool typed = false)
        {
            t = (t ?? "").Trim(); lock (lk) if (!typed && skip) { skip = false; lastClip = page + xOpen + "\n" + t; return; }
            if (t.Length < 6 || t.Length > 4000) { if (typed) throw new UserEx(T("Das ist nicht der richtige Text.", "That is not the right text.")); return; }
            string pg; lock (lk) { if (running) return; pg = page; string w = pg + xOpen + "\n" + t; if (!typed && w == lastClip) return; lastClip = w; } bool hit = true; // (denselben Text nicht zweimal prüfen)
            Match m;
            if (pg == "db" && (m = Regex.Match(t, @"\bsbp_[A-Za-z0-9_]{20,120}\b")).Success) Bg(() => CheckSb(m.Value));
            else if (pg == "web" && (m = Regex.Match(t, @"\bnfp_[A-Za-z0-9_-]{20,120}\b")).Success) Bg(() => CheckNl(m.Value));
            else if (pg == "discord" && Regex.IsMatch(t, @"^\d{17,20}$")) { lock (lk) { if (dcId != t) Again(); dcId = t; dcOk = false; dcErr = ""; } Bg(CheckDc); }
            else if (pg == "discord" && Regex.IsMatch(t, @"^[A-Za-z0-9_-]{32}$")) { lock (lk) { if (dcSecret != t) Again(); dcSecret = t; dcOk = false; dcErr = ""; } Bg(CheckDc); }
            else if (pg == "code" && Code.Read(t) != null) Bg(() => CheckCode(t));
            else if (pg == "extras") hit = XClip(t);
            else hit = false;
            if (typed && !hit) throw new UserEx(pg == "db" ? T("Das ist kein Schlüssel von Supabase. Er beginnt mit „sbp_“.", "That is not a Supabase key. It starts with “sbp_”.") : pg == "web" ? T("Das ist kein Schlüssel von Netlify. Er beginnt mit „nfp_“.", "That is not a Netlify key. It starts with “nfp_”.") :
                pg == "discord" ? T("Das ist weder die Client ID (nur Ziffern) noch das Client Secret (32 Zeichen).", "That is neither the client ID (digits only) nor the client secret (32 characters).") : pg == "code" ? T("Das ist kein Verbindungscode. Er beginnt mit „NEXLOOT1:“.", "That is not a connection code. It starts with “NEXLOOT1:”.") : T("Das passt hier nicht.", "That does not fit here."));
        }
        void CheckSb(string k)
        {
            lock (lk) { if (sbBusy != "") return; sbBusy = "key"; sbErr = ""; }
            try
            {
                // Bezahlte Organisationen nur, wenn der Mensch sie selbst wählt: dort kostet jedes weitere Projekt Geld
                var b = new Supabase(k); var o = b.Orgs(); foreach (var x in o.Take(8)) ((Dictionary<string, object>)x)["plan"] = b.PlanOf(Supabase.Slug(x));
                var frei = o.FirstOrDefault(x => Json.Str(x, "plan") == "free"); lock (lk) { sbKey = k; orgs = o; if (org == "" || !o.Any(x => Supabase.Slug(x) == org)) org = frei != null ? Supabase.Slug(frei) : "neu"; }
                if (mode == "update") FindInst(k);
            }
            catch (UserEx e) { lock (lk) { sbErr = e.Message; if (e.Id == "sbkey") sbKey = ""; } }
            catch (NetEx e) { Program.Log("Supabase: " + e.Message); lock (lk) sbErr = T("Keine Verbindung zu Supabase. Bitte versuche es gleich noch einmal.", "No connection to Supabase. Please try again in a moment."); }
            finally { lock (lk) sbBusy = ""; Save(); }
        }
        void CheckNl(string k)
        {
            lock (lk) { if (nlBusy != "") return; nlBusy = "key"; nlErr = ""; }
            try { string u = new Netlify(k).User(); lock (lk) { nlKey = k; nlUser = u; } }
            catch (UserEx e) { lock (lk) { nlErr = e.Message; if (e.Id == "nlkey") nlKey = ""; } }
            catch (NetEx e) { Program.Log("Netlify: " + e.Message); lock (lk) nlErr = T("Keine Verbindung zu Netlify. Bitte versuche es gleich noch einmal.", "No connection to Netlify. Please try again in a moment."); }
            finally { lock (lk) nlBusy = ""; Save(); }
        }
        // Passen Client ID und Client Secret zusammen? (Anmeldung der Anwendung selbst, ohne Rechte)
        void CheckDc()
        {
            string id, sec; lock (lk) { if (dcId == "" || dcSecret == "" || dcBusy != "") return; dcBusy = "1"; id = dcId; sec = dcSecret; }
            try
            {
                var r = Web.Retry(3, () => Web.Call("POST", "https://discord.com/api/v10/oauth2/token", null, Encoding.ASCII.GetBytes("grant_type=client_credentials&scope=identify"), "application/x-www-form-urlencoded", 20000, "Authorization", "Basic " + Convert.ToBase64String(Encoding.ASCII.GetBytes(id + ":" + sec))));
                lock (lk) { if (r.Ok) dcOk = true; else if (r.Code == 400 || r.Code == 401) { dcErr = T("Client ID und Client Secret passen nicht zusammen. Kopiere beide noch einmal von derselben Seite.", "Client ID and client secret do not match. Copy both again from the same page."); dcSecret = ""; } else dcErr = "Discord: HTTP " + r.Code; }
            }
            catch (NetEx) { lock (lk) dcErr = T("Keine Verbindung zu Discord. Bitte versuche es gleich noch einmal.", "No connection to Discord. Please try again in a moment."); }
            finally { lock (lk) dcBusy = ""; Save(); }
        }
        void CheckCode(string t)
        {
            var j = Code.Read(t);
            try
            {
                var r = Supabase.Rpc(Json.Str(j, "u").TrimEnd('/'), Json.Str(j, "k"), "nexloot_auth", Json.Obj("p_guild", Json.Str(j, "g"), "p_secret", Json.Str(j, "p")));
                lock (lk)
                {
                    if (r.Ok) { codeJ = j; guild = Json.Str(j, "g"); anon = Json.Str(j, "k"); pw = Json.Str(j, "p"); siteUrl = Json.Str(j, "w"); codeErr = ""; }
                    else codeErr = r.Code == 402 ? T("Die Datenbank der Gilde ist gerade gesperrt, weil ihr Datenverkehr aufgebraucht ist.", "The guild’s database is blocked right now because its traffic is used up.") : T("Dieser Code gilt nicht mehr. Lass dir von deinem Gildenleiter einen neuen geben.", "This code is no longer valid. Ask your guild leader for a new one.");
                }
            }
            catch (NetEx) { lock (lk) codeErr = T("Die Datenbank der Gilde antwortet nicht. Bitte versuche es gleich noch einmal.", "The guild’s database does not respond. Please try again in a moment."); }
        }

        // ---- „Weiter“ auf den Seiten Datenbank und Webseite: gleich anlegen, dann stehen die Adressen fest
        void DbNext()
        {
            string k, o; lock (lk) { if (sbKey == "") throw new UserEx(T("Der Schlüssel fehlt noch.", "The key is still missing.")); if (pr != "") { page = "web"; return; } if (sbBusy != "") return; sbBusy = "create"; sbErr = ""; k = sbKey; o = org; }
            try
            {
                var s = new Supabase(k); string name = "NexLoot " + NameFor(guild), r = "";
                foreach (var x in s.Projects()) if (Json.Str(x, "name") == name && !Regex.IsMatch(Json.Str(x, "status"), "REMOVED|GOING_DOWN|INIT_FAILED")) r = Supabase.Ref(x);      // schon angelegt (Abbruch danach)
                if (r == "") r = s.Create(s.Org(o, NameFor(guild)), name, region);
                lock (lk) { pr = r; anon = ""; page = "web"; }
            }
            catch (UserEx e) { if (e.Id == "sbkey") lock (lk) sbKey = ""; throw; }
            finally { lock (lk) sbBusy = ""; }
        }
        void Free(string n)
        {
            n = n.Trim().ToLowerInvariant(); lock (lk) { if (siteUrl != "") return; freeName = n; siteName = n; freeState = Netlify.ValidName(n) ? "busy" : "bad"; if (freeState == "bad") return; }
            Bg(() => { bool? f = Netlify.Free(n); lock (lk) if (freeName == n) freeState = f == null ? "?" : f.Value ? "free" : "taken"; });
        }
        void WebNext(string n)
        {
            n = n.Trim().ToLowerInvariant(); string k; lock (lk) { if (nlKey == "") throw new UserEx(T("Der Schlüssel fehlt noch.", "The key is still missing.")); if (siteUrl != "") { page = "discord"; return; } if (nlBusy != "") return; if (!Netlify.ValidName(n)) throw new UserEx(T("Erlaubt sind kleine Buchstaben, Ziffern und Bindestriche, mindestens drei Zeichen.", "Use lowercase letters, digits and hyphens, at least three characters."), "bad"); nlBusy = "create"; nlErr = ""; k = nlKey; }
            try { var s = new Netlify(k).Create(n); lock (lk) { siteId = Json.Str(s, "id"); siteUrl = Netlify.Url(s); siteName = n; page = "discord"; } }
            catch (UserEx e) { lock (lk) { if (e.Id == "taken") { freeName = n; freeState = "taken"; } if (e.Id == "nlkey") nlKey = ""; } throw; }
            finally { lock (lk) nlBusy = ""; }
        }
        void CodeNext(string name)
        {
            lock (lk)
            {
                if (codeJ == null) throw new UserEx(T("Der Verbindungscode fehlt noch.", "The connection code is still missing.")); name = name.Trim(); if (name == "") throw new UserEx(T("Bitte gib deinen Namen ein.", "Please enter your name."), "char");
                if (wow == null) throw new UserEx(T("Bitte wähle deinen WoW-Ordner.", "Please select your WoW folder.")); ch = name; page = "run"; takeOver = true;
            }
            Run();
        }
    }
}
