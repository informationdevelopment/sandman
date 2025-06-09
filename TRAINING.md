# Training Process for Sleep Study Analysis

This document describes how to train the system with new Sleep Study reports to improve pattern recognition and analysis accuracy.

## Directory Structure

```
training/
├── data/                    # Training data files
│   ├── training-database.csv
│   ├── training-scenarios.csv
│   ├── scenario-patterns.csv
│   └── all-scenarios.csv
├── Create-TrainingDatabase.ps1
└── Extract-ScenarioPatterns.ps1
```

## Prerequisites

1. Collect Sleep Study HTML reports from various computers
2. Ensure reports are from different scenarios (e.g., different power states, user actions)
3. Place reports in the `resources` directory

## Training Steps

### 1. Create Training Database

```powershell
cd training
.\Create-TrainingDatabase.ps1 -SleepStudyFiles "..\resources\*.html"
```

This step:
- Processes all HTML reports in the resources directory
- Extracts events and their sequences
- Creates a structured database of scenarios
- Outputs to `data/training-database.csv`

### 2. Extract Event Timeline

```powershell
.\Extract-EventTimeline.ps1 -SleepStudyFiles "..\resources\*.html"
```

This step:
- Creates a chronological timeline of events
- Extracts key event details
- Generates summary statistics
- Outputs to `event-timeline.csv` and `event-summary.csv`

### 3. Identify Patterns

```powershell
.\Extract-ScenarioPatterns.ps1
```

This step:
- Analyzes the training database
- Identifies common patterns in system behavior
- Categorizes scenarios by type
- Outputs to `data/scenario-patterns.csv` and `data/all-scenarios.csv`

## Training Data Structure

### data/training-database.csv
- Contains raw event data from all reports
- Includes event sequences and timing
- Used for pattern recognition

### data/training-scenarios.csv
- Contains categorized scenarios
- Includes success/failure outcomes
- Used for analysis training

### data/scenario-patterns.csv
- Contains identified patterns
- Includes pattern frequency and reliability
- Used for quick analysis

### data/all-scenarios.csv
- Comprehensive collection of all scenarios
- Includes detailed event chains
- Used for reference and validation

## Best Practices

1. **Diverse Data Collection**
   - Include reports from different computer models
   - Collect reports from various usage patterns
   - Include both successful and failed scenarios

2. **Regular Updates**
   - Add new reports periodically
   - Retrain when new patterns are discovered
   - Validate against known scenarios

3. **Quality Control**
   - Verify report integrity before training
   - Check for complete event chains
   - Validate pattern recognition accuracy

## Troubleshooting

### Common Issues

1. **Incomplete Data**
   - Ensure reports are complete
   - Check for missing events
   - Verify event chain continuity

2. **Pattern Recognition**
   - Review pattern categories
   - Check pattern reliability
   - Validate against known scenarios

3. **Training Accuracy**
   - Compare with manual analysis
   - Verify pattern matching
   - Check scenario categorization

## Maintenance

- Regularly update training data
- Monitor pattern recognition accuracy
- Adjust pattern categories as needed
- Validate against new scenarios 