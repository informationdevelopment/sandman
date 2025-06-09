# Sandman - Windows Sleep Study Analysis System

A sophisticated PowerShell system for analyzing Windows Sleep Study reports to determine system availability for automated maintenance scheduling. The system performs deep causal chain analysis to identify root causes of system unavailability, supporting both JSON-based and HTML table-based report formats.

## 🎯 System Purpose

**Primary Goal**: Determine if a Windows computer was available for maintenance at a specific point in time by analyzing Windows Sleep Study reports.

**Key Capabilities**:
- **Availability Assessment**: Determines if system was online and ready for maintenance at target time
- **Root Cause Analysis**: Identifies why system was unavailable (human actions vs. system issues)
- **Causal Chain Tracing**: Traces events backward through time while respecting causal breaks
- **Multi-Format Support**: Handles both modern JSON-embedded and legacy HTML table report formats
- **Hybrid State Detection**: Recognizes complex states like Application API-initiated hybrid shutdowns
- **Exit Code Integration**: Provides structured exit codes for automated maintenance scheduling systems

## 🏗️ System Architecture

### Core Components Structure

```
sandman/
├── Check-AvailableAtMaintStart.ps1     # Main entry point script
├── Sandman/                            # PowerShell module
│   ├── Sandman.psd1                   # Module manifest
│   ├── Sandman.psm1                   # Module loader
│   ├── Public/                        # Exported functions
│   │   ├── Get-SleepStudyAnalysis.ps1     # Main analysis orchestrator
│   │   ├── Get-SandmanScenarioPattern.ps1 # Pattern recognition
│   │   ├── New-SandmanTrainingDatabase.ps1 # Training data management
│   │   └── New-SandmanEventTimelineFile.ps1 # Timeline export
│   └── Private/                       # Internal functions
│       ├── Get-ScenariosFromReport.ps1    # Data extraction engine
│       ├── Get-EventTimeline.ps1          # Event processing pipeline
│       └── Trace-EventChain.ps1           # Causal analysis engine
├── sample-reports/                    # Test data and examples
├── Run-Test.ps1                      # Testing script
└── Quick-ReportSummary.ps1           # Utility for report overview
```

## 🔍 Core Algorithms

### 1. Data Extraction Algorithm (`Get-ScenariosFromReport.ps1`)

**Purpose**: Extracts structured scenario data from Windows Sleep Study HTML reports, handling multiple report formats.

**Multi-Format Detection**:
- **JSON Format Detection**: Searches for `LocalSprData` JavaScript variable containing JSON data
- **HTML Table Format Detection**: Falls back to parsing HTML table structure when JSON unavailable
- **Automatic Format Selection**: Seamlessly handles both formats without user intervention

**JSON Extraction Process**:
1. **HTML Parsing**: Uses regex to locate JavaScript sections containing sleep study data
2. **JSON Extraction**: Extracts and parses `LocalSprData` variable containing scenario instances
3. **Data Validation**: Validates JSON structure and required fields
4. **Scenario Mapping**: Maps JSON objects to standardized scenario format

**HTML Table Extraction Process**:
1. **Table Detection**: Locates summary tables with session information
2. **Row Processing**: Extracts start time, duration, and state from table rows
3. **Duration Calculation**: Handles various duration formats (H:MM:SS, etc.)
4. **State Normalization**: Maps text-based states to standardized scenario types

**Output**: Standardized scenario objects with consistent schema regardless of input format.

### 2. Event Timeline Algorithm (`Get-EventTimeline.ps1`)

**Purpose**: Transforms scenario data into a chronological event timeline for causal analysis.

**Event Generation Process**:
1. **Scenario Processing**: Iterates through all scenarios from extraction phase
2. **Entry Event Creation**: Generates timeline events for scenario start points
3. **Exit Event Creation**: Generates timeline events for scenario end points
4. **Synthetic Event Handling**: Creates events for scenarios with placeholder reasons (`"----"`)

**Critical Innovation - Synthetic Event Generation**:
```powershell
# Handles scenarios with meaningful duration but missing exit reasons
if ($scenario.ExitReason -eq "----" -and $duration.TotalMinutes -gt 30) {
    $shouldCreateExitEvent = $true
    $exitEventName = "End of Period"  # Synthetic event name
}
```

**Event Classification**:
- **Human Actions**: Lid closure, power button, power disconnection
- **System Actions**: API calls, hibernation, sleep transitions
- **Power Events**: AC/battery transitions, power state changes
- **Maintenance Events**: Windows Update, maintenance scheduler activities

**Timeline Sorting**: Events sorted chronologically by computer and timestamp for causal analysis.

### 3. Causal Chain Analysis Algorithm (`Trace-EventChain.ps1`)

**Purpose**: The heart of the system - determines system availability and traces causal chains to identify root causes.

#### Phase 1: System State Assessment
1. **Target Time Analysis**: Determines what scenarios were active at the target time
2. **Availability Classification**: Categorizes system states as available or unavailable
3. **State Detection Logic**:
   ```powershell
   # Unavailable states
   Type 1 = Screen Off
   Type 2 = Sleep  
   Type 5 = Hibernate
   Type 6 + Application API + Long Duration = Hybrid Shutdown
   ```

#### Phase 2: Causal Break Detection
**Critical Innovation**: Prevents attribution of distant causes when intervening activity breaks causation.

1. **Unavailable Period Identification**: Finds when current unavailable period began
2. **Available Period Search**: Locates most recent available period before unavailability  
3. **Causal Boundary Establishment**: Sets search boundary to respect causal breaks

**Example**:
```
June 2 9:32 AM  - Lid closure → Sleep
June 2 9:32 AM  - Brief transition
June 2 12:38 PM - 3-hour Active period ← CAUSAL BREAK
June 2 12:38 PM - Application API → Hybrid Shutdown
June 6 12:45 PM - Target time (Screen Off)

Result: Application API is root cause (not lid closure)
```

#### Phase 3: Root Cause Prioritization
**Hierarchical Causal Logic**:
1. **Direct Human Actions** (Highest Priority): Lid, Power Button
2. **Human Power Actions**: AC disconnection, battery removal  
3. **System Consequences**: Battery drain, timeouts (continue searching)
4. **Hybrid Shutdown Detection**: Application API-initiated shutdowns
5. **System Operations** (Lowest Priority): API calls, kernel operations

**Hybrid Shutdown Special Handling**:
- Recognizes Application API as initiating cause of long-term unavailability
- Continues through state transitions to find original cause
- Prevents "end of shutdown" from being identified as root cause

## 🔄 Data Flow Pipeline

### Complete Processing Pipeline

```mermaid
graph TD
    A[Windows Sleep Study HTML Report] --> B[Get-ScenariosFromReport]
    B --> C{Format Detection}
    C -->|JSON Found| D[JSON Extraction]
    C -->|No JSON| E[HTML Table Parsing]
    D --> F[Standardized Scenarios]
    E --> F
    F --> G[Get-EventTimeline]
    G --> H[Event Generation]
    H --> I[Synthetic Event Creation]
    I --> J[Chronological Timeline]
    J --> K[Trace-EventChain]
    K --> L[System State Assessment]
    L --> M{Available?}
    M -->|Yes| N[Available Result]
    M -->|No| O[Causal Break Detection]
    O --> P[Root Cause Analysis]
    P --> Q[Hierarchical Cause Classification]
    Q --> R[Final Analysis Result]
```

### Data Transformation Examples

**Input** (HTML Report):
```html
<script>
var LocalSprData = {"ScenarioInstances": [
  {"EntryTimestamp": "2025-06-02T16:32:14Z", 
   "ExitReason": "----", 
   "Duration": 11163540652}
]}
</script>
```

**Intermediate** (Scenario Object):
```powershell
@{
    SessionId = 3
    Type = 0
    EntryTimestampLocal = [datetime]"2025-06-02 09:32:14"
    ExitTimestampLocal = [datetime]"2025-06-02 12:38:18" 
    EnterReason = "----"
    ExitReason = "----"
    Duration = [timespan]"03:06:03"
}
```

**Output** (Timeline Events):
```powershell
@{
    EventID = 4
    EventTime = "2025-06-02 09:32:14"
    EventType = "Entry" 
    EventName = "Start of Period"  # Synthetic event
    ScenarioType = 0
    EventCategory = "Period Transition"
}
```

## 📚 Component Documentation

### Entry Point Script

#### `Check-AvailableAtMaintStart.ps1`
**Purpose**: Main command-line interface for system availability analysis.

**Parameters**:
- `SleepStudyFile`: Path to Windows Sleep Study HTML report
- `TargetTime`: DateTime to check for availability (maintenance window start)

**Exit Codes**:
- `0`: System available for maintenance
- `1`: System unavailable due to human cause (lid closed, power unplugged)
- `2`: System unavailable due to system cause (automatic sleep, API shutdown)
- `3`: Analysis indeterminate (insufficient data)

**Usage**:
```powershell
.\Check-AvailableAtMaintStart.ps1 -SleepStudyFile "report.html" -TargetTime "2025-06-04 00:15:00"
```

### Public Module Functions

#### `Get-SleepStudyAnalysis.ps1`
**Purpose**: Core orchestration function that coordinates the entire analysis pipeline.

**Process Flow**:
1. Validates input parameters and file accessibility
2. Calls extraction pipeline (`Get-ScenariosFromReport`)
3. Validates report coverage for target time
4. Processes event timeline (`Get-EventTimeline`) 
5. Performs causal analysis (`Trace-EventChain`)
6. Returns structured analysis result

**Return Object**:
```powershell
@{
    Computer = "191LAP"
    TargetTime = "6/6/2025 12:45:00 PM"
    RootCauseFound = $true
    RootCauseType = "System"
    RootCauseReason = "Application API-initiated hybrid shutdown causing Screen Off state"
    RootCauseEvent = "Application API"
    RootCauseTime = "6/2/2025 12:38:18 PM"
    IsAvailable = $false
    EventChain = @(...)  # Detailed event sequence
}
```

#### `Get-SandmanScenarioPattern.ps1`
**Purpose**: Pattern recognition for identifying common scenario sequences and system behaviors.

#### `New-SandmanTrainingDatabase.ps1`
**Purpose**: Creates training databases from sleep study reports for system learning and validation.

#### `New-SandmanEventTimelineFile.ps1`
**Purpose**: Exports event timeline data to external formats for analysis and reporting.

### Private Engine Functions

#### `Get-ScenariosFromReport.ps1` (Data Extraction Engine)
**Core Capabilities**:
- **Format Detection**: Automatically detects JSON vs. HTML table formats
- **JSON Processing**: Extracts data from JavaScript `LocalSprData` variables  
- **HTML Parsing**: Processes summary tables in legacy report formats
- **Data Normalization**: Converts various formats to consistent scenario objects
- **Error Handling**: Robust parsing with fallback mechanisms
- **Computer Name Detection**: Extracts system identifier from report metadata

**Technical Implementation**:
```powershell
# JSON format detection and extraction
if ($htmlContent -match 'LocalSprData\s*=\s*(\{.*?\});') {
    $jsonString = $matches[1]
    $parsedData = $jsonString | ConvertFrom-Json
    # Process ScenarioInstances array
}
```

#### `Get-EventTimeline.ps1` (Event Processing Pipeline)
**Core Capabilities**:
- **Event Synthesis**: Creates timeline events from scenario boundaries
- **Synthetic Event Generation**: Handles missing event data with intelligent defaults
- **Event Classification**: Categorizes events by type and human/system attribution
- **Timeline Construction**: Builds chronologically ordered event sequence
- **Power State Tracking**: Maintains power source context throughout timeline

**Synthetic Event Innovation**:
```powershell
# Critical fix for scenarios with placeholder exit reasons
if ($scenario.ExitReason -eq "----" -and $duration.TotalMinutes -gt 30) {
    $shouldCreateExitEvent = $true
    $exitEventName = "End of Period"
    Write-Verbose "Creating synthetic exit event for $($duration.TotalHours) hour duration"
}
```

#### `Trace-EventChain.ps1` (Causal Analysis Engine)
**Core Capabilities**:
- **State Assessment**: Determines system availability at target time
- **Causal Tracing**: Follows event chains backward through time
- **Causal Break Recognition**: Respects activity periods that break historical causation
- **Root Cause Classification**: Hierarchical prioritization of causal factors
- **Hybrid Shutdown Detection**: Specialized logic for Application API-initiated shutdowns

**Causal Break Algorithm**:
```powershell
# Find last available period before current unavailable period
foreach ($scenario in $availableScenarios) {
    if ($endTime -and $endTime -le $unavailableTransitionTime) {
        $lastAvailableTime = $endTime  # Causal break boundary
    }
}

# Only consider events after causal break
$causallyRelevantEvents = $eventsBeforeTarget | Where-Object {
    [datetime]::Parse($_.EventTime) -ge $lastAvailableTime
}
```

### Utility Components

#### `Quick-ReportSummary.ps1`
**Purpose**: Provides rapid overview of sleep study reports without full analysis.

**Output**: High-level statistics about sleep patterns, power events, and system activity.

#### `Run-Test.ps1`
**Purpose**: Automated testing script for validating system functionality across sample reports.

**Current Status**: ✅ **Still Needed** - Useful for regression testing and validation.

**Recommended Update**: Remove outdated comment about 046LAP format support (now fully supported).

## 🚀 Usage Examples

### Basic Availability Check
```powershell
# Check if system was available at midnight maintenance window
.\Check-AvailableAtMaintStart.ps1 -SleepStudyFile "report.html" -TargetTime "2025-06-04 00:00:00"
```

### Verbose Analysis with Root Cause
```powershell
# Get detailed analysis with causal chain information
.\Check-AvailableAtMaintStart.ps1 -SleepStudyFile "report.html" -TargetTime "2025-06-04 00:00:00" -Verbose
```

### Batch Processing Multiple Reports
```powershell
# Analyze multiple systems for maintenance window
$reports = Get-ChildItem -Path "C:\Reports" -Filter "*.html"
foreach ($report in $reports) {
    $result = .\Check-AvailableAtMaintStart.ps1 -SleepStudyFile $report.FullName -TargetTime "2025-06-04 00:00:00"
    Write-Host "$($report.BaseName): Exit Code $LASTEXITCODE"
}
```

### Integration with Maintenance Systems
```powershell
# Integration example for automated maintenance scheduling
$exitCode = .\Check-AvailableAtMaintStart.ps1 -SleepStudyFile $report -TargetTime $maintenanceTime
switch ($exitCode) {
    0 { Start-MaintenanceTask }           # Available
    1 { Schedule-UserNotification }       # Human cause
    2 { Check-SystemConfiguration }       # System cause  
    3 { Request-ManualAnalysis }          # Indeterminate
}
```

## 🧪 Technical Implementation Details

### Causal Chain Logic Principles

1. **Temporal Ordering**: Events must precede effects they cause
2. **Causal Continuity**: Intervening activity can break historical causation  
3. **Hierarchical Attribution**: Human actions take precedence over system consequences
4. **State Persistence**: Long-term states (hybrid shutdown) continue to cause effects
5. **Proximate vs. Root Causes**: Distinguish between triggering events and underlying causes

### Multi-Format Compatibility

**JSON Format** (Modern Reports):
- Embedded in JavaScript `LocalSprData` variable
- Rich metadata including timestamps, power states, battery levels
- Scenario instances with entry/exit reasons and durations

**HTML Table Format** (Legacy Reports):
- Tabular data in `#summary-table` elements
- Text-based state descriptions requiring parsing
- Duration calculations from time differences

### Exit Code Specifications

| Code | Meaning | Description | Automated Action |
|------|---------|-------------|------------------|
| `0` | Available | System online and ready | Proceed with maintenance |
| `1` | Human Cause | User action caused unavailability | Notify user, reschedule |
| `2` | System Cause | System/configuration issue | Check settings, retry later |
| `3` | Indeterminate | Insufficient data for analysis | Manual review required |

### Performance Considerations

- **Report Size**: Handles reports from KB to several MB
- **Timeline Complexity**: Efficient processing of hundreds of events
- **Memory Usage**: Streaming processing for large datasets
- **Analysis Speed**: Sub-second analysis for typical reports

## 🔧 Requirements

- **PowerShell**: 5.1 or PowerShell 7+
- **Windows**: Native Windows Sleep Study HTML reports
- **Permissions**: Read access to report files
- **Dependencies**: Self-contained (no external modules required)

## 📋 Exit Code Reference

```powershell
# Example exit code handling
$result = .\Check-AvailableAtMaintStart.ps1 -SleepStudyFile $report -TargetTime $time
switch ($LASTEXITCODE) {
    0 { "✅ AVAILABLE: System ready for maintenance" }
    1 { "❌ UNAVAILABLE (Human): $($result.RootCauseReason)" }
    2 { "❌ UNAVAILABLE (System): $($result.RootCauseReason)" }  
    3 { "⚠️ INDETERMINATE: Insufficient data" }
}
```

## 🤝 Contributing

This system was developed through extensive collaboration and testing. Key areas for enhancement:
- Additional report format support
- Enhanced pattern recognition
- Extended causal logic scenarios
- Performance optimizations

## 📄 License

MIT License - See LICENSE file for details

---

**Note**: This system represents a sophisticated approach to automated system availability analysis, incorporating advanced causal reasoning and multi-format compatibility developed through extensive real-world testing and refinement.