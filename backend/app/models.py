from datetime import datetime, timezone
from sqlalchemy import DateTime, ForeignKey, Integer, JSON, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from database.session import Base


class Player(Base):
    __tablename__ = "players"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    guest_uuid: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    display_name: Mapped[str] = mapped_column(String(32), default="Player")
    player_level: Mapped[int] = mapped_column(Integer, default=1)
    total_stars: Mapped[int] = mapped_column(Integer, default=0, index=True)
    coins: Mapped[int] = mapped_column(Integer, default=150)
    gems: Mapped[int] = mapped_column(Integer, default=10)
    daily_streak: Mapped[int] = mapped_column(Integer, default=0)
    cloud_save: Mapped[dict] = mapped_column(JSON, default=dict)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))


class ScoreSubmission(Base):
    __tablename__ = "score_submissions"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    player_id: Mapped[int] = mapped_column(ForeignKey("players.id"), index=True)
    level_id: Mapped[int] = mapped_column(Integer, index=True)
    moves: Mapped[int] = mapped_column(Integer)
    stars: Mapped[int] = mapped_column(Integer)
    time_remaining: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))


class DailyCompletion(Base):
    __tablename__ = "daily_completions"
    __table_args__ = (UniqueConstraint("player_id", "challenge_date", name="uq_player_daily_date"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    player_id: Mapped[int] = mapped_column(ForeignKey("players.id"), index=True)
    challenge_date: Mapped[str] = mapped_column(String(16), index=True)
    moves: Mapped[int] = mapped_column(Integer)
    stars: Mapped[int] = mapped_column(Integer)
    time_remaining: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))
