$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Write-Output "Validating ALTIMA-OS repository at: $root"
$failures = 0

function Check-Exists([string]$rel) {
    $full = Join-Path $root $rel
    if (-not (Test-Path $full)) {
        Write-Output "MISSING: $rel"
        $script:failures++
    }
}

# 1. Required docs
$requiredDocs = @(
    'README.md','AGENTS.md','FEASIBILITY.md','PROTOCOL_RESEARCH.md','OPEN_SOURCE_RESEARCH.md',
    'ARCHITECTURE.md','API_CAPABILITIES.md','DECISIONS.md','IMPLEMENTATION_STATUS.md','TASKS.md',
    'HANDOFF.md','BUILD_WINDOWS.md','CI_CD.md','INSTALLATION.md','TESTING.md',
    'DEVICE_TEST_CHECKLIST.md','PERFORMANCE.md','SECURITY.md','PRIVACY.md','KNOWN_LIMITATIONS.md',
    'TROUBLESHOOTING.md','THIRD_PARTY_NOTICES.md','CHANGELOG.md','LICENSE','project.yml',
    '.github/workflows/ci.yml'
)
foreach ($d in $requiredDocs) { Check-Exists $d }

# 2. App icons PNG signature check
$icons = @(
    'ALTIMAOS/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png',
    'ALTIMALink/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png'
)
foreach ($ic in $icons) {
    $p = Join-Path $root $ic
    if (-not (Test-Path $p)) {
        Write-Output "MISSING ICON: $ic"
        $failures++
        continue
    }
    $bytes = [System.IO.File]::ReadAllBytes($p)
    if ($bytes.Length -lt 1000 -or $bytes[0] -ne 0x89 -or $bytes[1] -ne 0x50 -or $bytes[2] -ne 0x4E -or $bytes[3] -ne 0x47) {
        Write-Output "INVALID PNG: $ic ($($bytes.Length) bytes)"
        $failures++
    } else {
        Write-Output "OK ICON: $ic ($($bytes.Length) bytes)"
    }
}

# 3. Swift lexical check + YAML/project.yml check (proper lexer handles interpolation/multiline strings)
$swiftFiles = Get-ChildItem -Path $root -Filter '*.swift' -Recurse
Write-Output "Checking $($swiftFiles.Count) Swift files via Python lexer..."
python (Join-Path $PSScriptRoot 'check_swift_and_yaml.py')
if ($LASTEXITCODE -ne 0) {
    $failures++
}

# 4. Forbidden secret / certificate file extensions
$badExts = @('*.p12','*.mobileprovision','*.cer','*.p7b','*.x963','*.pk8','*.pem','*.key')
foreach ($pat in $badExts) {
    $found = Get-ChildItem -Path $root -Filter $pat -Recurse -ErrorAction SilentlyContinue
    if ($found) {
        Write-Output "FORBIDDEN SECRET FILE: $($found.FullName)"
        $failures++
    }
}

if ($failures -gt 0) {
    Write-Output "VALIDATION FAILED with $failures issue(s)."
    exit 1
}
Write-Output "VALIDATION PASSED: 0 issues across $($swiftFiles.Count) Swift files and $($requiredDocs.Count) required files."
exit 0
