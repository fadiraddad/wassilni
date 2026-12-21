"""Tiny stand-in for the Supabase Management API, for testing scripts/supabase_setup.sh.
SQL sent to /database/query runs on a local PostgreSQL database; auth settings are
written to <workdir>/auth.json.  Usage: mock_supabase_api.py <db> <workdir> <port>"""
import json, subprocess, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
DB, WORK, PORT = sys.argv[1], sys.argv[2], int(sys.argv[3])
class H(BaseHTTPRequestHandler):
    def _send(self, code, obj):
        b=json.dumps(obj).encode(); self.send_response(code); self.send_header('Content-Type','application/json'); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        if self.path.endswith('/api-keys?reveal=false'):
            return self._send(200,[{"name":"anon","api_key":"eyJanon"},{"name":"service_role","api_key":"eyJsecret"}])
        return self._send(200,{"name":"wassilni","region":"eu-central-1","status":"ACTIVE_HEALTHY"})
    def do_PATCH(self):
        body=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        open(WORK + '/auth.json','w').write(json.dumps(body,ensure_ascii=False,indent=1))
        return self._send(200,body)
    def do_POST(self):
        body=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if self.path.endswith('/secrets'):
            open(WORK + '/secrets.json','w').write(json.dumps(body))
            return self._send(201,{})
        q=body['query']
        open(WORK + '/q.sql','w').write(q)
        r=subprocess.run(['sudo','-u','postgres','psql','-v','ON_ERROR_STOP=1','-qAt','-d',DB,'-f',WORK + '/q.sql'],capture_output=True,text=True)
        if r.returncode: return self._send(400,{"message":r.stderr})
        # crude: last non-empty line as a single json value if it parses
        lines=[l for l in r.stdout.splitlines() if l.strip()]
        out=[]
        if lines:
            v=lines[-1]
            try: v=json.loads(v)
            except Exception: pass
            out=[{"names":v,"phone":v,"p":v,"data":v}] if not isinstance(v,dict) else [{**v,"data":v}]
        return self._send(200,out)
    def log_message(self,*a): pass
HTTPServer(('127.0.0.1', PORT), H).serve_forever()
