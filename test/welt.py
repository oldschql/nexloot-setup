"""Nachgebaute Dienste für den Test des NexLoot Setup: Supabase (mit echter lokaler Datenbank), Netlify, Discord, Warcraft Logs, Raid-Helper."""
import sys, json, re, io, zipfile, threading, time, urllib.parse, base64, http.server, email.parser, email.policy
try: # mit echter lokaler Datenbank (nur beim Entwickeln); ohne sie antwortet die Datenbank mit festen Werten
    sys.path[:0] = ['/home/claude/a052/setup/db', '/home/claude/a052/schema_live', '/home/claude/a052/test']
    import inst_db, psycopg2
    from notifylib import Services, Edge
except ImportError: inst_db = None

class Welt:
    SB, NL, DC = 'sbp_' + 'ab12' * 10, 'nfp_' + 'Zx9' * 14, ('123456789012345678', 'S' * 20 + '_-' + 'x' * 10)
    WCL = ('9f1c2d3e-0000-4a5b-8c6d-112233445566', 'W' * 40); RH = ('R' * 40, '223344556677889900'); HOOK = 'https://discord.com/api/webhooks/1122334455667788/' + 'H' * 68
    def __init__(s, orgs=0, langsam=3, plan0='free'):
        s.log, s.lock = [], threading.RLock(); s.orgs = [dict(id='org%d' % i, slug='org%d' % i, name='Org %d' % i, plan='free' if i else plan0) for i in range(orgs)]; s.proj, s.sites, s.taken = {}, {}, {'nexloot', 'vergeben'}
        s.langsam, s.users, s.tok, s.fehler = langsam, {}, {}, {}      # fehler: Muster -> [HTTP-Code, Antwort, wie oft]
        w = s
        if inst_db: s.S = Services(); s.E = Edge(s.S)
        class H(http.server.BaseHTTPRequestHandler):
            protocol_version = 'HTTP/1.1'
            def log_message(self, *a): pass
            def do(self):
                n = int(self.headers.get('Content-Length') or 0); body = self.rfile.read(n) if n else b''
                try: r = w.answer(self.command, self.path, dict((k.lower(), v) for k, v in self.headers.items()), body)
                except Exception as e: import traceback; traceback.print_exc(); r = (500, {'message': 'Welt: ' + str(e)})
                code, d, h = (tuple(r) + ({},))[:3]; h = dict(h); b = d if isinstance(d, bytes) else json.dumps(d).encode()
                self.send_response(code); h.setdefault('Content-Type', 'application/json')
                for k, v in h.items(): self.send_header(k, v)
                self.send_header('Content-Length', str(len(b))); self.end_headers()
                if self.command != 'HEAD': self.wfile.write(b)
            do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = do_HEAD = do
        s.srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); s.url = 'http://127.0.0.1:%d' % s.srv.server_port; threading.Thread(target=s.srv.serve_forever, daemon=True).start()
    def map(s):
        return ' '.join(x for a, b in ((r'^https://api\.supabase\.com/', '/sbapi/'), (r'^https://([a-z0-9]+)\.supabase\.co/', '/proj/$1/'), (r'^https://api\.netlify\.com/api/v1/', '/nlapi/'), (r'^https://([a-z0-9-]+)\.netlify\.app/', '/site/$1/'), (r'^https://discord\.com/', '/dc/'), (r'^https://www\.warcraftlogs\.com/', '/wcl/')) for x in (a, s.url + b))
    def stop(s):
        s.srv.shutdown()
        if inst_db: s.E.stop()
    def fest(s, x, sql): # Antworten ohne Datenbank
        x['sql'].append(sql); m = re.search(r"nexloot_setup\('(.*)'::jsonb\)", sql, re.S)
        if m: x['setup'].update(json.loads(m[1].replace("''", "'")))
        if 'nexloot_rh_call' in sql: return [{'st': '200' if x['setup'].get('vault', {}).get('raidhelper_key') == s.RH[0] else '401'}]
        if 'to_regclass' in sql: return [{'da': bool(x['setup'])}]
        if 'from public.nexloot_secret' in sql: return [{'guild': x['setup'].get('guild'), 'site': x['auth'].get('site_url')}]
        return []
    def answer(s, m, path, h, body):
        p, _, qs = path.partition('?'); q = dict(urllib.parse.parse_qsl(qs)); s.log.append((m, p, h.get('authorization', ''), body[:4000]))
        for k, f in list(s.fehler.items()):
            if re.search(k, m + ' ' + p) and f[2] > 0: f[2] -= 1; return f[0], f[1]
        if p.startswith('/db/'): # Aufrufe aus der Datenbank: /db/<Rechner>/<Pfad>
            host, _, w = p[4:].partition('/'); p = '/proj/%s/%s' % (host.split('.')[0], w) if host.endswith('.supabase.co') else '/rh/' + w if host == 'raid-helper.xyz' else '/nix/'
        a = p.split('/', 2)[1]; rest = p[len(a) + 2:]
        return getattr(s, 'h_' + a, lambda *x: (404, {'message': 'nix'}))(m, rest, q, h, body)
    # ---- Supabase: Verwaltung
    def h_sbapi(s, m, p, q, h, body):
        if h.get('authorization') != 'Bearer ' + s.SB: return 401, {'message': 'Unauthorized'}
        j = json.loads(body) if body and h.get('content-type', '').startswith('application/json') else None
        if p == 'v1/organizations':
            if m == 'POST': o = dict(id='orgneu%d' % len(s.orgs), slug='orgneu%d' % len(s.orgs), name=j['name'], plan='free'); s.orgs.append(o); return 201, {k: o[k] for k in ('id', 'slug', 'name')}
            return 200, [{k: o[k] for k in ('id', 'slug', 'name')} for o in s.orgs]
        if p.startswith('v1/organizations/'): o = [o for o in s.orgs if o['slug'] == p[17:]]; return (200, o[0]) if o else (404, {'message': 'nix'})
        if p == 'v1/projects':
            if m == 'GET': return 200, [s.pub(x) for x in s.proj.values()]
            assert j['region_selection']['type'] == 'smartGroup' and j['region_selection']['code'] in ('emea', 'americas', 'apac') and len(j['db_pass']) >= 20 and any(o['slug'] == j['organization_slug'] for o in s.orgs), j
            if sum(x['status'] != 'INACTIVE' for x in s.proj.values()) >= 2: return 400, {'message': 'The following organization members have reached their maximum limits for the number of active free projects within organizations where they are an administrator or owner: x (2 project limit). Please either delete, pause, or upgrade one or more of these projects before creating a free project in this organization.'}
            ref = 'refneu%014d' % (len(s.proj) + 1); s.neu(ref, j['name'], j['organization_slug'], j['region_selection']['code']); return 201, s.pub(s.proj[ref])
        x = s.proj.get(p.split('/')[2]) if p.startswith('v1/projects/') else None
        if not x: return 404, {'message': 'Project not found'}
        w = '/'.join(p.split('/')[3:])
        if w == '':
            if x['status'] == 'COMING_UP': x['n'] += 1; x['status'] = 'ACTIVE_HEALTHY' if x['n'] > s.langsam else 'COMING_UP'
            return 200, s.pub(x)
        if w == 'restore': x['status'] = 'COMING_UP'; x['n'] = 0; return 201, {}
        if x['status'] != 'ACTIVE_HEALTHY': return 400, {'message': 'Project is not active'}
        if w == 'api-keys':
            x['kn'] += 1
            if x['kn'] < 3: return 200, []
            return 200, [dict(name='anon', type='legacy', api_key=x['anonjwt']), dict(name='service_role', type='legacy', api_key='eyJGEHEIM'), dict(name='default', type='publishable', api_key=x['pub']), dict(name='default', type='secret', api_key='sb_secret_GEHEIM')]
        if w == 'database/query':
            if not inst_db: return 201, s.fest(x, j['query'])
            k = x['db'].cursor(); sql = inst_db.ohne_ext(j['query'])
            try:
                k.execute('begin'); k.execute(sql); r = [dict(zip([d[0] for d in k.description], z)) for z in k.fetchall()] if k.description else []; k.execute('commit'); return 201, r
            except psycopg2.Error as e: k.execute('rollback'); return 400, {'message': 'Failed to run sql query: ' + str(e).split('\n')[0]}
        if w == 'config/auth': x['auth'].update(j); return 200, x['auth']
        if w == 'functions/deploy':
            msg = email.parser.BytesParser(policy=email.policy.default).parsebytes(b'Content-Type: ' + h['content-type'].encode() + b'\r\n\r\n' + body); f = {}
            for t in msg.iter_parts(): f[t.get_param('name', header='content-disposition')] = (t.get_filename(), t.get_payload(decode=True))
            meta = json.loads(f['metadata'][1]); assert meta['entrypoint_path'] == f['file'][0] and meta['name'] == q['slug']; x['fn'][q['slug']] = (meta, f['file'][1].decode()); return 201, dict(slug=q['slug'], status='ACTIVE', version=1)
        return 404, {'message': 'unbekannt: ' + w}
    def pub(s, x): return dict(id=x['ref'], ref=x['ref'], name=x['name'], organization_slug=x['org'], status=x['status'], region='eu-central-1')
    def neu(s, ref, name, org, code='emea', status='COMING_UP'):
        db = inst_db and inst_db.leer('w_' + ref)
        if not db: s.proj[ref] = dict(ref=ref, name=name, org=org, code=code, status=status, n=0, kn=0, db=None, auth={}, fn={}, sql=[], setup={}, pub='sb_publishable_' + 'k' * 31, anonjwt='eyJ' + 'a' * 60); return s.proj[ref]
        k = db.cursor(); k.execute("alter database \"w_%s\" set stub.von = 'https://'" % ref); k.execute("alter database \"w_%s\" set stub.nach = '%s/db/'" % (ref, s.url)); k.execute("set stub.von = 'https://'"); k.execute("set stub.nach = '%s/db/'" % s.url)
        s.proj[ref] = dict(ref=ref, name=name, org=org, code=code, status=status, n=0, kn=0, db=db, auth={}, fn={}, pub='sb_publishable_' + 'k' * 31, anonjwt='eyJ' + 'a' * 60); return s.proj[ref]
    # ---- Supabase: das Projekt selbst (Schnittstelle der Webseite)
    def h_proj(s, m, p, q, h, body):
        ref, _, p = p.partition('/'); x = s.proj.get(ref); cors = {'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*', 'Access-Control-Allow-Methods': '*', 'Access-Control-Expose-Headers': '*'}
        if not x: return 404, {'message': 'kein Projekt'}
        if m == 'OPTIONS': return 200, b'', cors
        if p.startswith('functions/v1/'):
            n = p[13:]
            if n not in x['fn']: return 404, {'message': 'Requested function was not found'}, cors
            if n == 'nexloot-app': c, d = s.E.call(json.loads(body)); return c, d if isinstance(d, (dict, list)) else (d or b''), cors
            return 200, {}, cors
        if p == 'auth/v1/authorize':
            back = q.get('redirect_to', ''); al = (x['auth'].get('uri_allow_list') or '').split(',')
            if not x['auth'].get('external_discord_enabled'): return 400, {'msg': 'Unsupported provider: provider is not enabled'}
            if not any(back == a or a.endswith('/**') and back.startswith(a[:-2]) for a in al): back = x['auth'].get('site_url', '')
            u = s.next_user; at = s.login(ref, u); return 200, ('<script>location.replace(%s)</script>' % json.dumps(back + '#access_token=%s&expires_in=3600&refresh_token=r-%s&token_type=bearer' % (at, at))).encode(), {'Content-Type': 'text/html'}
        if h.get('apikey') not in (x['pub'], x['anonjwt']): return 401, {'message': 'Invalid API key'}, cors
        if p == 'auth/v1/settings': return 200, {'external': {'discord': bool(x['auth'].get('external_discord_enabled')), 'email': x['auth'].get('external_email_enabled', True)}}, cors
        if p == 'auth/v1/token': at = json.loads(body)['refresh_token'][2:]; return 200, {'access_token': at, 'refresh_token': 'r-' + at, 'expires_in': 3600}, cors
        if p.startswith('auth/v1/logout'): return 204, b'', cors
        if not inst_db: a = json.loads(body or b'{}'); return ((200, {'ok': True}, cors) if a.get('p_secret') == x['setup'].get('secret') and a.get('p_guild') == x['setup'].get('guild') else (400, {'message': 'NexLoot: falsches Schreib-Passwort'}, cors)) if p.endswith('nexloot_auth') else (200, {}, cors)
        t = h.get('authorization', '')[7:]; uid = s.tok.get((ref, t)); role = 'authenticated' if uid else 'anon'
        with s.lock:
            k = x['db'].cursor(); k.execute('begin'); k.execute("select set_config('request.jwt.claims', %s, true), set_config('request.jwt.claim.sub', %s, true)", (json.dumps({'sub': uid, 'role': role, 'iss': 'https://%s.supabase.co/auth/v1' % ref} if uid else {'role': 'anon'}), uid or ''))
            try:
                if p.startswith('rest/v1/rpc/'):
                    fn = p[12:]; a = json.loads(body or b'{}')
                    k.execute("select p.proargnames[1:p.pronargs], array(select format_type(t, null) from unnest(p.proargtypes) with ordinality u(t, i) order by i) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = %s", (fn,)); z = [r for r in k.fetchall() if set(a) <= set(r[0] or [])]
                    if not z: k.execute('rollback'); return 404, {'code': 'PGRST202', 'message': 'Could not find the function public.%s' % fn}, cors
                    ty = dict(zip(z[0][0] or [], z[0][1])); k.execute('set local role ' + role)
                    k.execute('select public.%s(%s)' % (fn, ', '.join('%s => %%s::%s' % (n, ty[n]) for n in a)), [json.dumps(v) if ty[n] in ('jsonb', 'json') else v for n, v in a.items()]); r = k.fetchone()[0]
                else:
                    tb = p[8:]; assert re.match(r'^\w+$', tb), tb; w, v = [], []
                    for n, c in q.items():
                        if n in ('select', 'order', 'limit'): continue
                        op, _, y = c.partition('.'); w.append('"%s" %s %%s' % (n, {'eq': '=', 'gt': '>', 'gte': '>=', 'lt': '<', 'lte': '<='}[op])); v.append(y)
                    o = ', '.join('"%s" %s' % (y.split('.')[0], 'desc' if '.desc' in y else 'asc') for y in q['order'].split(',')) if 'order' in q else ''; k.execute('set local role ' + role)
                    k.execute('select to_jsonb(t) from (select %s from public.%s%s%s%s) t' % (q.get('select', '*'), tb, ' where ' + ' and '.join(w) if w else '', ' order by ' + o if o else '', ' limit %d' % int(q['limit']) if 'limit' in q else ''), v); r = [y[0] for y in k.fetchall()]
                k.execute('commit'); return 200, r, cors
            except psycopg2.Error as e: k.execute('rollback'); return (404 if e.pgcode == '42P01' else 401 if e.pgcode == '42501' and role == 'anon' else 403 if e.pgcode == '42501' else 400), {'code': e.pgcode, 'message': (e.diag.message_primary or str(e))}, cors
    next_user = ('200000000000000001', 'Kael')
    def login(s, ref, u):
        did, name = u; uid = '00000000-0000-4000-8000-' + did[-12:]; at = 'at-' + did; k = s.proj[ref]['db'].cursor()
        k.execute('insert into auth.users (id) values (%s) on conflict do nothing', (uid,)); k.execute("select 1 from auth.identities where user_id = %s", (uid,))
        if not k.fetchone(): k.execute("insert into auth.identities (user_id, provider, provider_id, identity_data) values (%s, 'discord', %s, %s)", (uid, did, json.dumps({'full_name': name})))
        s.tok[(ref, at)] = uid; return at
    # ---- Netlify
    def h_nlapi(s, m, p, q, h, body):
        if h.get('authorization') != 'Bearer ' + s.NL: return 401, {'code': 401, 'message': 'Access Denied: Origin access token is not valid'}
        if p == 'user': return 200, {'id': 'u1', 'full_name': 'Kael N.', 'slug': 'kael'}
        if p == 'accounts': return 200, [{'id': 'a1', 'slug': 'kaels-team', 'name': "Kael's team"}]
        if p == 'kaels-team/sites' and m == 'POST':
            n = json.loads(body)['name']
            if n in s.taken or n in s.sites: return 422, {'code': 422, 'errors': {'subdomain': ['must be unique']}}
            s.sites[n] = dict(id='site-' + n, name=n, files=None, dep={}); return 201, s.nsite(n)
        if p == 'sites': return 200, [s.nsite(n) for n in s.sites]
        for n, x in s.sites.items():
            if p == 'sites/' + x['id']: return 200, s.nsite(n)
            if p == 'sites/' + x['id'] + '/deploys' and m == 'POST':
                assert h['content-type'] == 'application/zip'; z = zipfile.ZipFile(io.BytesIO(body)); d = 'dep-%s-%d' % (n, len(x['dep']) + 1); x['dep'][d] = [0, {i: z.read(i) for i in z.namelist()}]; return 200, dict(id=d, state='uploaded')
        if p.startswith('deploys/'):
            for x in s.sites.values():
                d = x['dep'].get(p[8:])
                if d: d[0] += 1; ok = d[0] > 1; x['files'] = d[1] if ok else x['files']; return 200, dict(id=p[8:], state='ready' if ok else 'processing')
        return 404, {'code': 404, 'message': 'Not Found'}
    def nsite(s, n): return dict(id=s.sites[n]['id'], name=n, url='http://%s.netlify.app' % n, ssl_url='https://%s.netlify.app' % n)
    def h_site(s, m, p, q, h, body):
        n, _, f = p.partition('/'); x = s.sites.get(n)
        if n in s.taken: return 200, b'<html>x</html>', {'Content-Type': 'text/html'}
        if not x or not x['files']: return 404, b'Not Found - Request ID: 01X', {'Content-Type': 'text/plain'}
        f = f or 'index.html'; d = x['files'].get(f); ty = {'html': 'text/html; charset=utf-8', 'js': 'text/javascript', 'png': 'image/png', 'webmanifest': 'application/manifest+json'}.get(f.rsplit('.', 1)[-1], 'application/octet-stream')
        return (200, d, {'Content-Type': ty}) if d is not None else (404, b'Not Found', {'Content-Type': 'text/plain'})
    # ---- Discord, Warcraft Logs, Raid-Helper
    def basic(s, h): return tuple(base64.b64decode(h.get('authorization', '')[6:]).decode().split(':', 1)) if h.get('authorization', '').startswith('Basic ') else ()
    def h_dc(s, m, p, q, h, body):
        if p == 'api/v10/oauth2/token': return (200, {'access_token': 'x', 'scope': 'identify'}) if s.basic(h) == s.DC and b'client_credentials' in body else (401, {'error': 'invalid_client'})
        if m == 'GET' and p.startswith('api/webhooks/'): return (200, {'name': 'NexLoot', 'channel_id': '1'}) if 'https://discord.com/' + p == s.HOOK else (404, {'message': 'Unknown Webhook', 'code': 10015})
        return 404, {'message': 'nix'}
    def h_wcl(s, m, p, q, h, body): return (200, {'access_token': 'x', 'expires_in': 100}) if p == 'oauth/token' and s.basic(h) == s.WCL else (401, {'error': 'invalid_client'})
    def h_rh(s, m, p, q, h, body): return (200, {'postedEvents': []}) if h.get('authorization') == s.RH[0] and s.RH[1] in p else (401, {'reason': 'invalid key'})
