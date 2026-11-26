from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from .. import schemas as s
from ..database import get_db
from ..deps import get_current_user, require_roles
from ..models import Booking, Complaint, ComplaintEvent, ProviderSlot, ServiceProvider, User
from ..notifications import notify, notify_role
from ..serializers import booking_out
from ..timeutil import utcnow

router = APIRouter(prefix="/api/bookings", tags=["bookings"])

TRANSITIONS = {
    "pending": {"confirmed", "rejected", "cancelled"},
    "confirmed": {"in_progress", "completed", "cancelled"},
    "in_progress": {"completed"},
    "completed": set(),
    "rejected": set(),
    "cancelled": set(),
}
LABEL = {
    "confirmed": "confirmed",
    "rejected": "declined",
    "in_progress": "started",
    "completed": "completed",
    "cancelled": "cancelled",
}


def _fmt(b: Booking) -> str:
    return b.slot.start_time.strftime("%d %b %Y, %H:%M UTC") if b.slot else "the requested time"


def _can_view(user: User, b: Booking) -> bool:
    if user.role == "admin":
        return True
    if user.role == "resident":
        return b.resident_id == user.id
    return bool(user.provider_profile and b.provider_id == user.provider_profile.id)


@router.post("", response_model=s.BookingOut, status_code=201)
def create_booking(
    body: s.BookingIn, user: User = Depends(require_roles("resident")), db: Session = Depends(get_db)
):
    provider = db.get(ServiceProvider, body.provider_id)
    if not provider or not provider.user.is_active:
        raise HTTPException(404, "Provider not found")
    if not provider.is_available:
        raise HTTPException(409, "This provider is not accepting requests right now")

    # Lock the slot row so two residents cannot book the same slot at once (PostgreSQL).
    slot = (
        db.query(ProviderSlot)
        .filter(ProviderSlot.id == body.slot_id)
        .with_for_update()
        .first()
    )
    if not slot or slot.provider_id != provider.id:
        raise HTTPException(404, "Time slot not found for this provider")
    if slot.is_booked:
        raise HTTPException(409, "Sorry, that slot has just been booked. Please pick another.")
    if slot.start_time <= utcnow():
        raise HTTPException(409, "That slot is in the past")

    complaint: Optional[Complaint] = None
    if body.complaint_id is not None:
        complaint = db.get(Complaint, body.complaint_id)
        if not complaint or complaint.resident_id != user.id:
            raise HTTPException(404, "Complaint not found")

    slot.is_booked = True
    booking = Booking(
        resident_id=user.id,
        provider_id=provider.id,
        slot_id=slot.id,
        complaint_id=complaint.id if complaint else None,
        category=provider.category,
        description=body.description.strip(),
        status="pending",
    )
    db.add(booking)
    db.flush()
    booking.slot = slot

    when = _fmt(booking)
    flat = user.flat_number or "-"
    notify(db, provider.user, "New service request", f"{user.name} (Flat {flat}) requested {provider.category.replace('_', ' ')} service for {when}.")
    notify(db, user, "Request sent", f"Your request to {provider.user.name} for {when} is awaiting confirmation.")
    notify_role(db, "admin", "New booking", f"{user.name} booked {provider.user.name} for {when}.")
    db.commit()
    db.refresh(booking)
    return booking_out(booking)


@router.get("", response_model=List[s.BookingOut])
def list_bookings(
    status: Optional[str] = None, user: User = Depends(get_current_user), db: Session = Depends(get_db)
):
    q = db.query(Booking)
    if user.role == "resident":
        q = q.filter(Booking.resident_id == user.id)
    elif user.role == "provider":
        q = q.filter(Booking.provider_id == (user.provider_profile.id if user.provider_profile else -1))
    if status:
        q = q.filter(Booking.status == status)
    return [booking_out(b) for b in q.order_by(Booking.id.desc()).all()]


@router.get("/{booking_id}", response_model=s.BookingOut)
def get_booking(booking_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    b = db.get(Booking, booking_id)
    if not b or not _can_view(user, b):
        raise HTTPException(404, "Booking not found")
    return booking_out(b)


@router.patch("/{booking_id}/status", response_model=s.BookingOut)
def update_status(
    booking_id: int,
    body: s.BookingStatusIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    b = db.get(Booking, booking_id)
    if not b or not _can_view(user, b):
        raise HTTPException(404, "Booking not found")

    new = body.status
    if user.role == "resident" and new != "cancelled":
        raise HTTPException(403, "Residents can only cancel a booking")
    if user.role == "provider" and new == "cancelled":
        raise HTTPException(403, "Providers should decline (reject) a request instead of cancelling it")
    if new not in TRANSITIONS[b.status]:
        raise HTTPException(409, f"Cannot move a booking from '{b.status}' to '{new}'")

    b.status = new
    if new in ("rejected", "cancelled") and b.slot:
        b.slot.is_booked = False  # free the slot for others

    # Keep the linked complaint in step with the job.
    c = b.complaint
    if c and new in ("confirmed", "in_progress", "completed"):
        target = {"confirmed": "assigned", "in_progress": "in_progress", "completed": "resolved"}[new]
        if c.status != target and target in {"assigned", "in_progress", "resolved"}:
            if new == "confirmed":
                c.assigned_provider_id = b.provider_id
            c.status = target
            if target == "resolved":
                c.resolved_at = utcnow()
                if not c.resolution_notes:
                    c.resolution_notes = f"Completed by {b.provider.user.name}."
            db.add(ComplaintEvent(complaint_id=c.id, status=target, note=f"Booking #{b.id} {LABEL[new]}"))
            notify(db, c.resident, f"Complaint {c.code} update", f"Status: {target.replace('_', ' ')}.")

    when = _fmt(b)
    if user.role == "resident":
        notify(db, b.provider.user, "Booking cancelled", f"{b.resident.name} cancelled the request for {when}.")
    else:
        notify(db, b.resident, f"Booking {LABEL[new]}", f"{b.provider.user.name} {LABEL[new]} your {b.category.replace('_', ' ')} request for {when}.")
    db.commit()
    db.refresh(b)
    return booking_out(b)
