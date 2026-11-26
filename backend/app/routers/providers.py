from datetime import timedelta
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from .. import schemas as s
from ..database import get_db
from ..deps import get_current_user, require_roles
from ..models import ProviderSlot, ServiceProvider, User
from ..serializers import free_slots_query, provider_out
from ..timeutil import utcnow

router = APIRouter(prefix="/api", tags=["providers"])


# ---------- Directory (all logged-in users) ----------
@router.get("/providers", response_model=List[s.ProviderOut])
def list_providers(
    category: Optional[str] = None,
    only_available: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    if category and category not in s.CATEGORIES:
        raise HTTPException(422, f"category must be one of {s.CATEGORIES}")
    q = db.query(ServiceProvider).join(User, ServiceProvider.user_id == User.id).filter(User.is_active.is_(True))
    if category:
        q = q.filter(ServiceProvider.category == category)
    out = [provider_out(db, p) for p in q.all()]
    if only_available:
        out = [o for o in out if o.available]
    # available providers first, then by name
    return sorted(out, key=lambda o: (not o.available, o.name.lower()))


@router.get("/providers/{provider_id}", response_model=s.ProviderOut)
def provider_detail(
    provider_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)
):
    p = db.get(ServiceProvider, provider_id)
    if not p or not p.user.is_active:
        raise HTTPException(404, "Provider not found")
    return provider_out(db, p)


@router.get("/providers/{provider_id}/slots", response_model=List[s.SlotOut])
def provider_free_slots(
    provider_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)
):
    p = db.get(ServiceProvider, provider_id)
    if not p or not p.user.is_active:
        raise HTTPException(404, "Provider not found")
    if not p.is_available:
        return []
    return free_slots_query(db, provider_id).all()


# ---------- Provider's own dashboard ----------
def _me(user: User) -> ServiceProvider:
    if not user.provider_profile:
        raise HTTPException(404, "Provider profile not found")
    return user.provider_profile


@router.get("/provider/me", response_model=s.ProviderMeOut)
def provider_me(user: User = Depends(require_roles("provider")), db: Session = Depends(get_db)):
    p = _me(user)
    slots = (
        db.query(ProviderSlot)
        .filter(ProviderSlot.provider_id == p.id, ProviderSlot.end_time > utcnow())
        .order_by(ProviderSlot.start_time)
        .all()
    )
    return s.ProviderMeOut(
        provider=provider_out(db, p), slots=[s.SlotOut.model_validate(x) for x in slots]
    )


@router.put("/provider/availability", response_model=s.ProviderOut)
def set_availability(
    body: s.AvailabilityIn, user: User = Depends(require_roles("provider")), db: Session = Depends(get_db)
):
    p = _me(user)
    p.is_available = body.is_available
    db.commit()
    return provider_out(db, p)


@router.put("/provider/profile", response_model=s.ProviderOut)
def update_profile(
    body: s.ProviderProfileIn, user: User = Depends(require_roles("provider")), db: Session = Depends(get_db)
):
    p = _me(user)
    for key, value in body.model_dump(exclude_unset=True).items():
        if isinstance(value, str):
            value = value.strip() or None
        setattr(p, key, value)
    db.commit()
    return provider_out(db, p)


@router.post("/provider/slots", response_model=s.SlotOut, status_code=201)
def add_slot(body: s.SlotIn, user: User = Depends(require_roles("provider")), db: Session = Depends(get_db)):
    p = _me(user)
    if body.end_time <= body.start_time:
        raise HTTPException(422, "End time must be after start time")
    if body.end_time - body.start_time > timedelta(hours=8):
        raise HTTPException(422, "A slot cannot be longer than 8 hours")
    if body.start_time <= utcnow():
        raise HTTPException(422, "Slot must start in the future")
    overlap = (
        db.query(ProviderSlot)
        .filter(
            ProviderSlot.provider_id == p.id,
            ProviderSlot.start_time < body.end_time,
            ProviderSlot.end_time > body.start_time,
        )
        .first()
    )
    if overlap:
        raise HTTPException(409, "This slot overlaps one you already added")
    slot = ProviderSlot(provider_id=p.id, start_time=body.start_time, end_time=body.end_time)
    db.add(slot)
    db.commit()
    db.refresh(slot)
    return slot


@router.delete("/provider/slots/{slot_id}", status_code=204)
def delete_slot(slot_id: int, user: User = Depends(require_roles("provider")), db: Session = Depends(get_db)):
    p = _me(user)
    slot = db.get(ProviderSlot, slot_id)
    if not slot or slot.provider_id != p.id:
        raise HTTPException(404, "Slot not found")
    if slot.is_booked:
        raise HTTPException(409, "This slot is booked. Reject or complete the booking first.")
    db.delete(slot)
    db.commit()
