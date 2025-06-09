param([string]$ResourcesPath = ".\resources\")

Write-Host "Quick Sleep Study Report Summary" -ForegroundColor Cyan
Write-Host "================================" -ForegroundColor Cyan
Write-Host ""

$reports = Get-ChildItem "$ResourcesPath*.html" | Sort-Object Name

foreach ($report in $reports) {
    Write-Host "Analyzing: $($report.Name)" -ForegroundColor Yellow
    Write-Host "Size: $([math]::Round($report.Length/1MB,2)) MB" -ForegroundColor Gray
    
    try {
        Add-Type -Path "HtmlAgilityPack\lib\netstandard2.0\HtmlAgilityPack.dll"
        $doc = New-Object HtmlAgilityPack.HtmlDocument
        $doc.Load($report.FullName)
        
        # Find data script
        $scripts = $doc.DocumentNode.SelectNodes("//script")
        $dataScript = $null
        
        foreach ($script in $scripts) {
            $content = $script.InnerText
            if ($content -match "LocalSprData") {
                $dataScript = $content
                break
            }
        }
        
        if ($dataScript) {
            Write-Host "  ✓ Found LocalSprData (size: $([math]::Round($dataScript.Length/1MB,2)) MB)" -ForegroundColor Green
            
            # Quick extraction attempt
            $jsonMatch = [regex]::Match($dataScript, 'var LocalSprData = (\{.*?\});', [System.Text.RegularExpressions.RegexOptions]::Singleline)
            
            if ($jsonMatch.Success) {
                $jsonString = $jsonMatch.Groups[1].Value
                Write-Host "  ✓ JSON extracted (size: $([math]::Round($jsonString.Length/1MB,2)) MB)" -ForegroundColor Green
                
                # Try to parse just the header info
                try {
                    $data = $jsonString | ConvertFrom-Json
                    Write-Host "  ✓ Computer: $($data.SystemInformation.ComputerName)" -ForegroundColor Green
                    Write-Host "  ✓ Report Period: $($data.ReportInformation.ReportDuration) days" -ForegroundColor Green
                    Write-Host "  ✓ Scenarios: $($data.ScenarioInstances.Count)" -ForegroundColor Green
                    
                    # Show first and last scenario times
                    if ($data.ScenarioInstances.Count -gt 0) {
                        $firstScenario = $data.ScenarioInstances[0]
                        $lastScenario = $data.ScenarioInstances[-1]
                        Write-Host "  ✓ First scenario: $($firstScenario.EntryTimestampLocal)" -ForegroundColor Green
                        Write-Host "  ✓ Last scenario: $($lastScenario.EntryTimestampLocal)" -ForegroundColor Green
                    }
                } catch {
                    Write-Host "  ❌ JSON parse failed: $($_.Exception.Message)" -ForegroundColor Red
                }
            } else {
                Write-Host "  ❌ Could not extract JSON" -ForegroundColor Red
            }
        } else {
            Write-Host "  ❌ No LocalSprData found" -ForegroundColor Red
            
            # Check for different data patterns
            $foundScripts = $scripts.Count
            Write-Host "  Found $foundScripts script tags" -ForegroundColor Gray
            
            foreach ($script in $scripts | Select-Object -First 3) {
                $content = $script.InnerText
                if ($content.Length -gt 1000) {
                    Write-Host "    Script: $($content.Length) chars" -ForegroundColor Gray
                    if ($content -match "session" -or $content -match "Session") {
                        Write-Host "      Contains session references" -ForegroundColor Yellow
                    }
                }
            }
        }
        
    } catch {
        Write-Host "  ❌ Analysis failed: $($_.Exception.Message)" -ForegroundColor Red
    }
    
    Write-Host ""
}

Write-Host "Summary complete." -ForegroundColor Cyan 