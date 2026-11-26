from datetime import datetime, timezone
from typing import Annotated, List, Literal, Optional

from pydantic import AfterValidator, BaseModel, ConfigDict, Field, PlainSerializer, model_validator

CATEGORIES = ["plumbing", "electrical", "water_supply", "appliance", "general_repair"]
COMPLAINT_STATUSES = ["open", "assigned", "in_progress", "resolved", "closed"]
PRIORITIES = ["low", "medium", "high", "emergency"]
EMAIL_PATTERN = r"^[^@\s]+@[^@\s]+\.[^@\s]+$"


def _to_naive_utc(v: datetime) -> datetime:
    if v.tzinfo is not None:
        v = v.astimezone(timezone.utc).replace(tzinfo=None)
    return v


def _serialize(v: datetime) -> str:
    return v.isoformat() + "Z"


# Datetimes are stored as naive UTC and always serialized with a trailing "Z".
UTCDateTime = Annotated[
    datetime, AfterValidator(_to_naive_utc), PlainSerializer(_serialize, return_type=str)
]


# ---------- Apartment ----------
class ApartmentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    name: str
    tagline: Optional[str] = None
    address: Optional[str] = None
    owner_name: str
    owner_phone: str
    owner_email: Optional[str] = None


class ApartmentIn(BaseModel):
    name: str = Field(min_length=2, max_length=150)
    tagline: Optional[str] = Field(default=None, max_length=200)
    address: Optional[str] = None
    owner_name: str = Field(min_length=2, max_length=100)
    owner_phone: str = Field(min_length=5, max_length=20)
    owner_email: Optional[str] = Field(default=None, pattern=EMAIL_PATTERN)


class EmergencyContactOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    name: str
    phone: str
    kind: str


class EmergencyContactIn(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    phone: str = Field(min_length=3, max_length=20)
    kind: str = Field(default="other", max_length=20)


# ---------- Auth / users ----------
class RegisterIn(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    email: str = Field(pattern=EMAIL_PATTERN, max_length=255)
    phone: str = Field(min_length=7, max_length=15, pattern=r"^\+?[0-9]{7,15}$")
    password: str = Field(min_length=8, max_length=72)
    role: Literal["resident", "provider"] = "resident"
    flat_number: Optional[str] = Field(default=None, max_length=20)
    category: Optional[str] = None  # required for providers
    description: Optional[str] = Field(default=None, max_length=500)
    experience_years: Optional[int] = Field(default=None, ge=0, le=60)
    languages: Optional[str] = Field(default=None, max_length=100)
    working_hours: Optional[str] = Field(default=None, max_length=100)
    language: Literal["en", "te"] = "en"

    @model_validator(mode="after")
    def _check_role_fields(self):
        if self.role == "resident" and not (self.flat_number and self.flat_number.strip()):
            raise ValueError("flat_number is required for residents")
        if self.role == "provider" and self.category not in CATEGORIES:
            raise ValueError(f"category must be one of {CATEGORIES}")
        return self


class LoginIn(BaseModel):
    email: str = Field(pattern=EMAIL_PATTERN)
    password: str = Field(min_length=1, max_length=72)


class ProfileUpdateIn(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=100)
    phone: Optional[str] = Field(default=None, pattern=r"^\+?[0-9]{7,15}$")
    language: Optional[Literal["en", "te"]] = None
    fcm_token: Optional[str] = Field(default=None, max_length=512)


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    name: str
    email: str
    phone: str
    role: str
    flat_number: Optional[str] = None
    language: str
    is_active: bool
    provider_id: Optional[int] = None
    category: Optional[str] = None
    created_at: UTCDateTime


class TokenOut(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut


class UserActiveIn(BaseModel):
    is_active: bool


# ---------- Providers / slots ----------
class SlotOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    start_time: UTCDateTime
    end_time: UTCDateTime
    is_booked: bool


class SlotIn(BaseModel):
    start_time: UTCDateTime
    end_time: UTCDateTime


class ProviderOut(BaseModel):
    id: int
    name: str
    phone: str
    category: str
    description: Optional[str] = None
    experience_years: Optional[int] = None
    languages: Optional[str] = None
    working_hours: Optional[str] = None
    completed_jobs: int = 0
    active_jobs: int = 0
    member_since: Optional[UTCDateTime] = None
    is_available: bool  # provider's own "accepting requests" switch
    free_slots: int
    available: bool  # accepting AND has at least one future free slot
    next_slot: Optional[UTCDateTime] = None


class ProviderMeOut(BaseModel):
    provider: ProviderOut
    slots: List[SlotOut]


class AvailabilityIn(BaseModel):
    is_available: bool


class ProviderProfileIn(BaseModel):
    """Provider edits their own public profile. Only fields that are sent are changed."""
    description: Optional[str] = Field(default=None, max_length=500)
    experience_years: Optional[int] = Field(default=None, ge=0, le=60)
    languages: Optional[str] = Field(default=None, max_length=100)
    working_hours: Optional[str] = Field(default=None, max_length=100)


# ---------- Bookings ----------
class BookingIn(BaseModel):
    provider_id: int
    slot_id: int
    description: str = Field(min_length=5, max_length=1000)
    complaint_id: Optional[int] = None


class BookingStatusIn(BaseModel):
    status: Literal["confirmed", "rejected", "in_progress", "completed", "cancelled"]


class BookingOut(BaseModel):
    id: int
    resident_id: int
    resident_name: str
    resident_flat: Optional[str] = None
    resident_phone: str
    provider_id: int
    provider_name: str
    provider_phone: str
    category: str
    description: str
    status: str
    scheduled_start: Optional[UTCDateTime] = None
    scheduled_end: Optional[UTCDateTime] = None
    complaint_id: Optional[int] = None
    complaint_code: Optional[str] = None
    created_at: UTCDateTime


# ---------- Complaints ----------
class ComplaintIn(BaseModel):
    title: str = Field(min_length=3, max_length=120)
    description: str = Field(min_length=10, max_length=2000)
    category: Optional[str] = None
    priority: Optional[Literal["low", "medium", "high", "emergency"]] = None


class ComplaintUpdateIn(BaseModel):
    status: Optional[Literal["open", "assigned", "in_progress", "resolved", "closed"]] = None
    assigned_provider_id: Optional[int] = None
    resolution_notes: Optional[str] = Field(default=None, max_length=2000)


class ComplaintEventOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    status: str
    note: Optional[str] = None
    created_at: UTCDateTime


class ComplaintOut(BaseModel):
    id: int
    code: str
    resident_id: int
    resident_name: str
    resident_flat: Optional[str] = None
    category: str
    title: str
    description: str
    priority: str
    status: str
    assigned_provider_id: Optional[int] = None
    assigned_provider_name: Optional[str] = None
    assigned_provider_phone: Optional[str] = None
    resolution_notes: Optional[str] = None
    created_at: UTCDateTime
    updated_at: UTCDateTime
    resolved_at: Optional[UTCDateTime] = None
    events: List[ComplaintEventOut] = []


class ComplaintCreatedOut(BaseModel):
    complaint: ComplaintOut
    provider_available: bool
    message: str
    owner_contact: Optional[ApartmentOut] = None  # filled when no provider is available


# ---------- Chat ----------
class ChatIn(BaseModel):
    message: str = Field(min_length=1, max_length=2000)
    language: Optional[Literal["en", "te"]] = None


class ChatOut(BaseModel):
    reply: str
    category: Optional[str] = None
    is_emergency: bool = False
    emergency_type: Optional[str] = None
    needs_professional: bool = False
    suggested_action: Literal["emergency", "book", "complaint", "none"] = "none"
    available_providers: List[ProviderOut] = []
    owner_contact: Optional[ApartmentOut] = None
    used_llm: bool = False


class ChatMessageOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    role: str
    content: str
    category: Optional[str] = None
    created_at: UTCDateTime


class ClassifyIn(BaseModel):
    text: str = Field(min_length=1, max_length=2000)


class ClassifyOut(BaseModel):
    category: Optional[str] = None
    confidence: float
    emergency_type: Optional[str] = None
    needs_professional: bool


# ---------- Notifications / admin ----------
class NotificationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    title: str
    body: str
    is_read: bool
    created_at: UTCDateTime


class StatsOut(BaseModel):
    residents: int
    providers: int
    complaints_total: int
    complaints_by_status: dict
    bookings_total: int
    bookings_by_status: dict
    unassigned_complaints: int
