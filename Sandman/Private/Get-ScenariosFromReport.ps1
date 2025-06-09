function Get-ScenariosFromReport {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory=$true)]
        [string]$ReportPath
    )

    if (-not (Test-Path $ReportPath)) {
        throw "Sleep Study report not found at: $ReportPath"
    }

    # Use HtmlAgilityPack to parse the document
    $doc = New-Object HtmlAgilityPack.HtmlDocument
    $doc.Load($ReportPath)
    
    # Find the script tag containing the data
    $scriptNode = $doc.DocumentNode.SelectSingleNode("//script[contains(., 'LocalSprData')]")
    if (-null -eq $scriptNode) {
        throw "Could not find the LocalSprData script node in the report. The report format may have changed."
    }
    
    # Extract the JSON part from the JavaScript
    $jsonRegex = [regex]'(?s)var LocalSprData = (\{.*?\});'
    $match = $jsonRegex.Match($scriptNode.InnerText)
    
    if (-not $match.Success) {
        throw "Could not extract JSON data from the script node. Regex matching failed."
    }
    
    $jsonString = $match.Groups[1].Value
    
    # Convert the JSON to PowerShell objects
    $data = $jsonString | ConvertFrom-Json -Depth 100
    
    # Process the scenarios from the data
    $computerName = $data.SystemInfo.ComputerName
    $scenarios = @()
    $id = 1
    foreach ($s in $data.Scenarios) {
        $scenarios += [PSCustomObject]@{
            ID = $id++
            Computer = $computerName
            ScenarioType = $s.Type
            ScenarioTypeName = $s.Name
            StartTime = Get-Date($s.StartTime) -Format 'yyyy-MM-dd HH:mm:ss'
            EndTime = Get-Date($s.EndTime) -Format 'yyyy-MM-dd HH:mm:ss'
            DurationSec = $s.DurationInSeconds
            PowerSource = $s.AcDcState
            BatteryPctEntry = $s.StartBatteryPercentage
            BatteryPctExit = $s.EndBatteryPercentage
            EntryEvent = $s.EntryReason
            ExitEvent = $s.ExitReason
            PreviousID = if ($id -gt 2) { $id - 2 } else { $null }
            NextID = $id
            FileName = (Split-Path $ReportPath -Leaf)
        }
    }
    
    return $scenarios
} 