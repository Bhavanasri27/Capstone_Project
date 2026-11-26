"""Seed data.

    python -m app.seed            # core data only (apartment info, emergency numbers, admin)
    python -m app.seed --demo     # also demo providers with slots and a demo resident

Core seeding is idempotent and also runs on server startup when SEED_ON_STARTUP=true.
"""
import logging
import secrets
import sys
from datetime import timedelta

from sqlalchemy.orm import Session

from .config import settings
from .database import Base, SessionLocal, engine
from .models import ApartmentInfo, EmergencyContact, ProviderSlot, ServiceProvider, User
from .security import hash_password
from .timeutil import utcnow

log = logging.getLogger("smart_apartment.seed")

DEFAULT_EMERGENCY = [
    ("National Emergency (Police/Fire/Ambulance)", "112", "police"),
    ("Police", "100", "police"),
    ("Fire Service", "101", "fire"),
    ("Ambulance", "108", "ambulance"),
    ("LPG Gas Leak Emergency", "1906", "gas"),
    ("Electricity Complaints", "1912", "electricity"),
]


def seed_core(db: Session) -> None:
    if not db.query(ApartmentInfo).first():
        db.add(
            ApartmentInfo(
                name="Sunrise Residency",
                tagline="Smart living, effortless maintenance",
                address="Update this address in the Admin dashboard",
                owner_name="Apartment Owner",
                owner_phone="+910000000000",
                owner_email="owner@example.com",
            )
        )
    if not db.query(EmergencyContact).first():
        for i, (name, phone, kind) in enumerate(DEFAULT_EMERGENCY):
            db.add(EmergencyContact(name=name, phone=phone, kind=kind, sort_order=i))

    if not db.query(User).filter(User.role == "admin").first():
        password = settings.admin_password
        generated = False
        if not password:
            password = secrets.token_urlsafe(12)
            generated = True
        db.add(
            User(
                name="Apartment Admin",
                email=settings.admin_email,
                phone="+910000000001",
                password_hash=hash_password(password),
                role="admin",
                language="en",
            )
        )
        if generated:
            print(f"\n*** Admin account created: {settings.admin_email} / {password}  (shown once - change it) ***\n")
        else:
            log.info("Admin account created for %s", settings.admin_email)
    db.commit()


# (name, email, phone, category, description, experience_years, languages, working_hours)
DEMO_PROVIDERS = [
    ("Ravi Kumar", "ravi.plumber@example.com", "+919000000011", "plumbing",
     "Leaks, drains, taps, bathroom fittings", 8, "English, Telugu, Hindi", "Mon-Sat, 9 AM - 6 PM"),
    ("Suresh Reddy", "suresh.electrician@example.com", "+919000000012", "electrical",
     "Wiring, switches, MCB, fans and lights", 12, "English, Telugu", "Mon-Sat, 8 AM - 7 PM"),
    ("Lakshmi Devi", "lakshmi.water@example.com", "+919000000013", "water_supply",
     "Motor, pump and tank problems", 6, "Telugu, Hindi", "Mon-Sun, 7 AM - 5 PM"),
    ("Anil Sharma", "anil.appliance@example.com", "+919000000014", "appliance",
     "AC, fridge, washing machine, geyser", 10, "English, Hindi, Telugu", "Mon-Sat, 10 AM - 7 PM"),
    ("Mahesh Goud", "mahesh.repairs@example.com", "+919000000015", "general_repair",
     "Carpentry, painting, doors and locks", 15, "Telugu, English", "Mon-Sat, 9 AM - 5 PM"),
]


def seed_demo(db: Session) -> None:
    demo_password = "Demo@1234"
    base = utcnow().replace(minute=0, second=0, microsecond=0)
    for name, email, phone, category, desc, years, langs, hours in DEMO_PROVIDERS:
        if db.query(User).filter(User.email == email).first():
            continue
        u = User(name=name, email=email, phone=phone, password_hash=hash_password(demo_password), role="provider")
        db.add(u)
        db.flush()
        p = ServiceProvider(
            user_id=u.id,
            category=category,
            description=desc,
            experience_years=years,
            languages=langs,
            working_hours=hours,
            is_available=True,
        )
        db.add(p)
        db.flush()
        for day in range(1, 4):
            for hour in (4, 6, 9):  # UTC hours -> morning/afternoon in IST
                start = (base + timedelta(days=day)).replace(hour=hour)
                db.add(ProviderSlot(provider_id=p.id, start_time=start, end_time=start + timedelta(hours=2)))
    if not db.query(User).filter(User.email == "resident@example.com").first():
        db.add(
            User(
                name="Demo Resident",
                email="resident@example.com",
                phone="+919000000099",
                password_hash=hash_password(demo_password),
                role="resident",
                flat_number="A-101",
            )
        )
    db.commit()
    print(f"Demo accounts ready. Password for all demo users: {demo_password}")
    print("  resident@example.com, ravi.plumber@example.com, suresh.electrician@example.com, ...")


if __name__ == "__main__":
    Base.metadata.create_all(bind=engine)
    with SessionLocal() as session:
        seed_core(session)
        if "--demo" in sys.argv:
            seed_demo(session)
