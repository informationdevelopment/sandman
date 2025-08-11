@{
    # Version of the module
    ModuleVersion = '1.0.0'
    # A unique identifier for this module
    GUID = 'a1b2c3d4-e5f6-a1b2-c3d4-e5f6a1b2c3d4' # Placeholder GUID
    Author = 'Sandman Project'
    CompanyName = 'Community'
    Copyright = '(c) 2025. All rights reserved.'
    Description = 'A PowerShell module to analyze Windows Sleep Study reports for system availability.'
    PowerShellVersion = '5.1'

    # The main module file
    RootModule = 'Sandman.psm1'

    # Functions to export from the module
    FunctionsToExport = @(
        'Get-SleepStudyAnalysis',
        'New-SandmanTrainingDatabase',
        'Get-SandmanScenarioPattern',
        'New-SandmanEventTimelineFile',
        'Invoke-SandmanFromScenarios',
        'Find-SyntheticCandidates'
    )

    # Scripts to run in the module's scope to make private functions available
    ScriptsToProcess = @(
        'Private/Get-ScenariosFromReport.ps1',
        'Private/Get-EventTimeline.ps1',
        'Private/Trace-EventChain.ps1'
    )

    # Other module elements
    CmdletsToExport = @()
    VariablesToExport = '*'
    AliasesToExport = @()

    PrivateData = @{
        PSData = @{
            Tags = @('Windows', 'SleepStudy', 'Power', 'Maintenance', 'RMM')
            ProjectUri = 'https://github.com/user/sandman' # Placeholder
            LicenseUri = '' # Placeholder
        }
    }
} 