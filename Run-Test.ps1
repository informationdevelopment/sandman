# Test script for the Sandman module

# --- Configuration ---
$ReportsToTest = @(
    "./sample-reports/Sleep Study 00-175 2025-06-08 20-48-54.html",
    # "./sample-reports/Sleep Study 046LAP 2025-06-08 20-48-51.html", # Ignoring this report as it lacks LocalSprData
    "./sample-reports/Sleep Study 191LAP 2025-06-08 20-50-10.html"
)

# Set the target time to last Wednesday at 12:15 AM
$today = Get-Date
$daysToSubtract = ($today.DayOfWeek - [DayOfWeek]::Wednesday + 7) % 7
if ($daysToSubtract -eq 0) { $daysToSubtract = 7 } # If today is Wednesday, get last Wednesday
$TargetTime = $today.AddDays(-$daysToSubtract).Date.AddHours(0).AddMinutes(15)

Write-Host "---"
Write-Host "Running Sandman analysis for all sample reports."
Write-Host "Target Time: $TargetTime"
Write-Host "---`n"


# --- Execution ---
foreach ($report in $ReportsToTest) {
    $reportName = Split-Path -Path $report -Leaf
    Write-Host ">>> Analyzing report: $reportName..." -ForegroundColor Yellow
    
    # Run the main script
    ./Check-AvailableAtMaintStart.ps1 -SleepStudyFile $report -TargetTime $TargetTime -Verbose
    
    Write-Host "`n---`n"
} 