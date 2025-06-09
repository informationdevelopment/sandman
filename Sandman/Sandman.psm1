# Construct the path to the DLL
$dllPath = Join-Path -Path $PSScriptRoot -ChildPath 'Resources/HtmlAgilityPack/lib/netstandard2.0/HtmlAgilityPack.dll'

# Load the DLL
Write-Verbose "Attempting to load HtmlAgilityPack from $dllPath"
try {
    Add-Type -Path $dllPath
    Write-Verbose "Successfully loaded HtmlAgilityPack.dll"
}
catch {
    Write-Error "Failed to load HtmlAgilityPack.dll from '$dllPath'. Ensure the file exists and is accessible. Error: $_"
    return # Stop loading if the core dependency is missing
}

# Process private functions
$privateScripts = @(
    "Private/Get-ScenariosFromReport.ps1",
    "Private/Get-EventTimeline.ps1",
    "Private/Trace-EventChain.ps1"
)

foreach ($script in $privateScripts) {
    try {
        . (Join-Path $PSScriptRoot $script)
        Write-Verbose "Successfully processed private script: $script"
    }
    catch {
        Write-Error "Failed to process private script '$script': $_"
    }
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