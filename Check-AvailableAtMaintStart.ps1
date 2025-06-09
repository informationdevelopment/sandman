[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$SleepStudyFile,
    
    [Parameter(Mandatory=$true)]
    [string]$TargetTime,
    
    [Parameter()]
    [string]$Computer = $env:COMPUTERNAME
)

# Define exit codes for RMM integration
$ExitCodes = @{
    Available = 0
    Unavailable_Human = 1
    Unavailable_System = 2
    Indeterminate = 3
    ScriptError = 4
}

try {
    # Assuming the script is run from the project root, just resolve the path directly.
    $ResolvedReportPath = (Resolve-Path -Path $SleepStudyFile).Path
    $TargetDateTime = [datetime]$TargetTime
    
    Write-Host "Starting availability analysis for '$Computer' at '$TargetDateTime' using report '$ResolvedReportPath'..."

    # Import the Sandman module from the script's location
    $ModulePath = Join-Path $PSScriptRoot 'Sandman/Sandman.psd1'
    Import-Module $ModulePath -Force -Verbose

    # Run the analysis
    Write-Host "Running sleep study analysis..."
    $analysisResult = Get-SleepStudyAnalysis -ReportPath $ResolvedReportPath -TargetTime $TargetDateTime -Verbose:$VerbosePreference
    
    Write-Host "Analysis complete. Raw result:"
    Write-Host ($analysisResult | Format-List | Out-String)

    # --- Output a clear, concise summary ---
    $verdict = "❓ Unknown: Could not determine system state."
    $exitCode = $ExitCodes.Indeterminate

    if ($analysisResult.ErrorOccurred) {
        $verdict = "⚠️ INDETERMINATE: An error occurred during analysis: $($analysisResult.ErrorMessage)"
        $exitCode = $ExitCodes.Indeterminate
    }
    elseif ($analysisResult.IsAvailable) {
        $verdict = "✅ AVAILABLE: System was online and ready for maintenance."
        $exitCode = $ExitCodes.Available
    }
    else {
        if ($analysisResult.RootCauseType -eq "Human") {
            $verdict = "❌ UNAVAILABLE (Human Cause): $($analysisResult.RootCauseReason)"
            $exitCode = $ExitCodes.Unavailable_Human
        }
        else {
            $verdict = "❌ UNAVAILABLE (System Cause): $($analysisResult.RootCauseReason)"
            $exitCode = $ExitCodes.Unavailable_System
        }
    }
    
    Write-Host "---"
    Write-Host "Verdict: $verdict"
    Write-Host "---"

    # --- Provide detailed context for the technician ---
    if ($analysisResult.RootCauseFound) {
        Write-Host "Root Cause Event: $($analysisResult.RootCauseEvent)"
        $rootCauseTimeFormatted = if ($analysisResult.RootCauseTime) { 
            $analysisResult.RootCauseTime.ToString('yyyy-MM-dd HH:mm:ss') 
        } else { 
            "Unknown" 
        }
        Write-Host "Time of Event:    $rootCauseTimeFormatted"
        Write-Host "Power at Event:   $($analysisResult.PowerStateAtRoot)"
    }
    
    exit $exitCode
}
catch {
    Write-Host "##[error]An unexpected script error occurred in Check-AvailableAtMaintStart.ps1: $_"
    $_.Exception.ToString() | Write-Host
    exit $ExitCodes.ScriptError
} 