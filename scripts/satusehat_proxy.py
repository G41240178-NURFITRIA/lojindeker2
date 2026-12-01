"""
Server Proxy Ringan SATUSEHAT Kemenkes (HL7 FHIR R4 — Khusus Resource Patient) untuk D-Care.

Fungsi:
- Menghindari blokir CORS saat menjalankan D-Care di Chrome (Flutter Web).
- Menjaga SATUSEHAT_CLIENT_SECRET tetap aman di sisi server (.env) tanpa terekspos di browser.
- Menggunakan Python standard library saja (TIDAK perlu pip install).
- HANYA mengakses resource `Patient` (GET & POST), tidak mengirim Location/Encounter/Observation.

Endpoint:
- GET  /health
- GET  /satusehat/patient?name=...&birthdate=YYYY-MM-DD&gender=male|female
- POST /satusehat/patient  (body JSON: FHIR R4 resource Patient)
"""

from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
import time
import urllib.error
import urllib.parse
import urllib.request


def load_dotenv(env_path: str = ".env") -> dict:
    values = {}
    if not os.path.exists(env_path):
        return values
    with open(env_path, "r", encoding="utf-8") as fh:
        for raw_line in fh:
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            values[key.strip()] = val.strip().strip('"').strip("'")
    return values


ENV = {**load_dotenv(), **os.environ}
SATUSEHAT_ENV = ENV.get("SATUSEHAT_ENV", "sandbox").lower()
CLIENT_ID = ENV.get("SATUSEHAT_CLIENT_ID", "").strip()
CLIENT_SECRET = ENV.get("SATUSEHAT_CLIENT_SECRET", "").strip()
ORG_ID = ENV.get("SATUSEHAT_ORG_ID", "").strip()
PORT = int(ENV.get("SATUSEHAT_PROXY_PORT", "8085"))

if SATUSEHAT_ENV in ("production", "prod"):
    AUTH_URL = ENV.get(
        "SATUSEHAT_AUTH_URL", "https://api-satusehat.kemkes.go.id/oauth2/v1"
    ).rstrip("/")
    BASE_URL = ENV.get(
        "SATUSEHAT_BASE_URL", "https://api-satusehat.kemkes.go.id/fhir-r4/v1"
    ).rstrip("/")
elif SATUSEHAT_ENV in ("dev", "development"):
    AUTH_URL = ENV.get(
        "SATUSEHAT_AUTH_URL", "https://api-satusehat-dev.dto.kemkes.go.id/oauth2/v1"
    ).rstrip("/")
    BASE_URL = ENV.get(
        "SATUSEHAT_BASE_URL", "https://api-satusehat-dev.dto.kemkes.go.id/fhir-r4/v1"
    ).rstrip("/")
else:
    AUTH_URL = ENV.get(
        "SATUSEHAT_AUTH_URL", "https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1"
    ).rstrip("/")
    BASE_URL = ENV.get(
        "SATUSEHAT_BASE_URL", "https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1"
    ).rstrip("/")

_TOKEN_CACHE = {"token": None, "expires_at": 0.0}


def get_access_token() -> str:
    now = time.time()
    if _TOKEN_CACHE["token"] and now < _TOKEN_CACHE["expires_at"]:
        return _TOKEN_CACHE["token"]

    if not CLIENT_ID or not CLIENT_SECRET:
        raise RuntimeError(
            "SATUSEHAT_CLIENT_ID dan SATUSEHAT_CLIENT_SECRET belum diisi di file .env"
        )

    url = f"{AUTH_URL}/accesstoken?grant_type=client_credentials"
    payload = urllib.parse.urlencode(
        {"client_id": CLIENT_ID, "client_secret": CLIENT_SECRET}
    ).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=payload,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.loads(resp.read().decode("utf-8"))

    token = data.get("access_token")
    if not token:
        raise RuntimeError("Response SATUSEHAT tidak mengandung access_token")

    expires_in = int(data.get("expires_in", 3599))
    _TOKEN_CACHE["token"] = token
    _TOKEN_CACHE["expires_at"] = now + max(60, expires_in - 60)
    return token


class SatuSehatProxyHandler(BaseHTTPRequestHandler):
    def _send_json(self, status_code: int, payload: dict):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status_code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Accept")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Accept")
        self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)

        if parsed.path == "/health":
            self._send_json(
                200,
                {
                    "status": "ok",
                    "env": SATUSEHAT_ENV,
                    "fhir_base_url": BASE_URL,
                    "resource_scope": "Patient (GET & POST only)",
                    "credentials_configured": bool(CLIENT_ID and CLIENT_SECRET),
                    "organization_id_configured": bool(ORG_ID),
                },
            )
            return

        if parsed.path != "/satusehat/patient":
            self._send_json(404, {"error": "Endpoint tidak ditemukan"})
            return

        params = urllib.parse.parse_qs(parsed.query)
        name = (params.get("name") or [""])[0].strip()
        birthdate = (params.get("birthdate") or [""])[0].strip()
        gender = (params.get("gender") or [""])[0].strip().lower()

        if not name or not birthdate or gender not in ("male", "female"):
            self._send_json(
                400,
                {
                    "error": "Parameter wajib: name, birthdate (YYYY-MM-DD), gender (male|female)"
                },
            )
            return

        try:
            token = get_access_token()
            query = urllib.parse.urlencode(
                {"name": name, "birthdate": birthdate, "gender": gender}
            )
            fhir_url = f"{BASE_URL}/Patient?{query}"
            req = urllib.request.Request(
                fhir_url,
                headers={
                    "Authorization": f"Bearer {token}",
                    "Accept": "application/fhir+json",
                },
                method="GET",
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            self._send_json(200, data)
        except urllib.error.HTTPError as err:
            err_body = err.read().decode("utf-8", errors="replace")
            if err.code == 401:
                _TOKEN_CACHE["token"] = None
                _TOKEN_CACHE["expires_at"] = 0.0
            self._send_json(err.code, {"error": err_body})
        except Exception as exc:
            self._send_json(500, {"error": str(exc)})

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path != "/satusehat/patient":
            self._send_json(404, {"error": "Endpoint tidak ditemukan"})
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(length).decode("utf-8") if length > 0 else "{}"
            body = json.loads(raw)
        except Exception:
            self._send_json(400, {"error": "Body JSON Patient tidak valid"})
            return

        if not isinstance(body, dict) or body.get("resourceType") != "Patient":
            self._send_json(
                400,
                {"error": "Payload wajib berupa resource FHIR dengan resourceType: Patient"},
            )
            return

        try:
            token = get_access_token()
            fhir_url = f"{BASE_URL}/Patient"
            req = urllib.request.Request(
                fhir_url,
                data=json.dumps(body).encode("utf-8"),
                headers={
                    "Authorization": f"Bearer {token}",
                    "Content-Type": "application/json",
                    "Accept": "application/fhir+json",
                },
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=25) as resp:
                status_code = resp.status
                resp_raw = resp.read().decode("utf-8")
                data = json.loads(resp_raw) if resp_raw else {}
            self._send_json(status_code, data)
        except urllib.error.HTTPError as err:
            err_body = err.read().decode("utf-8", errors="replace")
            if err.code == 401:
                _TOKEN_CACHE["token"] = None
                _TOKEN_CACHE["expires_at"] = 0.0
            try:
                parsed_err = json.loads(err_body)
            except Exception:
                parsed_err = {"error": err_body}
            self._send_json(err.code, parsed_err)
        except Exception as exc:
            self._send_json(500, {"error": str(exc)})


if __name__ == "__main__":
    server = HTTPServer(("127.0.0.1", PORT), SatuSehatProxyHandler)
    print(f"SATUSEHAT Patient Proxy (GET & POST Patient saja) berjalan di http://localhost:{PORT}")
    print(f"Target FHIR R4: {BASE_URL}/Patient")
    print(
        f"Status kredensial .env: {'TERKONFIGURASI' if (CLIENT_ID and CLIENT_SECRET) else 'BELUM DIISI'}"
    )
    server.serve_forever()
