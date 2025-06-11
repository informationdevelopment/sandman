function Get-SandmanScenarioPattern {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$DatabasePath,

        [Parameter(Mandatory=$false)]
        [string]$OutputPath = "scenario-patterns.csv"
    )

    if (-not (Test-Path $DatabasePath)) {
        throw "Training database file not found at: $DatabasePath"
    }

    Write-Host "Analyzing scenario patterns from database..." -ForegroundColor Green
    $scenarios = Import-Csv -Path $DatabasePath

    # Create unique pattern summary for classification
    $uniquePatterns = $scenarios | Group-Object ScenarioTypeName, EntryEvent, ExitEvent | ForEach-Object {
        $group = $_.Group
        $sample = $group[0]
        
        [PSCustomObject]@{
            ScenarioTypeName = $sample.ScenarioTypeName
            EntryReason = $sample.EntryEvent
            ExitReason = $sample.ExitEvent
            Occurrences = $group.Count
            PowerSources = ($group | Group-Object PowerSource | ForEach-Object { "$($_.Name)($($_.Count))" }) -join ", "
            AvgDurationMinutes = [math]::Round(($group | Measure-Object DurationSec -Average).Average / 60, 2)
            SampleComputers = ($group | Select-Object -ExpandProperty Computer -Unique | Select-Object -First 3) -join ", "
            Classification = ""  # To be filled during training
            Notes = ""           # To be filled during training
        }
    } | Sort-Object ScenarioTypeName, EntryReason

    Write-Host "`nAnalysis Summary:" -ForegroundColor Green
    Write-Host "  Total scenarios analyzed: $($scenarios.Count)" -ForegroundColor White
    Write-Host "  Unique patterns found: $($uniquePatterns.Count)" -ForegroundColor White

    # Export unique patterns for classification training
    $uniquePatterns | Export-Csv -Path $OutputPath -NoTypeInformation
    Write-Host "  Unique patterns exported to: $OutputPath" -ForegroundColor White

    return $uniquePatterns
} 