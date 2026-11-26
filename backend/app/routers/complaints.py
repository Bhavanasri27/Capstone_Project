from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from .. import schemas as s
from ..classifier import classify
from ..database import get_db
from ..deps import get_current_user, require_roles
from ..models import Complaint, ComplaintEvent, ServiceProvider, User
from ..notifications import notify, notify_role
from ..serializers import available_providers, complaint_out, owner_contact
from ..timeutil import utcnow

router = APIRouter(prefix="/api/complaints", tags=["complaints"])

# Which status moves are allowed from each state.
TRANSITIONS = {
    "open": {"assigned", "in_progress", "resolved", "closed"},
    "assigned": {"open", "in_progress", "resolved", "closed"},
    "in_progress": {"resolved", "closed"},
    "resolved": {"in_progress", "closed"},  # reopen or confirm
    "closed": set(),
}
STATUS_LABEL = {
    "open": "Open",
    "assigned": "Assigned",
    "in_progress": "In progress",
    "resolved": "Resolved",
    "closed": "Closed",
}


def add_event(db: Session, c: Complaint, status: str, note: Optional[str] = None) -> None:
    db.add(ComplaintEvent(complaint_id=c.id, status=status, note=note))


def _load(db: Session, complaint_id: int) -> Complaint:
    c = db.get(Complaint, complaint_id)
    if not c:
        raise HTTPException(404, "Complaint not found")
    return c


def _can_view(user: User, c: Complaint) -> bool:
    if user.role == "admin":
        return True
    if user.role == "resident":
        return c.resident_id == user.id
    return bool(user.provider_profile and c.assigned_provider_id == user.provider_profile.id)


@router.post("", response_model=s.ComplaintCreatedOut, status_code=201)
def create_complaint(
    body: s.ComplaintIn, user: User = Depends(require_roles("resident")), db: Session = Depends(get_db)
):
    cls = classify(f"{body.title}. {body.description}")
    category = body.category or cls.category or "general_repair"
    if category not in s.CATEGORIES:
        raise HTTPException(422, f"category must be one of {s.CATEGORIES}")
    priority = body.priority or ("emergency" if cls.emergency_type else "high" if cls.needs_professional else "medium")

    c = Complaint(
        resident_id=user.id,
        category=category,
        title=body.title.strip(),
        description=body.description.strip(),
        priority=priority,
        status="open",
    )
    db.add(c)
    db.flush()
    c.code = f"CMP-{utcnow().year}-{c.id:05d}"  # unique, human-friendly complaint ID
    add_event(db, c, "open", "Complaint submitted")

    providers = available_providers(db, category)
    flat = f" (Flat {user.flat_number})" if user.flat_number else ""
    notify(db, user, f"Complaint {c.code} received", f"We have logged your {category.replace('_', ' ')} complaint.")
    notify_role(db, "admin", f"New complaint {c.code}", f"{user.name}{flat}: {c.title} [{priority}]")
    db.commit()
    db.refresh(c)

    if providers:
        msg = (
            f"Complaint {c.code} submitted. {len(providers)} provider(s) are available - "
            "book one now for faster service, or wait for the administrator to assign someone."
        )
        contact = None
    else:
        msg = (
            f"Complaint {c.code} submitted and is pending. No {category.replace('_', ' ')} provider is available "
            "right now. The administrator has been notified; for urgent help contact the apartment owner."
        )
        contact = owner_contact(db)
    return s.ComplaintCreatedOut(
        complaint=complaint_out(c), provider_available=bool(providers), message=msg, owner_contact=contact
    )


@router.get("", response_model=List[s.ComplaintOut])
def list_complaints(
    status: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    q = db.query(Complaint)
    if user.role == "resident":
        q = q.filter(Complaint.resident_id == user.id)
    elif user.role == "provider":
        pid = user.provider_profile.id if user.provider_profile else -1
        q = q.filter(Complaint.assigned_provider_id == pid)
    if status:
        if status not in s.COMPLAINT_STATUSES:
            raise HTTPException(422, f"status must be one of {s.COMPLAINT_STATUSES}")
        q = q.filter(Complaint.status == status)
    return [complaint_out(c) for c in q.order_by(Complaint.id.desc()).all()]


@router.get("/{complaint_id}", response_model=s.ComplaintOut)
def get_complaint(complaint_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    c = _load(db, complaint_id)
    if not _can_view(user, c):
        raise HTTPException(404, "Complaint not found")  # do not reveal other residents' complaints
    return complaint_out(c)


@router.patch("/{complaint_id}", response_model=s.ComplaintOut)
def update_complaint(
    complaint_id: int,
    body: s.ComplaintUpdateIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    c = _load(db, complaint_id)
    if not _can_view(user, c):
        raise HTTPException(404, "Complaint not found")

    # Residents may only confirm (close) or reopen their own resolved complaint.
    if user.role == "resident":
        if body.assigned_provider_id is not None or body.resolution_notes is not None:
            raise HTTPException(403, "Residents cannot change assignment or resolution notes")
        if body.status not in ("closed", "in_progress") or c.status != "resolved":
            raise HTTPException(403, "You can only close or reopen a resolved complaint")

    changed_note: Optional[str] = None

    if body.assigned_provider_id is not None:
        if user.role != "admin":
            raise HTTPException(403, "Only the administrator can assign a provider")
        prov = db.get(ServiceProvider, body.assigned_provider_id)
        if not prov or not prov.user.is_active:
            raise HTTPException(404, "Provider not found")
        c.assigned_provider_id = prov.id
        if c.status == "open" and body.status is None:
            body.status = "assigned"
        changed_note = f"Assigned to {prov.user.name}"
        notify(db, prov.user, f"New job {c.code}", f"{c.title} - Flat {c.resident.flat_number or '-'}")

    if body.resolution_notes is not None:
        if user.role == "resident":
            raise HTTPException(403, "Residents cannot edit resolution notes")
        c.resolution_notes = body.resolution_notes.strip() or None

    if body.status and body.status != c.status:
        if body.status not in TRANSITIONS[c.status]:
            raise HTTPException(409, f"Cannot move a complaint from '{c.status}' to '{body.status}'")
        c.status = body.status
        if body.status == "resolved":
            c.resolved_at = utcnow()
        elif body.status == "in_progress":
            c.resolved_at = None
        note = changed_note or (c.resolution_notes if body.status == "resolved" else None)
        add_event(db, c, body.status, note)
        notify(
            db,
            c.resident,
            f"Complaint {c.code}: {STATUS_LABEL[body.status]}",
            note or f"Your complaint status is now {STATUS_LABEL[body.status].lower()}.",
        )
        if user.role == "resident":
            notify_role(db, "admin", f"Complaint {c.code} {body.status}", f"{c.resident.name} updated the complaint.")
    elif changed_note:
        add_event(db, c, c.status, changed_note)
        notify(db, c.resident, f"Complaint {c.code} update", changed_note)

    db.commit()
    db.refresh(c)
    return complaint_out(c)
