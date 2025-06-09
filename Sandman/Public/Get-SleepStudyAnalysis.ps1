function Get-SleepStudyAnalysis {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ReportPath,

        [Parameter(Mandatory = $true)]
        [datetime]$TargetTime
    )

    try {
        # Step 1: Parse the raw HTML report to get structured scenarios
        $scenarios = Get-ScenariosFromReport -ReportPath $ReportPath
        if (-not $scenarios) {
            throw "Failed to extract scenarios from the report. The file might be invalid or empty."
        }

        # Determine the computer name from the report data
        $computerName = $scenarios[0].Computer

        # Step 2: Convert the scenarios into a flat timeline of events
        # Note: The 'Get-EventTimeline.ps1' file has a syntax error in the original code.
        # This function call assumes the file has been corrected to contain only the 'Get-EventTimeline' function.
        . "$PSScriptRoot/Private/Get-EventTimeline.ps1"
        $eventTimeline = Get-EventTimeline -Scenarios $scenarios
        if (-not $eventTimeline) {
            throw "Failed to create an event timeline from the scenarios."
        }

        # Step 3: Trace the event chain to find the root cause
        . "$PSScriptRoot/Private/Trace-EventChain.ps1"
        $analysisResult = Trace-EventChain -Events $eventTimeline -TargetTime $TargetTime -Computer $computerName
        
        # Step 4: Determine final availability status
        # If no blocking root cause was found, we assume the system was available.
        if (-not $analysisResult.RootCauseFound) {
            $analysisResult.IsAvailable = $true
        } else {
            $analysisResult.IsAvailable = $false
        }

        return $analysisResult
    }
    catch {
        # Catch any errors from the private functions and return a structured error object
        return [PSCustomObject]@{
            ErrorOccurred = $true
            ErrorMessage = "An error occurred during analysis: $($_.Exception.Message)"
            ScriptStackTrace = $_.ScriptStackTrace
            IsAvailable = $false
        }
    }
} 