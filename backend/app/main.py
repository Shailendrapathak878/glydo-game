import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path

from fastapi import Depends, FastAPI, HTTPException, Query, status
from sqlalchemy.orm import Session

# Allow importing tools.level_generator when running from backend/
ROOT_DIR = Path(__file__).resolve().parents[2]
if str(ROOT_DIR) not in sys.path:
    sys.path.append(str(ROOT_DIR))

from app.auth import create_access_token, get_current_player
from app.config import settings
from app.models import DailyCompletion, Player, ScoreSubmission
from app.rate_limit import rate_limiter
from app.schemas import (
    CloudSyncRequest,
    DailyCompleteRequest,
    GuestAuthRequest,
    GuestAuthResponse,
    LeaderboardEntry,
    LeaderboardResponse,
    LeaderboardSubmitRequest,
    PlayerProfileResponse,
)
from database.session import Base, engine, get_db

Base.metadata.create_all(bind=engine)

app = FastAPI(title=settings.app_name, version="1.0.0")


@app.get("/health")
def health() -> dict:
    return {"status": "ok", "environment": settings.environment}


@app.post("/api/v1/auth/guest", response_model=GuestAuthResponse, dependencies=[Depends(rate_limiter)])
def register_guest(req: GuestAuthRequest, db: Session = Depends(get_db)) -> GuestAuthResponse:
    guest_uuid = req.device_id or str(uuid.uuid4())
    player = db.query(Player).filter(Player.guest_uuid == guest_uuid).first()
    if not player:
        player = Player(guest_uuid=guest_uuid, display_name=req.display_name)
        db.add(player)
        db.commit()
        db.refresh(player)
    token = create_access_token(player.id, player.guest_uuid)
    return GuestAuthResponse(
        player_id=player.id,
        guest_uuid=player.guest_uuid,
        display_name=player.display_name,
        access_token=token,
    )


@app.get("/api/v1/player/profile", response_model=PlayerProfileResponse, dependencies=[Depends(rate_limiter)])
def get_profile(player: Player = Depends(get_current_player)) -> PlayerProfileResponse:
    return PlayerProfileResponse(
        player_id=player.id,
        guest_uuid=player.guest_uuid,
        display_name=player.display_name,
        player_level=player.player_level,
        total_stars=player.total_stars,
        coins=player.coins,
        gems=player.gems,
        daily_streak=player.daily_streak,
        cloud_save=player.cloud_save or {},
    )


@app.post("/api/v1/player/sync", response_model=PlayerProfileResponse, dependencies=[Depends(rate_limiter)])
def sync_cloud_save(
    req: CloudSyncRequest,
    player: Player = Depends(get_current_player),
    db: Session = Depends(get_db),
) -> PlayerProfileResponse:
    if req.display_name:
        player.display_name = req.display_name
    player.player_level = req.player_level
    player.total_stars = req.total_stars
    player.coins = req.coins
    player.gems = req.gems
    player.daily_streak = req.daily_streak
    player.cloud_save = req.cloud_save
    player.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(player)
    return get_profile(player)


@app.get("/api/v1/leaderboard", response_model=LeaderboardResponse, dependencies=[Depends(rate_limiter)])
def get_leaderboard(
    limit: int = Query(default=20, ge=1, le=100),
    db: Session = Depends(get_db),
) -> LeaderboardResponse:
    top_players = (
        db.query(Player)
        .order_by(Player.total_stars.desc(), Player.player_level.desc(), Player.id.asc())
        .limit(limit)
        .all()
    )
    entries = [
        LeaderboardEntry(
            rank=idx + 1,
            player_id=p.id,
            display_name=p.display_name,
            total_stars=p.total_stars,
            player_level=p.player_level,
        )
        for idx, p in enumerate(top_players)
    ]
    return LeaderboardResponse(entries=entries)


@app.post("/api/v1/leaderboard/submit", dependencies=[Depends(rate_limiter)])
def submit_score(
    req: LeaderboardSubmitRequest,
    player: Player = Depends(get_current_player),
    db: Session = Depends(get_db),
) -> dict:
    # Server-side sanity validation: impossible 3-star claim with >100 moves
    if req.stars == 3 and req.moves > 100:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid star/move combination")

    sub = ScoreSubmission(
        player_id=player.id,
        level_id=req.level_id,
        moves=req.moves,
        stars=req.stars,
        time_remaining=req.time_remaining,
    )
    db.add(sub)
    player.total_stars = max(player.total_stars, req.stars)
    player.updated_at = datetime.now(timezone.utc)
    db.commit()
    return {"status": "accepted", "submission_id": sub.id}


@app.get("/api/v1/daily-challenge", dependencies=[Depends(rate_limiter)])
def get_daily_challenge(
    date: str = Query(default_factory=lambda: datetime.now(timezone.utc).strftime("%Y-%m-%d"), pattern=r"^\d{4}-\d{2}-\d{2}$"),
) -> dict:
    try:
        from tools.level_generator import generate_daily_puzzle
        return generate_daily_puzzle(date)
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Failed to generate daily challenge: {exc}")


@app.post("/api/v1/daily-challenge/complete", dependencies=[Depends(rate_limiter)])
def complete_daily_challenge(
    req: DailyCompleteRequest,
    player: Player = Depends(get_current_player),
    db: Session = Depends(get_db),
) -> dict:
    existing = (
        db.query(DailyCompletion)
        .filter(DailyCompletion.player_id == player.id, DailyCompletion.challenge_date == req.challenge_date)
        .first()
    )
    if existing:
        existing.moves = min(existing.moves, req.moves)
        existing.stars = max(existing.stars, req.stars)
        existing.time_remaining = max(existing.time_remaining, req.time_remaining)
    else:
        comp = DailyCompletion(
            player_id=player.id,
            challenge_date=req.challenge_date,
            moves=req.moves,
            stars=req.stars,
            time_remaining=req.time_remaining,
        )
        db.add(comp)
        player.daily_streak += 1
    db.commit()
    return {"status": "recorded", "daily_streak": player.daily_streak}
