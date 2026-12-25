using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;
using System.Text;

namespace NexLootSetup
{
    // Alles, was im Programm steckt: Webseite, Datenbank-Skript, Funktionen, Companion-App, Addon und die Oberfläche
    public class Payload
    {
        readonly SortedDictionary<string, byte[]> f = new SortedDictionary<string, byte[]>(StringComparer.Ordinal);
        public Payload()
        {
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            using (var z = new ZipArchive(s, ZipArchiveMode.Read))
                foreach (var e in z.Entries) { if (e.FullName.EndsWith("/")) continue; using (var r = e.Open()) { var m = new MemoryStream(); r.CopyTo(m); f[e.FullName] = m.ToArray(); } }
        }
        public byte[] Get(string n) { byte[] b; return f.TryGetValue(n, out b) ? b : null; }
        public string Text(string n) { var b = Get(n); if (b == null) throw new InvalidDataException("fehlt im Programm: " + n); return Encoding.UTF8.GetString(b); }
        public IEnumerable<KeyValuePair<string, byte[]>> Under(string p) { return f.Where(x => x.Key.StartsWith(p, StringComparison.Ordinal)).Select(x => new KeyValuePair<string, byte[]>(x.Key.Substring(p.Length), x.Value)); }
        object v; object V { get { return v ?? (v = Json.Parse(Text("versionen.json"))); } }
        public string AddonVersion { get { return Json.Str(V, "addon"); } }
        public string WebVersion { get { return Json.Str(V, "web"); } }
        public string CompanionVersion { get { return Json.Str(V, "companion"); } }

        // Die Webseite dieser Gilde als ZIP: alle Dateien, dazu config.js und der Name der App
        public byte[] Site(string url, string anon, string guild, string lang)
        {
            var m = new MemoryStream();
            using (var z = new ZipArchive(m, ZipArchiveMode.Create, true))
            {
                Action<string, byte[]> add = (n, d) => { var e = z.CreateEntry(n, CompressionLevel.Optimal); e.LastWriteTime = new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero); using (var s = e.Open()) s.Write(d, 0, d.Length); };
                foreach (var x in Under("web/"))
                {
                    if (x.Key == "config.js") continue;
                    if (x.Key == "manifest.webmanifest")
                    {
                        var j = (Dictionary<string, object>)Json.Parse(Encoding.UTF8.GetString(x.Value)); j["short_name"] = guild; j["name"] = guild + " – NexLoot"; j["lang"] = lang;
                        if (lang == "en") { j["description"] = "Raids, setups, loot and wishlists of the guild, with raid notifications."; }
                        add(x.Key, Files.Utf8.GetBytes(Json.Write(j))); continue;
                    }
                    add(x.Key, x.Value);
                }
                add("config.js", Files.Utf8.GetBytes(Config(url, anon, guild, lang)));
            }
            return m.ToArray();
        }
        public static string Config(string url, string anon, string guild, string lang)
        {
            return "// NexLoot Webapp - Einstellungen, geschrieben vom NexLoot Setup.\n// Hier steht NUR der öffentliche Schlüssel (anon / publishable), niemals der geheime.\nwindow.NEXLOOT_CONFIG = " +
                Json.Write(Json.Obj("supabaseUrl", url, "anonKey", anon, "guild", guild, "lang", lang, "refreshSeconds", 60, "setup", true)) + ";\n";
        }
    }
}
