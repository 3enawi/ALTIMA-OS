param(
    [Parameter(Mandatory=$false)]
    [string]$RemoteUrl
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $RemoteUrl) {
    $RemoteUrl = Read-Host "Paste your empty GitHub repo HTTPS URL (e.g. https://github.com/YOUR_USER/altima-os.git)"
}

if (-not ($RemoteUrl -match '^https://github\.com/.+/.+\.git$|^https://github\.com/.+/.+$')) {
    Write-Error "Please provide a valid GitHub HTTPS repository URL."
    exit 1
}

$existing = git remote get-url origin 2>$null
if ($existing) {
    git remote set-url origin $RemoteUrl
} else {
    git remote add origin $RemoteUrl
}

Write-Output "Pushing main to $RemoteUrl (Git Credential Manager will handle sign-in securely)..."
git push -u origin main
Write-Output "Done! Open the Actions tab on GitHub to download ALTIMAOS-iPad-Unsigned.ipa and ALTIMALink-iPhone-Unsigned.ipa."
