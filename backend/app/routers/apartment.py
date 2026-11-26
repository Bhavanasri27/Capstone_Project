from typing import List

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from .. import schemas as s
from ..database import get_db
from ..models import ApartmentInfo, EmergencyContact

router = APIRouter(prefix="/api", tags=["apartment"])


@router.get("/apartment", response_model=s.ApartmentOut)
def get_apartment(db: Session = Depends(get_db)):
    """Public: shown on the welcome screen before login."""
    info = db.query(ApartmentInfo).first()
    if not info:
        raise HTTPException(404, "Apartment information has not been configured yet")
    return info


@router.get("/emergency-contacts", response_model=List[s.EmergencyContactOut])
def emergency_contacts(db: Session = Depends(get_db)):
    """Public so residents can reach it even if they cannot log in during an emergency."""
    return db.query(EmergencyContact).order_by(EmergencyContact.sort_order, EmergencyContact.id).all()
