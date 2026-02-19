#!/bin/bash
# Build AgentCore deployment package with all dependencies using Docker
# Entry point: opentelemetry-instrument, src/main.py
# Targets linux/arm64 (AgentCore runs on Graviton)
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_ZIP="${SCRIPT_DIR}/../build/agentcore_function.zip"
BUILD_DIR="$(mktemp -d)"

echo "=== Building AgentCore deployment package ==="
echo "Source: $SCRIPT_DIR"
echo "Build dir: $BUILD_DIR"

# Check Docker
if ! command -v docker &> /dev/null; then
    echo "Error: Docker is required to build deployment packages"
    exit 1
fi

# Copy source files to build context
cp "$SCRIPT_DIR/pyproject.toml" "$BUILD_DIR/"
cp -r "$SCRIPT_DIR/src" "$BUILD_DIR/"

# Create Dockerfile for building
cat > "$BUILD_DIR/Dockerfile" <<'EOF'
FROM python:3.13-slim

RUN pip install uv

WORKDIR /src

# Copy project files
COPY pyproject.toml .
COPY src/ src/

# Install dependencies into /deploy (outside source tree to avoid setuptools confusion)
RUN uv pip install --target /deploy --system . \
    && cp -r src /deploy/src \
    && cp pyproject.toml /deploy/ \
    && find /deploy -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null; true \
    && find /deploy -type d -name "*.egg-info" -exec rm -rf {} + 2>/dev/null; true \
    && find /deploy -name "*.pyc" -delete 2>/dev/null; true \
    && find /deploy -type d -name "tests" -exec rm -rf {} + 2>/dev/null; true \
    && find /deploy -type d -name ".pytest_cache" -exec rm -rf {} + 2>/dev/null; true

WORKDIR /deploy
EOF

echo "Building with Docker (linux/arm64)..."

# Build the Docker image targeting arm64
docker build --platform linux/arm64 -t agentcore-builder "$BUILD_DIR"

# Run the container to create the zip
mkdir -p "$(dirname "$OUTPUT_ZIP")"
docker run --platform linux/arm64 --rm \
    -v "$(dirname "$OUTPUT_ZIP"):/output" \
    agentcore-builder \
    /bin/sh -c "apt-get update -qq && apt-get install -y -qq zip > /dev/null 2>&1 && cd /deploy && zip -r /output/agentcore_function.zip . -x '*.DS_Store'"

# Verify output
PACKAGE_SIZE=$(du -h "$OUTPUT_ZIP" | cut -f1)
echo "=== Build complete ==="
echo "Output: $OUTPUT_ZIP ($PACKAGE_SIZE)"

# Cleanup
rm -rf "$BUILD_DIR"
docker rmi agentcore-builder -f > /dev/null 2>&1 || true
