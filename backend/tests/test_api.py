from datetime import datetime, timedelta, timezone

from app.classifier import classify
from conftest import auth, register


def future_slot(hours=24, length=2):
    start = datetime.now(timezone.utc) + timedelta(hours=hours)
    end = start + timedelta(hours=length)
    return {"start_time": start.isoformat(), "end_time": end.isoformat()}


# ---------- classifier (pure unit tests) ----------
def test_classifier_categories():
    assert classify("The kitchen tap is dripping and the sink is blocked").category == "plumbing"
    assert classify("My bedroom fan and light switch stopped working").category == "electrical"
    assert classify("No water coming and the motor is not starting").category == "water_supply"
    assert classify("My washing machine will not drain").category in ("appliance", "plumbing")
    assert classify("The door lock is jammed").category == "general_repair"


def test_classifier_emergencies():
    assert classify("I can smell gas in the kitchen").emergency_type == "gas_leak"
    assert classify("There is smoke coming from the socket").emergency_type == "fire"
    assert classify("I got an electric shock from the switch").emergency_type == "electric_shock"
    assert classify("A pipe has burst and there is flooding").emergency_type == "flooding"
    assert classify("The tap is dripping a little").emergency_type is None


def test_classifier_telugu():
    assert classify("కుళాయి లీక్ అవుతోంది").category == "plumbing"
    assert classify("గ్యాస్ వాసన వస్తోంది").emergency_type == "gas_leak"


# ---------- public ----------
def test_health_and_apartment(client):
    assert client.get("/api/health").json() == {"status": "ok"}
    info = client.get("/api/apartment").json()
    assert info["name"] and info["owner_phone"]
    contacts = client.get("/api/emergency-contacts").json()
    assert any(c["phone"] == "112" for c in contacts)


# ---------- auth ----------
def test_register_login_me(client):
    r = register(client)
    assert r.status_code == 201
    assert r.json()["user"]["role"] == "resident"

    r = client.post("/api/auth/login", json={"email": "RESIDENT@test.local", "password": "Password123"})
    assert r.status_code == 200
    token = r.json()["access_token"]
    me = client.get("/api/auth/me", headers=auth(token)).json()
    assert me["email"] == "resident@test.local"
    assert "password" not in str(me).lower()


def test_register_validation_and_duplicates(client):
    assert register(client).status_code == 201
    assert register(client).status_code == 409  # duplicate email
    assert register(client, email="x@test.local", password="short").status_code == 422
    assert register(client, email="y@test.local", flat_number=None).status_code == 422
    assert register(client, email="z@test.local", role="provider", category="magic").status_code == 422
    assert register(client, email="a@test.local", role="admin").status_code == 422  # cannot self-register as admin


def test_login_failures(client, resident):
    bad = client.post("/api/auth/login", json={"email": "resident@test.local", "password": "wrongpass1"})
    assert bad.status_code == 401
    unknown = client.post("/api/auth/login", json={"email": "nobody@test.local", "password": "wrongpass1"})
    assert unknown.status_code == 401
    assert bad.json()["detail"] == unknown.json()["detail"]
    assert client.get("/api/auth/me").status_code == 401
    assert client.get("/api/auth/me", headers=auth("garbage")).status_code == 401


# ---------- roles ----------
def test_role_protection(client, resident, provider, admin):
    assert client.get("/api/admin/stats", headers=auth(resident)).status_code == 403
    assert client.get("/api/admin/stats", headers=auth(provider)).status_code == 403
    assert client.get("/api/admin/stats", headers=auth(admin)).status_code == 200
    assert client.get("/api/provider/me", headers=auth(resident)).status_code == 403
    body = {"title": "Leaking tap", "description": "The kitchen tap is leaking badly"}
    assert client.post("/api/complaints", json=body, headers=auth(provider)).status_code == 403


# ---------- chatbot ----------
def test_chat_emergency_uses_safe_guide(client, resident):
    r = client.post("/api/chat", json={"message": "I smell gas in my flat"}, headers=auth(resident)).json()
    assert r["is_emergency"] and r["emergency_type"] == "gas_leak"
    assert r["suggested_action"] == "emergency"
    assert "1906" in r["reply"] and not r["used_llm"]


def test_chat_offline_troubleshooting_and_availability(client, resident, provider):
    # No provider slots yet -> category known but nobody available -> complaint + owner contact
    r = client.post("/api/chat", json={"message": "kitchen tap is leaking"}, headers=auth(resident)).json()
    assert r["category"] == "plumbing" and not r["is_emergency"]
    assert r["suggested_action"] == "complaint"
    assert r["owner_contact"] and r["available_providers"] == []

    client.post("/api/provider/slots", json=future_slot(), headers=auth(provider))
    r = client.post("/api/chat", json={"message": "kitchen tap is leaking"}, headers=auth(resident)).json()
    assert r["suggested_action"] == "book"
    assert len(r["available_providers"]) == 1 and r["owner_contact"] is None

    hist = client.get("/api/chat/history", headers=auth(resident)).json()
    assert len(hist) == 4


def test_chat_telugu_reply(client, resident):
    r = client.post(
        "/api/chat", json={"message": "కుళాయి లీక్ అవుతోంది", "language": "te"}, headers=auth(resident)
    ).json()
    assert r["category"] == "plumbing"
    assert any("ఀ" <= ch <= "౿" for ch in r["reply"])


# ---------- providers & slots ----------
def test_provider_slots(client, provider, resident):
    h = auth(provider)
    assert client.post("/api/provider/slots", json=future_slot(), headers=h).status_code == 201
    assert client.post("/api/provider/slots", json=future_slot(), headers=h).status_code == 409  # overlap
    past = {
        "start_time": (datetime.now(timezone.utc) - timedelta(hours=3)).isoformat(),
        "end_time": (datetime.now(timezone.utc) - timedelta(hours=1)).isoformat(),
    }
    assert client.post("/api/provider/slots", json=past, headers=h).status_code == 422

    lst = client.get("/api/providers?category=plumbing", headers=auth(resident)).json()
    assert lst[0]["available"] and lst[0]["free_slots"] == 1

    client.put("/api/provider/availability", json={"is_available": False}, headers=h)
    lst = client.get("/api/providers?category=plumbing", headers=auth(resident)).json()
    assert not lst[0]["available"]


# ---------- complaints ----------
def test_complaint_lifecycle(client, resident, provider, admin):
    r = client.post(
        "/api/complaints",
        json={"title": "Leaking kitchen tap", "description": "The kitchen tap has been leaking since morning"},
        headers=auth(resident),
    )
    assert r.status_code == 201
    created = r.json()
    c = created["complaint"]
    assert c["code"].startswith("CMP-") and c["category"] == "plumbing" and c["status"] == "open"
    assert created["provider_available"] is False and created["owner_contact"]  # pending path
    cid = c["id"]

    # admin was notified
    assert any(n["title"].startswith("New complaint") for n in client.get("/api/notifications", headers=auth(admin)).json())

    # assign provider (admin only)
    pid = client.get("/api/auth/me", headers=auth(provider)).json()["provider_id"]
    assert client.patch(f"/api/complaints/{cid}", json={"assigned_provider_id": pid}, headers=auth(resident)).status_code == 403
    r = client.patch(f"/api/complaints/{cid}", json={"assigned_provider_id": pid}, headers=auth(admin))
    assert r.status_code == 200 and r.json()["status"] == "assigned"

    # provider works the job
    h = auth(provider)
    assert client.patch(f"/api/complaints/{cid}", json={"status": "in_progress"}, headers=h).status_code == 200
    r = client.patch(
        f"/api/complaints/{cid}", json={"status": "resolved", "resolution_notes": "Replaced washer"}, headers=h
    )
    assert r.json()["status"] == "resolved" and r.json()["resolved_at"]
    assert [e["status"] for e in r.json()["events"]][-1] == "resolved"

    # resident notified and can close
    notes = client.get("/api/notifications", headers=auth(resident)).json()
    assert any("Resolved" in n["title"] for n in notes)
    r = client.patch(f"/api/complaints/{cid}", json={"status": "closed"}, headers=auth(resident))
    assert r.json()["status"] == "closed"
    assert client.patch(f"/api/complaints/{cid}", json={"status": "open"}, headers=auth(admin)).status_code == 409


def test_complaint_privacy(client, resident):
    r = client.post(
        "/api/complaints",
        json={"title": "Broken door lock", "description": "The main door lock is jammed and will not open"},
        headers=auth(resident),
    )
    cid = r.json()["complaint"]["id"]
    other = register(client, email="other@test.local", flat_number="C-303").json()["access_token"]
    assert client.get(f"/api/complaints/{cid}", headers=auth(other)).status_code == 404
    assert client.get("/api/complaints", headers=auth(other)).json() == []


# ---------- bookings ----------
def test_booking_flow_with_complaint(client, resident, provider):
    hp = auth(provider)
    slot = client.post("/api/provider/slots", json=future_slot(), headers=hp).json()
    pid = client.get("/api/auth/me", headers=hp).json()["provider_id"]

    cid = client.post(
        "/api/complaints",
        json={"title": "Clogged sink", "description": "Kitchen sink is completely clogged and water is rising"},
        headers=auth(resident),
    ).json()["complaint"]["id"]

    body = {"provider_id": pid, "slot_id": slot["id"], "description": "Please unclog the kitchen sink", "complaint_id": cid}
    r = client.post("/api/bookings", json=body, headers=auth(resident))
    assert r.status_code == 201 and r.json()["status"] == "pending"
    bid = r.json()["id"]

    # slot is now taken: a second resident cannot book it
    other = register(client, email="other@test.local", flat_number="C-303").json()["access_token"]
    r = client.post("/api/bookings", json={**body, "complaint_id": None}, headers=auth(other))
    assert r.status_code == 409

    # provider got notified, confirms; linked complaint becomes assigned
    assert any("service request" in n["title"].lower() for n in client.get("/api/notifications", headers=hp).json())
    assert client.patch(f"/api/bookings/{bid}/status", json={"status": "confirmed"}, headers=hp).json()["status"] == "confirmed"
    assert client.get(f"/api/complaints/{cid}", headers=auth(resident)).json()["status"] == "assigned"

    # invalid transition and role checks
    assert client.patch(f"/api/bookings/{bid}/status", json={"status": "rejected"}, headers=hp).status_code == 409
    assert client.patch(f"/api/bookings/{bid}/status", json={"status": "completed"}, headers=auth(resident)).status_code == 403

    client.patch(f"/api/bookings/{bid}/status", json={"status": "in_progress"}, headers=hp)
    client.patch(f"/api/bookings/{bid}/status", json={"status": "completed"}, headers=hp)
    assert client.get(f"/api/complaints/{cid}", headers=auth(resident)).json()["status"] == "resolved"


def test_booking_cancel_frees_slot(client, resident, provider):
    hp = auth(provider)
    slot = client.post("/api/provider/slots", json=future_slot(), headers=hp).json()
    pid = client.get("/api/auth/me", headers=hp).json()["provider_id"]
    body = {"provider_id": pid, "slot_id": slot["id"], "description": "Fix the leaking tap please"}
    bid = client.post("/api/bookings", json=body, headers=auth(resident)).json()["id"]
    assert client.get(f"/api/providers/{pid}/slots", headers=auth(resident)).json() == []
    client.patch(f"/api/bookings/{bid}/status", json={"status": "cancelled"}, headers=auth(resident))
    assert len(client.get(f"/api/providers/{pid}/slots", headers=auth(resident)).json()) == 1


# ---------- admin ----------
def test_admin_manage_users(client, resident, admin):
    users = client.get("/api/admin/users?role=resident", headers=auth(admin)).json()
    uid = users[0]["id"]
    r = client.patch(f"/api/admin/users/{uid}", json={"is_active": False}, headers=auth(admin))
    assert r.status_code == 200 and r.json()["is_active"] is False
    # deactivated user is locked out, even with an existing token
    assert client.get("/api/auth/me", headers=auth(resident)).status_code == 403
    assert client.post("/api/auth/login", json={"email": "resident@test.local", "password": "Password123"}).status_code == 403


def test_admin_updates_apartment_and_contacts(client, admin, resident):
    body = {"name": "Green Heights", "owner_name": "Mr. Rao", "owner_phone": "+919999999999"}
    assert client.put("/api/admin/apartment", json=body, headers=auth(admin)).json()["name"] == "Green Heights"
    assert client.put("/api/admin/apartment", json=body, headers=auth(resident)).status_code == 403
    c = client.post("/api/admin/emergency-contacts", json={"name": "Security Desk", "phone": "9000011111", "kind": "security"}, headers=auth(admin))
    assert c.status_code == 201
    assert client.delete(f"/api/admin/emergency-contacts/{c.json()['id']}", headers=auth(admin)).status_code == 204


# ---------- worker (provider) profile details ----------
def test_provider_profile_details(client, provider, resident):
    h = auth(provider)
    r = client.put(
        "/api/provider/profile",
        json={"experience_years": 7, "languages": "English, Telugu", "working_hours": "Mon-Sat, 9 AM - 6 PM"},
        headers=h,
    )
    assert r.status_code == 200, r.text
    assert r.json()["experience_years"] == 7

    lst = client.get("/api/providers?category=plumbing", headers=auth(resident)).json()
    pid = lst[0]["id"]
    d = client.get(f"/api/providers/{pid}", headers=auth(resident))
    assert d.status_code == 200
    body = d.json()
    assert body["languages"] == "English, Telugu"
    assert body["working_hours"] == "Mon-Sat, 9 AM - 6 PM"
    assert body["completed_jobs"] == 0 and body["member_since"].endswith("Z")

    assert client.get("/api/providers/9999", headers=auth(resident)).status_code == 404
    assert client.put("/api/provider/profile", json={"experience_years": 3}, headers=auth(resident)).status_code == 403
    assert client.put("/api/provider/profile", json={"experience_years": 99}, headers=h).status_code == 422


def test_provider_register_with_details(client):
    r = register(
        client, email="new@test.local", role="provider", flat_number=None, category="electrical",
        experience_years=5, languages="Telugu", working_hours="Daily 8-5",
    )
    assert r.status_code == 201, r.text
    token = r.json()["access_token"]
    me = client.get("/api/provider/me", headers=auth(token)).json()["provider"]
    assert me["experience_years"] == 5 and me["languages"] == "Telugu"
