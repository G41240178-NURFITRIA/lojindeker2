"""
Skrip uji langsung (Live) integrasi SATUSEHAT Sandbox Kemenkes untuk D-Care.
Menguji:
1. OAuth2 Token (POST /oauth2/v1/accesstoken?grant_type=client_credentials)
2. POST /fhir-r4/v1/Patient (memakai payload persis SatuSehatService.buildCreatePatientPayload)
3. GET  /fhir-r4/v1/Patient?name=...&birthdate=...&gender=... (verifikasi pasien yang baru di-POST)
4. GET  /fhir-r4/v1/Patient/{ihs_id} (verifikasi langsung by IHS Number)
5. GET  /fhir-r4/v1/Patient?identifier=https://fhir.kemkes.go.id/id/nik|{nik}
"""

import json
import os
import random
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


def build_ssl_context() -> ssl.SSLContext:
    try:
        import certifi  # type: ignore
        return ssl.create_default_context(cafile=certifi.where())
    except Exception:
        return ssl.create_default_context()


SSL_CTX = build_ssl_context()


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


def main():
    env = {**load_dotenv(), **os.environ}
    ss_env = env.get("SATUSEHAT_ENV", "sandbox").lower()
    client_id = env.get("SATUSEHAT_CLIENT_ID", "").strip()
    client_secret = env.get("SATUSEHAT_CLIENT_SECRET", "").strip()
    org_id = env.get("SATUSEHAT_ORG_ID", "").strip()

    if ss_env in ("production", "prod"):
        auth_url = "https://api-satusehat.kemkes.go.id/oauth2/v1"
        base_url = "https://api-satusehat.kemkes.go.id/fhir-r4/v1"
    elif ss_env in ("dev", "development"):
        auth_url = "https://api-satusehat-dev.dto.kemkes.go.id/oauth2/v1"
        base_url = "https://api-satusehat-dev.dto.kemkes.go.id/fhir-r4/v1"
    else:
        auth_url = "https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1"
        base_url = "https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1"

    print(f"ENV: {ss_env}")
    print(f"AUTH_URL: {auth_url}")
    print(f"BASE_URL: {base_url}")
    print(f"ORG_ID set: {bool(org_id)}, CLIENT_ID set: {bool(client_id)}, CLIENT_SECRET set: {bool(client_secret)}")

    if not client_id or not client_secret:
        print("ERROR: SATUSEHAT_CLIENT_ID atau SATUSEHAT_CLIENT_SECRET kosong di .env")
        sys.exit(1)

    # 1. OAuth2 Token
    print("\n=== 1. TEST OAUTH2 TOKEN ===")
    token_url = f"{auth_url}/accesstoken?grant_type=client_credentials"
    req = urllib.request.Request(
        token_url,
        data=urllib.parse.urlencode({"client_id": client_id, "client_secret": client_secret}).encode("utf-8"),
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=20, context=SSL_CTX) as resp:
            token_data = json.loads(resp.read().decode("utf-8"))
            token = token_data.get("access_token", "")
            print(f"OAuth2 OK! Status: {resp.status}, org: {token_data.get('organization_name')}, expires_in: {token_data.get('expires_in')}, token_len: {len(token)}")
    except urllib.error.HTTPError as e:
        print(f"OAuth2 FAILED ({e.code}): {e.read().decode('utf-8', errors='replace')}")
        sys.exit(1)

    # 2. POST /Patient
    print("\n=== 2. TEST POST /Patient ===")
    rand4 = str(random.randint(1000, 9999))
    test_name = f"Dcare Uji Live {rand4}"
    test_dob = "1998-05-14"
    test_gender = "female"
    test_nik = f"317101540598{rand4}"

    payload = {
        "resourceType": "Patient",
        "meta": {
            "profile": ["https://fhir.kemkes.go.id/r4/StructureDefinition/Patient"],
        },
        "identifier": [
            {
                "use": "official",
                "system": "https://fhir.kemkes.go.id/id/nik",
                "value": test_nik,
            }
        ],
        "active": True,
        "name": [{"use": "official", "text": test_name}],
        "telecom": [
            {"system": "phone", "value": "081234567890", "use": "mobile"},
            {"system": "email", "value": f"dcare.test.{rand4}@example.com", "use": "home"},
        ],
        "gender": test_gender,
        "birthDate": test_dob,
        "deceasedBoolean": False,
        "address": [
            {
                "use": "home",
                "line": ["Jl. Kesehatan No. 10"],
                "city": "Jakarta Pusat",
                "postalCode": "10270",
                "country": "ID",
                "extension": [
                    {
                        "url": "https://fhir.kemkes.go.id/r4/StructureDefinition/administrativeCode",
                        "extension": [
                            {"url": "province", "valueCode": "31"},
                            {"url": "city", "valueCode": "3171"},
                            {"url": "district", "valueCode": "317101"},
                            {"url": "village", "valueCode": "3171011001"},
                            {"url": "rt", "valueCode": "001"},
                            {"url": "rw", "valueCode": "002"},
                        ],
                    }
                ],
            }
        ],
        "maritalStatus": {
            "coding": [
                {
                    "system": "http://terminology.hl7.org/CodeSystem/v3-MaritalStatus",
                    "code": "U",
                    "display": "unmarried",
                }
            ],
            "text": "Belum Kawin",
        },
        "multipleBirthInteger": 0,
        "communication": [
            {
                "language": {
                    "coding": [
                        {
                            "system": "urn:ietf:bcp:47",
                            "code": "id-ID",
                            "display": "Indonesian",
                        }
                    ],
                    "text": "Indonesian",
                },
                "preferred": True,
            }
        ],
        "extension": [
            {
                "url": "https://fhir.kemkes.go.id/r4/StructureDefinition/birthPlace",
                "valueAddress": {"city": "Jakarta", "country": "ID"},
            },
            {
                "url": "https://fhir.kemkes.go.id/r4/StructureDefinition/citizenshipStatus",
                "valueCode": "WNI",
            },
        ],
    }

    post_req = urllib.request.Request(
        f"{base_url}/Patient",
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "Accept": "application/fhir+json",
        },
        method="POST",
    )
    ihs_id = ""
    try:
        with urllib.request.urlopen(post_req, timeout=25, context=SSL_CTX) as resp:
            post_body = json.loads(resp.read().decode("utf-8"))
            print(f"POST /Patient OK! Status: {resp.status}")
            print("POST Response:", json.dumps(post_body, indent=2))
            ihs_id = str(
                post_body.get("id")
                or (post_body.get("data") or {}).get("patient_id")
                or ""
            ).strip()
            print(f"Extracted IHS ID: {ihs_id}")
    except urllib.error.HTTPError as e:
        print(f"POST /Patient FAILED ({e.code}): {e.read().decode('utf-8', errors='replace')}")
        sys.exit(1)

    # Wait 1s then test GET by name+birthdate+gender
    time.sleep(1.5)
    print("\n=== 3. TEST GET /Patient?name&birthdate&gender ===")
    query = urllib.parse.urlencode({"name": test_name, "birthdate": test_dob, "gender": test_gender})
    get_url = f"{base_url}/Patient?{query}"
    get_req = urllib.request.Request(
        get_url,
        headers={"Authorization": f"Bearer {token}", "Accept": "application/fhir+json"},
        method="GET",
    )
    try:
        with urllib.request.urlopen(get_req, timeout=20, context=SSL_CTX) as resp:
            get_body = json.loads(resp.read().decode("utf-8"))
            print(f"GET by demographics OK! Status: {resp.status}, total: {get_body.get('total')}")
            print("GET Response:", json.dumps(get_body, indent=2)[:1500])
    except urllib.error.HTTPError as e:
        print(f"GET by demographics FAILED ({e.code}): {e.read().decode('utf-8', errors='replace')}")

    # 4. Test GET /Patient/{ihs_id}
    if ihs_id:
        print(f"\n=== 4. TEST GET /Patient/{ihs_id} ===")
        get_id_req = urllib.request.Request(
            f"{base_url}/Patient/{ihs_id}",
            headers={"Authorization": f"Bearer {token}", "Accept": "application/fhir+json"},
            method="GET",
        )
        try:
            with urllib.request.urlopen(get_id_req, timeout=20, context=SSL_CTX) as resp:
                get_id_body = json.loads(resp.read().decode("utf-8"))
                print(f"GET by IHS ID OK! Status: {resp.status}")
                print("GET by IHS Response:", json.dumps(get_id_body, indent=2)[:1200])
        except urllib.error.HTTPError as e:
            print(f"GET by IHS ID FAILED ({e.code}): {e.read().decode('utf-8', errors='replace')}")

    # 5. Test GET /Patient?identifier=nik|...
    print(f"\n=== 5. TEST GET /Patient?identifier=nik|{test_nik} ===")
    nik_q = urllib.parse.urlencode({"identifier": f"https://fhir.kemkes.go.id/id/nik|{test_nik}"})
    get_nik_req = urllib.request.Request(
        f"{base_url}/Patient?{nik_q}",
        headers={"Authorization": f"Bearer {token}", "Accept": "application/fhir+json"},
        method="GET",
    )
    try:
        with urllib.request.urlopen(get_nik_req, timeout=20, context=SSL_CTX) as resp:
            get_nik_body = json.loads(resp.read().decode("utf-8"))
            print(f"GET by NIK OK! Status: {resp.status}, total: {get_nik_body.get('total')}")
    except urllib.error.HTTPError as e:
        print(f"GET by NIK FAILED ({e.code}): {e.read().decode('utf-8', errors='replace')}")


if __name__ == "__main__":
    main()
