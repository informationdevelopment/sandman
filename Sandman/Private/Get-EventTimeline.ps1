function Get-EventTimeline {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$Scenarios
    )

    # Extract all events with their context
    $allEvents = @()
    $eventId = 1

    foreach ($scenario in $Scenarios) {
        # Extract Entry Event
        if ($scenario.EntryEvent -and $scenario.EntryEvent -ne "" -and $scenario.EntryEvent -ne "----") {
            $entryEvent = [PSCustomObject]@{
                EventID = $eventId++
                ScenarioID = $scenario.ID
                Computer = $scenario.Computer
                EventTime = $scenario.StartTime
                EventType = "Entry"
                EventName = $scenario.EntryEvent
                ScenarioType = $scenario.ScenarioType
                ScenarioTypeName = $scenario.ScenarioTypeName
                PowerSource = $scenario.PowerSource
                BatteryPct = $scenario.BatteryPctEntry
                NextScenarioID = $scenario.NextID
                PrevScenarioID = $scenario.PreviousID
                FileName = $scenario.FileName
                
                # Context for causality analysis
                IsHumanAction = $false
                IsSystemAction = $false
                IsPowerChange = $false
                IsMaintenanceRelated = $false
                EventCategory = ""
            }
            
            # Categorize the event based on our training rules
            switch -Regex ($entryEvent.EventName) {
                # Clear HUMAN actions
                "Lid|Power Button|Input Mouse|Input Touchpad" {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Human Input"
                }
                "Power Source Changed" {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.IsPowerChange = $true
                    $entryEvent.EventCategory = "Power Change"
                }
                # Battery-related events are ALWAYS human responsibility
                "Hibernate from Sleep.*Battery|Reserve Battery|Standby Battery" {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Battery Management"
                }
                "Hibernate, or Shutdown" {
                    # If on battery, it's human (should have plugged in)
                    if ($entryEvent.PowerSource -eq "Battery") {
                        $entryEvent.IsHumanAction = $true
                        $entryEvent.EventCategory = "Power State Change"
                    } else {
                        # On AC, could be system-initiated
                        $entryEvent.IsSystemAction = $true
                        $entryEvent.EventCategory = "Power State Change"
                    }
                }
                # Clear SYSTEM actions
                "Application API|Kernel API|Boot|Initialization" {
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "System Operations"
                }
                "Maintenance Scheduler|Windows Update" {
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.IsMaintenanceRelated = $true
                    $entryEvent.EventCategory = "Maintenance"
                }
                # Context-dependent
                "Video Idle Timeout" {
                    if ($entryEvent.PowerSource -eq "Battery") {
                        # Timeout on battery = human should have plugged in
                        $entryEvent.IsHumanAction = $true
                        $entryEvent.EventCategory = "Display Management"
                    } else {
                        # Timeout on AC = system configuration issue
                        $entryEvent.IsSystemAction = $true
                        $entryEvent.EventCategory = "Display Management"
                    }
                }
                "MonitorOff|MonitorOn" {
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "Display Management"
                }
                "Transition To Sleep" {
                    # Complex - depends on what triggered it
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "Power State Change"
                }
                "Restricted Standby" {
                    # Battery drain management - human should maintain power
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Battery Management"
                }
                default {
                    $entryEvent.EventCategory = "Other"
                }
            }
            
            $allEvents += $entryEvent
        }
        
        # Extract Exit Event
        if ($scenario.ExitEvent -and $scenario.ExitEvent -ne "" -and $scenario.ExitEvent -ne "----") {
            $exitEvent = [PSCustomObject]@{
                EventID = $eventId++
                ScenarioID = $scenario.ID
                Computer = $scenario.Computer
                EventTime = $scenario.EndTime
                EventType = "Exit"
                EventName = $scenario.ExitEvent
                ScenarioType = $scenario.ScenarioType
                ScenarioTypeName = $scenario.ScenarioTypeName
                PowerSource = $scenario.PowerSource
                BatteryPct = $scenario.BatteryPctExit
                NextScenarioID = $scenario.NextID
                PrevScenarioID = $scenario.PreviousID
                FileName = $scenario.FileName
                
                # Context for causality analysis
                IsHumanAction = $false
                IsSystemAction = $false
                IsPowerChange = $false
                IsMaintenanceRelated = $false
                EventCategory = ""
            }
            
            # Apply same categorization rules
            switch -Regex ($exitEvent.EventName) {
                # Clear HUMAN actions
                "Lid|Power Button|Input Mouse|Input Touchpad" {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.EventCategory = "Human Input"
                }
                "Power Source Changed|SwitchToAC|SwitchToDC" {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.IsPowerChange = $true
                    $exitEvent.EventCategory = "Power Change"
                }
                # Battery-related events
                "Hibernate from Sleep.*Battery|Reserve Battery|Standby Battery|Battery Drain" {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.EventCategory = "Battery Management"
                }
                "Hibernate, or Shutdown" {
                    if ($exitEvent.PowerSource -eq "Battery") {
                        $exitEvent.IsHumanAction = $true
                        $exitEvent.EventCategory = "Power State Change"
                    } else {
                        $exitEvent.IsSystemAction = $true
                        $exitEvent.EventCategory = "Power State Change"
                    }
                }
                # Clear SYSTEM actions
                "Application API|Kernel API" {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.EventCategory = "System Operations"
                }
                "Maintenance Scheduler|Windows Update" {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.IsMaintenanceRelated = $true
                    $exitEvent.EventCategory = "Maintenance"
                }
                # Context-dependent
                "Video Idle Timeout" {
                    if ($exitEvent.PowerSource -eq "Battery") {
                        $exitEvent.IsHumanAction = $true
                        $exitEvent.EventCategory = "Display Management"
                    } else {
                        $exitEvent.IsSystemAction = $true
                        $exitEvent.EventCategory = "Display Management"
                    }
                }
                "MonitorOff|MonitorOn" {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.EventCategory = "Display Management"
                }
                "Transition To Sleep" {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.EventCategory = "Power State Change"
                }
                "Restricted Standby" {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.EventCategory = "Battery Management"
                }
                default {
                    $exitEvent.EventCategory = "Other"
                }
            }
            
            $allEvents += $exitEvent
        }
    }

    # Sort events by time for each computer
    $sortedEvents = $allEvents | Sort-Object Computer, { [datetime]::Parse($_.EventTime) }

    return $sortedEvents
}

param(
    [string]$DatabaseFile = "training-database.csv",
    [string]$EventTimelineFile = "event-timeline.csv",
    [string]$EventSummaryFile = "event-summary.csv"
)

# Load the scenario database
if (-not (Test-Path $DatabaseFile)) {
    Write-Error "Database file not found: $DatabaseFile. Run Create-TrainingDatabase.ps1 first."
    exit 1
}

Write-Host "Extracting Event Timeline from Scenario Database..." -ForegroundColor Green

$scenarios = Import-Csv $DatabaseFile

# Extract all events with their context
$allEvents = @()
$eventId = 1

foreach ($scenario in $scenarios) {
    # Extract Entry Event
    if ($scenario.EntryEvent -and $scenario.EntryEvent -ne "" -and $scenario.EntryEvent -ne "----") {
        $entryEvent = [PSCustomObject]@{
            EventID = $eventId++
            ScenarioID = $scenario.ID
            Computer = $scenario.Computer
            EventTime = $scenario.StartTime
            EventType = "Entry"
            EventName = $scenario.EntryEvent
            ScenarioType = $scenario.ScenarioType
            ScenarioTypeName = $scenario.ScenarioTypeName
            PowerSource = $scenario.PowerSource
            BatteryPct = $scenario.BatteryPctEntry
            NextScenarioID = $scenario.NextID
            PrevScenarioID = $scenario.PreviousID
            FileName = $scenario.FileName
            
            # Context for causality analysis
            IsHumanAction = $false
            IsSystemAction = $false
            IsPowerChange = $false
            IsMaintenanceRelated = $false
            EventCategory = ""
        }
        
        # Categorize the event based on our training rules
        switch -Regex ($entryEvent.EventName) {
            # Clear HUMAN actions
            "Lid|Power Button|Input Mouse|Input Touchpad" {
                $entryEvent.IsHumanAction = $true
                $entryEvent.EventCategory = "Human Input"
            }
            "Power Source Changed" {
                $entryEvent.IsHumanAction = $true
                $entryEvent.IsPowerChange = $true
                $entryEvent.EventCategory = "Power Change"
            }
            # Battery-related events are ALWAYS human responsibility
            "Hibernate from Sleep.*Battery|Reserve Battery|Standby Battery" {
                $entryEvent.IsHumanAction = $true
                $entryEvent.EventCategory = "Battery Management"
            }
            "Hibernate, or Shutdown" {
                # If on battery, it's human (should have plugged in)
                if ($entryEvent.PowerSource -eq "Battery") {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Power State Change"
                } else {
                    # On AC, could be system-initiated
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "Power State Change"
                }
            }
            # Clear SYSTEM actions
            "Application API|Kernel API|Boot|Initialization" {
                $entryEvent.IsSystemAction = $true
                $entryEvent.EventCategory = "System Operations"
            }
            "Maintenance Scheduler|Windows Update" {
                $entryEvent.IsSystemAction = $true
                $entryEvent.IsMaintenanceRelated = $true
                $entryEvent.EventCategory = "Maintenance"
            }
            # Context-dependent
            "Video Idle Timeout" {
                if ($entryEvent.PowerSource -eq "Battery") {
                    # Timeout on battery = human should have plugged in
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Display Management"
                } else {
                    # Timeout on AC = system configuration issue
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "Display Management"
                }
            }
            "MonitorOff|MonitorOn" {
                $entryEvent.IsSystemAction = $true
                $entryEvent.EventCategory = "Display Management"
            }
            "Transition To Sleep" {
                # Complex - depends on what triggered it
                $entryEvent.IsSystemAction = $true
                $entryEvent.EventCategory = "Power State Change"
            }
            "Restricted Standby" {
                # Battery drain management - human should maintain power
                $entryEvent.IsHumanAction = $true
                $entryEvent.EventCategory = "Battery Management"
            }
            default {
                $entryEvent.EventCategory = "Other"
            }
        }
        
        $allEvents += $entryEvent
    }
    
    # Extract Exit Event
    if ($scenario.ExitEvent -and $scenario.ExitEvent -ne "" -and $scenario.ExitEvent -ne "----") {
        $exitEvent = [PSCustomObject]@{
            EventID = $eventId++
            ScenarioID = $scenario.ID
            Computer = $scenario.Computer
            EventTime = $scenario.EndTime
            EventType = "Exit"
            EventName = $scenario.ExitEvent
            ScenarioType = $scenario.ScenarioType
            ScenarioTypeName = $scenario.ScenarioTypeName
            PowerSource = $scenario.PowerSource
            BatteryPct = $scenario.BatteryPctExit
            NextScenarioID = $scenario.NextID
            PrevScenarioID = $scenario.PreviousID
            FileName = $scenario.FileName
            
            # Context for causality analysis
            IsHumanAction = $false
            IsSystemAction = $false
            IsPowerChange = $false
            IsMaintenanceRelated = $false
            EventCategory = ""
        }
        
        # Apply same categorization rules
        switch -Regex ($exitEvent.EventName) {
            # Clear HUMAN actions
            "Lid|Power Button|Input Mouse|Input Touchpad" {
                $exitEvent.IsHumanAction = $true
                $exitEvent.EventCategory = "Human Input"
            }
            "Power Source Changed|SwitchToAC|SwitchToDC" {
                $exitEvent.IsHumanAction = $true
                $exitEvent.IsPowerChange = $true
                $exitEvent.EventCategory = "Power Change"
            }
            # Battery-related events
            "Hibernate from Sleep.*Battery|Reserve Battery|Standby Battery|Battery Drain" {
                $exitEvent.IsHumanAction = $true
                $exitEvent.EventCategory = "Battery Management"
            }
            "Hibernate, or Shutdown" {
                if ($exitEvent.PowerSource -eq "Battery") {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.EventCategory = "Power State Change"
                } else {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.EventCategory = "Power State Change"
                }
            }
            # Clear SYSTEM actions
            "Application API|Kernel API" {
                $exitEvent.IsSystemAction = $true
                $exitEvent.EventCategory = "System Operations"
            }
            "Maintenance Scheduler|Windows Update" {
                $exitEvent.IsSystemAction = $true
                $exitEvent.IsMaintenanceRelated = $true
                $exitEvent.EventCategory = "Maintenance"
            }
            # Context-dependent
            "Video Idle Timeout" {
                if ($exitEvent.PowerSource -eq "Battery") {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.EventCategory = "Display Management"
                } else {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.EventCategory = "Display Management"
                }
            }
            "MonitorOff|MonitorOn" {
                $exitEvent.IsSystemAction = $true
                $exitEvent.EventCategory = "Display Management"
            }
            "Transition To Sleep" {
                $exitEvent.IsSystemAction = $true
                $exitEvent.EventCategory = "Power State Change"
            }
            "Restricted Standby" {
                $exitEvent.IsHumanAction = $true
                $exitEvent.EventCategory = "Battery Management"
            }
            default {
                $exitEvent.EventCategory = "Other"
            }
        }
        
        $allEvents += $exitEvent
    }
}

# Sort events by time for each computer
$sortedEvents = $allEvents | Sort-Object Computer, { [datetime]::Parse($_.EventTime) }

Write-Host "Extracted $($allEvents.Count) events from $($scenarios.Count) scenarios" -ForegroundColor Green

# Export full timeline
$sortedEvents | Export-Csv -Path $EventTimelineFile -NoTypeInformation
Write-Host "Event timeline exported to: $EventTimelineFile" -ForegroundColor White

# Create event summary for analysis
Write-Host "`nCreating Event Summary..." -ForegroundColor Yellow

$eventSummary = $sortedEvents | Group-Object EventName | ForEach-Object {
    $events = $_.Group
    $humanCount = ($events | Where-Object IsHumanAction).Count
    $systemCount = ($events | Where-Object IsSystemAction).Count
    
    [PSCustomObject]@{
        EventName = $_.Name
        TotalOccurrences = $events.Count
        AsEntry = ($events | Where-Object EventType -eq "Entry").Count
        AsExit = ($events | Where-Object EventType -eq "Exit").Count
        HumanActionCount = $humanCount
        SystemActionCount = $systemCount
        Category = $events[0].EventCategory
        PowerChangeRelated = ($events | Where-Object IsPowerChange).Count
        MaintenanceRelated = ($events | Where-Object IsMaintenanceRelated).Count
        Computers = ($events | Group-Object Computer | ForEach-Object { $_.Name }) -join ", "
    }
} | Sort-Object TotalOccurrences -Descending

$eventSummary | Export-Csv -Path $EventSummaryFile -NoTypeInformation
Write-Host "Event summary exported to: $EventSummaryFile" -ForegroundColor White

# Display summary statistics
Write-Host "`n=== EVENT EXTRACTION SUMMARY ===" -ForegroundColor Green
Write-Host "Total Events: $($allEvents.Count)" -ForegroundColor White
Write-Host "Unique Event Types: $($eventSummary.Count)" -ForegroundColor White
Write-Host "Human Actions: $(($allEvents | Where-Object IsHumanAction).Count)" -ForegroundColor Red
Write-Host "System Actions: $(($allEvents | Where-Object IsSystemAction).Count)" -ForegroundColor Blue

# Show top events by category
Write-Host "`n=== TOP EVENTS BY CATEGORY ===" -ForegroundColor Yellow

$categories = $allEvents | Group-Object EventCategory | Sort-Object Count -Descending
foreach ($category in $categories) {
    Write-Host "`n$($category.Name): $($category.Count) events" -ForegroundColor Cyan
    $topInCategory = $category.Group | Group-Object EventName | Sort-Object Count -Descending | Select-Object -First 3
    foreach ($event in $topInCategory) {
        Write-Host "  - $($event.Name): $($event.Count)" -ForegroundColor White
    }
}

# Identify rapid event sequences (events within 10 seconds)
Write-Host "`n=== RAPID EVENT SEQUENCES ===" -ForegroundColor Yellow

$rapidSequences = @()
for ($i = 1; $i -lt $sortedEvents.Count; $i++) {
    $prev = $sortedEvents[$i-1]
    $curr = $sortedEvents[$i]
    
    if ($prev.Computer -eq $curr.Computer) {
        $timeDiff = ([datetime]::Parse($curr.EventTime) - [datetime]::Parse($prev.EventTime)).TotalSeconds
        
        if ($timeDiff -ge 0 -and $timeDiff -le 10) {
            $rapidSequences += [PSCustomObject]@{
                Computer = $curr.Computer
                Time1 = $prev.EventTime
                Event1 = "$($prev.EventName) ($($prev.EventType))"
                Time2 = $curr.EventTime
                Event2 = "$($curr.EventName) ($($curr.EventType))"
                GapSeconds = [math]::Round($timeDiff, 1)
                Category1 = $prev.EventCategory
                Category2 = $curr.EventCategory
            }
        }
    }
}

Write-Host "Found $($rapidSequences.Count) rapid sequences (≤10 seconds apart)" -ForegroundColor White

# Show some examples of rapid sequences
$rapidExamples = $rapidSequences | Select-Object -First 5
foreach ($seq in $rapidExamples) {
    Write-Host "`n  $($seq.Computer) at $($seq.Time1):" -ForegroundColor Yellow
    Write-Host "    $($seq.Event1) → $($seq.Event2)" -ForegroundColor White
    Write-Host "    Gap: $($seq.GapSeconds)s | Categories: $($seq.Category1) → $($seq.Category2)" -ForegroundColor Gray
}

Write-Host "`nUse the event timeline for:" -ForegroundColor Green
Write-Host "- Tracing true event sequences without scenario overlap confusion" -ForegroundColor White
Write-Host "- Understanding rapid-fire event chains" -ForegroundColor White
Write-Host "- Identifying root cause events that trigger cascades" -ForegroundColor White 