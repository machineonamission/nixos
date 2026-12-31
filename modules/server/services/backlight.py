"""Small authenticated HTTP API for MelServer2's sysfs backlight.

GET  /brightness -> {"level": 0..255, "raw": int, "max": int}
PUT  /brightness -> {"level": 0..255}

The service runs as root because sysfs brightness files are root-writable.
The token is read from BACKLIGHT_TOKEN_FILE and is never written to the repo.
"""

import hmac
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

TOKEN_FILE = Path(
    os.environ.get("BACKLIGHT_TOKEN_FILE", "/etc/melserver2/backlight-token")
)
TOKEN = TOKEN_FILE.read_text(encoding="utf-8").strip()


def backlight():
    root = Path("/sys/class/backlight")
    candidates = sorted(
        root.iterdir(), key=lambda p: (p.name != "intel_backlight", p.name)
    )
    for device in candidates:
        brightness = device / "brightness"
        maximum = device / "max_brightness"
        if brightness.exists() and maximum.exists():
            return brightness, int(maximum.read_text().strip())
    raise RuntimeError("no readable backlight device found")


def current():
    brightness, maximum = backlight()
    raw = int(brightness.read_text().strip())
    return {"level": round(raw * 255 / maximum), "raw": raw, "max": maximum}


class Handler(BaseHTTPRequestHandler):
    def authorized(self):
        supplied = self.headers.get("Authorization", "")
        expected = f"Bearer {TOKEN}"
        return hmac.compare_digest(supplied, expected)

    def reply(self, status, value):
        body = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path != "/brightness":
            self.reply(404, {"error": "not found"})
        elif not self.authorized():
            self.reply(401, {"error": "unauthorized"})
        else:
            try:
                self.reply(200, current())
            except (OSError, ValueError, RuntimeError) as error:
                self.reply(500, {"error": str(error)})

    def do_PUT(self):
        if self.path != "/brightness":
            self.reply(404, {"error": "not found"})
        elif not self.authorized():
            self.reply(401, {"error": "unauthorized"})
        else:
            try:
                length = int(self.headers.get("Content-Length", "0"))
                if length > 4096:
                    raise ValueError("request too large")
                level = json.loads(self.rfile.read(length))["level"]
                if (
                    isinstance(level, bool)
                    or not isinstance(level, int)
                    or not 0 <= level <= 255
                ):
                    raise ValueError("level must be an integer from 0 to 255")
                brightness, maximum = backlight()
                raw = round(level * maximum / 255)
                brightness.write_text(str(raw), encoding="utf-8")
                self.reply(200, current())
            except (
                OSError,
                ValueError,
                KeyError,
                TypeError,
                json.JSONDecodeError,
            ) as error:
                self.reply(400, {"error": str(error)})

    def log_message(self, fmt, *args):
        print(f"{self.address_string()} - {fmt % args}", flush=True)


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
