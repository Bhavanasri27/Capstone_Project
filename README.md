# AI-Powered Smart Apartment Assistance & Intelligent Maintenance Management App

A mobile-first (Android, iOS-capable) app for apartment communities. Residents describe household problems to an
AI assistant, get safe troubleshooting steps, find available plumbers/electricians, book appointments, and track
maintenance complaints. Service providers and administrators have their own dashboards.

| Layer | Technology |
|---|---|
| Mobile app | Flutter (Dart), `provider` state management |
| Backend | Python, FastAPI, SQLAlchemy 2 |
| Database | PostgreSQL (SQLite is used only by the automated tests) |
| AI chatbot | Anthropic Messages API or any OpenAI-compatible API; built-in offline guide as fallback |
| Auth | Email + password (bcrypt), JWT bearer tokens, role-based access (resident / provider / admin) |
| Push | Firebase Cloud Messaging (optional, server side) + always-on in-app notifications |
| Languages | English and Telugu (switchable at runtime) |

```
smart-apartment-app/
├── backend/            FastAPI service
│   ├── app/            models, schemas, routers, classifier, LLM client, seed data
│   ├── tests/          pytest suite (API + classifier)
│   ├── schema.sql      PostgreSQL schema for manual setup
│   ├── .env.example    configuration template
│   └── Dockerfile
├── mobile/             Flutter app (lib/, pubspec.yaml)
├── docker-compose.yml  PostgreSQL + API in one command
└── README.md
```

---

## 1. Features → where they live

| # | Feature | Implementation |
|---|---|---|
| 1 | Welcome screen (name, logo, owner contact, register/login) | `screens/auth/welcome_screen.dart`, `GET /api/apartment` (admin-editable) |
| 2 | Registration & login for 3 roles | `routers/auth.py`; admins are created by the server, not self-registered |
| 3 | Resident dashboard | `screens/resident/resident_home.dart` |
| 4 | AI chatbot | `routers/chat.py`, `llm.py`, `guides.py`, `screens/resident/chat_tab.dart` |
| 5 | Smart classification | `classifier.py` – plumbing, electrical, water supply, appliance, general repair; English + Telugu keywords; priority and emergency detection |
| 6 | Provider directory | `GET /api/providers` with live availability and next free slot |
| 7 | Service booking | `POST /api/bookings` – books a specific free slot; cancelling frees it again |
| 8 | Complaints with unique IDs | `POST /api/complaints` → `CMP-<year>-<00001>`; status tracking with a timeline |
| 9 | Emergency assistance | Emergency contacts (admin-managed) + built-in safety tips; works without login |
| 10 | Provider dashboard | availability toggle, time slots, accept/decline, start/complete jobs |
| 11 | Admin dashboard | stats, residents/providers (activate/deactivate), assign complaints, apartment & emergency settings |
| 12 | Notifications | stored per user, shown in the app; FCM push when configured |
| 13 | Complaint history | filter chips (All / Active / History) with timeline and resolution notes |
| 15 | Worker details | Providers have experience, languages, working hours, about text and a track record (jobs done / in progress). Residents see them on the directory cards and a full profile screen (`screens/resident/provider_detail_screen.dart`, `GET /api/providers/{id}`); providers edit them under Schedule → My profile (`PUT /api/provider/profile`) |
| 14 | English + Telugu | `mobile/lib/l10n/strings.dart`; chatbot replies in the user's language |

**Workflow rule 10:** when no provider of the needed category is available, the chatbot and complaint flow say so,
the complaint is saved as *pending/unassigned*, and the owner's contact details are shown.

**Safety design:** for gas leaks, fire, electric shock and similar, the chatbot never relies on the LLM. It always
returns the reviewed safety guide in `guides.py` plus emergency numbers. Troubleshooting guides for electrical work
tell residents not to open panels or touch wiring.

---

## 2. Prerequisites

- Python 3.10+ (3.12 recommended)
- PostgreSQL 14+ (or Docker)
- Flutter SDK 3.19+ (Dart 3.3+) with Android Studio or VS Code, and an Android emulator or device
- Optional: an LLM API key; a Firebase project for push

---

## 3. Run the backend

### Option A – Docker (easiest)
```bash
cd backend
cp .env.example .env
python -c "import secrets; print(secrets.token_urlsafe(48))"   # paste into JWT_SECRET in .env
# optional: set LLM_API_KEY and ADMIN_PASSWORD in .env
cd ..
docker compose up --build
```
API: http://localhost:8000 · interactive docs: http://localhost:8000/docs

### Option B – local Python + PostgreSQL
```bash
createdb smart_apartment                       # or use psql / pgAdmin
cd backend
python -m venv .venv && source .venv/bin/activate      # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env                           # then edit DATABASE_URL, JWT_SECRET, ...
# Optional: create tables manually instead of letting the API do it
psql -d smart_apartment -f schema.sql
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

On first start the server creates the tables (if missing), the apartment record and one **admin account**. When `APP_ENV` is not `production` it also creates the demo accounts below.
If `ADMIN_PASSWORD` is empty, a random admin password is generated and **printed once in the server log** – copy it.

### Demo accounts (seeded when `SEED_ON_STARTUP=true`)
| Role | Email | Password |
|---|---|---|
| Admin | `ADMIN_EMAIL` from `.env` (default `admin@apartment.local`) | `ADMIN_PASSWORD` or the one printed in the log |
| Resident | `resident@example.com` | `Demo@1234` |
| Providers | `ravi.plumber@example.com`, `suresh.electrician@example.com`, `lakshmi.water@example.com`, `anil.appliance@example.com`, `mahesh.repairs@example.com` | `Demo@1234` |

> Before any real deployment set `SEED_ON_STARTUP=false`, remove the demo users, set `APP_ENV=production`
> (the server then refuses to start without `JWT_SECRET`), restrict `CORS_ORIGINS`, and serve over HTTPS.

### Configuration (`backend/.env`)
| Variable | Purpose |
|---|---|
| `DATABASE_URL` | SQLAlchemy URL, e.g. `postgresql+psycopg2://user:pass@host:5432/smart_apartment` |
| `JWT_SECRET`, `JWT_EXPIRE_MINUTES` | Token signing key (required in production) and lifetime |
| `ADMIN_EMAIL`, `ADMIN_PASSWORD` | First admin account |
| `LLM_PROVIDER` | `anthropic` or `openai` (any OpenAI-compatible endpoint) |
| `LLM_API_KEY`, `LLM_MODEL`, `LLM_API_URL` | Chatbot credentials/model/optional endpoint override |
| `FIREBASE_CREDENTIALS` | Path to service-account JSON to enable push (also `pip install firebase-admin`) |

The LLM key lives **only on the server**; the mobile app never contains an API key. With no key set, the chatbot
uses the built-in offline troubleshooting guide, so the whole app remains testable without any paid service.

---

## 4. Run the mobile app

The repository contains the Dart source (`lib/`) and `pubspec.yaml`. Generate the Android/iOS platform folders once:

```bash
cd mobile
flutter create . --platforms=android,ios --org com.smartapartment --project-name smart_apartment_app
flutter pub get
```

Then, because the app calls a plain-HTTP development server, allow cleartext traffic for **development only**:
in `android/app/src/main/AndroidManifest.xml` add to the `<application ...>` tag
`android:usesCleartextTraffic="true"`, and make sure the manifest has
`<uses-permission android:name="android.permission.INTERNET"/>` (the generated debug manifest already does).
For release builds use HTTPS and remove the cleartext flag. To let the Call buttons work on Android 11+, add inside `<manifest>`:

```xml
<queries>
  <intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>
</queries>
```

Run it:

```bash
# Android emulator (reaches the host machine at 10.0.2.2 – this is the default)
flutter run

# Physical phone on the same Wi-Fi: use your computer's LAN IP
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000
```
Build an APK: `flutter build apk --release --dart-define=API_BASE_URL=https://your-server`

### Push notifications (optional)
Server side is ready (`fcm_token` column + `notifications.py`). To use it: create a Firebase project, put the service
account JSON path in `FIREBASE_CREDENTIALS`, install `firebase-admin`, and add `firebase_messaging` to the app to send the
device token via `PUT /api/auth/me` (`{"fcm_token": "..."}`). Without this, notifications still appear in the app's
notification screen (pull to refresh).

---

## 5. Testing

### Automated backend tests
```bash
cd backend
pip install -r requirements.txt
pytest -v
```
The tests run against in-memory SQLite with no LLM key, and cover: classifier (English, Telugu, emergencies),
register/login/validation, role protection, offline chatbot + availability messaging, provider slots, the full
complaint lifecycle, complaint privacy between residents, booking flow and slot release, and admin management.

### Manual end-to-end test script
1. Open the app → welcome screen shows apartment name and owner contact.
2. Register a resident (or log in as `resident@example.com`).
3. **Assistant tab:** type *"my kitchen tap is leaking"* → category *Plumbing*, troubleshooting steps, and the plumber shown as available.
4. Tap **Book**, pick a slot, send the request → a booking appears under *Bookings* as *Pending*.
5. Log in as `ravi.plumber@example.com` → *Requests* → **Accept** → resident gets a notification.
6. As the resident submit a complaint → note the `CMP-…` ID, open it and watch the timeline.
7. As the provider move it to *In progress* → *Resolved*; as the resident press **Confirm & close**.
8. Type *"I can smell gas"* in the assistant → emergency safety guide + emergency numbers (no LLM involved).
9. In provider dashboard turn off *Accepting requests*, then ask the assistant about plumbing again → pending-request option and owner contact appear.
10. Log in as admin → *Overview* stats, assign an unassigned complaint, deactivate a user, edit owner contact.
11. Switch to **తెలుగు** from the language menu → all screens and assistant replies change language.
12. Stop the server → screens show an error with a **Retry** button instead of crashing.

---

## 6. REST API summary

Base path `/api`. Authenticated calls send `Authorization: Bearer <token>`. Full interactive documentation: `/docs`.

| Area | Endpoints |
|---|---|
| Public | `GET /apartment`, `GET /emergency-contacts`, `GET /health` |
| Auth | `POST /auth/register`, `POST /auth/login`, `GET/PUT /auth/me` |
| Assistant | `POST /classify`, `POST /chat`, `GET/DELETE /chat/history` |
| Providers | `GET /providers`, `GET /providers/{id}`, `GET /providers/{id}/slots` |
| Provider self | `GET /provider/me`, `PUT /provider/availability`, `PUT /provider/profile`, `POST /provider/slots`, `DELETE /provider/slots/{id}` |
| Bookings | `POST /bookings`, `GET /bookings`, `GET /bookings/{id}`, `PATCH /bookings/{id}/status` |
| Complaints | `POST /complaints`, `GET /complaints`, `GET /complaints/{id}`, `PATCH /complaints/{id}` |
| Notifications | `GET /notifications`, `GET /notifications/unread-count`, `POST /notifications/read-all`, `POST /notifications/{id}/read` |
| Admin | `GET /admin/stats`, `GET /admin/users`, `PATCH /admin/users/{id}`, `PUT /admin/apartment`, `POST/DELETE /admin/emergency-contacts` |

(Exact route prefixes are visible in `/docs`.)

### Status flows
- **Complaint:** `open → assigned → in_progress → resolved → closed` (resolved can be reopened; closed is final).
- **Booking:** `pending → confirmed → in_progress → completed`; `pending/confirmed` can be `cancelled`, `pending` can be `rejected`.

---

## 7. Database

Tables (see `backend/schema.sql`): `users`, `service_providers`, `provider_slots`, `complaints`, `complaint_events`,
`bookings`, `notifications`, `chat_messages`, `apartment_info`, `emergency_contacts`.

- Users hold the role and hashed password; `service_providers` extends a provider user with category/availability.
- `provider_slots` are the real availability: a booking claims one slot, so the same slot cannot be double-booked.
- `complaint_events` is the status timeline shown in the app; `complaints.code` is the unique public ID.

**Upgrading an existing database:** `create_all` does not add columns to existing tables. Run the three `ALTER TABLE service_providers ...` lines at the bottom of `schema.sql` once.

## 8. Security notes
- Passwords hashed with bcrypt; JWT access tokens with expiry; role checks on every protected route.
- Residents can only read their own complaints/bookings; providers only their assigned work; admins everything.
- Public registration can create only resident and provider accounts; admin accounts come from server configuration.
- Secrets are read from environment variables / `.env` (git-ignored); `.env.example` has no real values.
- The mobile app stores its token in the platform secure storage and contains no API keys.
- Input is validated by Pydantic models (email, phone, lengths) and by form validators in the app; validation errors return one readable message.
- LLM output is never trusted for emergencies; the chatbot is instructed to avoid hazardous DIY instructions.

## 9. Known limitations / next steps
- The Dart code was written without access to a Flutter toolchain in this environment, so run `flutter analyze` once and fix any small
  analyzer warnings on your machine. The backend was syntax-checked here; run `pytest` on your machine to execute the test suite.
- The Flutter side of FCM (device token registration) is not included because it needs your own `google-services.json`.
- No image attachments on complaints and no payment features (not in the requirements).
