# Buid.ps1
# This script packages the Sandman module into a single zip file for deployment.

param(
    [switch]$Deploy
)

# Stop on any error
$ErrorActionPreference = 'Stop'

# Get the script's directory and resolve the project root (one level up)
$PSScriptRoot = (Resolve-Path (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..')).Path

# --- Configuration ---
$moduleName = 'Sandman'
$buildDir = Join-Path -Path $PSScriptRoot -ChildPath 'build'
$moduleSourcePath = Join-Path -Path $PSScriptRoot -ChildPath $moduleName

# Define destination paths for the final artifacts
$finalZipPath = Join-Path -Path $buildDir -ChildPath "$moduleName.zip"
$deployScriptPath = Join-Path -Path $buildDir -ChildPath "Deploy-$moduleName.ps1"

# --- Build Process ---

# 1. Clean build directory
Write-Host "Cleaning up previous builds..."
if (Test-Path -Path $buildDir) {
    Remove-Item -Path $buildDir -Recurse -Force
}
New-Item -Path $buildDir -ItemType Directory | Out-Null

# 2. Copy the entire module source to a temporary packaging directory
Write-Host "Copying module source to a temporary packaging directory..."
$packagingDir = Join-Path -Path $buildDir -ChildPath $moduleName
Copy-Item -Path $moduleSourcePath -Destination $packagingDir -Recurse

# 3. Create the zip file from the contents of the packaging directory
Write-Host "Creating deployment zip file: $finalZipPath"
Compress-Archive -Path "$packagingDir\*" -DestinationPath $finalZipPath -Force

# 4. Create the deployment script
Write-Host "Creating deployment script: $deployScriptPath"
$deployScriptContent = @"
<#
.SYNOPSIS
Installs or updates the $moduleName PowerShell module.
.DESCRIPTION
This script installs the $moduleName module from the '$($moduleName).zip' file located in the same directory.
It will install the module for all users in the standard PowerShell module path.
#>
param()

Write-Host "Starting installation of the $moduleName module..."

# Stop on any error
`$ErrorActionPreference = 'Stop'

try {
    # Get the script's directory to find the zip file
    `$scriptPath = Get-Location
    `$zipPath = Join-Path -Path `$scriptPath -ChildPath '$($moduleName).zip'

    if (-not (Test-Path `$zipPath)) {
        throw "Error: '$($moduleName).zip' not found in the script directory."
    }

    # Find the AllUsers module path
    `$moduleBasePath = Join-Path -Path `$env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
    if (-not (Test-Path `$moduleBasePath)) {
        New-Item -Path `$moduleBasePath -ItemType Directory -Force | Out-Null
    }

    # The final module installation path will be inside the Modules folder
    `$moduleInstallPath = Join-Path `$moduleBasePath `$moduleName`

    # Remove existing module to ensure a clean install
    if (Test-Path `$moduleInstallPath) {
        Write-Host "Removing existing version of $moduleName..."
        Remove-Item -Path `$moduleInstallPath -Recurse -Force
    }
    
    # Create the module directory before expanding the archive
    New-Item -Path `$moduleInstallPath -ItemType Directory -Force | Out-Null

    Write-Host "Installing $moduleName to `$moduleInstallPath..."
    # Unzip the archive directly into the new module folder
    Expand-Archive -Path `$zipPath -DestinationPath `$moduleInstallPath -Force
    
    Write-Host "Installation complete."
    Write-Host "You can now import the module using: Import-Module $moduleName"
    
    # Clean up the zip file
    # Remove-Item -Path `$zipPath -Force
    Write-Host "Setup complete. The zip file '$($moduleName).zip' has been left for inspection."
    
}
catch {
    Write-Error "An error occurred during installation: `$_"
    exit 1
}

"@
Set-Content -Path $deployScriptPath -Value $deployScriptContent

Write-Host "`nBuild process complete!" -ForegroundColor Green
Write-Host "Two files have been created in the '$buildDir' directory:"
Write-Host "1. $finalZipPath - The module package."
Write-Host "2. $deployScriptPath - The script to deploy the module on a target machine."
Write-Host "`nDeploy both files to the same directory on the target machine and run the deployment script." 