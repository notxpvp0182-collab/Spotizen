$ErrorActionPreference = "Stop"

$mainCpp = "windows/runner/main.cpp"
if (Test-Path $mainCpp) {
    $content = Get-Content $mainCpp -Raw
    $content = $content -replace 'window\.Create\(L"[^"]*"', 'window.Create(L"Spitizen"'
    Set-Content -Path $mainCpp -Value $content -NoNewline
}

$runnerRc = "windows/runner/Runner.rc"
if (Test-Path $runnerRc) {
    $rc = Get-Content $runnerRc -Raw
    $rc = $rc -replace 'VALUE "FileDescription", "[^"]*"', 'VALUE "FileDescription", "Spitizen Music Streaming Application"'
    $rc = $rc -replace 'VALUE "ProductName", "[^"]*"', 'VALUE "ProductName", "Spitizen"'
    $rc = $rc -replace 'VALUE "CompanyName", "[^"]*"', 'VALUE "CompanyName", "Spitizen"'
    $rc = $rc -replace 'VALUE "InternalName", "[^"]*"', 'VALUE "InternalName", "Spitizen"'
    Set-Content -Path $runnerRc -Value $rc -NoNewline
}

Write-Host "Applied Spitizen Windows branding."
