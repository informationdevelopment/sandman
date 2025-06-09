function Get-EventTimeline {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$SleepStudyFile
    )

    Write-Verbose "Reading sleep study file: $SleepStudyFile"
    
    # Read the file content
    try {
        $content = Get-Content -Path $SleepStudyFile -Raw -ErrorAction Stop
    } catch {
        Write-Error "Failed to read sleep study file: $_"
        return $null
    }

    # Extract the LocalSprData JSON object
    $jsonMatch = [regex]::Match($content, 'var\s+LocalSprData\s*=\s*({.*?});', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if (-not $jsonMatch.Success) {
        Write-Error "Could not find LocalSprData in sleep study file"
        return $null
    }

    # Parse the JSON data
    try {
        $jsonData = $jsonMatch.Groups[1].Value | ConvertFrom-Json
    } catch {
        Write-Error "Failed to parse LocalSprData JSON: $_"
        return $null
    }

    # Extract session data
    $sessions = @()
    foreach ($session in $jsonData.Sessions) {
        $sessionData = @{
            SessionID = $session.SessionID
            StartTime = $session.StartTime
            EndTime = $session.EndTime
            Duration = $session.Duration
            PowerSource = $session.PowerSource
            LidState = $session.LidState
            Events = @()
        }

        # Extract events for this session
        foreach ($event in $session.Events) {
            $eventData = @{
                EventID = $event.EventID
                EventTime = $event.EventTime
                EventName = $event.EventName
                EventType = $event.EventType
                PowerSource = $event.PowerSource
                LidState = $event.LidState
            }
            $sessionData.Events += $eventData
        }

        $sessions += $sessionData
    }

    # Create the timeline file
    $timelineFile = Join-Path $PSScriptRoot "..\Resources\event-timeline.json"
    try {
        $sessions | ConvertTo-Json -Depth 10 | Set-Content -Path $timelineFile -Force
        Write-Verbose "Timeline saved to: $timelineFile"
    } catch {
        Write-Error "Failed to save timeline file: $_"
        return $null
    }

    # Return the sessions data
    return $sessions
} 