using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace NexLootSetup
{
    // Geheimnisse im Zwischenstand: nur dieser Windows-Benutzer kann sie lesen
    static class Vault
    {
        public static string Lock(string s) { return s == "" ? "" : Convert.ToBase64String(System.Security.Cryptography.ProtectedData.Protect(Encoding.UTF8.GetBytes(s), null, System.Security.Cryptography.DataProtectionScope.CurrentUser)); }
        public static string Open(string s)
        { try { return s == "" ? "" : Encoding.UTF8.GetString(System.Security.Cryptography.ProtectedData.Unprotect(Convert.FromBase64String(s), null, System.Security.Cryptography.DataProtectionScope.CurrentUser)); } catch (Exception) { return ""; } }
    }

    // Die Einrichtung selbst: Schritt für Schritt, jeder Schritt darf wiederholt werden
    public partial class Flow
    {
        bool companionOn;
        void Add(string id, string name, Action<Step> a) { steps.Add(new Step { Id = id, Name = name, Do = a }); }
        void Plan()
        {
            if (steps.Count > 0 && !done) return; steps.Clear(); done = false;
            if (mode == "new" || mode == "update")
            {
                Add("db", T("Datenbank starten", "Start the database"), StepDb);
                Add("sql", mode == "new" ? T("Tabellen und Regeln anlegen", "Create tables and rules") : T("Datenbank aktualisieren", "Update the database"), StepSql);
                Add("web", T("Webseite hochladen", "Upload the website"), StepWeb);
                if (mode == "new") Add("auth", T("Anmeldung mit Discord einschalten", "Turn on sign-in with Discord"), StepAuth);
                Add("push", T("Mitteilungen fürs Handy einschalten", "Turn on phone notifications"), StepPush);
            }
            Add("app", T("Companion-App auf diesem PC einrichten", "Set up the companion app on this PC"), StepApp);
            Add("addon", T("Addon im Spiel", "Addon in the game"), StepAddon);
            Add("test", T("Alles einmal prüfen", "Check everything once"), StepTest);
        }
        void Run()
        {
            lock (lk) { if (running) return; Plan(); running = true; runErr = ""; foreach (var s in steps) if (s.State == "err") { s.State = "wait"; s.Info = ""; } }
            var t = new Thread(delegate ()
            {
                string err = "";
                try
                {
                    foreach (var s in steps)
                    {
                        if (s.State == "ok" || s.State == "skip") continue;
                        lock (lk) { s.State = "run"; s.Info = ""; }
                        try { s.Do(s); lock (lk) if (s.State == "run") s.State = "ok"; }
                        catch (UserEx e) { err = e.Message; }
                        catch (NetEx e) { Program.Log(s.Id + ", Netz: " + e.Message); err = T("Die Verbindung ist abgebrochen. Prüfe dein Internet und klicke auf „Nochmal versuchen“.", "The connection was lost. Check your internet and click “Try again”."); }
                        catch (Exception e) { Program.Log(s.Id + ": " + e); err = T("Da ist etwas schiefgegangen: ", "Something went wrong: ") + e.Message; }
                        if (err != "") { Program.Log("Schritt " + s.Id + " fehlgeschlagen: " + err); lock (lk) { s.State = "err"; s.Info = ""; } break; }
                        Save();
                    }
                }
                finally { lock (lk) { running = false; runErr = err; done = err == ""; } if (err == "" && mode != "code") Info(); Save(); }
            }) { IsBackground = true, Name = "Einrichtung" };
            t.Start();
        }
        void Say(Step s, string t) { lock (lk) s.Info = t; }
        void Skip(Step s, string t) { lock (lk) { s.State = "skip"; s.Info = t; } }

        void StepDb(Step s)
        {
            Say(s, T("Das dauert meist ein bis drei Minuten.", "This usually takes one to three minutes."));
            var b = new Supabase(sbKey); b.WaitReady(pr, t => Say(s, t)); string k = b.PublicKey(pr); lock (lk) { anon = k; s.Info = ""; }
        }
        void StepSql(Step s)
        {
            var b = new Supabase(sbKey); var l = Json.List(Json.Parse(p.Text("db/install.json")), "teile"); int n = 0;
            foreach (var x in l) { n++; Say(s, T("Teil ", "Part ") + n + T(" von ", " of ") + l.Count); b.Sql(pr, Json.Str(x, "sql")); }
            if (mode == "new")
            {
                lock (lk) { if (pw == "") pw = Program.Random(32); if (first == "") first = Program.Random(40); } Save();
                b.Sql(pr, "select public.nexloot_setup(" + Supabase.Lit(Json.Write(Json.Obj("guild", guild, "secret", pw, "char", ch, "code", first, "server", server, "region", region, "tz", Zone(region)))) + "::jsonb) as ok");
            }
            Say(s, "");
        }
        static string Zone(string r) { return r == "eu" ? "Europe/Berlin" : r == "us" ? "America/Chicago" : r == "cn" || r == "tw" ? "Asia/Shanghai" : "Asia/Seoul"; }
        void StepWeb(Step s) { new Netlify(nlKey).Upload(siteId, p.Site(Supabase.Url(pr), anon, guild, lang), t => Say(s, t)); }
        void StepAuth(Step s) { new Supabase(sbKey).Auth(pr, siteUrl, dcId, dcSecret); }
        void StepPush(Step s)
        {
            var b = new Supabase(sbKey);
            b.Deploy(pr, "nexloot-app", p.Text("fn/nexloot-app.ts")); b.Deploy(pr, "nexloot-raidhelper", p.Text("fn/nexloot-raidhelper.ts"));
            for (int n = 1; ; n++) // die frisch hochgeladene Funktion braucht manchmal einen Moment
            {
                try { b.Sql(pr, "select public.nexloot_notify_init(" + Supabase.Lit(Supabase.Url(pr)) + ", " + Supabase.Lit(siteUrl) + ") as ok"); return; }
                catch (UserEx e) { if (n >= 6) { Program.Log("Mitteilungen: " + e.Message); Skip(s, T("Klappt gerade nicht. Über „Aktualisieren“ kannst du es später nachholen, alles andere läuft.", "Not working right now. You can retry later via “Update”, everything else works.")); return; } }
                Thread.Sleep(Program.Speed(4000));
            }
        }
        void StepApp(Step s)
        {
            string url = Url();
            if (wow == null) { Skip(s, T("WoW wurde nicht gefunden. Mit dem Verbindungscode kannst du das später nachholen.", "WoW was not found. You can do this later with the connection code.")); return; }
            string other = Companion.Other(url, guild);
            if (other != "" && !takeOver) { Skip(s, T("Bleibt für „" + other + "“ eingerichtet, so wie du es wolltest.", "Stays set up for “" + other + "”, as you chose.")); return; }
            if (mode == "update" && pw == "" && other == "" && Companion.Config() == null) { Skip(s, T("Auf diesem PC ist keine Companion-App eingerichtet.", "There is no companion app set up on this PC.")); return; }
            Companion.Stop(); Companion.Install(p); Companion.WriteConfig(url, anon, guild, pw, ch == "" ? guild : ch, siteUrl, wow); Companion.Shortcuts(); Companion.Start();
            lock (lk) companionOn = true; Say(s, T("Startet ab jetzt mit Windows.", "Starts with Windows from now on."));
        }
        void StepAddon(Step s)
        {
            if (wow == null) { Skip(s, T("Installiere „NexLoot“ über die CurseForge-App.", "Install “NexLoot” with the CurseForge app.")); return; }
            string old = wow.Addon; bool neu; try { neu = Wow.InstallAddon(wow, p); }
            catch (UnauthorizedAccessException) { Skip(s, T("Windows lässt das Schreiben im WoW-Ordner nicht zu. Installiere „NexLoot“ über die CurseForge-App.", "Windows does not allow writing to the WoW folder. Install “NexLoot” with the CurseForge app.")); return; }
            Say(s, neu ? (old == "" ? T("Installiert, Version ", "Installed, version ") : T("Aktualisiert auf Version ", "Updated to version ")) + p.AddonVersion + T(". Läuft WoW gerade, starte es einmal neu.", ". If WoW is running, restart it once.") : T("Ist schon da, Version ", "Already there, version ") + wow.Addon);
        }
        void StepTest(Step s)
        {
            string url = Url(); var bad = new List<string>();
            var a = Supabase.Rpc(url, anon, "nexloot_public_guild", Json.Obj("p_guild", guild)); if (a.Code == 404) { Thread.Sleep(Program.Speed(6000)); a = Supabase.Rpc(url, anon, "nexloot_setups", Json.Obj("p_guild", guild)); }
            if (pw != "") { var r = Supabase.Rpc(url, anon, "nexloot_auth", Json.Obj("p_guild", guild, "p_secret", pw)); for (int n = 0; n < 5 && r.Code == 404; n++) { Thread.Sleep(Program.Speed(4000)); r = Supabase.Rpc(url, anon, "nexloot_auth", Json.Obj("p_guild", guild, "p_secret", pw)); } if (!r.Ok) bad.Add(T("Datenbank: ", "Database: ") + (r.Why() == "" ? "HTTP " + r.Code : r.Why())); }
            if (mode != "code")
            {
                var l = Web.Retry(3, () => Web.Get(url + "/auth/v1/settings", null, 20000, "apikey", anon)); if (!l.Ok || mode == "new" && !Json.Bool(l.J, "external", "discord")) bad.Add(T("Die Anmeldung mit Discord ist noch nicht an.", "Sign-in with Discord is not on yet."));
                Res w = null; for (int n = 0; n < 6; n++) { w = Web.Retry(3, () => Web.Get(siteUrl + "/config.js", null, 20000)); if (w.Ok && w.Text.Contains(Supabase.Url(pr))) break; Thread.Sleep(Program.Speed(3000)); }
                if (!w.Ok || !w.Text.Contains(Supabase.Url(pr))) bad.Add(T("Die Webseite antwortet noch nicht.", "The website does not respond yet."));
            }
            if (bad.Count > 0) throw new UserEx(string.Join(" ", bad.ToArray()));
            Say(s, T("Alles antwortet.", "Everything responds."));
        }

        // ---- Extras
        bool XClip(string t)
        {
            string k; lock (lk) k = xOpen; Match m;
            Action<string, string> set = (n, v) => { lock (lk) { xv[n] = v; xErr[k] = ""; } };
            if (k == "hook" && (m = Regex.Match(t, @"^https://(?:(?:canary|ptb)\.)?discord(?:app)?\.com/api/webhooks/\d+/[A-Za-z0-9_-]{40,}")).Success) { set("hook", m.Value); return true; }
            if (k == "wcl" && Regex.IsMatch(t, "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", RegexOptions.IgnoreCase)) { set("wcl_id", t); return true; }
            if (k == "wcl" && Regex.IsMatch(t, "^[A-Za-z0-9]{36,64}$")) { set("wcl_secret", t); return true; }
            if (k == "rh" && (m = Regex.Match(t, @"^https://(?:(?:canary|ptb)\.)?discord(?:app)?\.com/channels/(\d{17,20})")).Success) { set("rh_server", m.Groups[1].Value); return true; }
            if (k == "rh" && Regex.IsMatch(t, @"^\d{17,20}$")) { set("rh_server", t); return true; }
            if (k == "rh" && Regex.IsMatch(t, "^[A-Za-z0-9]{24,80}$")) { set("rh_key", t); return true; }
            return false;
        }
        void Extra(string k)
        {
            Func<string, string> v = n => { lock (lk) { string t; return xv.TryGetValue(n, out t) ? t : ""; } };
            lock (lk) { string s; if (xs.TryGetValue(k, out s) && s == "busy") return; }
            if (k == "rh" && (v("rh_server") == "" || v("rh_key") == "") || k == "wcl" && (v("wcl_id") == "" || v("wcl_secret") == "") || k == "hook" && v("hook") == "") throw new UserEx(T("Da fehlt noch etwas.", "Something is still missing."));
            lock (lk) { xs[k] = "busy"; xErr[k] = ""; }
            Bg(() =>
            {
                string err = "";
                try
                {
                    var b = new Supabase(sbKey);
                    if (k == "rh")
                    {
                        b.Sql(pr, "select public.nexloot_setup(" + Supabase.Lit(Json.Write(Json.Obj("guild", guild, "vault", Json.Obj("raidhelper_key", v("rh_key"), "raidhelper_server", v("rh_server"))))) + "::jsonb) as ok");
                        var r = b.Sql(pr, "select public.nexloot_rh_call('GET', '/servers/' || public.nexloot_rh_server() || '/events', null, null, 1)->>'status' as st"); string st = Json.Str(r, 0, "st");
                        if (st != "200") err = st == "401" || st == "403" ? T("Raid-Helper nimmt den Schlüssel für diesen Server nicht an. Kopiere ihn noch einmal.", "Raid-Helper does not accept the key for this server. Copy it again.") : "Raid-Helper: HTTP " + st;
                    }
                    else if (k == "wcl")
                    {
                        var r = Web.Retry(3, () => Web.Call("POST", "https://www.warcraftlogs.com/oauth/token", null, Encoding.ASCII.GetBytes("grant_type=client_credentials"), "application/x-www-form-urlencoded", 20000, "Authorization", "Basic " + Convert.ToBase64String(Encoding.ASCII.GetBytes(v("wcl_id") + ":" + v("wcl_secret")))));
                        if (!r.Ok) err = r.Code == 400 || r.Code == 401 ? T("Warcraft Logs nimmt die beiden Schlüssel nicht an. Kopiere sie noch einmal.", "Warcraft Logs does not accept the two keys. Copy them again.") : "Warcraft Logs: HTTP " + r.Code;
                        else b.Sql(pr, "select public.nexloot_setup(" + Supabase.Lit(Json.Write(Json.Obj("guild", guild, "vault", Json.Obj("wcl_client_id", v("wcl_id"), "wcl_client_secret", v("wcl_secret"))))) + "::jsonb) as ok");
                    }
                    else
                    {
                        var r = Web.Retry(3, () => Web.Get(v("hook"), null, 20000)); // nur lesen, es wird nichts gepostet
                        if (!r.Ok) err = T("Diesen Webhook gibt es bei Discord nicht (mehr).", "This webhook does not exist at Discord (any more).");
                        else if (!companionOn) err = T("Dafür muss die Companion-App auf diesem PC laufen.", "The companion app has to run on this PC for that.");
                        else { Companion.Stop(); Companion.SetHook(v("hook")); Companion.Start(); }
                    }
                }
                catch (UserEx e) { err = e.Message; }
                catch (NetEx) { err = T("Keine Verbindung. Bitte versuche es gleich noch einmal.", "No connection. Please try again in a moment."); }
                catch (Exception e) { Program.Log("Extra " + k + ": " + e); err = e.Message; }
                lock (lk) { xs[k] = err == "" ? "ok" : ""; xErr[k] = err; if (err == "") { xOpen = ""; foreach (string n in new[] { "rh_key", "wcl_secret", "hook" }) if (k == "rh" && n == "rh_key" || k == "wcl" && n == "wcl_secret" || k == "hook" && n == "hook") xv.Remove(n); } }
                Save();
            });
        }

        // ---- Aktualisieren: welche Einrichtung gehört zu diesem Schlüssel?
        void FindInst(string k)
        {
            var b = new Supabase(k); var l = new List<object>(); object mine = null; try { if (File.Exists(InfoP)) mine = Json.Parse(File.ReadAllText(InfoP, Files.Utf8)); } catch (Exception) { }
            foreach (var x in b.Projects())
            {
                string r = Supabase.Ref(x), st = Json.Str(x, "status"); if (Regex.IsMatch(st, "REMOVED|GOING_DOWN|INIT_FAILED")) continue;
                if (st != "ACTIVE_HEALTHY") { if (Json.Str(x, "name").StartsWith("NexLoot") || r == Json.Str(mine, "pr")) l.Add(Json.Obj("id", r, "name", Json.Str(x, "name"), "guild", Json.Str(mine, "pr") == r ? Json.Str(mine, "guild") : "", "site", Json.Str(mine, "pr") == r ? Json.Str(mine, "site") : "", "state", st)); continue; }
                try
                {
                    if (!Json.Bool(b.Sql(r, "select to_regclass('public.nexloot_secret') is not null and to_regclass('public.nexloot_notify_cfg') is not null as da"), 0, "da")) continue;
                    foreach (var g in b.Sql(r, "select s.guild, (select c.site from public.nexloot_notify_cfg c where c.id = 1) as site from public.nexloot_secret s order by 1") as List<object> ?? new List<object>()) l.Add(Json.Obj("id", r, "name", Json.Str(x, "name"), "guild", Json.Str(g, "guild"), "site", Json.Str(g, "site"), "state", st));
                }
                catch (UserEx e) { Program.Log("Projekt " + r + ": " + e.Message); }
            }
            lock (lk) { inst = l; if (l.Count == 0) sbErr = T("Zu diesem Schlüssel gibt es keine Einrichtung von NexLoot. Hast du dich mit dem richtigen Konto angemeldet?", "There is no NexLoot setup for this key. Did you sign in with the right account?"); }
        }
        void UpdNext(string id)
        {
            object x; lock (lk) { x = inst.FirstOrDefault(y => Json.Str(y, "id") + "/" + Json.Str(y, "guild") == id) ?? (inst.Count == 1 ? inst[0] : null); if (x == null) throw new UserEx(T("Bitte wähle eure Gilde aus.", "Please select your guild.")); }
            if (page == "db") { lock (lk) { pr = Json.Str(x, "id"); guild = Json.Str(x, "guild"); siteUrl = Json.Str(x, "site").TrimEnd('/'); page = "web"; } return; }
            string k; lock (lk) { k = nlKey; if (k == "") throw new UserEx(T("Der Schlüssel fehlt noch.", "The key is still missing.")); }
            object site = null; var n = new Netlify(k); foreach (var y in n.Sites()) if (Netlify.Url(y) == siteUrl || Json.Str(y, "url").Replace("http://", "https://").TrimEnd('/') == siteUrl) site = y;
            if (site == null) throw new UserEx(T("In diesem Netlify-Konto liegt eure Webseite nicht (" + siteUrl + "). Melde dich dort mit dem richtigen Konto an und erstelle einen neuen Schlüssel.", "Your website (" + siteUrl + ") is not in this Netlify account. Sign in with the right account there and create a new key."), "nlkey");
            var c = Web.Retry(3, () => Web.Get(siteUrl + "/config.js", null, 20000)); var m = Regex.Match(c.Text, "\"?guild\"?\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\""); var lg = Regex.Match(c.Text, "\"?lang\"?\\s*:\\s*\"(de|en)\"");
            lock (lk) { siteId = Json.Str(site, "id"); if (m.Success) guild = (string)Json.Parse("\"" + m.Groups[1].Value + "\""); if (lg.Success) lang = lg.Groups[1].Value; page = "run"; }
            Run();
        }
        // Neuer Einmal-Link (Aktualisieren): das nächste Discord-Konto, das ihn öffnet, wird Offizier
        void NewFirst()
        {
            string k, c = Program.Random(40); lock (lk) { if (mode != "update" || page != "fertig" || sbKey == "") throw new UserEx("?"); k = sbKey; }
            new Supabase(k).Sql(pr, "select public.nexloot_setup(" + Supabase.Lit(Json.Write(Json.Obj("guild", guild, "code", c))) + "::jsonb) as ok"); lock (lk) first = c;
        }
        void Info()
        {
            try { Directory.CreateDirectory(DirP); Files.Atomic(InfoP, Files.Utf8.GetBytes(Json.Write(Json.Obj("guild", guild, "pr", pr, "site", siteUrl, "siteId", siteId, "lang", lang, "version", Program.Version)))); }
            catch (Exception e) { Program.Log("Merken: " + e.Message); }
        }
        // Alles fertig: Schlüssel vergessen, Zwischenstand weg
        void Finish()
        {
            lock (lk) { if (running) return; sbKey = nlKey = dcSecret = pw = first = ""; saved = null; mode = ""; xv.Clear(); }
            try { if (File.Exists(StandP)) File.Delete(StandP); } catch (Exception e) { Program.Log("Aufräumen: " + e.Message); }
            host.Quit();
        }
    }
}
