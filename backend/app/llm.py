"""LLM integration for the household assistant.

Supports the Anthropic Messages API (default) and any OpenAI-compatible chat API.
The API key is read from the environment only; it never goes to the mobile app.
Returns None on any failure so callers can fall back to the offline guide.
"""
import logging
from typing import List, Optional, Tuple

import httpx

from .config import settings

log = logging.getLogger("smart_apartment.llm")

SYSTEM_PROMPT = """You are the household assistant for a residential apartment complex.
Residents describe maintenance problems (plumbing, electrical, water supply, appliances, general repairs).

Rules:
- Be concise: at most 6 short numbered steps, plain language, no markdown headers.
- Give only SAFE, simple checks a non-expert can do. Never tell anyone to open switchboards,
  touch wiring, repair gas equipment, or work on live electrical parts.
- If the problem could be dangerous (gas smell, fire/smoke, sparking, shock, burst pipe, flooding),
  tell the resident to stay safe first and use the app's Emergency screen.
- When the problem needs a professional, say so clearly and suggest booking a provider in the app
  or submitting a complaint to track it.
- If the description is too vague, ask ONE clarifying question.
- Stay on topic (home maintenance and apartment living). Politely decline anything unrelated.
- Reply in the language requested by the system note (English or Telugu)."""


def llm_enabled() -> bool:
    return bool(settings.llm_api_key)


def _alternate(messages: List[Tuple[str, str]]) -> List[dict]:
    """Merge consecutive same-role messages and make sure the list starts with a user turn."""
    out: List[dict] = []
    for role, content in messages:
        if out and out[-1]["role"] == role:
            out[-1]["content"] += "\n" + content
        else:
            out.append({"role": role, "content": content})
    while out and out[0]["role"] != "user":
        out.pop(0)
    return out


def ask_llm(
    history: List[Tuple[str, str]],
    message: str,
    language: str,
    category: Optional[str],
) -> Optional[str]:
    """history: list of (role, content) with role in {'user','assistant'}, oldest first."""
    if not llm_enabled():
        return None

    lang_name = "Telugu" if language == "te" else "English"
    note = f"Reply in {lang_name}."
    if category:
        note += f" The problem was pre-classified as: {category}."
    msgs = _alternate(history + [("user", message)])
    if not msgs:
        return None

    try:
        if settings.llm_provider == "openai":
            url = settings.llm_api_url or "https://api.openai.com/v1/chat/completions"
            payload = {
                "model": settings.llm_model,
                "max_tokens": 600,
                "messages": [{"role": "system", "content": SYSTEM_PROMPT + "\n\n" + note}] + msgs,
            }
            headers = {"Authorization": f"Bearer {settings.llm_api_key}"}
            r = httpx.post(url, json=payload, headers=headers, timeout=25)
            r.raise_for_status()
            return r.json()["choices"][0]["message"]["content"].strip() or None

        url = settings.llm_api_url or "https://api.anthropic.com/v1/messages"
        payload = {
            "model": settings.llm_model,
            "max_tokens": 600,
            "system": SYSTEM_PROMPT + "\n\n" + note,
            "messages": msgs,
        }
        headers = {
            "x-api-key": settings.llm_api_key,
            "anthropic-version": "2023-06-01",
            "content-type": "application/json",
        }
        r = httpx.post(url, json=payload, headers=headers, timeout=25)
        r.raise_for_status()
        blocks = r.json().get("content", [])
        text = "".join(b.get("text", "") for b in blocks if b.get("type") == "text").strip()
        return text or None
    except Exception as exc:  # network, auth, quota, malformed response ...
        log.warning("LLM call failed, using offline guide: %s", exc.__class__.__name__)
        return None
