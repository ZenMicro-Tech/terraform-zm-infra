import os
from typing import Optional
from pydantic import computed_field, ConfigDict
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    """Application settings loaded from environment variables"""

    # Auth0 configuration
    AUTH0_DOMAIN: str = ""
    AUTH0_AUDIENCE: str = ""

    # AWS configuration
    AWS_REGION: str = "us-east-1"
    AWS_ACCOUNT_ID: str = ""

    # DynamoDB configuration
    APP_NAME: str = "genai-infrastructure-chatbot"
    DYNAMODB_USER_TABLE_NAME: str = ""

    # API configuration
    API_TITLE: str = "ZenMicro AI API"
    API_VERSION: str = "1.0.0"
    API_DESCRIPTION: str = "FastAPI application for AWS operations with Auth0 authentication"
    ROOT_PATH: str = ""  # Set to "/prod" for API Gateway deployment, empty for local dev

    model_config = ConfigDict(
        env_file=".env",
        case_sensitive=True,
        extra="ignore"
    )

    @computed_field
    @property
    def AUTH0_JWKS_URL(self) -> Optional[str]:
        """Compute the Auth0 JWKS URL from the domain"""
        if self.AUTH0_DOMAIN:
            return f'https://{self.AUTH0_DOMAIN}/.well-known/jwks.json'
        return None

    def model_post_init(self, __context) -> None:
        """Set default DynamoDB table name if not provided"""
        if not self.DYNAMODB_USER_TABLE_NAME:
            # Use object.__setattr__ to bypass Pydantic's validation
            object.__setattr__(self, 'DYNAMODB_USER_TABLE_NAME', f"{self.APP_NAME}-users")


settings = Settings()
