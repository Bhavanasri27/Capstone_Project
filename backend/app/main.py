import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .config import settings
from .database import Base, SessionLocal, engine
from .routers import admin, apartment, auth, bookings, chat, complaints, notifications, providers
from .seed import seed_core, seed_demo

logging.basicConfig(level=logging.INFO)


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Creates tables if they do not exist. schema.sql contains the same schema for manual setup.
    Base.metadata.create_all(bind=engine)
    if settings.seed_on_startup:
        with SessionLocal() as db:
            seed_core(db)
            if settings.seed_demo and settings.app_env != "production":
                seed_demo(db)  # demo residents/providers for testing; skipped in production
    yield


app = FastAPI(
    title="Smart Apartment Assistance API",
    version="1.0.0",
    description="Backend for the AI-Powered Smart Apartment Assistance and Intelligent Maintenance Management App.",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(RequestValidationError)
async def validation_handler(request: Request, exc: RequestValidationError):
    """Return a single readable message the mobile app can show directly."""
    first = exc.errors()[0] if exc.errors() else {}
    field = ".".join(str(p) for p in first.get("loc", []) if p not in ("body", "query", "path"))
    msg = first.get("msg", "Invalid input").removeprefix("Value error, ")
    return JSONResponse(status_code=422, content={"detail": f"{field}: {msg}" if field else msg})


for r in (
    apartment.router,
    auth.router,
    chat.router,
    providers.router,
    bookings.router,
    complaints.router,
    notifications.router,
    admin.router,
):
    app.include_router(r)


@app.get("/api/health", tags=["meta"])
def health():
    return {"status": "ok"}
