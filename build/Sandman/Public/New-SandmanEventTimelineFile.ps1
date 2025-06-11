function New-SandmanEventTimelineFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$DatabasePath,

        [Parameter(Mandatory=$false)]
        [string]$TimelineOutputPath = "event-timeline.csv",
        
        [Parameter(Mandatory=$false)]
        [string]$SummaryOutputPath = "event-summary.csv"
    )

    if (-not (Test-Path $DatabasePath)) {
        throw "Training database file not found at: $DatabasePath"
    }

    Write-Host "Creating event timeline and summary from database..." -ForegroundColor Green
    $scenarios = Import-Csv -Path $DatabasePath
    
    # Use the module's private function to get the sorted event timeline
    . "$PSScriptRoot/Private/Get-EventTimeline.ps1"
    $eventTimeline = Get-EventTimeline -Scenarios $scenarios
    
    # Export full timeline
    $eventTimeline | Export-Csv -Path $TimelineOutputPath -NoTypeInformation
    Write-Host "Event timeline exported to: $TimelineOutputPath" -ForegroundColor White

    # Create and export event summary for analysis
    $eventSummary = $eventTimeline | Group-Object EventName | ForEach-Object {
        [PSCustomObject]@{
            EventName = $_.Name
            TotalOccurrences = $_.Count
            AsEntry = ($_.Group | Where-Object EventType -eq "Entry").Count
            AsExit = ($_.Group | Where-Object EventType -eq "Exit").Count
            HumanActionCount = ($_.Group | Where-Object IsHumanAction -eq $true).Count
            SystemActionCount = ($_.Group | Where-Object IsSystemAction -eq $true).Count
            Category = $_.Group[0].EventCategory
            Computers = ($_.Group | Select-Object -ExpandProperty Computer -Unique) -join ", "
        }
    } | Sort-Object TotalOccurrences -Descending

    $eventSummary | Export-Csv -Path $SummaryOutputPath -NoTypeInformation
    Write-Host "Event summary exported to: $SummaryOutputPath" -ForegroundColor White

    return $eventSummary
} 