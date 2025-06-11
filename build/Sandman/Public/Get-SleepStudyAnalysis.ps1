function Get-SleepStudyAnalysis {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ReportPath,

        [Parameter(Mandatory = $true)]
        [datetime]$TargetTime
    )

    try {
        Write-Verbose "Starting sleep study analysis for report: $ReportPath at target time: $TargetTime"
        
        # Step 1: Extract scenarios from the report
        Write-Verbose "Step 1: Calling Get-ScenariosFromReport"
        $scenarios = Get-ScenariosFromReport -ReportPath $ReportPath
        
        # Step 1.5: Validate report coverage for target time
        Write-Verbose "Step 1.5: Validating report coverage for target time"
        if ($scenarios.Count -eq 0) {
            Write-Verbose "No scenarios found in report - insufficient data"
            return [PSCustomObject]@{
                Computer = "Unknown"
                TargetTime = $TargetTime
                RootCauseFound = $false
                RootCauseType = "Unknown"
                RootCauseReason = "Insufficient data: No scenarios found in sleep study report"
                EventChain = @()
                IsAvailable = $false
                ErrorOccurred = $true
                ErrorMessage = "Sleep study report contains no scenario data"
            }
        }
        
        # Check if report covers the target time period
        $earliestScenario = ($scenarios | Sort-Object EntryTimestampLocal | Select-Object -First 1)
        $latestScenario = ($scenarios | Sort-Object EntryTimestampLocal | Select-Object -Last 1)
        
        Write-Verbose "Report coverage: $($earliestScenario.EntryTimestampLocal) to $($latestScenario.EntryTimestampLocal)"
        Write-Verbose "Target time: $TargetTime"
        
        # If target time is before the first scenario, we can't determine system state
        if ($TargetTime -lt $earliestScenario.EntryTimestampLocal) {
            Write-Verbose "Target time $TargetTime is before first scenario at $($earliestScenario.EntryTimestampLocal)"
            return [PSCustomObject]@{
                Computer = $earliestScenario.Computer
                TargetTime = $TargetTime
                RootCauseFound = $false
                RootCauseType = "Unknown"
                RootCauseReason = "Insufficient data: Target time precedes sleep study report coverage"
                EventChain = @()
                IsAvailable = $false
                ErrorOccurred = $true
                ErrorMessage = "Target time $($TargetTime.ToString('yyyy-MM-dd HH:mm:ss')) is before report coverage begins at $($earliestScenario.EntryTimestampLocal.ToString('yyyy-MM-dd HH:mm:ss'))"
            }
        }
        
        # Warn if target time is significantly after the latest scenario (but still allow analysis)
        $hoursSinceLastScenario = ($TargetTime - $latestScenario.EntryTimestampLocal).TotalHours
        if ($hoursSinceLastScenario -gt 24) {
            Write-Verbose "WARNING: Target time is $([math]::Round($hoursSinceLastScenario, 1)) hours after last scenario. Results may be less reliable."
        }
        
        # Step 2: Convert scenarios to timeline events
        Write-Verbose "Step 2: Calling Get-EventTimeline"
        $eventTimeline = Get-EventTimeline -Scenarios $scenarios
        if (-not $eventTimeline) {
            throw "Failed to create an event timeline from the scenarios."
        }
        Write-Verbose "Created event timeline with $($eventTimeline.Count) events."

        # Determine the computer name from the report data
        $computerName = $scenarios[0].Computer
        Write-Verbose "Computer name identified as: $computerName"

        # Step 3: Trace the event chain to find the root cause
        Write-Verbose "Step 3: Calling Trace-EventChain"
        $analysisResult = Trace-EventChain -Events $eventTimeline -TargetTime $TargetTime -Computer $computerName
        Write-Verbose "Trace-EventChain result: $($analysisResult | Out-String)"
        
        # Step 4: Determine final availability status
        # Check if system is in an unavailable state, regardless of root cause detection
        $isAvailable = if ($analysisResult.RootCauseReason -match "Sleep|Hibernate|Screen Off|Shutdown") {
            Write-Verbose "Analysis complete: System determined to be unavailable due to power state: $($analysisResult.RootCauseReason)"
            $false
        } elseif ($analysisResult.RootCauseFound) {
            Write-Verbose "Analysis complete: Root cause found. System determined to be unavailable."
            $false
        } else {
            Write-Verbose "Analysis complete: No unavailable state detected. System determined to be available."
            $true
        }

        # Create the final result object with the IsAvailable property
        $finalResult = [PSCustomObject]@{
            Computer = $analysisResult.Computer
            TargetTime = $analysisResult.TargetTime
            RootCauseFound = $analysisResult.RootCauseFound
            RootCauseType = $analysisResult.RootCauseType
            RootCauseReason = $analysisResult.RootCauseReason
            EventChain = $analysisResult.EventChain
            IsAvailable = $isAvailable
            ErrorOccurred = $false
            ErrorMessage = $null
        }

        return $finalResult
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