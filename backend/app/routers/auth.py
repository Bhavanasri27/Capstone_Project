from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from .. import schemas as s
from ..database import get_db
from ..deps import get_current_user
from ..models import ServiceProvider, User
from ..notifications import notify_role
from ..security import create_access_token, hash_password, verify_password

router = APIRouter(prefix="/api/auth", tags=["auth"])


@router.post("/register", response_model=s.TokenOut, status_code=201)
def register(body: s.RegisterIn, db: Session = Depends(get_db)):
    email = body.email.strip().lower()
    if db.query(User).filter(User.email == email).first():
        raise HTTPException(409, "An account with this email already exists")

    user = User(
        name=body.name.strip(),
        email=email,
        phone=body.phone,
        password_hash=hash_password(body.password),
        role=body.role,
        flat_number=body.flat_number.strip() if body.flat_number else None,
        language=body.language,
    )
    db.add(user)
    db.flush()
    if body.role == "provider":
        db.add(
            ServiceProvider(
                user_id=user.id,
                category=body.category,
                description=body.description,
                experience_years=body.experience_years,
                languages=(body.languages or "").strip() or None,
                working_hours=(body.working_hours or "").strip() or None,
                is_available=True,
            )
        )
        notify_role(db, "admin", "New service provider", f"{user.name} registered as a {body.category} provider.")
    db.commit()
    db.refresh(user)
    return s.TokenOut(access_token=create_access_token(user.id, user.role), user=s.UserOut.model_validate(user))


@router.post("/login", response_model=s.TokenOut)
def login(body: s.LoginIn, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.email == body.email.strip().lower()).first()
    # Same message for unknown email and wrong password: do not reveal which accounts exist.
    if not user or not verify_password(body.password, user.password_hash):
        raise HTTPException(401, "Incorrect email or password")
    if not user.is_active:
        raise HTTPException(403, "This account has been deactivated. Please contact the administrator.")
    return s.TokenOut(access_token=create_access_token(user.id, user.role), user=s.UserOut.model_validate(user))


@router.get("/me", response_model=s.UserOut)
def me(user: User = Depends(get_current_user)):
    return user


@router.put("/me", response_model=s.UserOut)
def update_me(body: s.ProfileUpdateIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    data = body.model_dump(exclude_unset=True)
    for key, value in data.items():
        setattr(user, key, value)
    db.add(user)
    db.commit()
    db.refresh(user)
    return user
