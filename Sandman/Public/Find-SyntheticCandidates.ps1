function Find-SyntheticCandidates {
    <#
    .SYNOPSIS
    Identify scenarios with placeholder reasons and durations between a min/max window.

    .DESCRIPTION
    Reads a scenarios CSV (from New-SandmanTrainingDatabase) and finds entries where
    either EnterReason or ExitReason equals '----' and the duration falls within the
    specified [MinMinutes, MaxMinutes) window. Useful for tuning synthetic event thresholds.

    .PARAMETER ScenariosCsvPath
    Path to the scenarios CSV.

    .PARAMETER MinMinutes
    Inclusive minimum duration in minutes. Default: 3.

    .PARAMETER MaxMinutes
    Exclusive maximum duration in minutes. Default: 30.

    .PARAMETER OutputCsvPath
    Optional path to export the candidates list as CSV.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ScenariosCsvPath,

        [Parameter(Mandatory = $false)]
        [int]$MinMinutes = 3,

        [Parameter(Mandatory = $false)]
        [int]$MaxMinutes = 30,

        [Parameter(Mandatory = $false)]
        [string]$OutputCsvPath
    )

    if (-not (Test-Path -LiteralPath $ScenariosCsvPath)) {
        throw "Scenarios CSV not found at: $ScenariosCsvPath"
    }

    $rows = Import-Csv -Path $ScenariosCsvPath
    if (-not $rows -or $rows.Count -eq 0) {
        Write-Verbose "No rows in scenarios CSV."
        return @()
    }

    $col = @()
    foreach ($s in $rows) {
        $hasPlaceholder = ($s.EnterReason -eq '----') -or ($s.ExitReason -eq '----')
        if (-not $hasPlaceholder) { continue }

        if ($s.EntryTimestampLocal -and $s.ExitTimestampLocal) {
            try {
                $entry = [datetime]$s.EntryTimestampLocal
                $exit  = [datetime]$s.ExitTimestampLocal
                $dur   = $exit - $entry
                $mins  = [math]::Round($dur.TotalMinutes, 2)
                if ($mins -ge $MinMinutes -and $mins -lt $MaxMinutes) {
                    $col += [PSCustomObject]@{
                        Computer    = $s.Computer
                        SessionId   = $s.SessionId
                        Type        = $s.Type
                        Start       = $s.EntryTimestampLocal
                        End         = $s.ExitTimestampLocal
                        Minutes     = $mins
                        Missing     = if ($s.EnterReason -eq '----') { 'Entry' } else { 'Exit' }
                        OnAc        = $s.OnAc
                        EnterReason = $s.EnterReason
                        ExitReason  = $s.ExitReason
                    }
                }
            } catch {
                # skip parse errors
            }
        }
    }
    $candidates = $col | Sort-Object Minutes -Descending

    if ($OutputCsvPath) {
        $candidates | Export-Csv -Path $OutputCsvPath -NoTypeInformation
        Write-Verbose "Exported candidates to: $OutputCsvPath"
    }

    return $candidates
}


