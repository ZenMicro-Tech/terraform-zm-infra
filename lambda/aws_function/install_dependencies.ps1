# PowerShell script to install Lambda dependencies locally
# This script will install Python dependencies into a local directory structure for AWS Lambda

# Create a packages directory if it doesn't exist
$packagesDir = ".\src\packages"
if (-not (Test-Path $packagesDir)) {
    New-Item -Path $packagesDir -ItemType Directory -Force
    Write-Host "Created packages directory: $packagesDir"
}

# Ensure pip is up to date
python -m pip install --upgrade pip
Write-Host "Upgraded pip to latest version"

# Install dependencies from requirements.txt to the local packages directory
Write-Host "Installing dependencies to local packages directory..."
python -m pip install -r requirements.txt -t $packagesDir --upgrade

# Remove unnecessary files to reduce package size
Write-Host "Cleaning up unnecessary files to reduce package size..."
Get-ChildItem -Path $packagesDir -Recurse -Include "*.dist-info", "*.egg-info", "__pycache__", "*.pyc", "*.pyo" | 
    ForEach-Object {
        Remove-Item -Recurse -Force -Path $_.FullName
        Write-Host "Removed: $($_.FullName)"
    }

# Create an empty __init__.py file in the packages directory to mark it as a package
$initPyPath = Join-Path -Path $packagesDir -ChildPath "__init__.py"
if (-not (Test-Path $initPyPath)) {
    New-Item -Path $initPyPath -ItemType File -Force
    Write-Host "Created __init__.py in packages directory"
}

Write-Host "Dependencies successfully installed to: $packagesDir"
Write-Host "Run 'Compress-Archive -Path .\* -DestinationPath ..\build\aws_function.zip -Force' to create the deployment package"
