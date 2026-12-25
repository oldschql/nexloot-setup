using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace NexLootSetup
{
    // Ein WoW-Ordner (z. B. ...\World of Warcraft\_classic_beta_) mit Konto und zuletzt gespieltem Charakter
    public class WowDir
    {
        public string Dir, Account, Sv, Realm = "", Char = "", Portal = "", Addon = ""; public long When;
        public string AddonDir { get { return Path.Combine(Dir, "Interface", "AddOns", "NexLoot"); } }
        public Dictionary<string, object> Json() { return NexLootSetup.Json.Obj("dir", Dir, "account", Account, "realm", Realm, "char", Char, "region", Portal, "addon", Addon == "" ? null : Addon); }
    }

    public static class Wow
    {
        static IEnumerable<string> Roots()
        {
            foreach (string v in new[] { "ProgramFiles(x86)", "ProgramFiles", "ProgramW6432" }) { string d = Environment.GetEnvironmentVariable(v); if (!string.IsNullOrEmpty(d)) yield return Path.Combine(d, "World of Warcraft"); }
            foreach (string k in new[] { @"HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft", @"HKEY_LOCAL_MACHINE\SOFTWARE\Blizzard Entertainment\World of Warcraft" })
            {
                string p = null; try { p = Microsoft.Win32.Registry.GetValue(k, "InstallPath", null) as string; } catch (Exception) { }
                if (string.IsNullOrEmpty(p)) continue;
                p = p.TrimEnd('\\', '/'); yield return p; string up = Path.GetDirectoryName(p); if (!string.IsNullOrEmpty(up)) yield return up;
            }
            DriveInfo[] dr; try { dr = DriveInfo.GetDrives(); } catch (Exception) { dr = new DriveInfo[0]; }
            foreach (var d in dr)
            {
                bool ok; try { ok = d.DriveType == DriveType.Fixed && d.IsReady; } catch (Exception) { ok = false; }
                if (!ok || Path.DirectorySeparatorChar == '/') continue;
                foreach (string s in new[] { @"World of Warcraft", @"Games\World of Warcraft", @"Program Files (x86)\World of Warcraft", @"Program Files\World of Warcraft", @"Blizzard\World of Warcraft", @"Battle.net\World of Warcraft", @"Spiele\World of Warcraft" })
                    yield return Path.Combine(d.RootDirectory.FullName, s);
            }
        }
        static string[] Dirs(string d) { try { return Directory.Exists(d) ? Directory.GetDirectories(d) : new string[0]; } catch (Exception) { return new string[0]; } }
        static long Time(string d) { try { return File.Exists(d) ? File.GetLastWriteTimeUtc(d).Ticks : Directory.Exists(d) ? Directory.GetLastWriteTimeUtc(d).Ticks : 0; } catch (Exception) { return 0; } }

        // Alle WoW-Ordner mit mindestens einem Konto; zuletzt gespielter zuerst. NexLoot schon benutzt oder installiert: davor.
        public static List<WowDir> Find(string given = null)
        {
            var roots = string.IsNullOrEmpty(given) ? Program.TestRoots() ?? Roots() : new[] { given, Path.GetDirectoryName(given.TrimEnd('\\', '/')) ?? given };
            var l = new List<WowDir>(); var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (string r in roots)
            {
                if (string.IsNullOrEmpty(r) || !Directory.Exists(r)) continue;
                var fl = new List<string>(); if (Directory.Exists(Path.Combine(r, "WTF"))) fl.Add(r);
                fl.AddRange(Dirs(r).Where(d => Regex.IsMatch(Path.GetFileName(d), "^_.+_$")));
                foreach (string f in fl)
                    foreach (string a in Dirs(Path.Combine(f, "WTF", "Account")))
                    {
                        if (Path.GetFileName(a) == "SavedVariables" || !seen.Add(a)) continue;
                        var w = new WowDir { Dir = f, Account = Path.GetFileName(a), Sv = Path.Combine(a, "SavedVariables", "NexLoot.lua") };
                        foreach (string realm in Dirs(a))
                        {
                            if (Path.GetFileName(realm) == "SavedVariables") continue;
                            foreach (string c in Dirs(realm))
                            {
                                long t = new[] { c, Path.Combine(c, "SavedVariables"), Path.Combine(c, "AddOns.txt"), Path.Combine(c, "layout-local.txt"), Path.Combine(c, "config-cache.wtf"), Path.Combine(c, "macros-cache.txt") }.Max(x => Time(x));
                                if (t > w.When) { w.When = t; w.Realm = Path.GetFileName(realm); w.Char = Path.GetFileName(c); }
                            }
                        }
                        w.When = Math.Max(w.When, Time(w.Sv)); w.Portal = Portal(f); w.Addon = AddonVersion(w.AddonDir);
                        l.Add(w);
                    }
            }
            return l.OrderByDescending(x => File.Exists(x.Sv) || x.Addon != "").ThenByDescending(x => x.When).ToList();
        }
        // Region aus WTF\Config.wtf: SET portal "EU"
        static string Portal(string dir)
        {
            try { var m = Regex.Match(File.ReadAllText(Path.Combine(dir, "WTF", "Config.wtf")), "^SET portal \"([A-Za-z]{2})\"", RegexOptions.Multiline | RegexOptions.IgnoreCase); return m.Success ? m.Groups[1].Value.ToLowerInvariant() : ""; }
            catch (Exception) { return ""; }
        }
        public static string AddonVersion(string dir)
        {
            try { var m = Regex.Match(File.ReadAllText(Path.Combine(dir, "NexLoot.toc")), @"^## Version:\s*(\S+)", RegexOptions.Multiline); return m.Success ? m.Groups[1].Value : "?"; }
            catch (Exception) { return ""; }
        }
        // Realmname im Spiel -> Kennung bei Warcraft Logs (Roleplay PvP -> roleplay-pvp)
        public static string ServerSlug(string realm) { return Regex.Replace(Regex.Replace(realm.Trim().ToLowerInvariant(), "[^a-z0-9]+", "-"), "^-+|-+$", ""); }

        // Addon in den Spielordner kopieren. Nur wenn es fehlt oder älter ist; WebData.lua (Daten der Companion-App) bleibt, wie sie ist.
        public static bool InstallAddon(WowDir w, Payload p)
        {
            string neu = p.AddonVersion; if (w.Addon != "" && !Newer(neu, w.Addon)) return false;
            foreach (var f in p.Under("addon/NexLoot/"))
            {
                string to = Safe(w.AddonDir, f.Key); if (f.Key == "WebData.lua" && File.Exists(to)) continue;
                Directory.CreateDirectory(Path.GetDirectoryName(to)); Files.Atomic(to, f.Value);
            }
            w.Addon = neu; return true;
        }
        public static string Safe(string dir, string rel)
        {
            if (rel.Contains("..") || rel.Contains(":") || rel.StartsWith("/") || rel.StartsWith("\\")) throw new InvalidDataException("Pfad: " + rel);
            return Path.Combine(dir, rel.Replace('/', Path.DirectorySeparatorChar));
        }
        public static bool Newer(string a, string b)
        {
            Func<string, int[]> v = s => Regex.Matches(s, @"\d+").Cast<Match>().Take(4).Select(m => { int n; return int.TryParse(m.Value, out n) ? n : 0; }).ToArray();
            int[] x = v(a), y = v(b);
            for (int i = 0; i < 4; i++) { int p = i < x.Length ? x[i] : 0, q = i < y.Length ? y[i] : 0; if (p != q) return p > q; }
            return false;
        }
    }

    public static class Files
    {
        public static readonly Encoding Utf8 = new UTF8Encoding(false);
        // Erst daneben schreiben, dann tauschen: ein Abbruch hinterlässt nie eine halbe Datei
        public static void Atomic(string path, byte[] data)
        {
            string t = path + ".neu"; File.WriteAllBytes(t, data);
            if (File.Exists(path)) { try { File.Replace(t, path, null); return; } catch (Exception) { File.Copy(t, path, true); File.Delete(t); return; } }
            File.Move(t, path);
        }
    }
}
