"""密碼雜湊與 token。

新密碼使用 Argon2id。2.x 以前的帳號存的是 bcrypt，登入成功時會就地換成 Argon2id，
使用者不需要做任何事。
"""

import hashlib
import secrets
from dataclasses import dataclass
from datetime import timedelta

import bcrypt
import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError

from app.core.clock import utcnow
from app.core.config import get_settings

# OWASP Password Storage Cheat Sheet 建議的 Argon2id 最低參數；記憶體用量不高，
# 小型主機同時處理多個登入也不會吃緊。
_hasher = PasswordHasher(time_cost=2, memory_cost=19_456, parallelism=1)

# bcrypt 只看前 72 個位元組；舊版函式庫默默截斷，新版會直接拋錯，因此驗證時自行截斷。
_BCRYPT_MAX_BYTES = 72


@dataclass(frozen=True, slots=True)
class PasswordCheck:
    valid: bool
    needs_rehash: bool = False


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password: str, password_hash: str) -> PasswordCheck:
    if password_hash.startswith("$2"):
        secret = password.encode()[:_BCRYPT_MAX_BYTES]
        try:
            valid = bcrypt.checkpw(secret, password_hash.encode())
        except ValueError:
            return PasswordCheck(valid=False)
        return PasswordCheck(valid=valid, needs_rehash=valid)
    try:
        _hasher.verify(password_hash, password)
    except (VerificationError, InvalidHashError):
        return PasswordCheck(valid=False)
    return PasswordCheck(valid=True, needs_rehash=_hasher.check_needs_rehash(password_hash))


# 帳號不存在時也做一次同樣昂貴的驗證，讓回應時間不會洩漏「這個 email 有沒有註冊」。
_DUMMY_HASH = hash_password(secrets.token_urlsafe(16))


def burn_password_check(password: str) -> None:
    verify_password(password, _DUMMY_HASH)


@dataclass(frozen=True, slots=True)
class AccessClaims:
    user_id: int
    session_id: str | None


class InvalidToken(Exception):
    pass


def create_access_token(user_id: int, *, session_id: str, lifetime: timedelta) -> str:
    settings = get_settings()
    now = utcnow()
    return jwt.encode(
        {"sub": str(user_id), "sid": session_id, "iat": now, "exp": now + lifetime},
        settings.SECRET_KEY,
        algorithm=settings.ALGORITHM,
    )


def decode_access_token(token: str) -> AccessClaims:
    settings = get_settings()
    try:
        payload = jwt.decode(
            token,
            settings.SECRET_KEY,
            algorithms=[settings.ALGORITHM],
            options={"require": ["exp", "sub"]},
        )
        # 2.x 簽出的 token 沒有 sid，讓它們自然到期即可。
        return AccessClaims(user_id=int(payload["sub"]), session_id=payload.get("sid"))
    except (jwt.InvalidTokenError, ValueError) as error:
        raise InvalidToken from error


def generate_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def hash_refresh_token(token: str) -> str:
    """Refresh token 本身已是高熵亂數，用 SHA-256 即可，不需要慢雜湊。"""
    return hashlib.sha256(token.encode()).hexdigest()
