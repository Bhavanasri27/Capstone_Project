from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func
from sqlalchemy.orm import Session

from .. import schemas as s
from ..database import get_db
from ..deps import require_roles
from ..models import ApartmentInfo, Booking, Complaint, EmergencyContact, User
from ..notifications import notify

router = APIRouter(prefix="/api/admin", tags=["admin"])
admin_only = require_roles("admin")


@router.get("/stats", response_model=s.StatsOut)
def stats(user: User = Depends(admin_only), db: Session = Depends(get_db)):
    def count(model, *conds):
        return db.query(func.count(model.id)).filter(*conds).scalar() or 0

    c_rows = db.query(Complaint.status, func.count(Complaint.id)).group_by(Complaint.status).all()
    b_rows = db.query(Booking.status, func.count(Booking.id)).group_by(Booking.status).all()
    return s.StatsOut(
        residents=count(User, User.role == "resident"),
        providers=count(User, User.role == "provider"),
        complaints_total=sum(n for _, n in c_rows),
        complaints_by_status={k: n for k, n in c_rows},
        bookings_total=sum(n for _, n in b_rows),
        bookings_by_status={k: n for k, n in b_rows},
        unassigned_complaints=count(
            Complaint, Complaint.assigned_provider_id.is_(None), Complaint.status.in_(["open", "assigned"])
        ),
    )


@router.get("/users", response_model=List[s.UserOut])
def list_users(
    role: Optional[str] = None, user: User = Depends(admin_only), db: Session = Depends(get_db)
):
    q = db.query(User)
    if role:
        if role not in ("resident", "provider", "admin"):
            raise HTTPException(422, "role must be resident, provider or admin")
        q = q.filter(User.role == role)
    return q.order_by(User.role, User.name).all()


@router.patch("/users/{user_id}", response_model=s.UserOut)
def set_user_active(
    user_id: int, body: s.UserActiveIn, admin: User = Depends(admin_only), db: Session = Depends(get_db)
):
    target = db.get(User, user_id)
    if not target:
        raise HTTPException(404, "User not found")
    if target.id == admin.id:
        raise HTTPException(409, "You cannot deactivate your own account")
    target.is_active = body.is_active
    notify(
        db,
        target,
        "Account update",
        "Your account has been reactivated." if body.is_active else "Your account has been deactivated by the administrator.",
    )
    db.commit()
    db.refresh(target)
    return target


@router.put("/apartment", response_model=s.ApartmentOut)
def update_apartment(body: s.ApartmentIn, user: User = Depends(admin_only), db: Session = Depends(get_db)):
    info = db.query(ApartmentInfo).first()
    if not info:
        info = ApartmentInfo(**body.model_dump())
        db.add(info)
    else:
        for k, v in body.model_dump().items():
            setattr(info, k, v)
    db.commit()
    db.refresh(info)
    return info


@router.post("/emergency-contacts", response_model=s.EmergencyContactOut, status_code=201)
def add_emergency_contact(
    body: s.EmergencyContactIn, user: User = Depends(admin_only), db: Session = Depends(get_db)
):
    last = db.query(func.max(EmergencyContact.sort_order)).scalar() or 0
    c = EmergencyContact(**body.model_dump(), sort_order=last + 1)
    db.add(c)
    db.commit()
    db.refresh(c)
    return c


@router.delete("/emergency-contacts/{contact_id}", status_code=204)
def delete_emergency_contact(contact_id: int, user: User = Depends(admin_only), db: Session = Depends(get_db)):
    c = db.get(EmergencyContact, contact_id)
    if not c:
        raise HTTPException(404, "Contact not found")
    db.delete(c)
    db.commit()
