# Password Policy

- **Hashing:** MUST use `bcrypt` + `worker_threads` (non-blocking)
- **Default requirements:** min 8 chars, at least one digit, at least one special character
- **Error response:** MUST return generic "Invalid credentials" — MUST NOT distinguish "user not found" from "wrong password"
