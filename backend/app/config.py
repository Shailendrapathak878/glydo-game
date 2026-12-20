from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "GLYDO API"
    environment: str = "development"
    secret_key: str = "dev-only-insecure-key-override-in-env"
    database_url: str = "sqlite:///./glydo_dev.db"
    rate_limit_per_minute: int = 60

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")


settings = Settings()
