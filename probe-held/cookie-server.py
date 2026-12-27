import http.server, json, ssl, subprocess, sys
folder, log, port = sys.argv[1], sys.argv[2], int(sys.argv[3])
key, cert, root = folder + "/key.pem", folder + "/cert.pem", folder + "/root.pem"
def openssl(*args):
    subprocess.run(["openssl", *args], check=True, capture_output=True)
openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", folder + "/root.key", "-out", root, "-days", "2", "-subj", "/CN=Probe root")
openssl("req", "-newkey", "rsa:2048", "-nodes", "-keyout", key, "-out", folder + "/ask.pem", "-subj", "/CN=suggest.probe.example")
with open(folder + "/names.txt", "w") as names:
    names.write("subjectAltName=DNS:suggest.probe.example\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n")
openssl("x509", "-req", "-in", folder + "/ask.pem", "-CA", root, "-CAkey", folder + "/root.key", "-CAcreateserial", "-out", cert, "-days", "2", "-extfile", folder + "/names.txt")
class Answers(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        names = sorted(part.split("=")[0].strip() for part in (self.headers.get("Cookie") or "").split(";") if part.strip())
        with open(log, "a") as out:
            out.write(f"{self.path.split('?')[0]} got cookies: {', '.join(names) or 'none'}\n")
        body = json.dumps(["weather", ["weather today", "weather tomorrow"]]).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Set-Cookie", "tracker=1; Secure; Path=/; Max-Age=9999")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *args):
        pass
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)
server = http.server.ThreadingHTTPServer(("127.0.0.1", port), Answers)
server.socket = context.wrap_socket(server.socket, server_side=True)
open(folder + "/ready", "w").close()
server.serve_forever()
