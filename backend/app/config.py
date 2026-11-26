"""Application settings, read from environment variables (and a local .env file)."""
import logging
import os
import secrets

from dotenv import load_dotenv

load_dotenv()
log = logging.getLogger("smart_apartment")


def _bool(name: str, default: bool) -> bool:
    return os.getenv(name, str(default)).strip().lower() in ("1", "true", "yes", "on")


class Settings:
    def __init__(self) -> None:
        self.app_env = os.getenv("APP_ENV", "development").lower()
        self.database_url = os.getenv(
            "DATABASE_URL",
            "postgresql+psycopg2://postgres:postgres@localhost:5432/smart_apartment",
        )

        secret = os.getenv("JWT_SECRET", "").strip()
        if not secret:
            if self.app_env == "production":
                raise RuntimeError("JWT_SECRET must be set when APP_ENV=production")
            secret = secrets.token_urlsafe(48)
            log.warning(
                "JWT_SECRET not set - using a random per-process secret. "
                "Logins will be invalidated on every restart. Set JWT_SECRET in .env."
            )
        self.jwt_secret = secret
        self.jwt_algorithm = "HS256"
        self.jwt_expire_minutes = int(os.getenv("JWT_EXPIRE_MINUTES", "1440"))

        self.cors_origins = [o.strip() for o in os.getenv("CORS_ORIGINS", "*").split(",") if o.strip()]

        self.admin_email = os.getenv("ADMIN_EMAIL", "admin@apartment.local").strip().lower()
        self.admin_password = os.getenv("ADMIN_PASSWORD", "").strip()
        self.seed_on_startup = _bool("SEED_ON_STARTUP", True)
        self.seed_demo = _bool("SEED_DEMO", True)

        self.llm_provider = os.getenv("LLM_PROVIDER", "anthropic").lower()
        self.llm_api_key = os.getenv("LLM_API_KEY", "").strip()
        self.llm_model = os.getenv("LLM_MODEL", "claude-sonnet-5-5")
        self.llm_api_url = os.getenv("LLM_API_URL", "").strip()

        self.firebase_credentials = os.getenv("FIREBASE_CREDENTIALS", "").strip()


settings = Settings()
