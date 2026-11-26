"""Helpers that turn ORM objects into API response models."""
from typing import List, Optional

from sqlalchemy import func
from sqlalchemy.orm import Session

from . import schemas as s
from .models import ApartmentInfo, Booking, Complaint, ProviderSlot, ServiceProvider
from .timeutil import utcnow


def free_slots_query(db: Session, provider_id: int):
    return (
        db.query(ProviderSlot)
        .filter(
            ProviderSlot.provider_id == provider_id,
            ProviderSlot.is_booked.is_(False),
            ProviderSlot.start_time > utcnow(),
        )
        .order_by(ProviderSlot.start_time)
    )


def _job_counts(db: Session, provider_id: int) -> tuple:
    rows = (
        db.query(Booking.status, func.count(Booking.id))
        .filter(Booking.provider_id == provider_id)
        .group_by(Booking.status)
        .all()
    )
    by = {k: n for k, n in rows}
    return by.get("completed", 0), by.get("confirmed", 0) + by.get("in_progress", 0)


def provider_out(db: Session, p: ServiceProvider) -> s.ProviderOut:
    free = free_slots_query(db, p.id).all()
    active = p.user.is_active and p.is_available
    completed, in_progress = _job_counts(db, p.id)
    return s.ProviderOut(
        id=p.id,
        name=p.user.name,
        phone=p.user.phone,
        category=p.category,
        description=p.description,
        experience_years=p.experience_years,
        languages=p.languages,
        working_hours=p.working_hours,
        completed_jobs=completed,
        active_jobs=in_progress,
        member_since=p.created_at,
        is_available=p.is_available,
        free_slots=len(free),
        available=bool(active and free),
        next_slot=free[0].start_time if free else None,
    )


def available_providers(db: Session, category: Optional[str]) -> List[s.ProviderOut]:
    q = db.query(ServiceProvider).filter(ServiceProvider.is_available.is_(True))
    if category:
        q = q.filter(ServiceProvider.category == category)
    out = [provider_out(db, p) for p in q.all() if p.user.is_active]
    return sorted([o for o in out if o.available], key=lambda o: o.next_slot)


def booking_out(b: Booking) -> s.BookingOut:
    return s.BookingOut(
        id=b.id,
        resident_id=b.resident_id,
        resident_name=b.resident.name,
        resident_flat=b.resident.flat_number,
        resident_phone=b.resident.phone,
        provider_id=b.provider_id,
        provider_name=b.provider.user.name,
        provider_phone=b.provider.user.phone,
        category=b.category,
        description=b.description,
        status=b.status,
        scheduled_start=b.slot.start_time if b.slot else None,
        scheduled_end=b.slot.end_time if b.slot else None,
        complaint_id=b.complaint_id,
        complaint_code=b.complaint.code if b.complaint else None,
        created_at=b.created_at,
    )


def complaint_out(c: Complaint) -> s.ComplaintOut:
    ap = c.assigned_provider
    return s.ComplaintOut(
        id=c.id,
        code=c.code or f"CMP-{c.id}",
        resident_id=c.resident_id,
        resident_name=c.resident.name,
        resident_flat=c.resident.flat_number,
        category=c.category,
        title=c.title,
        description=c.description,
        priority=c.priority,
        status=c.status,
        assigned_provider_id=c.assigned_provider_id,
        assigned_provider_name=ap.user.name if ap else None,
        assigned_provider_phone=ap.user.phone if ap else None,
        resolution_notes=c.resolution_notes,
        created_at=c.created_at,
        updated_at=c.updated_at,
        resolved_at=c.resolved_at,
        events=[s.ComplaintEventOut.model_validate(e) for e in c.events],
    )


def owner_contact(db: Session) -> Optional[s.ApartmentOut]:
    info = db.query(ApartmentInfo).first()
    return s.ApartmentOut.model_validate(info) if info else None
