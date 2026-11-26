from typing import List

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from .. import schemas as s
from ..classifier import classify
from ..database import get_db
from ..deps import get_current_user
from ..guides import (
    EMERGENCY_FOOTER,
    EMERGENCY_GUIDES,
    NEXT_STEP,
    NO_CATEGORY_REPLY,
    OFFLINE_TIPS,
)
from ..llm import ask_llm
from ..models import ChatMessage, User
from ..serializers import available_providers, owner_contact

router = APIRouter(prefix="/api", tags=["assistant"])


@router.post("/classify", response_model=s.ClassifyOut)
def classify_problem(body: s.ClassifyIn, user: User = Depends(get_current_user)):
    c = classify(body.text)
    return s.ClassifyOut(
        category=c.category,
        confidence=c.confidence,
        emergency_type=c.emergency_type,
        needs_professional=c.needs_professional,
    )


@router.post("/chat", response_model=s.ChatOut)
def chat(body: s.ChatIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    lang = body.language or user.language or "en"
    if lang not in ("en", "te"):
        lang = "en"
    cls = classify(body.message)

    recent = (
        db.query(ChatMessage)
        .filter(ChatMessage.user_id == user.id)
        .order_by(ChatMessage.id.desc())
        .limit(8)
        .all()
    )
    history = [(m.role, m.content) for m in reversed(recent)]
    db.add(ChatMessage(user_id=user.id, role="user", content=body.message, category=cls.category))

    used_llm = False
    if cls.emergency_type:
        # Safety-critical: always the reviewed guide, never LLM-generated.
        reply = EMERGENCY_GUIDES[cls.emergency_type][lang] + EMERGENCY_FOOTER[lang]
    else:
        llm_reply = ask_llm(history, body.message, lang, cls.category)
        if llm_reply:
            reply, used_llm = llm_reply, True
        elif cls.category:
            reply = OFFLINE_TIPS[cls.category][lang] + NEXT_STEP[lang]
        else:
            reply = NO_CATEGORY_REPLY[lang]

    db.add(ChatMessage(user_id=user.id, role="assistant", content=reply, category=cls.category))
    db.commit()

    providers = available_providers(db, cls.category) if cls.category else []
    if cls.emergency_type:
        action = "emergency"
    elif cls.category and providers:
        action = "book"
    elif cls.category:
        action = "complaint"
    else:
        action = "none"

    return s.ChatOut(
        reply=reply,
        category=cls.category,
        is_emergency=bool(cls.emergency_type),
        emergency_type=cls.emergency_type,
        needs_professional=cls.needs_professional,
        suggested_action=action,
        available_providers=providers[:5],
        owner_contact=owner_contact(db) if (cls.category and not providers) else None,
        used_llm=used_llm,
    )


@router.get("/chat/history", response_model=List[s.ChatMessageOut])
def chat_history(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = (
        db.query(ChatMessage)
        .filter(ChatMessage.user_id == user.id)
        .order_by(ChatMessage.id.desc())
        .limit(50)
        .all()
    )
    return list(reversed(rows))


@router.delete("/chat/history", status_code=204)
def clear_history(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    db.query(ChatMessage).filter(ChatMessage.user_id == user.id).delete()
    db.commit()
