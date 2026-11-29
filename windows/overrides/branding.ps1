$ErrorActionPreference = "Stop"

$cmakeFile = "windows/CMakeLists.txt"
if (Test-Path $cmakeFile) {
    $lines = Get-Content $cmakeFile
    $out = @()
    $added = $false
    foreach ($line in $lines) {
        $out += $line
        if (-not $added -and $line -match '^project\(') {
            $out += 'add_compile_definitions(_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)'
            $added = $true
        }
    }
    Set-Content -Path $cmakeFile -Value $out
}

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

Write-Host "Applied Spitizen Windows branding and MSVC coroutine fix."
