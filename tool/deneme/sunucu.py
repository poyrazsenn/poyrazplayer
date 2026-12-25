"""Deneme dosyalarını Jellyfin gibi sunar: Range isteklerini karşılar (python -m http.server karşılamaz, o zaman mpv dosyada geri gidemez).
sunucu.py <klasör> <kapı>"""
import os
import re
import socketserver
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

root, port = sys.argv[1], int(sys.argv[2])


class H(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def do_HEAD(self):
        self.send(False)

    def do_GET(self):
        self.send(True)

    def send(self, body):
        p = os.path.join(root, os.path.basename(self.path.split('?')[0]))
        if not os.path.isfile(p):
            self.send_response(404)
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        size = os.path.getsize(p)
        m = re.match(r'bytes=(\d+)-(\d*)', self.headers.get('Range') or '')
        a = int(m[1]) if m else 0
        b = min(int(m[2]), size - 1) if m and m[2] else size - 1
        if a >= size:
            self.send_response(416)
            self.send_header('Content-Range', f'bytes */{size}')
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        self.send_response(206 if m else 200)
        self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Content-Type', 'video/x-matroska')
        self.send_header('Content-Length', str(b - a + 1))
        if m:
            self.send_header('Content-Range', f'bytes {a}-{b}/{size}')
        self.end_headers()
        if not body:
            return
        left = b - a + 1
        with open(p, 'rb') as f:
            f.seek(a)
            try:
                while left > 0:
                    d = f.read(min(1 << 16, left))
                    self.wfile.write(d)
                    left -= len(d)
            except (BrokenPipeError, ConnectionResetError):
                self.close_connection = True


class S(ThreadingHTTPServer):
    def server_bind(self):  # asıl hâli bilgisayar adını sorar, macOS'ta uzun sürebilir
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = '127.0.0.1', port


S(('127.0.0.1', port), H).serve_forever()
