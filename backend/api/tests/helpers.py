import json
from types import SimpleNamespace

from rest_framework.test import APIClient

from database.models import User


def make_user(email="alice@example.com", password="S3cure-pass!"):
    return User.objects.create_user(email=email, password=password, name=email.split("@")[0])


def client_for(user):
    """An API client authenticated with a real token for `user`."""
    from api.controllers.auth.services import issue_token

    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {issue_token(user)}")
    return client


def fake_llm_response(action="query", query="", clarification="", explanation="Results."):
    payload = {"action": action, "query": query, "clarification": clarification, "explanation": explanation}
    text = json.dumps(payload)
    output = [SimpleNamespace(type="message", content=[SimpleNamespace(type="output_text", text=text)])]
    return SimpleNamespace(status="completed", output=output, output_text=text)
