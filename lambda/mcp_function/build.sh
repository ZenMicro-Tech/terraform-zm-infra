#!/bin/bash
# Build MCP Lambda deployment package with all dependencies using Docker
# Entry point: main.handler
# Targets linux/amd64 (Lambda default architecture)
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_ZIP="${SCRIPT_DIR}/../build/mcp_function.zip"
BUILD_DIR="$(mktemp -d)"

echo "=== Building MCP Lambda deployment package ==="
echo "Source: $SCRIPT_DIR"
echo "Build dir: $BUILD_DIR"

# Check Docker
if ! command -v docker &> /dev/null; then
    echo "Error: Docker is required to build deployment packages"
    exit 1
fi

# Copy source files to build context
cp "$SCRIPT_DIR/requirements.txt" "$BUILD_DIR/"
cp "$SCRIPT_DIR/main.py" "$BUILD_DIR/"
cp "$SCRIPT_DIR/aws_operations.py" "$BUILD_DIR/"
cp "$SCRIPT_DIR/config.py" "$BUILD_DIR/"

# Create Dockerfile for building
cat > "$BUILD_DIR/Dockerfile" <<'EOF'
FROM public.ecr.aws/lambda/python:3.12

# Install zip utility
RUN microdnf install -y zip || yum install -y zip || dnf install -y zip

WORKDIR /build

# Copy requirements and install dependencies
COPY requirements.txt .
RUN pip install -r requirements.txt -t /build --no-cache-dir

# Copy application code
COPY *.py /build/

# Remove unnecessary files
RUN cd /build && \
    find . -type d -name "tests" -exec rm -rf {} + 2>/dev/null || true && \
    find . -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true && \
    find . -name "*.pyc" -delete 2>/dev/null || true && \
    find . -name "*.pyo" -delete 2>/dev/null || true && \
    rm -rf boto3* botocore* 2>/dev/null || true
EOF

echo "Building with Docker (linux/amd64)..."

# Build the Docker image targeting amd64
docker build --network=host --platform linux/amd64 -t mcp-builder "$BUILD_DIR"

# Run the container to create the zip
mkdir -p "$(dirname "$OUTPUT_ZIP")"
docker run --network=host --platform linux/amd64 --rm --entrypoint "" \
    -v "$(dirname "$OUTPUT_ZIP"):/output" \
    mcp-builder \
    /bin/sh -c "cd /build && zip -r /output/mcp_function.zip . -x '*.DS_Store'"

# Verify output
PACKAGE_SIZE=$(du -h "$OUTPUT_ZIP" | cut -f1)
echo "=== Build complete ==="
echo "Output: $OUTPUT_ZIP ($PACKAGE_SIZE)"

# Cleanup
rm -rf "$BUILD_DIR"
docker rmi mcp-builder -f > /dev/null 2>&1 || true
