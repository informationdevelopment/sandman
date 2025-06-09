function New-SandmanTrainingDatabase {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory=$true, ValueFromPipeline=$true)]
        [string[]]$Path,

        [Parameter(Mandatory=$false)]
        [string]$OutputPath = "training-database.csv"
    )

    Begin {
        Write-Host "Creating Training Database..." -ForegroundColor Green
        $allScenarios = [System.Collections.Generic.List[psobject]]::new()
    }

    Process {
        foreach ($p in $Path) {
            try {
                # This handles wildcards in paths
                $resolvedPaths = Resolve-Path $p -ErrorAction SilentlyContinue
                if (-not $resolvedPaths) {
                    Write-Warning "Could not find any files matching path: $p"
                    continue
                }
            }
            catch {
                Write-Warning "Invalid path specified: $p. $_"
                continue
            }

            foreach ($file in $resolvedPaths) {
                Write-Host "Processing: $($file.Path)" -ForegroundColor Yellow
                try {
                    # Use the module's private function to do the parsing
                    # This assumes the Sandman module is imported, so private functions are available.
                    $scenarios = Get-ScenariosFromReport -ReportPath $file.Path
                    if ($scenarios) {
                        $allScenarios.AddRange($scenarios)
                        Write-Host "  Found $($scenarios.Count) scenarios." -ForegroundColor Cyan
                    }
                }
                catch {
                    Write-Warning "Failed to process report '$($file.Path)': $_"
                }
            }
        }
    }

    End {
        if ($allScenarios.Count -eq 0) {
            Write-Warning "No scenarios were extracted. No database file will be generated."
            return
        }

        # Export complete database
        $allScenarios | Export-Csv -Path $OutputPath -NoTypeInformation
        Write-Host "`nDatabase Creation Summary:" -ForegroundColor Green
        Write-Host "  Total scenarios: $($allScenarios.Count)" -ForegroundColor White
        Write-Host "  Database exported to: $OutputPath" -ForegroundColor White
    }
}

# Function to extract JSON data from HTML file
function Get-JsonFromHtml {
    param([string]$FilePath)
    
    try {
        $content = Get-Content $FilePath -Raw -ErrorAction Stop
        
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

Write-Host "Creating Training Database for Interactive Classification..." -ForegroundColor Green

$allScenarios = @()
$scenarioId = 1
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
    
    # Sort scenarios by time for proper sequence
    $sortedScenarios = $scenarios | Sort-Object { [datetime]::Parse($_.EntryTimestampLocal) }
    
    for ($i = 0; $i -lt $sortedScenarios.Count; $i++) {
        $scenario = $sortedScenarios[$i]
        
        # Convert timestamps and calculate duration
        $startTime = if ($scenario.EntryTimestampLocal) { [datetime]::Parse($scenario.EntryTimestampLocal) } else { $null }
        $endTime = if ($scenario.ExitTimestampLocal) { [datetime]::Parse($scenario.ExitTimestampLocal) } else { $null }
        $durationMinutes = if ($scenario.Duration) { [math]::Round($scenario.Duration / 60000000, 2) } else { 0 }
        
        # Determine power source
        $powerSource = if ($scenario.OnAc -eq $true) { "AC Power" } elseif ($scenario.OnAc -eq $false) { "Battery" } else { "Unknown" }
        
        # Calculate battery percentage
        $batteryPctEntry = if ($scenario.EntryFullChargeCapacity -gt 0) { 
            [math]::Round($scenario.EntryRemainingCapacity * 100.0 / $scenario.EntryFullChargeCapacity, 1) 
        } else { $null }
        $batteryPctExit = if ($scenario.ExitFullChargeCapacity -gt 0) { 
            [math]::Round($scenario.ExitRemainingCapacity * 100.0 / $scenario.ExitFullChargeCapacity, 1) 
        } else { $null }
        
        # Determine previous and next scenario IDs for sequence analysis
        $prevScenarioId = if ($i -gt 0) { $scenarioId - 1 } else { $null }
        $nextScenarioId = if ($i -lt $sortedScenarios.Count - 1) { $scenarioId + 1 } else { $null }
        
        # Create comprehensive scenario record
        $scenarioRecord = [PSCustomObject]@{
            ID = $scenarioId
            Computer = $computerName
            FileName = $file.Name
            SequenceOrder = $i + 1
            TotalScenariosInFile = $sortedScenarios.Count
            PreviousID = $prevScenarioId
            NextID = $nextScenarioId
            
            # Core scenario data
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
            
            # Event data (what you see in browser)
            EntryEvent = $scenario.EnterReason
            ExitEvent = $scenario.ExitReason
            
            # Timing
            StartTime = $startTime
            EndTime = $endTime
            DurationMinutes = $durationMinutes
            
            # Power context
            PowerSource = $powerSource
            BatteryPctEntry = $batteryPctEntry
            BatteryPctExit = $batteryPctExit
            
            # Original JSON properties for reference
            SessionId = $scenario.SessionId
            ActivityLevel = $scenario.ActivityLevel
            OnAc = $scenario.OnAc
            
            # Classification fields for training
            RootCause = ""  # Human or System
            RootCauseEvent = ""  # The actual event that started the chain
            RootCauseID = ""  # ID of the scenario containing the root cause
            TraceBack = ""  # Comma-separated list of IDs showing the causal chain
            Notes = ""
            Classified = $false
        }
        
        $allScenarios += $scenarioRecord
        $scenarioId++
    }
}

Write-Host "`nDatabase Creation Summary:" -ForegroundColor Green
Write-Host "  Total scenarios: $($allScenarios.Count)" -ForegroundColor White
Write-Host "  Files processed: $($htmlFiles.Count)" -ForegroundColor White

# Export complete database
$allScenarios | Export-Csv -Path $DatabaseFile -NoTypeInformation
Write-Host "  Complete database exported to: $DatabaseFile" -ForegroundColor White

# Create training subset focusing on key patterns for classification
Write-Host "`nCreating Training Subset..." -ForegroundColor Yellow

# Include scenarios that are likely to need sequence analysis
$trainingCandidates = $allScenarios | Where-Object {
    # Events that often need context from previous events
    $_.EntryEvent -match "Video Idle Timeout|Power Source Changed|Restricted Standby|PDC Task" -or
    $_.ExitEvent -match "Video Idle Timeout|Power Source Changed|Restricted Standby|PDC Task|Hibernate" -or
    # Scenarios on battery (likely preceded by power disconnection)
    $_.PowerSource -eq "Battery" -or
    # Critical maintenance window events
    ($_.EntryEvent -match "Maintenance Scheduler" -or $_.ExitEvent -match "Maintenance Scheduler")
}

$trainingSubset = $trainingCandidates | Select-Object ID, Computer, SequenceOrder, ScenarioTypeName, EntryEvent, ExitEvent, PowerSource, StartTime, DurationMinutes, PreviousID, NextID, RootCause, Notes | Sort-Object Computer, SequenceOrder

$trainingSubset | Export-Csv -Path $TrainingFile -NoTypeInformation
Write-Host "  Training subset ($($trainingSubset.Count) scenarios) exported to: $TrainingFile" -ForegroundColor White

# Show computer summary to confirm we found the duplicate
Write-Host "`nComputer Summary:" -ForegroundColor Green
$computerSummary = $allScenarios | Group-Object Computer | Sort-Object Name
$computerSummary | ForEach-Object {
    $files = ($_.Group | Group-Object FileName).Name -join ", "
    Write-Host "  $($_.Name): $($_.Count) scenarios across $($_.Group | Group-Object FileName | Measure-Object | Select-Object -ExpandProperty Count) files" -ForegroundColor Cyan
    Write-Host "    Files: $files" -ForegroundColor Gray
}

Write-Host "`nNext Steps:" -ForegroundColor Green
Write-Host "1. Use the database for sequence analysis and root cause tracing" -ForegroundColor White
Write-Host "2. Interactive training can reference scenarios by ID" -ForegroundColor White
Write-Host "3. Use PreviousID/NextID to trace event sequences" -ForegroundColor White 