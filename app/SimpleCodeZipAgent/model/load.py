import os
from functools import lru_cache

import boto3
from langchain_openai import ChatOpenAI

OPENAI_MODEL = os.getenv("OPENAI_MODEL", "gpt-4.1")
OPENAI_API_KEY_SECRET_ARN = os.getenv("OPENAI_API_KEY_SECRET_ARN")
OPENAI_BASE_URL_PARAMETER_NAME = os.getenv("OPENAI_BASE_URL_PARAMETER_NAME")


@lru_cache(maxsize=1)
def _resolve_openai_api_key() -> str:
    """
    Resolve the OpenAI API key.

    Priority:
    1. OPENAI_API_KEY env var (local dev override)
    2. AWS Secrets Manager via OPENAI_API_KEY_SECRET_ARN
    """
    api_key = os.getenv("OPENAI_API_KEY")
    if api_key:
        return api_key

    if not OPENAI_API_KEY_SECRET_ARN:
        raise RuntimeError(
            "Neither OPENAI_API_KEY nor OPENAI_API_KEY_SECRET_ARN is set"
        )

    region = os.getenv("AWS_REGION") or boto3.session.Session().region_name or "ap-northeast-1"
    sm = boto3.client("secretsmanager", region_name=region)
    response = sm.get_secret_value(SecretId=OPENAI_API_KEY_SECRET_ARN)
    return response["SecretString"]


@lru_cache(maxsize=1)
def _resolve_openai_base_url() -> str | None:
    """
    Resolve the OpenAI-compatible base URL.

    Priority:
    1. OPENAI_BASE_URL env var (local dev override)
    2. SSM Parameter Store via OPENAI_BASE_URL_PARAMETER_NAME
    3. None — SDK uses its default (api.openai.com)
    """
    base_url = os.getenv("OPENAI_BASE_URL")
    if base_url:
        return base_url

    if not OPENAI_BASE_URL_PARAMETER_NAME:
        return None

    region = os.getenv("AWS_REGION") or boto3.session.Session().region_name or "ap-northeast-1"
    ssm = boto3.client("ssm", region_name=region)
    response = ssm.get_parameter(Name=OPENAI_BASE_URL_PARAMETER_NAME, WithDecryption=True)
    return response["Parameter"]["Value"]


def load_model() -> ChatOpenAI:
    """Get authenticated OpenAI model client."""
    return ChatOpenAI(
        model=OPENAI_MODEL,
        api_key=_resolve_openai_api_key(),
        base_url=_resolve_openai_base_url(),
    )
