from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field


class GuestAuthRequest(BaseModel):
    device_id: Optional[str] = Field(default=None, max_length=64)
    display_name: str = Field(default="Player", min_length=1, max_length=32)


class GuestAuthResponse(BaseModel):
    player_id: int
    guest_uuid: str
    display_name: str
    access_token: str


class PlayerProfileResponse(BaseModel):
    player_id: int
    guest_uuid: str
    display_name: str
    player_level: int
    total_stars: int
    coins: int
    gems: int
    daily_streak: int
    cloud_save: Dict[str, Any]


class CloudSyncRequest(BaseModel):
    display_name: Optional[str] = Field(default=None, min_length=1, max_length=32)
    player_level: int = Field(ge=1, le=999)
    total_stars: int = Field(ge=0, le=5000)
    coins: int = Field(ge=0, le=10_000_000)
    gems: int = Field(ge=0, le=1_000_000)
    daily_streak: int = Field(ge=0, le=3650)
    cloud_save: Dict[str, Any] = Field(default_factory=dict)


class LeaderboardSubmitRequest(BaseModel):
    level_id: int = Field(ge=1, le=10000)
    moves: int = Field(ge=1, le=500)
    stars: int = Field(ge=1, le=3)
    time_remaining: int = Field(ge=0, le=3600)


class LeaderboardEntry(BaseModel):
    rank: int
    player_id: int
    display_name: str
    total_stars: int
    player_level: int


class LeaderboardResponse(BaseModel):
    entries: List[LeaderboardEntry]


class DailyCompleteRequest(BaseModel):
    challenge_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    moves: int = Field(ge=1, le=500)
    stars: int = Field(ge=1, le=3)
    time_remaining: int = Field(ge=0, le=3600)
