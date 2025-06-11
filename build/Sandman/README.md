# Sandman PowerShell Module

A PowerShell module for analyzing Windows Sleep Study reports to determine system availability during maintenance windows.

## Installation

1. Clone this repository to your PowerShell modules directory:
```powershell
git clone https://github.com/yourusername/sandman.git "$env:USERPROFILE\Documents\WindowsPowerShell\Modules\Sandman"
```

2. Import the module:
```powershell
Import-Module Sandman
```

## Functions

### Test-MaintenanceWindow

Analyzes a sleep study file to determine if a system was available for maintenance at a specific time.

```powershell
Test-MaintenanceWindow -SleepStudyFile "path\to\sleep-study.html" -TargetTime (Get-Date) -Computer "COMPUTERNAME"
```

#### Parameters

- `SleepStudyFile` (Required): Path to the Windows Sleep Study HTML file
- `TargetTime` (Required): The time to check for maintenance availability
- `Computer` (Optional): Computer name to analyze (defaults to current computer)
- `ForceAnalysis` (Switch): Show detailed event chain even if maintenance was successful

#### Exit Codes

- `0`: Maintenance was possible
- `1`: Maintenance blocked by human action (e.g., laptop lid closed, running on battery)
- `2`: Maintenance blocked by system action (e.g., sleep, hibernate, other maintenance)
- `3`: Could not determine maintenance status
- `4`: Script error occurred

### Get-EventTimeline

Extracts event timeline data from a Windows Sleep Study HTML file.

```powershell
Get-EventTimeline -SleepStudyFile "path\to\sleep-study.html"
```

#### Parameters

- `SleepStudyFile` (Required): Path to the Windows Sleep Study HTML file

### Trace-EventChain

Traces the chain of events leading up to a target time to identify root causes of system unavailability.

```powershell
Trace-EventChain -TargetTime (Get-Date) -Computer "COMPUTERNAME" -MinutesForward 30
```

#### Parameters

- `TargetTime` (Required): The time to analyze
- `Computer` (Optional): Computer name to analyze (defaults to current computer)
- `MinutesForward` (Optional): Number of minutes to look forward from target time (default: 30)

## Example Usage

```powershell
# Import the module
Import-Module Sandman

# Check if maintenance was possible at a specific time
$result = Test-MaintenanceWindow -SleepStudyFile "C:\SleepStudy\sleep-study.html" -TargetTime "2024-03-20 02:00:00"

# Show detailed analysis
$result = Test-MaintenanceWindow -SleepStudyFile "C:\SleepStudy\sleep-study.html" -TargetTime "2024-03-20 02:00:00" -ForceAnalysis
```

## Output

The module provides detailed output including:

- System state at the target time
- Root cause of any maintenance blocks
- Event chain leading up to the target time
- Power state and lid state information
- Recommendations for resolving issues

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- Windows Sleep Study HTML report file

## License

MIT License

## Sandman Module

This PowerShell module provides tools to analyze Windows Sleep Study reports (`sleepstudy-report.html`). It is designed to help system administrators and IT professionals determine periods of system availability, identify what processes are running during sleep, and diagnose potential issues with system sleep states. This is particularly useful for planning maintenance windows in an RMM environment.

## Features

*   **Sleep Study Analysis**: Parses the HTML sleep study report to extract critical information.
*   **Availability Reporting**: Generates reports on system uptime and sleep intervals. 