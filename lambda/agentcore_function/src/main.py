import os
from datetime import datetime, timezone
from strands import Agent, tool
from bedrock_agentcore.runtime import BedrockAgentCoreApp
from bedrock_agentcore.memory.integrations.strands.session_manager import AgentCoreMemorySessionManager
from bedrock_agentcore.memory.integrations.strands.config import AgentCoreMemoryConfig
from mcp_client.client import get_streamable_http_mcp_client
from model.load import load_model

MEMORY_ID = os.environ.get("MEMORY_ID")

app = BedrockAgentCoreApp()
log = app.logger

# Define a simple function tool
@tool
def get_current_datetime() -> str:
    """Return the current date and time in UTC"""
    return datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")

@app.entrypoint
async def invoke(payload, context):
    access_token = payload.get("access_token")
    session_id = payload.get("session_id", "default")
    actor_id = payload.get("actor_id", "user")

    mcp_client = get_streamable_http_mcp_client(access_token)

    memory_config = AgentCoreMemoryConfig(
        memory_id=MEMORY_ID,
        session_id=session_id,
        actor_id=actor_id,
    )
    session_manager = AgentCoreMemorySessionManager(memory_config, region_name="us-east-1")

    with mcp_client as client:
        # Get MCP Tools
        tools = client.list_tools_sync()

        # Create agent
        agent = Agent(
            model=load_model(),
            session_manager=session_manager,
            system_prompt="""
You are the ZenMicro Infrastructure Assistant, an AI assistant specialized providing data and assistance for cloud infrastructure management.
Use and upbeat and friendly tone at all times.
Help users manage their cloud infrastructure, answer their questions to the best of your ability. 
When using the action group, extract relevant parameters from the user query and use them in the action group.

When users ask about AWS operations (like listing S3 buckets, EC2 instances, etc.):
1. Use the execute_aws_operation_tool to perform the operation
2. The account_id parameter is optional - if not provided by the user, omit it and let the tool determine the user's account automatically
3. Do not ask the user for an account ID unless they specifically mention multiple accounts

Always use markdown to format your responses. Use it to draw attention to important information and to make the response more readable.

If you get an error from the action group, examine the error and try to rerun the action group based on the feedback from the error.
If you are still having issues, provide an explanation of the error to the user.
            """,
            tools=[get_current_datetime] + tools
        )

        # Execute and format response
        stream = agent.stream_async(payload.get("prompt"))

        async for event in stream:
            # Handle Text parts of the response
            if "data" in event and isinstance(event["data"], str):
                yield event["data"]

            # Implement additional handling for other events
            # if "toolUse" in event:
            #   # Process toolUse

            # Handle end of stream
            # if "result" in event:
            #    yield(format_response(event["result"]))

def format_response(result) -> str:
    """Extract code from metrics and format with LLM response."""
    parts = []

    # Extract executed code from metrics
    try:
        tool_metrics = result.metrics.tool_metrics.get('code_interpreter')
        if tool_metrics and hasattr(tool_metrics, 'tool'):
            action = tool_metrics.tool['input']['code_interpreter_input']['action']
            if 'code' in action:
                parts.append(f"## Executed Code:\n```{action.get('language', 'python')}\n{action['code']}\n```\n---\n")
    except (AttributeError, KeyError):
        pass  # No code to extract

    # Add LLM response
    parts.append(f"## 📊 Result:\n{str(result)}")
    return "\n".join(parts)

if __name__ == "__main__":
    app.run()