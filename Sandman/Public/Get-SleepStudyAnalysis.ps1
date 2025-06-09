function Get-SleepStudyAnalysis {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ReportPath,

        [Parameter(Mandatory = $true)]
        [datetime]$TargetTime
    )

    Write-Verbose "Starting sleep study analysis for report: $ReportPath at target time: $TargetTime"

    try {
        # Step 1: Parse the raw HTML report to get structured scenarios
        Write-Verbose "Step 1: Calling Get-ScenariosFromReport"
        $scenarios = Get-ScenariosFromReport -ReportPath $ReportPath
        if (-not $scenarios) {
            throw "Failed to extract scenarios from the report. The file might be invalid or empty."
        }
        Write-Verbose "Found $($scenarios.Count) scenarios."

        # Determine the computer name from the report data
        $computerName = $scenarios[0].Computer
        Write-Verbose "Computer name identified as: $computerName"

        # Step 2: Convert the scenarios into a flat timeline of events
        Write-Verbose "Step 2: Calling Get-EventTimeline"
        $eventTimeline = Get-EventTimeline -Scenarios $scenarios
        if (-not $eventTimeline) {
            throw "Failed to create an event timeline from the scenarios."
        }
        Write-Verbose "Created event timeline with $($eventTimeline.Count) events."

        # Step 3: Trace the event chain to find the root cause
        Write-Verbose "Step 3: Calling Trace-EventChain"
        $analysisResult = Trace-EventChain -Events $eventTimeline -TargetTime $TargetTime -Computer $computerName
        Write-Verbose "Trace-EventChain result: $($analysisResult | Out-String)"
        
        # Step 4: Determine final availability status
        # If no blocking root cause was found, we assume the system was available.
        if (-not $analysisResult.RootCauseFound) {
            $analysisResult.IsAvailable = $true
            Write-Verbose "Analysis complete: Root cause NOT found. System determined to be available."
        } else {
            $analysisResult.IsAvailable = $false
            Write-Verbose "Analysis complete: Root cause found. System determined to be unavailable."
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