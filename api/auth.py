import base64
import binascii
import hmac
import json
from typing import Optional


AUTHORIZED_USERS = {
    "admin": "momo_secure_2026",
    "analyst": "dsa_benchmark_pass",
}


def send_unauthorized_response(handler, message: str = "Authentication required") -> None:
    """Send a 401 Unauthorized JSON response along with the WWW-Authenticate header."""
    payload = json.dumps({
        "status": "error",
        "code": 401,
        "message": message,
    }).encode("utf-8")

    handler.send_response(401)
    handler.send_header("WWW-Authenticate", 'Basic realm="MoMo Transactions API"')
    handler.send_header("Content-Type", "application/json")
    handler.send_header("Content-Length", str(len(payload)))
    handler.end_headers()
    handler.wfile.write(payload)


def authenticate_request(handler) -> Optional[str]:
    """
    Extract and validate the 'Authorization: Basic <base64>' header from an HTTP request.
    Returns the authenticated username if valid, or sends a 401 response and returns None.
    """
    auth_header = handler.headers.get("Authorization")
    if not auth_header:
        send_unauthorized_response(handler, "Missing Authorization header")
        return None

    # Split scheme and encoded token
    parts = auth_header.strip().split(" ", 1)
    if len(parts) != 2 or parts[0].lower() != "basic":
        send_unauthorized_response(handler, "Invalid Authorization scheme; expected 'Basic'")
        return None

    encoded_credentials = parts[1].strip()
    if not encoded_credentials:
        send_unauthorized_response(handler, "Empty credentials provided")
        return None

    # Decode Base64 safely
    try:
        decoded_bytes = base64.b64decode(encoded_credentials, validate=True)
        decoded_str = decoded_bytes.decode("utf-8")
    except (binascii.Error, UnicodeDecodeError, ValueError):
        send_unauthorized_response(handler, "Malformed Base64 credentials")
        return None

    # Split into username and password (maxsplit=1 allows colons inside passwords)
    if ":" not in decoded_str:
        send_unauthorized_response(handler, "Invalid credentials format; expected 'username:password'")
        return None

    username, password = decoded_str.split(":", 1)
    expected_password = AUTHORIZED_USERS.get(username)

    # Constant-time comparison prevents timing side-channel attacks
    if expected_password is None or not hmac.compare_digest(
        password.encode("utf-8"), expected_password.encode("utf-8")
    ):
        send_unauthorized_response(handler, "Invalid username or password")
        return None

    return username