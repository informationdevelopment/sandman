function Get-EventTimeline {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$Scenarios
    )

    Write-Verbose "--- DEBUG: Get-EventTimeline Input ---"
    Write-Verbose "Received $($Scenarios.Count) scenarios"
    
    # Show first few scenarios around our target date
    $targetDate = [datetime]"2025-06-04"
    $relevantScenarios = $Scenarios | Where-Object { 
        $_.EntryTimestampLocal -ge $targetDate.AddDays(-1) -and $_.EntryTimestampLocal -le $targetDate.AddDays(1)
    } | Sort-Object EntryTimestampLocal | Select-Object -First 10
    
    Write-Verbose "Scenarios around target time (June 3-4, 2025):"
    foreach ($s in $relevantScenarios) {
        Write-Verbose "  Scenario Type: $($s.Type), SessionId: $($s.SessionId)"
        Write-Verbose "    Entry: $($s.EntryTimestampLocal) - $($s.EnterReason)"
        Write-Verbose "    Exit:  $($s.ExitTimestampLocal) - $($s.ExitReason)"
        Write-Verbose "    OnAc: $($s.OnAc)"
        Write-Verbose "    ---"
    }
    Write-Verbose "-----------------------------------"

    $allEvents = [System.Collections.Generic.List[psobject]]::new()
    $eventId = 1

    foreach ($scenario in $Scenarios) {
        # Extract Entry Event
        if ($scenario.EnterReason -and $scenario.EnterReason -ne "" -and $scenario.EnterReason -ne "----") {
            $entryEvent = [PSCustomObject]@{
                EventID              = $eventId++
                ScenarioID           = $scenario.SessionId  # Use SessionId instead of ID
                Computer             = $scenario.Computer
                EventTime            = $scenario.EntryTimestampLocal.ToString('yyyy-MM-dd HH:mm:ss')
                EventType            = "Entry"
                EventName            = $scenario.EnterReason
                ScenarioType         = $scenario.Type
                ScenarioTypeName     = $scenario.Type  # Use Type for both
                PowerSource          = if ($scenario.OnAc) { "AC Power" } else { "Battery" }
                BatteryPct           = 0  # We don't have this data easily accessible
                NextScenarioID       = $null
                PrevScenarioID       = $null
                FileName             = ""
                IsHumanAction        = $false
                IsSystemAction       = $false
                IsPowerChange        = $false
                IsMaintenanceRelated = $false
                EventCategory        = ""
            }
            
            switch -Regex ($entryEvent.EventName) {
                "Lid|Power Button|Input Mouse|Input Touchpad" {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Human Input"
                }
                "Power Source Changed" {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.IsPowerChange = $true
                    $entryEvent.EventCategory = "Power Change"
                }
                "Hibernate from Sleep.*Battery|Reserve Battery|Standby Battery" {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Battery Management"
                }
                "Hibernate, or Shutdown" {
                    if ($entryEvent.PowerSource -eq "Battery") { $entryEvent.IsHumanAction = $true } else { $entryEvent.IsSystemAction = $true }
                    $entryEvent.EventCategory = "Power State Change"
                }
                "Application API|Kernel API|Boot|Initialization" {
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "System Operations"
                }
                "Maintenance Scheduler|Windows Update" {
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.IsMaintenanceRelated = $true
                    $entryEvent.EventCategory = "Maintenance"
                }
                "Video Idle Timeout" {
                    if ($entryEvent.PowerSource -eq "Battery") { $entryEvent.IsHumanAction = $true } else { $entryEvent.IsSystemAction = $true }
                    $entryEvent.EventCategory = "Display Management"
                }
                "MonitorOff|MonitorOn" {
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "Display Management"
                }
                "Transition To Sleep" {
                    $entryEvent.IsSystemAction = $true
                    $entryEvent.EventCategory = "Power State Change"
                }
                "Restricted Standby" {
                    $entryEvent.IsHumanAction = $true
                    $entryEvent.EventCategory = "Battery Management"
                }
                default { $entryEvent.EventCategory = "Other" }
            }
            $allEvents.Add($entryEvent)
        }
        
        # Extract Exit Event
        if ($scenario.ExitReason -and $scenario.ExitReason -ne "" -and $scenario.ExitReason -ne "----") {
            $exitEvent = [PSCustomObject]@{
                EventID              = $eventId++
                ScenarioID           = $scenario.SessionId  # Use SessionId instead of ID
                Computer             = $scenario.Computer
                EventTime            = $scenario.ExitTimestampLocal.ToString('yyyy-MM-dd HH:mm:ss')
                EventType            = "Exit"
                EventName            = $scenario.ExitReason
                ScenarioType         = $scenario.Type
                ScenarioTypeName     = $scenario.Type  # Use Type for both
                PowerSource          = if ($scenario.OnAc) { "AC Power" } else { "Battery" }
                BatteryPct           = 0  # We don't have this data easily accessible
                NextScenarioID       = $null
                PrevScenarioID       = $null
                FileName             = ""
                IsHumanAction        = $false
                IsSystemAction       = $false
                IsPowerChange        = $false
                IsMaintenanceRelated = $false
                EventCategory        = ""
            }
            
            switch -Regex ($exitEvent.EventName) {
                "Lid|Power Button|Input Mouse|Input Touchpad" {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.EventCategory = "Human Input"
                }
                "Power Source Changed|SwitchToAC|SwitchToDC" {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.IsPowerChange = $true
                    $exitEvent.EventCategory = "Power Change"
                }
                "Hibernate from Sleep.*Battery|Reserve Battery|Standby Battery|Battery Drain" {
                    $exitEvent.IsHumanAction = $true
                    $exitEvent.EventCategory = "Battery Management"
                }
                "Hibernate, or Shutdown" {
                    if ($exitEvent.PowerSource -eq "Battery") { $exitEvent.IsHumanAction = $true } else { $exitEvent.IsSystemAction = $true }
                    $exitEvent.EventCategory = "Power State Change"
                }
                "Application API|Kernel API" {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.EventCategory = "System Operations"
                }
                "Maintenance Scheduler|Windows Update" {
                    $exitEvent.IsSystemAction = $true
                    $exitEvent.IsMaintenanceRelated = $true
                    $exitEvent.EventCategory = "Maintenance"
                }
                "Video Idle Timeout" {
                    if ($exitEvent.PowerSource -eq "Battery") { $exitEvent.IsHumanAction = $true } else { $exitEvent.IsSystemAction = $true }
                    $exitEvent.EventCategory = "Display Management"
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
                default { $exitEvent.EventCategory = "Other" }
            }
            $allEvents.Add($exitEvent)
        }
    }

    $sortedEvents = $allEvents | Sort-Object Computer, { [datetime]::Parse($_.EventTime) }
    
    Write-Verbose "Created $($sortedEvents.Count) events total"
    Write-Verbose "Sample events around target time:"
    $targetTime = [datetime]"2025-06-04 00:15:00"
    $nearEvents = $sortedEvents | Where-Object { 
        $eventTime = [datetime]::Parse($_.EventTime)
        $eventTime -ge $targetTime.AddHours(-8) -and $eventTime -le $targetTime.AddHours(1)
    } | Sort-Object { [datetime]::Parse($_.EventTime) }
    
    foreach ($event in $nearEvents) {
        Write-Verbose "  $($event.EventTime) - $($event.EventType) - $($event.EventName) (Type: $($event.ScenarioType))"
    }
    
    return $sortedEvents
}