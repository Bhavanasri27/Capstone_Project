"""In-app notifications (always stored) plus optional FCM push (best effort)."""
import logging
from typing import Optional

from sqlalchemy.orm import Session

from .config import settings
from .models import Notification, User

log = logging.getLogger("smart_apartment.notify")
_firebase_ready: Optional[bool] = None


def _init_firebase() -> bool:
    global _firebase_ready
    if _firebase_ready is not None:
        return _firebase_ready
    if not settings.firebase_credentials:
        _firebase_ready = False
        return False
    try:
        import firebase_admin
        from firebase_admin import credentials

        firebase_admin.initialize_app(credentials.Certificate(settings.firebase_credentials))
        _firebase_ready = True
    except Exception as exc:
        log.warning("Firebase disabled: %s", exc.__class__.__name__)
        _firebase_ready = False
    return _firebase_ready


def _push(token: str, title: str, body: str) -> None:
    if not _init_firebase():
        return
    try:
        from firebase_admin import messaging

        messaging.send(
            messaging.Message(token=token, notification=messaging.Notification(title=title, body=body))
        )
    except Exception as exc:
        log.warning("FCM push failed: %s", exc.__class__.__name__)


def notify(db: Session, user: Optional[User], title: str, body: str) -> None:
    """Store a notification for the user (committed with the caller's transaction)."""
    if user is None:
        return
    db.add(Notification(user_id=user.id, title=title, body=body))
    if user.fcm_token:
        _push(user.fcm_token, title, body)


def notify_role(db: Session, role: str, title: str, body: str) -> None:
    for u in db.query(User).filter(User.role == role, User.is_active.is_(True)).all():
        notify(db, u, title, body)
