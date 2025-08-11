function New-SandmanTrainingDatabase {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory=$true, ValueFromPipeline=$true)]
        [string[]]$Path,

        [Parameter(Mandatory=$false)]
        [string]$OutputPath = "training-database.csv"
    )

    Begin {
        Write-Host "Creating Training Database..." -ForegroundColor Green
        $allScenarios = [System.Collections.Generic.List[psobject]]::new()
    }

    Process {
        # This function relies on a private function, so we ensure it's loaded.
        . "$PSScriptRoot/../Private/Get-ScenariosFromReport.ps1"

        foreach ($p in $Path) {
            $resolvedPaths = try { Resolve-Path $p -ErrorAction SilentlyContinue } catch { $null }
            if (-not $resolvedPaths) {
                Write-Warning "Could not find any files matching path: $p"
                continue
            }

            foreach ($file in $resolvedPaths) {
                Write-Host "Processing: $($file.Path)" -ForegroundColor Yellow
                try {
                    $scenarios = Get-ScenariosFromReport -ReportPath $file.Path
                    if ($scenarios) {
                        foreach ($row in $scenarios) { $allScenarios.Add($row) }
                        Write-Host "  Found $($scenarios.Count) scenarios." -ForegroundColor Cyan
                    }
                }
                catch {
                    Write-Warning "Failed to process report '$($file.Path)': $_"
                }
            }
        }
    }

    End {
        if ($allScenarios.Count -eq 0) {
            Write-Warning "No scenarios were extracted. No database file will be generated."
            return
        }

        $allScenarios | Export-Csv -Path $OutputPath -NoTypeInformation
        Write-Host "`nDatabase Creation Summary:" -ForegroundColor Green
        Write-Host "  Total scenarios: $($allScenarios.Count)" -ForegroundColor White
        Write-Host "  Database exported to: $OutputPath" -ForegroundColor White
    }
}