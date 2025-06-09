function Get-EventTimeline {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$Scenarios
    )

    $allEvents = [System.Collections.Generic.List[psobject]]::new()
    $eventId = 1

    foreach ($scenario in $Scenarios) {
        # Extract Entry Event
        if ($scenario.EntryEvent -and $scenario.EntryEvent -ne "" -and $scenario.EntryEvent -ne "----") {
            $entryEvent = [PSCustomObject]@{
                EventID              = $eventId++
                ScenarioID           = $scenario.ID
                Computer             = $scenario.Computer
                EventTime            = $scenario.StartTime
                EventType            = "Entry"
                EventName            = $scenario.EntryEvent
                ScenarioType         = $scenario.ScenarioType
                ScenarioTypeName     = $scenario.ScenarioTypeName
                PowerSource          = $scenario.PowerSource
                BatteryPct           = $scenario.BatteryPctEntry
                NextScenarioID       = $scenario.NextID
                PrevScenarioID       = $scenario.PreviousID
                FileName             = $scenario.FileName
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
        if ($scenario.ExitEvent -and $scenario.ExitEvent -ne "" -and $scenario.ExitEvent -ne "----") {
            $exitEvent = [PSCustomObject]@{
                EventID              = $eventId++
                ScenarioID           = $scenario.ID
                Computer             = $scenario.Computer
                EventTime            = $scenario.EndTime
                EventType            = "Exit"
                EventName            = $scenario.ExitEvent
                ScenarioType         = $scenario.ScenarioType
                ScenarioTypeName     = $scenario.ScenarioTypeName
                PowerSource          = $scenario.PowerSource
                BatteryPct           = $scenario.BatteryPctExit
                NextScenarioID       = $scenario.NextID
                PrevScenarioID       = $scenario.PreviousID
                FileName             = $scenario.FileName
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
    return $sortedEvents
}