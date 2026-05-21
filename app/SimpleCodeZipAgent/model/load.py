import os
from langchain_openai import ChatOpenAI


def load_model() -> ChatOpenAI:
    """Get authenticated OpenAI model client."""
    api_key = os.getenv("OPENAI_API_KEY")
    if not api_key:
        raise RuntimeError("OPENAI_API_KEY environment variable is not set")
    base_url = os.getenv("OPENAI_BASE_URL")
    return ChatOpenAI(model="gpt-4.1", api_key=api_key, **({"base_url": base_url} if base_url else {}))
