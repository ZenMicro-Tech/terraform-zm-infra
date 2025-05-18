#!/bin/bash
# Bash script to install Lambda dependencies locally
# This script will install Python dependencies into a local directory structure for AWS Lambda

# Create a packages directory if it doesn't exist
PACKAGES_DIR="./src/packages"
mkdir -p $PACKAGES_DIR
echo "Created packages directory: $PACKAGES_DIR"

# Ensure pip is up to date
python -m pip install --upgrade pip
echo "Upgraded pip to latest version"

# Install dependencies from requirements.txt to the local packages directory
echo "Installing dependencies to local packages directory..."
python -m pip install -r requirements.txt -t $PACKAGES_DIR --upgrade

# Remove unnecessary files to reduce package size
echo "Cleaning up unnecessary files to reduce package size..."
find $PACKAGES_DIR -type d -name "*.dist-info" -o -name "*.egg-info" -o -name "__pycache__" | xargs rm -rf
find $PACKAGES_DIR -type f -name "*.pyc" -o -name "*.pyo" | xargs rm -f

# Create an empty __init__.py file in the packages directory to mark it as a package
INIT_PY="$PACKAGES_DIR/__init__.py"
touch $INIT_PY
echo "Created __init__.py in packages directory"

echo "Dependencies successfully installed to: $PACKAGES_DIR"
echo "Run 'zip -r ../build/aws_function.zip .' to create the deployment package"
