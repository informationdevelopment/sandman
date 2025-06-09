# Training Workflow for the Sandman Module

This document describes how to use the `Sandman` module's built-in functions to process new Sleep Study reports, generate training data, and discover event patterns. This process is essential for improving the accuracy of the root cause analysis engine.

## Prerequisites

1.  **Collect Sleep Study Reports:** Gather new Sleep Study `.html` files from target computers.
2.  **Place Reports:** Store all the `.html` files in a dedicated directory. For this guide, we will assume they are in a `C:\SleepStudyReports` folder.
3.  **Import the Module:** Make sure you have the `Sandman` module available and import it into your PowerShell session:
    ```powershell
    Import-Module -Name "Path\to\Sandman"
    ```

## Step 1: Create the Master Scenario Database

This is the first step in the pipeline. The `New-SandmanTrainingDatabase` function processes all your raw HTML reports and compiles them into a single, structured CSV file. This database is the foundation for all further analysis.

**Command:**
```powershell
# Point to the directory containing your HTML reports
$reportPath = "C:\SleepStudyReports\*.html"

# Define where to save the output database
$dbOutputPath = "C:\SandmanTraining\training-database.csv"

# Create the database
New-SandmanTrainingDatabase -Path $reportPath -OutputPath $dbOutputPath
```

This command will:
- Find and parse every `.html` file in `C:\SleepStudyReports`.
- Use the module's internal parsing logic to extract all scenarios.
- Save the consolidated data to `training-database.csv`.

## Step 2: Generate the Event Timeline and Summary

The master database is useful, but for tracing root causes, we need a flat, chronological timeline of events. The `New-SandmanEventTimelineFile` function transforms the scenario database into this format.

**Command:**
```powershell
# Use the database created in the previous step
$dbPath = "C:\SandmanTraining\training-database.csv"

# Define output paths for the new files
$timelinePath = "C:\SandmanTraining\event-timeline.csv"
$summaryPath = "C:\SandmanTraining\event-summary.csv"

# Create the timeline and summary files
New-SandmanEventTimelineFile -DatabasePath $dbPath -TimelineOutputPath $timelinePath -SummaryOutputPath $summaryPath
```
This command creates two crucial files:
- `event-timeline.csv`: A chronological list of every single event, perfect for analysis.
- `event-summary.csv`: A summary of event types and their frequencies.

## Step 3: Identify New Scenario Patterns

Once you have a training database, you can analyze it to find common or new patterns of system behavior. This is how you can spot new event sequences that may need to be added to the classification rules in `Trace-EventChain.ps1`.

**Command:**
```powershell
# Use the database created in Step 1
$dbPath = "C:\SandmanTraining\training-database.csv"

# Define where to save the pattern analysis
$patternsPath = "C:\SandmanTraining\scenario-patterns.csv"

# Run the analysis and get the patterns
$patterns = Get-SandmanScenarioPattern -DatabasePath $dbPath -OutputPath $patternsPath

# You can also view the patterns directly in the console
$patterns | Format-Table
```

## How to Use the Training Output

1.  **Review `scenario-patterns.csv`:** Open this file in a spreadsheet application.
2.  **Look for Unclassified Events:** Identify event sequences that are not yet handled by the rules in `Sandman/Private/Trace-EventChain.ps1`.
3.  **Update the Rules:** Modify the `switch` statements in `Trace-EventChain.ps1` to correctly classify these new patterns as either "Human" or "System" actions.
4.  **Commit Changes:** Save your changes to the function and commit them to your Git repository.

By repeating this process periodically with new data, you can continuously improve the accuracy and intelligence of the Sandman analysis engine. 