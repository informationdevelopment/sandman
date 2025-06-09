param(
    [string]$ResourcesPath = ".\resources",
    [string]$OutputFile = "scenario-patterns.csv"
)

# Function to extract JSON data from HTML file
function Get-JsonFromHtml {
    param([string]$FilePath)
    
    try {
        $content = Get-Content $FilePath -Raw -ErrorAction Stop
        
        # Find the LocalSprData assignment
        if ($content -match 'LocalSprData\s*=\s*(\{.*?\});') {
            $jsonString = $matches[1]
            return $jsonString | ConvertFrom-Json
        }
        else {
            Write-Warning "No LocalSprData found in $FilePath"
            return $null
        }
    }
    catch {
        Write-Error "Failed to process $FilePath : $($_.Exception.Message)"
        return $null
    }
}

# Main extraction logic
Write-Host "Extracting scenario patterns for classification training..." -ForegroundColor Green

$allPatterns = @()
$htmlFiles = Get-ChildItem -Path $ResourcesPath -Filter "*.html"

if ($htmlFiles.Count -eq 0) {
    Write-Error "No HTML files found in $ResourcesPath"
    exit 1
}

foreach ($file in $htmlFiles) {
    Write-Host "Processing: $($file.Name)" -ForegroundColor Yellow
    
    $jsonData = Get-JsonFromHtml -FilePath $file.FullName
    if (-not $jsonData) {
        continue
    }
    
    $computerName = if ($jsonData.SystemInformation.ComputerName) { $jsonData.SystemInformation.ComputerName } else { $file.BaseName }
    $scenarios = $jsonData.ScenarioInstances
    
    if (-not $scenarios) {
        Write-Warning "No ScenarioInstances found in $($file.Name)"
        continue
    }
    
    Write-Host "  Found $($scenarios.Count) scenarios" -ForegroundColor Cyan
    
    foreach ($scenario in $scenarios) {
        # Convert timestamps and calculate duration
        $startTime = if ($scenario.EntryTimestampLocal) { [datetime]::Parse($scenario.EntryTimestampLocal) } else { $null }
        $endTime = if ($scenario.ExitTimestampLocal) { [datetime]::Parse($scenario.ExitTimestampLocal) } else { $null }
        $durationMs = if ($scenario.Duration) { [math]::Round($scenario.Duration / 1000) } else { 0 }  # Convert from microseconds to milliseconds
        $durationMinutes = if ($scenario.Duration) { [math]::Round($scenario.Duration / 60000000, 2) } else { 0 }  # Convert from microseconds to minutes
        
        # Determine power source
        $powerSource = if ($scenario.OnAc -eq $true) { "AC Power" } elseif ($scenario.OnAc -eq $false) { "Battery" } else { "Unknown" }
        
        # Create pattern object
        $pattern = [PSCustomObject]@{
            Computer = $computerName
            FileName = $file.Name
            ScenarioType = $scenario.Type
            ScenarioTypeName = switch ($scenario.Type) {
                0 { "Active/On" }
                1 { "Screen Off" }
                2 { "Sleep" }
                5 { "Hibernate" }
                6 { "Unknown" }
                7 { "Boot" }
                default { "Type_$($scenario.Type)" }
            }
            EntryReason = $scenario.EnterReason
            ExitReason = $scenario.ExitReason
            PowerSource = $powerSource
            StartTime = $startTime
            EndTime = $endTime
            DurationMs = $durationMs
            DurationMinutes = $durationMinutes
        }
        
        $allPatterns += $pattern
    }
}

# Create unique pattern summary for classification
$uniquePatterns = $allPatterns | Group-Object ScenarioType, EntryReason, ExitReason | ForEach-Object {
    $group = $_.Group
    $sample = $group[0]
    
    [PSCustomObject]@{
        ScenarioType = $sample.ScenarioType
        ScenarioTypeName = $sample.ScenarioTypeName
        EntryReason = $sample.EntryReason
        ExitReason = $sample.ExitReason
        Occurrences = $group.Count
        PowerSources = ($group | Group-Object PowerSource | ForEach-Object { "$($_.Name)($($_.Count))" }) -join ", "
        AvgDurationMinutes = [math]::Round(($group | Measure-Object DurationMinutes -Average).Average, 2)
        SampleComputers = ($group | Group-Object Computer | Select-Object -First 3 | ForEach-Object { $_.Name }) -join ", "
        Classification = ""  # To be filled during training
        Notes = ""           # To be filled during training
    }
} | Sort-Object ScenarioType, EntryReason

Write-Host "`nExtraction Summary:" -ForegroundColor Green
Write-Host "  Total scenarios found: $($allPatterns.Count)" -ForegroundColor White
Write-Host "  Unique patterns found: $($uniquePatterns.Count)" -ForegroundColor White
Write-Host "  Files processed: $($htmlFiles.Count)" -ForegroundColor White

# Export detailed data
$allPatterns | Export-Csv -Path "all-scenarios.csv" -NoTypeInformation
Write-Host "  Detailed scenarios exported to: all-scenarios.csv" -ForegroundColor White

# Export unique patterns for classification training
$uniquePatterns | Export-Csv -Path $OutputFile -NoTypeInformation
Write-Host "  Unique patterns exported to: $OutputFile" -ForegroundColor White

# Display summary on screen
Write-Host "`nUnique Scenario Patterns Found:" -ForegroundColor Green
Write-Host "================================" -ForegroundColor Green

$uniquePatterns | ForEach-Object {
    Write-Host "`n$($_.ScenarioTypeName) (Type $($_.ScenarioType))" -ForegroundColor Yellow
    Write-Host "  Entry: $($_.EntryReason)" -ForegroundColor White
    Write-Host "  Exit: $($_.ExitReason)" -ForegroundColor White
    Write-Host "  Occurrences: $($_.Occurrences)" -ForegroundColor Cyan
    Write-Host "  Power Sources: $($_.PowerSources)" -ForegroundColor Cyan
    Write-Host "  Avg Duration: $($_.AvgDurationMinutes) minutes" -ForegroundColor Cyan
}

Write-Host "`nNext Steps:" -ForegroundColor Green
Write-Host "1. Review the patterns in $OutputFile" -ForegroundColor White
Write-Host "2. Add Classification (Human/System) and Notes columns" -ForegroundColor White
Write-Host "3. Use this data to establish classification rules" -ForegroundColor White 