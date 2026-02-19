import os
from mcp.client.streamable_http import streamablehttp_client
from strands.tools.mcp.mcp_client import MCPClient

def get_streamable_http_mcp_client(access_token: str = None) -> MCPClient:
    """
    Returns an MCP Client compatible with Strands

    Uses MCP_LAMBDA_URL environment variable for the endpoint.
    Falls back to localhost for local testing if not set.
    """
    mcp_endpoint = os.getenv("MCP_LAMBDA_URL", "http://localhost:8000/mcp")

    headers = {}
    if access_token:
        headers["Authorization"] = f"Bearer {access_token}"

    return MCPClient(lambda: streamablehttp_client(mcp_endpoint, headers=headers, terminate_on_close=False))