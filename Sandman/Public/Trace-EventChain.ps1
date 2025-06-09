function Trace-EventChain {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [datetime]$TargetTime,
        
        [string]$Computer = $env:COMPUTERNAME,
        
        [int]$MinutesForward = 30
    )

    # Load the event timeline
    $timelineFile = Join-Path $PSScriptRoot "..\Resources\event-timeline.json"
    if (-not (Test-Path $timelineFile)) {
        Write-Error "Event timeline file not found: $timelineFile"
        return $null
    }

    try {
        $sessions = Get-Content -Path $timelineFile -Raw | ConvertFrom-Json
    } catch {
        Write-Error "Failed to load event timeline: $_"
        return $null
    }

    # Find events around the target time
    $nearbyEvents = @()
    $eventChain = @()
    $rootCauseFound = $false
    $rootCauseType = $null
    $rootCauseEvent = $null
    $rootCauseTime = $null
    $rootCauseReason = $null
    $powerState = $null

    foreach ($session in $sessions) {
        foreach ($event in $session.Events) {
            $eventTime = [datetime]::Parse($event.EventTime)
            $timeDiff = ($TargetTime - $eventTime).TotalMinutes

            # Only look at events before the target time
            if ($timeDiff -ge 0) {
                $nearbyEvents += $event

                # Check if this event is a root cause
                $isRoot = $false
                $rootReason = $null

                # Human action checks
                if ($event.EventName -match "Battery|Power Source") {
                    if ($event.PowerSource -eq "Battery") {
                        $isRoot = $true
                        $rootReason = "System running on battery power"
                        $rootCauseType = "Human"
                    }
                } elseif ($event.EventName -match "Lid") {
                    if ($event.LidState -eq "Closed") {
                        $isRoot = $true
                        $rootReason = "Laptop lid was closed"
                        $rootCauseType = "Human"
                    }
                }

                # System action checks
                if (-not $isRoot) {
                    if ($event.EventName -match "Sleep|Hibernate") {
                        $isRoot = $true
                        $rootReason = "System entered sleep/hibernate state"
                        $rootCauseType = "System"
                    } elseif ($event.EventName -match "Maintenance") {
                        $isRoot = $true
                        $rootReason = "System was performing maintenance"
                        $rootCauseType = "System"
                    }
                }

                # Add to event chain
                $eventChain += @{
                    Event = $event
                    IsRoot = $isRoot
                    RootReason = $rootReason
                }

                # Update root cause if found
                if ($isRoot -and -not $rootCauseFound) {
                    $rootCauseFound = $true
                    $rootCauseEvent = $event.EventName
                    $rootCauseTime = $event.EventTime
                    $rootCauseReason = $rootReason
                    $powerState = $event.PowerSource
                }
            }
        }
    }

    # Sort events by time (newest first)
    $nearbyEvents = $nearbyEvents | Sort-Object { [datetime]::Parse($_.EventTime) } -Descending
    $eventChain = $eventChain | Sort-Object { [datetime]::Parse($_.Event.EventTime) } -Descending

    # Determine exit code
    $exitCode = 0
    if ($rootCauseFound) {
        if ($rootCauseType -eq "Human") {
            $exitCode = 1
        } else {
            $exitCode = 2
        }
    } elseif ($nearbyEvents.Count -eq 0) {
        $exitCode = 3
    }

    # Create result object
    $result = @{
        NearbyEvents = $nearbyEvents
        EventChain = $eventChain
        RootCauseFound = $rootCauseFound
        RootCauseType = $rootCauseType
        RootCauseEvent = $rootCauseEvent
        RootCauseTime = $rootCauseTime
        RootCauseReason = $rootCauseReason
        PowerState = $powerState
    }

    # Set exit code
    $global:LASTEXITCODE = $exitCode

    # Return result
    return $result
} 