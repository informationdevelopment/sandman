function Trace-EventChain {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [array]$Events,

        [Parameter(Mandatory=$true)]
        [datetime]$TargetTime,
        
        [Parameter(Mandatory=$true)]
        [string]$Computer,

        [int]$MinutesForward = 30
    )

    $result = [PSCustomObject]@{
        Computer = $Computer
        TargetTime = $TargetTime
        RootCauseFound = $false
        RootCauseType = "Unknown"
        RootCauseReason = "Not determined"
        RootCauseEvent = $null
        RootCauseTime = $null
        PowerStateAtRoot = "Unknown"
        EventChain = @()
    }

    # Get ALL events for the computer up to and slightly after target time
    $endTime = $TargetTime.AddMinutes($MinutesForward)

    $allComputerEvents = $Events | Where-Object {
        $_.Computer -eq $Computer
    } | Sort-Object { [datetime]::Parse($_.EventTime) }

    # Filter to events before end time
    $relevantEvents = $allComputerEvents | Where-Object {
        [datetime]::Parse($_.EventTime) -le $endTime
    }

    if ($relevantEvents.Count -eq 0) {
        # Return a result indicating no events were found
        return $result
    }

    # CRITICAL FIX: Check if system is in an unavailable state at target time
    # Look at the scenarios to determine system state at target time
    Write-Verbose "Checking system state at target time: $TargetTime"
    
    $scenariosAtTargetTime = @()
    
    # Group events by scenario to reconstruct scenario timeline
    $scenarioGroups = $relevantEvents | Group-Object ScenarioID
    
    Write-Verbose "Found $($scenarioGroups.Count) scenario groups from events"
    
    foreach ($group in $scenarioGroups) {
        if (-not $group.Name -or $group.Name -eq "") { continue }
        
        $scenarioEvents = $group.Group | Sort-Object { [datetime]::Parse($_.EventTime) }
        $startEvent = $scenarioEvents | Where-Object { $_.EventType -eq "Entry" } | Select-Object -First 1
        $endEvent = $scenarioEvents | Where-Object { $_.EventType -eq "Exit" } | Select-Object -First 1
        
        if ($startEvent -and $endEvent) {
            $startTime = [datetime]::Parse($startEvent.EventTime)
            $endTime = [datetime]::Parse($endEvent.EventTime)
            
            Write-Verbose "Scenario $($group.Name): $startTime to $endTime (Type: $($startEvent.ScenarioType))"
            
            # Check if target time falls within this scenario
            if ($TargetTime -ge $startTime -and $TargetTime -le $endTime) {
                Write-Verbose "  -> Target time $TargetTime falls within this scenario!"
                
                $scenariosAtTargetTime += [PSCustomObject]@{
                    ScenarioID = $group.Name
                    ScenarioType = $startEvent.ScenarioType
                    ScenarioTypeName = $startEvent.ScenarioTypeName
                    StartTime = $startTime
                    EndTime = $endTime
                    PowerSource = $startEvent.PowerSource
                    EntryEvent = $startEvent.EventName
                    ExitEvent = $endEvent.EventName
                }
            }
        }
        elseif ($startEvent -and -not $endEvent) {
            # Scenario that started but hasn't ended yet
            $startTime = [datetime]::Parse($startEvent.EventTime)
            if ($TargetTime -ge $startTime) {
                Write-Verbose "Scenario $($group.Name): $startTime to [ongoing] (Type: $($startEvent.ScenarioType))"
                Write-Verbose "  -> Target time $TargetTime falls within this ongoing scenario!"
                
                $scenariosAtTargetTime += [PSCustomObject]@{
                    ScenarioID = $group.Name
                    ScenarioType = $startEvent.ScenarioType
                    ScenarioTypeName = $startEvent.ScenarioTypeName
                    StartTime = $startTime
                    EndTime = $null
                    PowerSource = $startEvent.PowerSource
                    EntryEvent = $startEvent.EventName
                    ExitEvent = "Ongoing"
                }
            }
        }
    }
    
    Write-Verbose "Found $($scenariosAtTargetTime.Count) scenarios active at target time"
    foreach ($scenario in $scenariosAtTargetTime) {
        Write-Verbose "  - Scenario $($scenario.ScenarioID): Type $($scenario.ScenarioType), Entry: $($scenario.EntryEvent), Exit: $($scenario.ExitEvent)"
    }
    
    # Check if any active scenario indicates the system is unavailable
    $unavailableStates = @()
    foreach ($scenario in $scenariosAtTargetTime) {
        Write-Verbose "Checking scenario type: $($scenario.ScenarioType)"
        
        # Unavailable states: Type 1 = Screen Off, Type 2 = Sleep, Type 5 = Hibernate  
        if ($scenario.ScenarioType -eq 1) {
            $unavailableStates += "Screen Off"
            Write-Verbose "  -> Found Screen Off state (Type 1)"
        }
        elseif ($scenario.ScenarioType -eq 2) {
            $unavailableStates += "Sleep"
            Write-Verbose "  -> Found Sleep state (Type 2)"
        }
        elseif ($scenario.ScenarioType -eq 5) {
            $unavailableStates += "Hibernate"  
            Write-Verbose "  -> Found Hibernate state (Type 5)"
        }
        # CRITICAL FIX: Type 6 with Application API entry and long duration = Hybrid Shutdown
        elseif ($scenario.ScenarioType -eq 6 -and $scenario.EntryEvent -match "Application API") {
            # Check if this is a long-duration scenario (likely Hybrid Shutdown)
            $startTime = $scenario.StartTime
            $endTime = if ($scenario.EndTime) { $scenario.EndTime } else { Get-Date }
            $duration = $endTime - $startTime
            
            if ($duration.TotalHours -gt 1) {  # Hybrid shutdown is typically long duration
                $unavailableStates += "Hybrid Shutdown"
                Write-Verbose "  -> Found Hybrid Shutdown state (Type 6 + Application API + long duration: $($duration.TotalHours.ToString('F1')) hours)"
            } else {
                Write-Verbose "  -> Found short Type 6 Application API scenario ($($duration.TotalMinutes.ToString('F1')) minutes) - treating as available"
            }
        }
        # Check for other indicators of unavailability
        elseif ($scenario.EntryEvent -match "Hibernate|Transition To Sleep" -or 
                $scenario.ExitEvent -match "Hibernate|Transition To Sleep") {
            $unavailableStates += "Sleep/Hibernate State"
            Write-Verbose "  -> Found Sleep/Hibernate indicators in events"
        }
    }
    
    # If system is in an unavailable state, find the root cause
    if ($unavailableStates.Count -gt 0) {
        Write-Verbose "System is in unavailable state(s): $($unavailableStates -join ', ')"
        
        # Now trace back to find the root cause of why system entered this state
        $eventsBeforeTarget = $relevantEvents | Where-Object {
            [datetime]::Parse($_.EventTime) -le $TargetTime
        } | Sort-Object { [datetime]::Parse($_.EventTime) } -Descending

        # CRITICAL FIX: Find the most recent transition INTO unavailable state
        # Don't trace back beyond periods when system was active (causal breaks)
        $lastAvailableTime = $null
        $unavailableTransitionTime = $null
        
        # Find when the current unavailable period began
        Write-Verbose "Determining when current unavailable period began..."
        foreach ($scenario in $scenariosAtTargetTime) {
            if ($scenario.StartTime) {
                if (-not $unavailableTransitionTime -or $scenario.StartTime -gt $unavailableTransitionTime) {
                    $unavailableTransitionTime = $scenario.StartTime
                    Write-Verbose "  -> Unavailable period started at: $unavailableTransitionTime"
                }
            }
        }
        
        # Find the last time system was in an available state before this unavailable period
        if ($unavailableTransitionTime) {
            $availableScenarios = @()
            foreach ($group in $scenarioGroups) {
                if (-not $group.Name -or $group.Name -eq "") { continue }
                
                $scenarioEvents = $group.Group | Sort-Object { [datetime]::Parse($_.EventTime) }
                $startEvent = $scenarioEvents | Where-Object { $_.EventType -eq "Entry" } | Select-Object -First 1
                $endEvent = $scenarioEvents | Where-Object { $_.EventType -eq "Exit" } | Select-Object -First 1
                
                if ($startEvent) {
                    $startTime = [datetime]::Parse($startEvent.EventTime)
                    $endTime = if ($endEvent) { [datetime]::Parse($endEvent.EventTime) } else { $null }
                    
                    # Available states: Type 6 = Active (but NOT if it's Application API hybrid shutdown), Type 8 = Video, etc.
                    $isAvailable = $false
                    if ($startEvent.ScenarioType -eq 8 -or $startEvent.ScenarioType -eq 0) {
                        $isAvailable = $true
                    }
                    elseif ($startEvent.ScenarioType -eq 6) {
                        # Type 6 is only available if it's NOT a long-duration Application API scenario (hybrid shutdown)
                        if ($startEvent.EventName -match "Application API" -and $endTime) {
                            $duration = $endTime - $startTime
                            if ($duration.TotalHours -le 1) {
                                $isAvailable = $true  # Short Application API = truly active
                                Write-Verbose "    -> Short Type 6 Application API scenario - treating as available"
                            } else {
                                Write-Verbose "    -> Long Type 6 Application API scenario - treating as hybrid shutdown (unavailable)"
                            }
                        } else {
                            $isAvailable = $true  # Other Type 6 scenarios are available
                        }
                    }
                    
                    if ($isAvailable) {
                        # Check if this available period ended before current unavailable period
                        if ($endTime -and $endTime -le $unavailableTransitionTime) {
                            if (-not $lastAvailableTime -or $endTime -gt $lastAvailableTime) {
                                $lastAvailableTime = $endTime
                                Write-Verbose "  -> Found available period ending at: $lastAvailableTime"
                            }
                        }
                    }
                }
            }
        }
        
        # Only consider events after the last available period (respect causal breaks)
        $causallyRelevantEvents = if ($lastAvailableTime) {
            Write-Verbose "  -> CAUSAL BREAK detected: Limiting search to events at/after last available period: $lastAvailableTime"
            $filteredEvents = $eventsBeforeTarget | Where-Object {
                [datetime]::Parse($_.EventTime) -ge $lastAvailableTime
            }
            Write-Verbose "  -> Filtered from $($eventsBeforeTarget.Count) to $($filteredEvents.Count) causally relevant events"
            $filteredEvents
        } else {
            Write-Verbose "  -> No recent available period found, considering all events"
            $eventsBeforeTarget
        }

        $rootCause = $null
        $rootCauseType = "Unknown"
        $rootReason = "System is in $($unavailableStates[0]) state"
        $lastPowerState = "Unknown"
        $foundDirectHumanAction = $false
        $bestCandidateRoot = $null
        $bestCandidateType = "Unknown"
        $bestCandidateReason = "Not determined"
        $eventChain = @()

        # REVISED LOGIC: Distinguish between direct human actions and system consequences
        $directHumanActions = @("Lid", "Power Button")  # Actions that start causal chains
        $humanPowerActions = @("Power Source Changed")  # Direct power management actions
        $systemConsequences = @("Hibernate from Sleep.*Battery", "Reserve Battery", "Standby Battery", "Restricted Standby", "Battery Drain", "Video Idle Timeout", "MonitorOff")
        $systemOperations = @("Application API", "Kernel API", "Boot", "Initialization")

        Write-Verbose "Tracing backward through causally relevant events to find root cause..."

        foreach ($event in $causallyRelevantEvents) {
            $eventTime = [datetime]::Parse($event.EventTime)
            
            # Update power state tracking
            if ($event.PowerSource -ne "Unknown") {
                $lastPowerState = $event.PowerSource
            }
            
            Write-Verbose "  Checking event: $($event.EventTime) - $($event.EventName) (Power: $($event.PowerSource))"
            
            # 1. DIRECT HUMAN ACTIONS - These are always the true root cause
            if ($directHumanActions | Where-Object { $event.EventName -match $_ }) {
                Write-Verbose "    -> Found direct human action: $($event.EventName)"
                $rootCause = $event
                $rootCauseType = "Human"
                $rootReason = "Direct human action ($($event.EventName)) leading to $($unavailableStates[0])"
                $foundDirectHumanAction = $true
                break  # Stop here - this is the true root cause
            }
            
            # 2. HUMAN POWER ACTIONS - Direct user power management
            elseif (($event.EventName -eq "Power Source Changed") -and ($event.EventType -eq "Exit") -and ($event.PowerSource -eq "AC Power")) {
                Write-Verbose "    -> Found power disconnection action"
                $rootCause = $event
                $rootCauseType = "Human"
                $rootReason = "AC power disconnected (unplugged) leading to $($unavailableStates[0])"
                $foundDirectHumanAction = $true
                break  # Stop here - this is the true root cause
            }
            
            # 3. SYSTEM CONSEQUENCES - These are intermediate causes, keep looking
            elseif ($systemConsequences | Where-Object { $event.EventName -match $_ }) {
                Write-Verbose "    -> Found system consequence: $($event.EventName) (continue searching for human action)"
                # Don't stop - this is just a consequence of an earlier human action
                if (-not $bestCandidateRoot) {
                    $bestCandidateRoot = $event
                    $bestCandidateType = "Human"
                    $bestCandidateReason = "System consequence: $($event.EventName) leading to $($unavailableStates[0]) - likely caused by earlier human action"
                }
            }
            
            # 4. CONTEXT-DEPENDENT EVENTS
            elseif ($event.EventName -match "Video Idle Timeout|MonitorOff") {
                Write-Verbose "    -> Found timeout/display event: $($event.EventName)"
                if ($lastPowerState -eq "Battery") {
                    # On battery = human responsibility (should have plugged in)
                    if (-not $bestCandidateRoot) {
                        $bestCandidateRoot = $event
                        $bestCandidateType = "Human"
                        $bestCandidateReason = "Timeout while on battery leading to $($unavailableStates[0]) (AC should have been connected)"
                    }
                } else {
                    # On AC = system configuration issue
                    if (-not $bestCandidateRoot) {
                        $bestCandidateRoot = $event
                        $bestCandidateType = "System"
                        $bestCandidateReason = "Timeout while on AC leading to $($unavailableStates[0]) (incorrect power settings)"
                    }
                }
            }
            
            # 5. HYBRID SHUTDOWN TRANSITIONS - Look for what initiated the hybrid shutdown, not what ended it
            elseif (($event.EventName -match "Unknown") -and ($event.EventType -eq "Exit") -and 
                    ($event.ScenarioType -eq 6)) {
                # This is the end of a hybrid shutdown period - keep looking for what started it
                Write-Verbose "    -> Found end of hybrid shutdown period, continue searching for initiating cause"
                # Don't stop here - the real cause is what started the hybrid shutdown, not what ended it
            }
            
            # 6. SYSTEM OPERATIONS - Application API that initiates hybrid shutdown
            elseif ($systemOperations | Where-Object { $event.EventName -match $_ }) {
                Write-Verbose "    -> Found system operation: $($event.EventName)"
                if (-not $bestCandidateRoot) {
                    $bestCandidateRoot = $event
                    $bestCandidateType = "System"
                    if ($event.EventName -match "Application API") {
                        # Check if this Application API is starting a hybrid shutdown that's still affecting us
                        if ($unavailableStates -contains "Hybrid Shutdown" -or $unavailableStates -contains "Screen Off") {
                            $bestCandidateReason = "Application API-initiated hybrid shutdown causing $($unavailableStates[0]) state"
                        } else {
                            $bestCandidateReason = "Application-initiated action ($($event.EventName)) leading to $($unavailableStates[0])"
                        }
                    } else {
                        $bestCandidateReason = "System operation ($($event.EventName)) leading to $($unavailableStates[0])"
                    }
                }
            }
            
            $eventChain += $event
        }

        # Use the best root cause we found
        if ($foundDirectHumanAction) {
            Write-Verbose "Found direct human action as root cause: $($rootCause.EventName)"
        } elseif ($bestCandidateRoot) {
            Write-Verbose "No direct human action found, using best candidate: $($bestCandidateRoot.EventName)"
            $rootCause = $bestCandidateRoot
            $rootCauseType = $bestCandidateType
            $rootReason = $bestCandidateReason
        }

        $foundRoot = ($rootCause -ne $null)

        # Build the final result object - system is UNAVAILABLE
        $result.RootCauseFound = $foundRoot
        $result.RootCauseType = $rootCauseType
        $result.RootCauseEvent = if ($rootCause) { $rootCause.EventName } else { $null }
        $result.RootCauseTime = if ($rootCause) { [datetime]::Parse($rootCause.EventTime) } else { $null }
        $result.RootCauseReason = $rootReason
        $result.PowerStateAtRoot = if ($rootCause) { $rootCause.PowerSource } else { "Unknown" }
        $result.EventChain = ($eventChain | Sort-Object { [datetime]::Parse($_.EventTime) })
        
        return $result
    }
    
    # If we get here, system appears to be available at target time
    Write-Verbose "System appears to be in available state at target time"
    
    # Original logic for when system is available...
    # (Keep the rest of the original function for cases where system is actually available)
    
    return $result
} 