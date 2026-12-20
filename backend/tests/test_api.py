from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health() -> None:
    res = client.get("/health")
    assert res.status_code == 200
    assert res.json()["status"] == "ok"


def test_guest_auth_profile_sync_and_leaderboard() -> None:
    auth = client.post("/api/v1/auth/guest", json={"display_name": "TesterOne"})
    assert auth.status_code == 200
    data = auth.json()
    token = data["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    prof = client.get("/api/v1/player/profile", headers=headers)
    assert prof.status_code == 200
    assert prof.json()["display_name"] == "TesterOne"

    sync = client.post(
        "/api/v1/player/sync",
        headers=headers,
        json={
            "player_level": 3,
            "total_stars": 18,
            "coins": 300,
            "gems": 15,
            "daily_streak": 2,
            "cloud_save": {"current_level": 7},
        },
    )
    assert sync.status_code == 200
    assert sync.json()["total_stars"] == 18

    sub = client.post(
        "/api/v1/leaderboard/submit",
        headers=headers,
        json={"level_id": 1, "moves": 2, "stars": 3, "time_remaining": 0},
    )
    assert sub.status_code == 200

    lb = client.get("/api/v1/leaderboard")
    assert lb.status_code == 200
    assert len(lb.json()["entries"]) >= 1


def test_validation_and_unauthorized() -> None:
    unauth = client.get("/api/v1/player/profile")
    assert unauth.status_code == 401

    bad_sync = client.post(
        "/api/v1/auth/guest",
        json={"display_name": ""},
    )
    assert bad_sync.status_code == 422


def test_daily_challenge_endpoints() -> None:
    daily = client.get("/api/v1/daily-challenge?date=2026-12-20")
    assert daily.status_code == 200
    assert daily.json()["date"] == "2026-12-20"

    auth = client.post("/api/v1/auth/guest", json={"display_name": "DailyRunner"})
    token = auth.json()["access_token"]
    comp = client.post(
        "/api/v1/daily-challenge/complete",
        headers={"Authorization": f"Bearer {token}"},
        json={"challenge_date": "2026-12-20", "moves": 9, "stars": 3, "time_remaining": 40},
    )
    assert comp.status_code == 200
    assert comp.json()["daily_streak"] >= 1
