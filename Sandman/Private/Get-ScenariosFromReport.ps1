function Get-ScenariosFromReport {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory=$true)]
        [string]$ReportPath
    )

    if (-not (Test-Path -LiteralPath $ReportPath)) {
        throw "Sleep study report not found at: $ReportPath"
    }

    # Use HtmlAgilityPack to parse the document
    $doc = New-Object HtmlAgilityPack.HtmlDocument
    $doc.Load($ReportPath)
    
    # Find the script tag containing the data by iterating through all script nodes
    $scriptNode = $null
    foreach($node in $doc.DocumentNode.SelectNodes("//script")) {
        if ($node.InnerText.Contains("LocalSprData")) {
            $scriptNode = $node
            Write-Verbose "Found script node containing 'LocalSprData'."
            break
        }
    }

    if ($scriptNode -eq $null) {
        Write-Verbose "No LocalSprData found. Attempting to parse HTML table format..."
        return Get-ScenariosFromHtmlTable -doc $doc
    }

    # Extract the JavaScript data more carefully
    $scriptContent = $scriptNode.InnerText
    $varStart = $scriptContent.IndexOf("var LocalSprData = ")
    if ($varStart -eq -1) {
        throw "Could not find 'var LocalSprData =' in script content."
    }

    $jsonStart = $scriptContent.IndexOf("{", $varStart)
    if ($jsonStart -eq -1) {
        throw "Could not find opening brace for JSON data."
    }

    # Find the matching closing brace by counting braces
    $braceCount = 0
    $jsonEnd = $jsonStart
    for ($i = $jsonStart; $i -lt $scriptContent.Length; $i++) {
        $char = $scriptContent[$i]
        if ($char -eq '{') {
            $braceCount++
        } elseif ($char -eq '}') {
            $braceCount--
            if ($braceCount -eq 0) {
                $jsonEnd = $i + 1
                break
            }
        }
    }

    if ($braceCount -ne 0) {
        throw "Could not find matching closing brace for JSON data."
    }

    $jsonString = $scriptContent.Substring($jsonStart, $jsonEnd - $jsonStart)
    
    Write-Verbose "Attempting to parse JSON data..."
    Write-Verbose "JSON string length: $($jsonString.Length) characters"

    try {
        $data = $jsonString | ConvertFrom-Json
    }
    catch {
        Write-Verbose "JSON parsing failed. First 200 chars: $($jsonString.Substring(0, [Math]::Min(200, $jsonString.Length)))"
        Write-Verbose "Last 200 chars: $($jsonString.Substring([Math]::Max(0, $jsonString.Length - 200)))"
        throw "Failed to parse JSON data from script node: $($_.Exception.Message)"
    }

    # Extract the data we need for analysis
    Write-Verbose "Successfully parsed JSON data."
    Write-Verbose "Available top-level properties in parsed data:"
    $data | Get-Member -MemberType Properties | ForEach-Object { Write-Verbose "  - $($_.Name)" }
    
    # Check for different possible session data structures
    $sessionsData = $null
    if ($data.Sessions) {
        $sessionsData = $data.Sessions
        Write-Verbose "Found Sessions property with $($sessionsData.Count) items"
    } elseif ($data.PSObject.Properties.Name -contains "Sessions") {
        $sessionsData = $data.Sessions
        Write-Verbose "Found Sessions property (PSObject check) with $($sessionsData.Count) items"
    } else {
        # Look for any property that might contain session-like data
        foreach ($prop in $data.PSObject.Properties) {
            if ($prop.Value -is [Array] -and $prop.Value.Count -gt 0) {
                $firstItem = $prop.Value[0]
                if ($firstItem.PSObject.Properties.Name -contains "SessionId" -or 
                    $firstItem.PSObject.Properties.Name -contains "Type" -or
                    $firstItem.PSObject.Properties.Name -contains "EntryTimestamp") {
                    $sessionsData = $prop.Value
                    Write-Verbose "Found session-like data in property '$($prop.Name)' with $($sessionsData.Count) items"
                    break
                }
            }
        }
    }

    if (-not $sessionsData) {
        Write-Verbose "Could not find Sessions data. Available properties and their types:"
        foreach ($prop in $data.PSObject.Properties) {
            $valueType = if ($prop.Value -eq $null) { "null" } else { $prop.Value.GetType().Name }
            $count = if ($prop.Value -is [Array]) { " (Count: $($prop.Value.Count))" } else { "" }
            Write-Verbose "  - $($prop.Name): $valueType$count"
        }
        throw "No Sessions found in the parsed data."
    }

    # Convert scenario instances to scenario objects
    $scenarios = @()
    $computer = $data.SystemInformation.ComputerName
    
    Write-Verbose "Found $($data.ScenarioInstances.Count) sessions in the report for computer: $computer"
    
    # First, create initial scenario objects with entry times
    $tempScenarios = @()
    foreach ($session in $data.ScenarioInstances) {
        $entryTime = [datetime]::Parse($session.EntryTimestamp)
        $entryTimeLocal = [datetime]::Parse($session.EntryTimestampLocal)
        
        $tempScenarios += [PSCustomObject]@{
            SessionId = $session.SessionId
            Type = $session.Type
            EntryTimestamp = $entryTime
            EntryTimestampLocal = $entryTimeLocal
            EnterReason = $session.EnterReason
            ExitReason = $session.ExitReason
            OnAc = $session.OnAc
            Computer = $computer
            OriginalExitTimestamp = if ($session.ExitTimestamp) { [datetime]::Parse($session.ExitTimestamp) } else { $null }
            OriginalExitTimestampLocal = if ($session.ExitTimestampLocal) { [datetime]::Parse($session.ExitTimestampLocal) } else { $null }
        }
    }
    
    # Sort by entry time to establish chronological order
    $tempScenarios = $tempScenarios | Sort-Object EntryTimestamp
    
    # Now calculate proper end times based on next scenario start times
    for ($i = 0; $i -lt $tempScenarios.Count; $i++) {
        $currentScenario = $tempScenarios[$i]
        
        # Calculate end time as the start time of the next scenario (if exists)
        if ($i + 1 -lt $tempScenarios.Count) {
            $nextScenario = $tempScenarios[$i + 1]
            $exitTime = $nextScenario.EntryTimestamp
            $exitTimeLocal = $nextScenario.EntryTimestampLocal
        } else {
            # Last scenario - use original exit time if available, otherwise ongoing
            $exitTime = $currentScenario.OriginalExitTimestamp
            $exitTimeLocal = $currentScenario.OriginalExitTimestampLocal
        }
        
        $scenarios += [PSCustomObject]@{
            SessionId = $currentScenario.SessionId
            Type = $currentScenario.Type
            EntryTimestamp = $currentScenario.EntryTimestamp
            EntryTimestampLocal = $currentScenario.EntryTimestampLocal
            ExitTimestamp = $exitTime
            ExitTimestampLocal = $exitTimeLocal
            EnterReason = $currentScenario.EnterReason
            ExitReason = $currentScenario.ExitReason
            OnAc = $currentScenario.OnAc
            Computer = $currentScenario.Computer
        }
    }
    
    Write-Verbose "Converted $($scenarios.Count) sessions to scenario objects."
    return $scenarios
}

function Get-ScenariosFromHtmlTable {
    param(
        [Parameter(Mandatory=$true)]
        [HtmlAgilityPack.HtmlDocument]$doc
    )
    
    Write-Verbose "Parsing HTML table format for session data..."
    
    # Find the summary table
    $summaryTable = $doc.DocumentNode.SelectSingleNode("//table[@id='summary-table']")
    if (-not $summaryTable) {
        throw "Could not find summary table with id 'summary-table' in HTML document."
    }
    
    # Get computer name from system information section
    $computerNameNode = $doc.DocumentNode.SelectSingleNode("//td[contains(text(), 'COMPUTER NAME')]/following-sibling::td")
    $computer = if ($computerNameNode) { $computerNameNode.InnerText.Trim() } else { "Unknown" }
    
    Write-Verbose "Found HTML table with computer: $computer"
    
    # Get all data rows (skip header)
    $rows = $summaryTable.SelectNodes(".//tr[position()>1]")
    if (-not $rows) {
        throw "No data rows found in summary table."
    }
    
    Write-Verbose "Found $($rows.Count) table rows to process"
    
    # Parse each row into scenario objects
    $tempScenarios = @()
    foreach ($row in $rows) {
        $cells = $row.SelectNodes(".//td")
        if ($cells.Count -lt 4) { continue }
        
        # Extract data from table cells
        $sessionId = $cells[0].SelectSingleNode(".//a")?.InnerText?.Trim()
        if (-not $sessionId) { continue }
        
        # Parse date and time from dateTime cell
        $dateTimeCell = $cells[1]
        $dateSpan = $dateTimeCell.SelectSingleNode(".//span[@class='date']")?.InnerText?.Trim()
        $timeSpan = $dateTimeCell.SelectSingleNode(".//span[@class='time']")?.InnerText?.Trim()
        
        if (-not $timeSpan) { continue }
        
        # Combine date and time
        $dateTimeStr = if ($dateSpan -and $dateSpan -ne "" -and $dateSpan -ne " ") {
            "$dateSpan $timeSpan"
        } else {
            # Use previous date if date is empty (same day continuation)
            if ($tempScenarios.Count -gt 0) {
                $prevDate = $tempScenarios[-1].EntryTimestampLocal.ToString("yyyy-MM-dd")
                "$prevDate $timeSpan"
            } else {
                "2025-01-01 $timeSpan"  # Fallback
            }
        }
        
        try {
            $entryTime = [datetime]::Parse($dateTimeStr)
        } catch {
            Write-Verbose "Could not parse datetime: $dateTimeStr"
            continue
        }
        
        # Duration from hms cell  
        $duration = $cells[2].InnerText.Trim()
        
        # State from state cell
        $state = $cells[3].InnerText.Trim()
        
        # Convert state name to scenario type
        $scenarioType = switch -Regex ($state) {
            "Active" { 0; break }
            "Screen Off" { 1; break }
            "Sleep" { 2; break }
            "Hibernate" { 5; break }
            "Shutdown.*Hybrid" { 6; break }
            "Shutdown" { 6; break }
            "Abnormal Shutdown" { 7; break }
            "Bugcheck" { 7; break }
            default { 0; break }
        }
        
        # Determine power source (assume AC for most states)
        $onAc = $state -notmatch "Battery"
        
        $tempScenarios += [PSCustomObject]@{
            SessionId = [int]$sessionId
            Type = $scenarioType
            EntryTimestampLocal = $entryTime
            EnterReason = $state
            ExitReason = "----"
            OnAc = $onAc
            Computer = $computer
            Duration = $duration
        }
    }
    
    if ($tempScenarios.Count -eq 0) {
        throw "No valid scenarios found in HTML table."
    }
    
    Write-Verbose "Parsed $($tempScenarios.Count) scenarios from HTML table"
    
    # Sort by entry time to establish chronological order
    $tempScenarios = $tempScenarios | Sort-Object EntryTimestampLocal
    
    # Calculate proper end times based on next scenario start times (same logic as JSON version)
    $scenarios = @()
    for ($i = 0; $i -lt $tempScenarios.Count; $i++) {
        $currentScenario = $tempScenarios[$i]
        
        # Calculate end time as the start time of the next scenario (if exists)
        if ($i + 1 -lt $tempScenarios.Count) {
            $nextScenario = $tempScenarios[$i + 1]
            $exitTimeLocal = $nextScenario.EntryTimestampLocal
        } else {
            # Last scenario - ongoing
            $exitTimeLocal = $null
        }
        
        # Convert local time to UTC (assuming same offset as other reports)
        $entryTimeUtc = $currentScenario.EntryTimestampLocal.AddHours(7)  # Convert from GMT-7 to UTC
        $exitTimeUtc = if ($exitTimeLocal) { $exitTimeLocal.AddHours(7) } else { $null }
        
        $scenarios += [PSCustomObject]@{
            SessionId = $currentScenario.SessionId
            Type = $currentScenario.Type
            EntryTimestamp = $entryTimeUtc
            EntryTimestampLocal = $currentScenario.EntryTimestampLocal
            ExitTimestamp = $exitTimeUtc
            ExitTimestampLocal = $exitTimeLocal
            EnterReason = $currentScenario.EnterReason
            ExitReason = $currentScenario.ExitReason
            OnAc = $currentScenario.OnAc
            Computer = $currentScenario.Computer
        }
    }
    
    Write-Verbose "Converted $($scenarios.Count) sessions to scenario objects using HTML table format."
    return $scenarios
} 