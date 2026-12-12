# A fake SMTP relay for tests (loopback, no TLS: the service is started with --smtp-plain-for-test 127.0.0.1).
# usage: fake-smtp.py PORT MODEFILE OUTFILE
# Every accepted message is appended to OUTFILE as one line: Subject<TAB>body with newlines as \n.
# While MODEFILE holds the word "fail", a message whose subject starts with "New registration" is refused after DATA with 554;
# every other message (sign-in codes, "You can come in") is accepted. MODEFILE is read at each message, so a test flips it live.
import socketserver, sys, base64

port, modefile, outfile = int(sys.argv[1]), sys.argv[2], sys.argv[3]

def mode():
    try:
        return open(modefile).read().strip()
    except OSError:
        return ""

class H(socketserver.StreamRequestHandler):
    def say(self, s):
        self.wfile.write((s + "\r\n").encode())
        self.wfile.flush()

    def handle(self):
        self.say("220 fake ready")
        while True:
            line = self.rfile.readline()
            if not line:
                return
            cmd = line.decode("latin-1").strip()
            up = cmd.upper()
            if up.startswith("EHLO") or up.startswith("HELO"):
                self.say("250-fake")
                self.say("250 AUTH LOGIN")
            elif up == "AUTH LOGIN":
                self.say("334 " + base64.b64encode(b"Username:").decode())
                self.rfile.readline()
                self.say("334 " + base64.b64encode(b"Password:").decode())
                self.rfile.readline()
                self.say("235 welcome")
            elif up.startswith("MAIL FROM") or up.startswith("RCPT TO"):
                self.say("250 ok")
            elif up == "DATA":
                self.say("354 go on")
                lines = []
                while True:
                    l = self.rfile.readline().decode("utf-8", "replace").rstrip("\r\n")
                    if l == ".":
                        break
                    lines.append(l[1:] if l.startswith("..") else l)
                subject = ""
                body = []
                inbody = False
                for l in lines:
                    if inbody:
                        body.append(l)
                    elif l == "":
                        inbody = True
                    elif l.lower().startswith("subject:"):
                        subject = l[8:].strip()
                if mode() == "fail" and subject.startswith("New registration"):
                    self.say("554 refused for the test")
                else:
                    with open(outfile, "a", encoding="utf-8") as f:
                        f.write(subject + "\t" + "\\n".join(body) + "\n")
                    self.say("250 queued")
            elif up == "QUIT":
                self.say("221 bye")
                return
            else:
                self.say("250 ok")

class S(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

srv = S(("127.0.0.1", port), H)   # PORT 0: the system picks one, and the ready line says which
print("fake-smtp: listening on 127.0.0.1:%d" % srv.server_address[1], flush=True)
srv.serve_forever()
