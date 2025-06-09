# Construct the path to the DLL
$dllPath = Join-Path -Path $PSScriptRoot -ChildPath 'Resources/HtmlAgilityPack/lib/netstandard2.0/HtmlAgilityPack.dll'

# Load the DLL
try {
    Add-Type -Path $dllPath
}
catch {
    Write-Error "Failed to load HtmlAgilityPack.dll from '$dllPath'. Ensure the file exists and is accessible. Error: $_"
    return # Stop loading if the core dependency is missing
}

# Get all public function files
$publicFunctions = Get-ChildItem -Path $PSScriptRoot\Public\*.ps1 -ErrorAction SilentlyContinue

# Dot source the public function files
foreach ($functionFile in $publicFunctions) {
    try {
        . $functionFile.FullName
    }
    catch {
        Write-Error "Failed to import function $($functionFile.FullName): $_"
    }
}

# Export the public functions defined in the manifest
Export-ModuleMember -Function $publicFunctions.BaseName 