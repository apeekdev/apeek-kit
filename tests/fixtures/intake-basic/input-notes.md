# Feature Notes: JWT Authentication

## Overview
Add JWT-based authentication to the API. Support login, registration, and token refresh.

## Requirements
- Login endpoint: POST /api/auth/login
- Registration: POST /api/auth/register
- Token refresh: POST /api/auth/refresh
- Role-based access: admin, editor, viewer

## Notes
- Use bcrypt for password hashing
- JWT expiry: 15 minutes access, 7 days refresh
- Store refresh tokens in database
