from dataclasses import dataclass
from datetime import datetime
from enum import Enum
from uuid import UUID


class ThemePreference(str, Enum):
    SYSTEM = "system"
    LIGHT = "light"
    DARK = "dark"


class LanguagePreference(str, Enum):
    SYSTEM = "system"
    EN = "en"
    ES = "es"
    FIL = "fil"


@dataclass(frozen=True)
class UserAccount:
    id: UUID
    email: str
    created_at: datetime


@dataclass(frozen=True)
class UserPreferences:
    theme: ThemePreference
    language: LanguagePreference
    save_history: bool
    keep_documents: bool


@dataclass(frozen=True)
class HistoryRecord:
    id: UUID
    original_text: str
    result_text: str
    mode: str
    strength: str
    source: str
    is_saved: bool
    created_at: datetime
