# MoMo Transactions REST API Documentation

## Authentication & API Security

### How Authentication Works

All endpoints on the MoMo Transactions API are protected using **HTTP Basic Authentication** (`api/auth.py`). Every incoming HTTP request must include an `Authorization` header formatted as:

    Authorization: Basic <base64(username:password)>

#### Example Credential Encoding

Using the default test account `admin:momo_secure_2026`:

1. Combine username and password with a colon: `admin:momo_secure_2026`
2. Base64-encode the string: `YWRtaW46bW9tb19zZWN1cmVfMjAyNg==`
3. Attach the header to the request:

   Authorization: Basic YWRtaW46bW9tb19zZWN1cmVfMjAyNg==

#### Unauthorized Responses (`401`)

If the `Authorization` header is missing, uses a scheme other than `Basic`, contains corrupted Base64, or supplies invalid credentials, the server blocks the request before any CRUD logic executes and returns:

- **Status Code:** `401 Unauthorized`
- **Header:** `WWW-Authenticate: Basic realm="MoMo Transactions API"`
- **Body:**

```json
{
  "status": "error",
  "code": 401,
  "message": "Invalid username or password"
}
```
