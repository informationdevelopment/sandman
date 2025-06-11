<#
.SYNOPSIS
Installs or updates the Sandman PowerShell module.
.DESCRIPTION
This script installs the Sandman module from the 'Sandman.zip' file located in the same directory.
It will install the module for all users in the standard PowerShell module path.
#>
param()

Write-Host "Starting installation of the Sandman module..."

# Stop on any error
$ErrorActionPreference = 'Stop'

try {
    # Get the script's directory to find the zip file
    $scriptPath = Get-Location
    $zipPath = Join-Path -Path $scriptPath -ChildPath 'Sandman.zip'

    if (-not (Test-Path $zipPath)) {
        throw "Error: 'Sandman.zip' not found in the script directory."
    }

    # Find the AllUsers module path
    $moduleBasePath = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
    if (-not (Test-Path $moduleBasePath)) {
        New-Item -Path $moduleBasePath -ItemType Directory -Force | Out-Null
    }

    # The final module installation path will be inside the Modules folder
    $moduleInstallPath = Join-Path $moduleBasePath $moduleName

    # Remove existing module to ensure a clean install
    if (Test-Path $moduleInstallPath) {
        Write-Host "Removing existing version of Sandman..."
        Remove-Item -Path $moduleInstallPath -Recurse -Force
    }
    
    # Create the module directory before expanding the archive
    New-Item -Path $moduleInstallPath -ItemType Directory -Force | Out-Null

    Write-Host "Installing Sandman to $moduleInstallPath..."
    # Unzip the archive directly into the new module folder
    Expand-Archive -Path $zipPath -DestinationPath $moduleInstallPath -Force
    
    Write-Host "Installation complete."
    Write-Host "You can now import the module using: Import-Module Sandman"
    
    # Clean up the zip file
    # Remove-Item -Path $zipPath -Force
    Write-Host "Setup complete. The zip file 'Sandman.zip' has been left for inspection."
    
}
catch {
    Write-Error "An error occurred during installation: $_"
    exit 1
}

