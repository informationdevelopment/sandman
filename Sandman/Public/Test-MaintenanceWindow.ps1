function Test-MaintenanceWindow {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$SleepStudyFile,
        
        [Parameter(Mandatory=$true)]
        [datetime]$TargetTime,
        
        [string]$Computer = $env:COMPUTERNAME,
        
        [switch]$ForceAnalysis  # Use this to analyze even if maintenance was successful
    )

    # Define exit codes
    $ExitCodes = @{
        Success = 0        # Maintenance was possible
        HumanAction = 1    # Maintenance blocked by human action
        SystemAction = 2   # Maintenance blocked by system action
        Unknown = 3        # Couldn't determine status
        ScriptError = 4    # Error in script execution or analysis
    }

    Write-Host "=== Maintenance Window Analysis ===" -ForegroundColor Green
    Write-Host "Computer: $Computer" -ForegroundColor Yellow
    Write-Host "Target Time: $TargetTime" -ForegroundColor Yellow
    Write-Host "Sleep Study File: $SleepStudyFile" -ForegroundColor Yellow
    Write-Host ""

    # First, extract the timeline from the sleep study
    Write-Host "Extracting event timeline from sleep study..." -ForegroundColor Cyan
    try {
        $timelineResult = Get-EventTimeline -SleepStudyFile $SleepStudyFile
        if (-not $timelineResult) {
            Write-Error "Failed to extract event timeline"
            Write-Host "`nTECHNICIAN ACTION REQUIRED:" -ForegroundColor Red
            Write-Host "  - Check if sleep study file exists and is valid" -ForegroundColor Red
            Write-Host "  - Verify sleep study file format" -ForegroundColor Red
            Write-Host "  - Review sleep study file for corruption or unusual format" -ForegroundColor Red
            return $ExitCodes.ScriptError
        }
    } catch {
        Write-Error "Error extracting event timeline: $_"
        Write-Host "`nTECHNICIAN ACTION REQUIRED:" -ForegroundColor Red
        Write-Host "  - Check if sleep study file exists and is valid" -ForegroundColor Red
        Write-Host "  - Verify sleep study file format" -ForegroundColor Red
        Write-Host "  - Review sleep study file for corruption or unusual format" -ForegroundColor Red
        return $ExitCodes.ScriptError
    }

    Write-Host "`nAnalyzing maintenance window..." -ForegroundColor Cyan

    # Run the analysis
    try {
        $result = Trace-EventChain -TargetTime $TargetTime -Computer $Computer
        $exitCode = $LASTEXITCODE
    } catch {
        Write-Error "Error analyzing maintenance window: $_"
        Write-Host "`nTECHNICIAN ACTION REQUIRED:" -ForegroundColor Red
        Write-Host "  - Check if event timeline file was created successfully" -ForegroundColor Red
        Write-Host "  - Review error message for specific issues" -ForegroundColor Red
        return $ExitCodes.ScriptError
    }

    # Display summary based on exit code
    Write-Host "`n=== Analysis Summary ===" -ForegroundColor Green

    switch ($exitCode) {
        0 {
            Write-Host "✅ MAINTENANCE POSSIBLE" -ForegroundColor Green
            Write-Host "System was online and available for maintenance at $TargetTime" -ForegroundColor Green
            
            # Show the closest event for context
            $closestEvent = $result.NearbyEvents | Where-Object { 
                [datetime]::Parse($_.EventTime) -le $TargetTime 
            } | Select-Object -Last 1
            
            if ($closestEvent) {
                $timeDiff = ([datetime]::Parse($closestEvent.EventTime) - $TargetTime).TotalMinutes
                Write-Host "`nLast known state before maintenance:" -ForegroundColor Cyan
                Write-Host "  Time: $($closestEvent.EventTime)" -ForegroundColor White
                Write-Host "  Event: $($closestEvent.EventName)" -ForegroundColor White
                Write-Host "  Power: $($closestEvent.PowerSource)" -ForegroundColor White
                Write-Host "  Time to maintenance: $([math]::Round($timeDiff, 1)) minutes" -ForegroundColor White
            }
        }
        1 {
            Write-Host "❌ MAINTENANCE BLOCKED - Human Action" -ForegroundColor Red
            Write-Host "System was offline due to user action:" -ForegroundColor Red
            Write-Host "  Root Cause: $($result.RootCauseEvent)" -ForegroundColor Red
            Write-Host "  Reason: $($result.RootCauseReason)" -ForegroundColor Red
            Write-Host "  Time: $($result.RootCauseTime)" -ForegroundColor Red
            Write-Host "  Power State: $($result.PowerState)" -ForegroundColor Red
            
            Write-Host "`nRecommendation: User education required" -ForegroundColor Yellow
            if ($result.RootCauseEvent -match "Battery|Power Source") {
                Write-Host "  - User must maintain AC power connection for updates" -ForegroundColor Yellow
            } elseif ($result.RootCauseEvent -match "Lid") {
                Write-Host "  - User must leave laptop open during maintenance window" -ForegroundColor Yellow
            }
        }
        2 {
            Write-Host "❌ MAINTENANCE BLOCKED - System Action" -ForegroundColor Yellow
            Write-Host "System was offline due to system action:" -ForegroundColor Yellow
            Write-Host "  Root Cause: $($result.RootCauseEvent)" -ForegroundColor Yellow
            Write-Host "  Reason: $($result.RootCauseReason)" -ForegroundColor Yellow
            Write-Host "  Time: $($result.RootCauseTime)" -ForegroundColor Yellow
            Write-Host "  Power State: $($result.PowerState)" -ForegroundColor Yellow
            
            Write-Host "`nRecommendation: Review system configuration" -ForegroundColor Yellow
            if ($result.RootCauseEvent -match "Maintenance") {
                Write-Host "  - System was performing other maintenance tasks" -ForegroundColor Yellow
            } else {
                Write-Host "  - Check power settings and sleep configuration" -ForegroundColor Yellow
            }
        }
        3 {
            Write-Host "❓ MAINTENANCE STATUS UNKNOWN" -ForegroundColor Gray
            Write-Host "Could not determine if system was available for maintenance" -ForegroundColor Gray
            Write-Host "  Earliest event: $($result.RootCauseEvent)" -ForegroundColor Gray
            Write-Host "  Time: $($result.RootCauseTime)" -ForegroundColor Gray
            Write-Host "  Power State: $($result.PowerState)" -ForegroundColor Gray
            
            Write-Host "`nRecommendation: Manual investigation required" -ForegroundColor Yellow
        }
        4 {
            Write-Host "⚠️ SCRIPT ERROR" -ForegroundColor Red
            Write-Host "There was an error running the analysis script" -ForegroundColor Red
            Write-Host "`nTECHNICIAN ACTION REQUIRED:" -ForegroundColor Red
            Write-Host "  - Check script execution logs" -ForegroundColor Red
            Write-Host "  - Verify all required files are present" -ForegroundColor Red
            Write-Host "  - Review sleep study file for issues" -ForegroundColor Red
        }
    }

    # If ForceAnalysis is specified, show detailed event chain
    if ($ForceAnalysis) {
        Write-Host "`n=== Detailed Event Chain ===" -ForegroundColor Green
        foreach ($item in $result.EventChain) {
            $eventItem = $item.Event
            $eventTime = [datetime]::Parse($eventItem.EventTime)
            $timeToTarget = ($TargetTime - $eventTime).TotalMinutes
            
            $marker = if ($item.IsRoot) { "🔴 ROOT:" } else { "  →" }
            $color = if ($item.IsRoot) { 
                if ($result.RootCauseType -eq "Human") { "Red" } else { "Blue" }
            } else { "White" }
            
            Write-Host "$marker [$($eventItem.EventID)] $($eventTime.ToString('HH:mm:ss'))" -NoNewline -ForegroundColor $color
            Write-Host " (-$([math]::Round($timeToTarget, 1)) min)" -NoNewline -ForegroundColor Gray
            Write-Host " $($eventItem.EventName) ($($eventItem.EventType))" -NoNewline -ForegroundColor $color
            Write-Host " [$($eventItem.PowerSource)]" -ForegroundColor $(if($eventItem.PowerSource -eq "Battery") {"Yellow"} else {"Green"})
            
            if ($item.IsRoot) {
                Write-Host "     REASON: $($item.RootReason)" -ForegroundColor Magenta
            }
        }
    }

    # Return the analysis result object
    $result

    # Return the exit code
    return $exitCode
} 