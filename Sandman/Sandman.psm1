# This script is the RootModule for the Sandman module.
# It handles all loading and exporting logic.

# Load the required .NET assembly
try {
    $dllPath = Join-Path -Path $PSScriptRoot -ChildPath 'Resources/HtmlAgilityPack/lib/netstandard2.0/HtmlAgilityPack.dll'
    Add-Type -Path $dllPath
}
catch {
    Write-Error "Failed to load HtmlAgilityPack.dll. Error: $_"
    return 
}

# Get the paths to all private and public function scripts
$privateFunctions = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private/*.ps1')).FullName
$publicFunctions = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public/*.ps1')).FullName

# Load all private functions into the module scope
foreach ($script in $privateFunctions) {
    try {
        . $script
    }
    catch {
        Write-Error "Failed to process private script '$script': $_"
    }
}

# Load all public functions into the module scope
foreach ($script in $publicFunctions) {
    try {
        . $script
    }
    catch {
        Write-Error "Failed to process public script '$script': $_"
    }
}

# Export ONLY the public functions by their base name
Export-ModuleMember -Function (Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public/*.ps1') | Select-Object -ExpandProperty BaseName) 