# Windows Sleep Study Analysis Tools

A collection of PowerShell tools for analyzing Windows Sleep Study reports to determine system state and availability at specific points in time.

## Tool Summary

| Tool | Purpose | Primary Use Case |
|------|---------|-----------------|
| `Trace-EventChain.ps1` | Detailed system state analysis | Understanding why a system was unavailable at a specific time |
| `Check-MaintenanceWindow.ps1` | Quick availability check | Determining if a system was available for maintenance at a specific time |
| `Extract-EventTimeline.ps1` | Data extraction | Converting HTML reports to structured timeline data |
| `Quick-ReportSummary.ps1` | Report overview | Getting a quick summary of a Sleep Study report |
| `Parse-JsonData.ps1` | Data parsing | Technical tool for JSON extraction and validation |
| `Test-JsonExtraction.ps1` | Testing | Verifying JSON extraction functionality |
| `Find-DataSource.ps1` | Troubleshooting | Locating and validating report files |

## Analysis Process

The tools use a multi-step process to determine system state:

1. **Data Extraction** (`Extract-EventTimeline.ps1`)
   - Parses the HTML Sleep Study report
   - Extracts events and their details
   - Creates a chronological timeline

2. **Event Analysis** (`Trace-EventChain.ps1`)
   - Takes a target time point
   - Traces backward through the event timeline
   - Identifies key events that affected system state
   - Determines root causes of unavailability

3. **State Determination**
   - Analyzes power state changes
   - Identifies human actions (lid closed, power unplugged)
   - Detects system actions (sleep, hibernate)
   - Provides recommendations for resolution

## Core Tools

### Trace-EventChain.ps1
The primary tool for analyzing system state at a specific point in time. It traces the chain of events leading up to the target time to identify:
- System power state
- Root causes of system unavailability
- Event sequences that led to the current state
- Recommendations for resolving issues

### Check-MaintenanceWindow.ps1
A specialized version of Trace-EventChain that focuses on determining if a system was available for maintenance at a specific time. It provides:
- Clear yes/no determination of maintenance availability
- Root cause analysis if the system was unavailable
- Detailed event chain leading up to the target time
- Exit codes for automated processing

### Extract-EventTimeline.ps1
Extracts and structures event data from Windows Sleep Study HTML reports into a timeline format. This tool:
- Parses the HTML report
- Extracts relevant events and their details
- Creates a structured timeline of system events
- Outputs data in CSV format for further analysis

## Supporting Tools

### Quick-ReportSummary.ps1
Generates a quick summary of a Sleep Study report, showing:
- Total sleep time
- Number of sleep sessions
- Power source changes
- Key system events

### Parse-JsonData.ps1
Utility for parsing and validating JSON data extracted from Sleep Study reports.

### Test-JsonExtraction.ps1
Testing tool for verifying JSON extraction functionality.

### Find-DataSource.ps1
Utility for locating and validating Sleep Study report files.

## Data Files

The following CSV files are used in the analysis process:

- `event-timeline.csv`: Required - Contains the chronological event data used by `Trace-EventChain.ps1`
- `event-summary.csv`: Required - Contains summary statistics used for analysis

## Usage Examples

### Basic System State Analysis
```powershell
.\Trace-EventChain.ps1 -TargetTime "2024-03-20 02:00:00" -Computer "COMPUTERNAME"
```

### Check System Availability
```powershell
.\Check-MaintenanceWindow.ps1 -SleepStudyFile "path\to\sleep-study.html" -TargetTime "2024-03-20 02:00:00"
```

### Extract Event Timeline
```powershell
.\Extract-EventTimeline.ps1 -SleepStudyFile "path\to\sleep-study.html"
```

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- Windows Sleep Study HTML report file
- HtmlAgilityPack (included in the HtmlAgilityPack directory)

## Notes

- All tools are designed to work with Windows Sleep Study HTML reports
- Tools can be used independently or as part of a larger analysis workflow
- Output is provided in both human-readable and machine-processable formats
- Exit codes are provided for automated processing and integration

## Training

For information about training the system with new Sleep Study reports, see [TRAINING.md](TRAINING.md).

## License

MIT License