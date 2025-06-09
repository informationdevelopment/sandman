param(
    [Parameter(Mandatory=$true)]
    [string]$SleepStudyFile,
    
    [Parameter(Mandatory=$true)]
    [datetime]$TargetTime,
    
    [string]$Computer = $env:COMPUTERNAME,
    
    [switch]$ForceAnalysis  # Use this to analyze even if maintenance was successful
)

# Define exit codes for RMM integration
$ExitCodes = @{
    Available = 0
    HumanCause = 1
    SystemCause = 2
    Unknown = 3
    ScriptError = 4
}

# Ensure we can find the module. Assumes the module is in a subdirectory of the script's location.
$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$modulePath = Join-Path -Path $scriptRoot -ChildPath "Sandman"

try {
    Import-Module -Name $modulePath -Force
}
catch {
    Write-Host "##[error]Failed to import the Sandman module from '$modulePath'."
    exit $ExitCodes.ScriptError
}

Write-Host "Starting availability analysis for $Computer at $TargetTime..."

try {
    # Call the main function from the module to get the analysis
    $analysisResult = Get-SleepStudyAnalysis -ReportPath $SleepStudyFile -TargetTime $TargetTime
    
    # --- Output a clear, concise summary ---
    $verdict = "❓ Unknown: Could not determine system state."
    $exitCode = $ExitCodes.Unknown

    if ($analysisResult.RootCauseFound) {
        switch ($analysisResult.RootCauseType) {
            "Human" {
                $verdict = "❌ UNAVAILABLE (Human Cause): $($analysisResult.RootCauseReason)"
                $exitCode = $ExitCodes.HumanCause
            }
            "System" {
                $verdict = "⚠️ UNAVAILABLE (System Cause): $($analysisResult.RootCauseReason)"
                $exitCode = $ExitCodes.SystemCause
            }
        }
    } elseif ($analysisResult.IsAvailable) {
        $verdict = "✅ AVAILABLE: System was online and ready for maintenance."
        $exitCode = $ExitCodes.Available
    }
    
    Write-Host "---"
    Write-Host "Verdict: $verdict"
    Write-Host "---"
    
    # --- Provide detailed context for the technician ---
    if ($analysisResult.RootCauseFound) {
        Write-Host "Root Cause Event: $($analysisResult.RootCauseEvent)"
        Write-Host "Time of Event:    $($analysisResult.RootCauseTime | Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
        Write-Host "Power at Event:   $($analysisResult.PowerStateAtRoot)"
    }
    
    # For debugging, output the full object
    # $analysisResult | Format-List | Out-String | Write-Host
    
    exit $exitCode
}
catch {
    Write-Host "##[error]An unexpected error occurred during analysis: $_"
    # Write full error details for debugging
    $_.Exception.ToString() | Write-Host
    exit $ExitCodes.ScriptError
} 