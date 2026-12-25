using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;

namespace NexLootSetup
{
    // Verbindungscode für weitere Offiziere: NEXLOOT1:<Base64 von {u,k,g,p,w}>. Enthält das Schreib-Passwort, deshalb nur privat weitergeben.
    public static class Code
    {
        public static string Make(string url, string anon, string guild, string pw, string web)
        { return "NEXLOOT1:" + Convert.ToBase64String(Encoding.UTF8.GetBytes(Json.Write(Json.Obj("u", url, "k", anon, "g", guild, "p", pw, "w", web)))); }
        public static object Read(string s)
        {
            s = (s ?? "").Trim(); if (!s.StartsWith("NEXLOOT1:")) return null;
            try
            {
                var j = Json.Parse(Encoding.UTF8.GetString(Convert.FromBase64String(s.Substring(9))));
                return Json.Str(j, "u").StartsWith("https://") && Json.Str(j, "k") != "" && Json.Str(j, "g") != "" ? j : null;
            }
            catch (FormatException) { return null; }
        }
    }

    // Companion-App einrichten: Dateien ablegen, Einstellungen schreiben, Autostart, starten
    public static class Companion
    {
        public static string DataDir { get { return Path.Combine(Program.Dir(Environment.SpecialFolder.ApplicationData), "NexLootCompanion"); } }
        public static string AppDir { get { return Path.Combine(Program.Dir(Environment.SpecialFolder.LocalApplicationData), "NexLoot Companion"); } }
        static string ConfigPath { get { return Path.Combine(DataDir, "config.json"); } }

        // So wie ConvertFrom-SecureString: nur dieser Windows-Benutzer kann es lesen
        public static string Protect(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            try { return "dpapi:" + BitConverter.ToString(ProtectedData.Protect(Encoding.Unicode.GetBytes(s), null, DataProtectionScope.CurrentUser)).Replace("-", "").ToLowerInvariant(); }
            catch (CryptographicException) { return "plain:" + s; }
        }
        public static Dictionary<string, object> Config()
        { try { return File.Exists(ConfigPath) ? Json.Parse(File.ReadAllText(ConfigPath, Files.Utf8)) as Dictionary<string, object> : null; } catch (Exception) { return null; } }
        // Ist die Companion-App hier schon für eine andere Gilde eingerichtet? Dann deren Name, sonst ""
        public static string Other(string url, string guild)
        {
            var c = Config(); if (c == null || Json.Str(c, "url") == "") return "";
            return Json.Str(c, "url").TrimEnd('/') == url && Json.Str(c, "guild") == guild ? "" : Json.Str(c, "guild") == "" ? "?" : Json.Str(c, "guild");
        }
        public static void WriteConfig(string url, string anon, string guild, string pw, string name, string web, WowDir w)
        {
            Directory.CreateDirectory(DataDir); var old = Config(); Dictionary<string, object> c;
            if (old != null && Other(url, guild) == "") c = old;                                   // gleiche Gilde: eigene Einstellungen bleiben
            else
            {
                if (File.Exists(ConfigPath)) File.Copy(ConfigPath, Path.Combine(DataDir, "config.vorher-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".json"), true);
                string st = Path.Combine(DataDir, "state.json"); if (old != null && File.Exists(st)) File.Move(st, Path.Combine(DataDir, "state.vorher-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".json"));
                c = Json.Obj("discord", "", "discordRaid", true, "discordMsHook", "", "discordMilestones", true, "msSince", Program.Unix(), "discordSetupHook", "", "discordSetups", true, "discordSetupPing", true);
            }
            c["url"] = url; c["key"] = anon; c["guild"] = guild; if (pw != "") c["password"] = Protect(pw); if (name != "") c["name"] = name; c["webUrl"] = web;
            if (w != null) { c["svPath"] = w.Sv; c["addonPath"] = w.AddonDir; }
            Files.Atomic(ConfigPath, Files.Utf8.GetBytes(Json.Write(c)));
        }
        public static void SetHook(string hook)
        {
            var c = Config(); if (c == null) return; c["discord"] = Protect(hook); c["discordSince"] = Program.Unix();
            Files.Atomic(ConfigPath, Files.Utf8.GetBytes(Json.Write(c)));
        }
        public static void Install(Payload p)
        {
            Directory.CreateDirectory(AppDir);
            foreach (var f in p.Under("companion/")) Files.Atomic(Wow.Safe(AppDir, f.Key), f.Value);
        }

        static string Sys(string rel) { return Path.Combine(Environment.GetEnvironmentVariable("SystemRoot") ?? @"C:\Windows", rel); }
        // Wurde das Setup aus PowerShell 7 gestartet, zeigt PSModulePath auf dessen Module; damit startet die Windows PowerShell nicht richtig
        static ProcessStartInfo Clean(ProcessStartInfo i) { i.EnvironmentVariables.Remove("PSModulePath"); return i; }
        static void Launch(out string file, out string args)
        {
            string ps = Sys(@"System32\WindowsPowerShell\v1.0\powershell.exe"), ch = Sys(@"System32\conhost.exe");
            args = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + Path.Combine(AppDir, "NexLootCompanion.ps1") + "\""; file = ps;
            if (File.Exists(ch)) { file = ch; args = "--headless \"" + ps + "\" " + args; }                  // ohne Fenster, auch unter Windows 11
        }
        public static void Shortcuts()
        {
            if (!Program.Windows) return;
            string file, args; Launch(out file, out args);
            foreach (var dir in new[] { Environment.SpecialFolder.Startup, Environment.SpecialFolder.Programs })
            {
                object sh = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
                object l = sh.GetType().InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, sh, new object[] { Path.Combine(Environment.GetFolderPath(dir), "NexLoot Companion.lnk") });
                Action<string, object> set = (n, v) => l.GetType().InvokeMember(n, BindingFlags.SetProperty, null, l, new[] { v });
                set("TargetPath", file); set("Arguments", args); set("WorkingDirectory", AppDir); set("WindowStyle", 7); set("Description", "NexLoot Companion");
                l.GetType().InvokeMember("Save", BindingFlags.InvokeMethod, null, l, null);
            }
        }
        // Läuft schon eine? Dann beenden (sie liest ihre Einstellungen nur beim Start)
        public static void Stop()
        {
            if (!Program.Windows) return;
            const string cmd = "Get-CimInstance Win32_Process -Filter \\\"Name='powershell.exe'\\\" | Where-Object { $_.CommandLine -like '*NexLootCompanion.ps1*' -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }";
            using (var p = Process.Start(Clean(new ProcessStartInfo(Sys(@"System32\WindowsPowerShell\v1.0\powershell.exe"), "-NoProfile -NonInteractive -Command \"" + cmd + "\"") { UseShellExecute = false, CreateNoWindow = true }))) p.WaitForExit(20000);
        }
        public static void Start()
        {
            if (!Program.Windows) return;
            string file, args; Launch(out file, out args);
            Process.Start(Clean(new ProcessStartInfo(file, args) { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = AppDir }));
        }
    }
}
