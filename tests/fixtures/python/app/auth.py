"""Authenticate requests through the session module."""
from app.session import Session


def authenticate(user: str) -> Session:
    return Session(user)
