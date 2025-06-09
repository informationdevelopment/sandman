function Trace-EventChain {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [array]$Events,

        [Parameter(Mandatory=$true)]
        [datetime]$TargetTime,
        
        [Parameter(Mandatory=$true)]
        [string]$Computer,

        [int]$MinutesForward = 30
    )

    # Get ALL events for the computer up to and slightly after target time
    $endTime = $TargetTime.AddMinutes($MinutesForward)

    $allComputerEvents = $Events | Where-Object {
        $_.Computer -eq $Computer
    } | Sort-Object { [datetime]::Parse($_.EventTime) }

    # Filter to events before end time
    $relevantEvents = $allComputerEvents | Where-Object {
        [datetime]::Parse($_.EventTime) -le $endTime
    }

    if ($relevantEvents.Count -eq 0) {
        # Return a result indicating no events were found
        return [PSCustomObject]@{
            Computer = $Computer
            TargetTime = $TargetTime
            RootCauseFound = $false
            RootCauseType = "Unknown"
            RootCauseReason = "No events found for this computer in the provided data."
            EventChain = @()
        }
    }

    # Get the earliest event time for this computer
    $earliestEvent = $relevantEvents | Select-Object -First 1
    $earliestTime = [datetime]::Parse($earliestEvent.EventTime)

    # Events before target time, sorted newest to oldest for backward tracing
    $eventsBeforeTarget = $relevantEvents | Where-Object {
        [datetime]::Parse($_.EventTime) -le $TargetTime
    } | Sort-Object { [datetime]::Parse($_.EventTime) } -Descending

    $rootCause = $null
    $rootCauseType = "Unknown"
    $rootReason = "Not determined"
    $lastPowerState = "Unknown"
    $foundRoot = $false
    $eventChain = @()

    # Define clear root causes based on our training
    $humanRootCauses = @("Lid", "Power Button")
    $humanBatteryEvents = @("Hibernate from Sleep.*Battery", "Reserve Battery", "Standby Battery", "Restricted Standby", "Battery Drain")
    $systemRootCauses = @("Application API", "Kernel API", "Boot", "Initialization")

    foreach ($event in $eventsBeforeTarget) {
        $eventTime = [datetime]::Parse($event.EventTime)
        
        # Update power state tracking
        if ($event.PowerSource -ne "Unknown") {
            $lastPowerState = $event.PowerSource
        }
        
        # Check for Power Source Changed (unplugging)
        if ($event.EventName -eq "Power Source Changed" -and $event.EventType -eq "Exit" -and $event.PowerSource -eq "AC Power") {
            $rootCause = $event; $rootCauseType = "Human"; $rootReason = "AC power disconnected (unplugged)"; $foundRoot = $true;
        }
        # Check for battery-related events (always human responsibility)
        elseif ($humanBatteryEvents | Where-Object { $event.EventName -match $_ }) {
            $rootCause = $event; $rootCauseType = "Human"; $rootReason = "Battery management failure - user should maintain power"; $foundRoot = $true;
        }
        # Check for hibernate/shutdown on battery
        elseif ($event.EventName -match "Hibernate, or Shutdown" -and $lastPowerState -eq "Battery") {
            $rootCause = $event; $rootCauseType = "Human"; $rootReason = "System hibernated on battery - user should have plugged in"; $foundRoot = $true;
        }
        # Check other clear human root causes
        elseif ($humanRootCauses | Where-Object { $event.EventName -match $_ }) {
            $rootCause = $event; $rootCauseType = "Human"; $rootReason = "Clear human action ($($event.EventName))"; $foundRoot = $true;
        }
        # Check for system root causes (but don't stop searching for human causes)
        elseif ($systemRootCauses | Where-Object { $event.EventName -match $_ } -and -not $foundRoot) {
            $rootCause = $event; $rootCauseType = "System"; $rootReason = "Clear system action ($($event.EventName))";
        }
        # Check for context-dependent root causes
        elseif (($event.EventName -match "Video Idle Timeout|MonitorOff") -and -not $foundRoot) {
            if ($lastPowerState -eq "Battery") {
                $rootCause = $event; $rootCauseType = "Human"; $rootReason = "Timeout while on battery (AC should have been connected)"; $foundRoot = $true;
            }
            elseif ($lastPowerState -eq "AC Power") {
                $rootCause = $event; $rootCauseType = "System"; $rootReason = "Timeout while on AC (incorrect power settings)"; $foundRoot = $true;
            }
        }
        
        $eventChain += $event
        if ($foundRoot) { break }
    }

    # If we didn't find a human root cause but found a system one, use it
    if (-not $foundRoot -and $rootCause) {
        $foundRoot = $true
    }

    # If no root cause was found, check if the system started on battery
    if (-not $foundRoot -and $earliestEvent.PowerSource -eq "Battery") {
        $rootCause = $earliestEvent
        $rootCauseType = "Human"
        $rootReason = "System was on battery at the start of the report. User failed to maintain power."
        $foundRoot = $true
    }

    # Build the final result object
    return [PSCustomObject]@{
        Computer = $Computer
        TargetTime = $TargetTime
        RootCauseFound = $foundRoot
        RootCauseType = $rootCauseType
        RootCauseEvent = if ($rootCause) { $rootCause.EventName } else { $null }
        RootCauseTime = if ($rootCause) { [datetime]::Parse($rootCause.EventTime) } else { $null }
        RootCauseReason = $rootReason
        PowerStateAtRoot = if ($rootCause) { $rootCause.PowerSource } else { "Unknown" }
        EventChain = ($eventChain | Sort-Object { [datetime]::Parse($_.EventTime) })
    }
} 