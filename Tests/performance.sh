#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'if [[ -n "${server:-}" ]]; then kill "$server" || true; wait "$server" 2>/dev/null || true; fi; rm -rf "$tmp"' EXIT
bash Packaging/sparkle.sh
swiftc -O -F build/sparkle -framework Sparkle -Xlinker -rpath -Xlinker "$PWD/build/sparkle" -module-cache-path build/module-cache $(find Sources -name '*.swift' ! -name App.swift) Tests/PanelPerformance.swift -o "$tmp/check"
python3 - "$tmp/port" <<'PYTHON' &
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sys, time

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args): pass
    def do_GET(self):
        if self.path == '/slow':
            time.sleep(1)
            self.send_response(204)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header('Content-Type', 'text/html')
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(b'<main data-inbox>Loaded</main><img src="/slow">')

server = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
Path(sys.argv[1]).write_text(str(server.server_port))
server.serve_forever()
PYTHON
server=$!
for attempt in {1..100}; do
    if [[ -s "$tmp/port" ]]; then break; fi
    sleep 0.05
done
"$tmp/check" "$(cat "$tmp/port")"
