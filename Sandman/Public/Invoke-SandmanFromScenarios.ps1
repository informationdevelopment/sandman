function Invoke-SandmanFromScenarios {
    <#
    .SYNOPSIS
    Run Sandman analysis from a pre-extracted Scenarios CSV (no HTML parsing).

    .DESCRIPTION
    Loads scenarios from a CSV previously created by New-SandmanTrainingDatabase,
    normalizes types, builds the event timeline, and runs causal analysis.

    .PARAMETER ScenariosCsvPath
    Path to the scenarios CSV file (produced by New-SandmanTrainingDatabase).

    .PARAMETER TargetTime
    The target DateTime to analyze system availability for.

    .PARAMETER Computer
    The computer name to analyze. If omitted, the first computer in the CSV is used.

    .PARAMETER OutTimelineCsv
    Optional path to export the generated event timeline as CSV.

    .PARAMETER OutSummaryCsv
    Optional path to export an event summary CSV (grouped counts by EventName and category).

    .OUTPUTS
    PSCustomObject with the same shape as Get-SleepStudyAnalysis output.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ScenariosCsvPath,

        [Parameter(Mandatory = $true)]
        [datetime]$TargetTime,

        [Parameter(Mandatory = $false)]
        [string]$Computer,

        [Parameter(Mandatory = $false)]
        [string]$OutTimelineCsv,

        [Parameter(Mandatory = $false)]
        [string]$OutSummaryCsv
    )

    if (-not (Test-Path -LiteralPath $ScenariosCsvPath)) {
        throw "Scenarios CSV not found at: $ScenariosCsvPath"
    }

    Write-Verbose "Loading scenarios from CSV: $ScenariosCsvPath"
    $raw = Import-Csv -Path $ScenariosCsvPath

    if (-not $raw -or $raw.Count -eq 0) {
        throw "No scenarios found in CSV: $ScenariosCsvPath"
    }

    # Normalize types to what the engine expects
    $scenarios = foreach ($r in $raw) {
        # Best-effort parsing with guards
        $entryLocal = $null
        try { if ($r.EntryTimestampLocal) { $entryLocal = [datetime]$r.EntryTimestampLocal } } catch {}

        $exitLocal = $null
        try { if ($r.ExitTimestampLocal) { $exitLocal = [datetime]$r.ExitTimestampLocal } } catch {}

        $entryUtc = $null
        try { if ($r.EntryTimestamp) { $entryUtc = [datetime]$r.EntryTimestamp } } catch {}

        $exitUtc = $null
        try { if ($r.ExitTimestamp) { $exitUtc = [datetime]$r.ExitTimestamp } } catch {}

        $sessionId = 0
        try { $sessionId = [int]$r.SessionId } catch {}

        $typeInt = 0
        try { $typeInt = [int]$r.Type } catch {}

        $onAcBool = $false
        try { $onAcBool = [bool]::Parse([string]$r.OnAc) } catch {}

        $computerName = if ($r.Computer) { [string]$r.Computer } else { 'Unknown' }

        [PSCustomObject]@{
            SessionId             = $sessionId
            Type                  = $typeInt
            EntryTimestamp        = $entryUtc
            EntryTimestampLocal   = $entryLocal
            ExitTimestamp         = $exitUtc
            ExitTimestampLocal    = $exitLocal
            EnterReason           = $r.EnterReason
            ExitReason            = $r.ExitReason
            OnAc                  = $onAcBool
            Computer              = $computerName
        }
    }

    # Determine computer if not provided
    if (-not $Computer -or [string]::IsNullOrWhiteSpace($Computer)) {
        $Computer = ($scenarios | Select-Object -ExpandProperty Computer -Unique | Select-Object -First 1)
        Write-Verbose "Computer parameter not provided. Using first in CSV: $Computer"
    }

    # Build the event timeline directly from scenarios
    Write-Verbose "Building event timeline from scenarios..."
    $eventTimeline = Get-EventTimeline -Scenarios $scenarios
    if (-not $eventTimeline) {
        throw "Failed to build event timeline from scenarios CSV."
    }
    Write-Verbose ("Created {0} timeline events" -f $eventTimeline.Count)

    # Optional exports
    if ($OutTimelineCsv) {
        Write-Verbose "Exporting event timeline to: $OutTimelineCsv"
        $eventTimeline | Export-Csv -Path $OutTimelineCsv -NoTypeInformation
    }
    if ($OutSummaryCsv) {
        Write-Verbose "Exporting event summary to: $OutSummaryCsv"
        $eventSummary = $eventTimeline | Group-Object EventName | ForEach-Object {
            [PSCustomObject]@{
                EventName          = $_.Name
                TotalOccurrences   = $_.Count
                AsEntry            = ($_.Group | Where-Object EventType -eq 'Entry').Count
                AsExit             = ($_.Group | Where-Object EventType -eq 'Exit').Count
                HumanActionCount   = ($_.Group | Where-Object IsHumanAction -eq $true).Count
                SystemActionCount  = ($_.Group | Where-Object IsSystemAction -eq $true).Count
                Category           = if ($_.Group.Count -gt 0) { $_.Group[0].EventCategory } else { '' }
                Computers          = ($_.Group | Select-Object -ExpandProperty Computer -Unique) -join ', '
            }
        } | Sort-Object TotalOccurrences -Descending
        $eventSummary | Export-Csv -Path $OutSummaryCsv -NoTypeInformation
    }

    # Run causal analysis for the specified computer and target time
    Write-Verbose "Running causal analysis for $Computer at $TargetTime ..."
    $analysisResult = Trace-EventChain -Events $eventTimeline -TargetTime $TargetTime -Computer $Computer

    # Determine availability similar to Get-SleepStudyAnalysis
    $isAvailable = if ($analysisResult.RootCauseReason -match 'Sleep|Hibernate|Screen Off|Shutdown') {
        $false
    } elseif ($analysisResult.RootCauseFound) {
        $false
    } else {
        $true
    }

    return [PSCustomObject]@{
        Computer        = $analysisResult.Computer
        TargetTime      = $analysisResult.TargetTime
        RootCauseFound  = $analysisResult.RootCauseFound
        RootCauseType   = $analysisResult.RootCauseType
        RootCauseReason = $analysisResult.RootCauseReason
        RootCauseEvent  = $analysisResult.RootCauseEvent
        RootCauseTime   = $analysisResult.RootCauseTime
        EventChain      = $analysisResult.EventChain
        IsAvailable     = $isAvailable
        ErrorOccurred   = $false
        ErrorMessage    = $null
    }
}


