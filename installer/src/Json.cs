using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace NexLootSetup
{
    // Kleiner JSON-Leser und -Schreiber ohne fremde Bibliothek.
    // Objekt = Dictionary<string, object>, Liste = List<object>, Zahl = double, sonst string, bool, null
    public static class Json
    {
        public static object Parse(string s)
        {
            int i = 0; if (s.Length > 0 && s[0] == '\uFEFF') i = 1;
            object v = Val(s, ref i, 0); Ws(s, ref i);
            if (i != s.Length) throw new FormatException("JSON: unerwartetes Zeichen an Stelle " + i);
            return v;
        }
        public static object TryParse(string s) { try { return string.IsNullOrEmpty(s) ? null : Parse(s); } catch (FormatException) { return null; } }

        static void Ws(string s, ref int i) { while (i < s.Length && (s[i] == ' ' || s[i] == '\t' || s[i] == '\r' || s[i] == '\n')) i++; }
        static object Val(string s, ref int i, int depth)
        {
            if (depth > 60) throw new FormatException("JSON: zu tief verschachtelt");
            Ws(s, ref i); if (i >= s.Length) throw new FormatException("JSON: zu Ende");
            char c = s[i];
            if (c == '{')
            {
                var o = new Dictionary<string, object>(); i++; Ws(s, ref i);
                if (i < s.Length && s[i] == '}') { i++; return o; }
                while (true)
                {
                    Ws(s, ref i); if (i >= s.Length || s[i] != '"') throw new FormatException("JSON: Name erwartet");
                    string k = Str(s, ref i); Ws(s, ref i);
                    if (i >= s.Length || s[i] != ':') throw new FormatException("JSON: Doppelpunkt erwartet");
                    i++; o[k] = Val(s, ref i, depth + 1); Ws(s, ref i);
                    if (i < s.Length && s[i] == ',') { i++; continue; }
                    if (i < s.Length && s[i] == '}') { i++; return o; }
                    throw new FormatException("JSON: Komma oder } erwartet");
                }
            }
            if (c == '[')
            {
                var l = new List<object>(); i++; Ws(s, ref i);
                if (i < s.Length && s[i] == ']') { i++; return l; }
                while (true)
                {
                    l.Add(Val(s, ref i, depth + 1)); Ws(s, ref i);
                    if (i < s.Length && s[i] == ',') { i++; continue; }
                    if (i < s.Length && s[i] == ']') { i++; return l; }
                    throw new FormatException("JSON: Komma oder ] erwartet");
                }
            }
            if (c == '"') return Str(s, ref i);
            if (Word(s, ref i, "true")) return true;
            if (Word(s, ref i, "false")) return false;
            if (Word(s, ref i, "null")) return null;
            int a = i; while (i < s.Length && "+-0123456789.eE".IndexOf(s[i]) >= 0) i++;
            double d;
            if (i == a || !double.TryParse(s.Substring(a, i - a), NumberStyles.Float, CultureInfo.InvariantCulture, out d)) throw new FormatException("JSON: unerwartetes Zeichen an Stelle " + a);
            return d;
        }
        static bool Word(string s, ref int i, string w) { if (string.CompareOrdinal(s, i, w, 0, w.Length) != 0) return false; i += w.Length; return true; }
        static string Str(string s, ref int i)
        {
            var b = new StringBuilder(); i++;
            while (i < s.Length)
            {
                char c = s[i++];
                if (c == '"') return b.ToString();
                if (c != '\\') { b.Append(c); continue; }
                if (i >= s.Length) break;
                c = s[i++];
                switch (c)
                {
                    case 'n': b.Append('\n'); break;
                    case 'r': b.Append('\r'); break;
                    case 't': b.Append('\t'); break;
                    case 'b': b.Append('\b'); break;
                    case 'f': b.Append('\f'); break;
                    case 'u':
                        int u; if (i + 4 > s.Length || !int.TryParse(s.Substring(i, 4), NumberStyles.HexNumber, CultureInfo.InvariantCulture, out u)) throw new FormatException("JSON: falsches \\u");
                        b.Append((char)u); i += 4; break;
                    default: b.Append(c); break;
                }
            }
            throw new FormatException("JSON: Text ohne Ende");
        }

        public static string Write(object v) { var b = new StringBuilder(); W(b, v); return b.ToString(); }
        static void W(StringBuilder b, object v)
        {
            if (v == null) { b.Append("null"); return; }
            if (v is string) { Q(b, (string)v); return; }
            if (v is bool) { b.Append((bool)v ? "true" : "false"); return; }
            var o = v as IDictionary;
            if (o != null)
            {
                b.Append('{'); bool f = true;
                foreach (DictionaryEntry e in o) { if (!f) b.Append(','); f = false; Q(b, (string)e.Key); b.Append(':'); W(b, e.Value); }
                b.Append('}'); return;
            }
            var l = v as IEnumerable;
            if (l != null) { b.Append('['); bool f = true; foreach (object x in l) { if (!f) b.Append(','); f = false; W(b, x); } b.Append(']'); return; }
            if (v is double) { double d = (double)v; b.Append(d == Math.Floor(d) && Math.Abs(d) < 1e15 ? ((long)d).ToString(CultureInfo.InvariantCulture) : d.ToString("R", CultureInfo.InvariantCulture)); return; }
            b.Append(Convert.ToString(v, CultureInfo.InvariantCulture));
        }
        static void Q(StringBuilder b, string s)
        {
            b.Append('"');
            foreach (char c in s)
            {
                if (c == '"' || c == '\\') b.Append('\\').Append(c);
                else if (c == '\n') b.Append("\\n");
                else if (c == '\r') b.Append("\\r");
                else if (c == '\t') b.Append("\\t");
                else if (c < ' ' || c == '\u2028' || c == '\u2029' || c == '<') b.Append("\\u").Append(((int)c).ToString("x4"));
                else b.Append(c);
            }
            b.Append('"');
        }

        // Bequem lesen: Get(j, "a", 0, "b") -> Wert oder null
        public static object Get(object j, params object[] path)
        {
            foreach (object p in path)
            {
                if (p is int) { var l = j as List<object>; if (l == null || (int)p >= l.Count) return null; j = l[(int)p]; }
                else { var o = j as Dictionary<string, object>; object v; if (o == null || !o.TryGetValue((string)p, out v)) return null; j = v; }
            }
            return j;
        }
        public static string Str(object j, params object[] path)
        {
            object v = Get(j, path); if (v == null) return "";
            if (v is bool) return (bool)v ? "true" : "false";
            return v is string || v is double ? (v is double ? Write(v) : (string)v) : "";
        }
        public static bool Bool(object j, params object[] path) { object v = Get(j, path); return v is bool && (bool)v; }
        public static List<object> List(object j, params object[] path) { return Get(j, path) as List<object> ?? new List<object>(); }
        // Obj("a", 1, "b", "x") -> Objekt
        public static Dictionary<string, object> Obj(params object[] kv)
        {
            var o = new Dictionary<string, object>();
            for (int i = 0; i + 1 < kv.Length; i += 2) o[(string)kv[i]] = kv[i + 1];
            return o;
        }
    }
}
