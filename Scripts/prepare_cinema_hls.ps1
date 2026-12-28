[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $InputPath,

    [Parameter(Mandatory)]
    [string] $OutputDirectory,

    [ValidateSet(360, 480, 720)]
    [int] $Height = 480
)

$ErrorActionPreference = 'Stop'
$ffmpeg = (Get-Command ffmpeg.exe -ErrorAction Stop).Source
$media = Get-Item -LiteralPath $InputPath
if ($media.PSIsContainer) {
    throw 'InputPath must point to a local video file.'
}

$destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
if (Test-Path -LiteralPath $destination) {
    if (!(Test-Path -LiteralPath $destination -PathType Container) -or
        (Get-ChildItem -LiteralPath $destination -Force | Select-Object -First 1)) {
        throw 'Choose a new directory or an empty directory.'
    }
} else {
    New-Item -Path $destination -ItemType Directory | Out-Null
}

$targets = @{
    360 = @('650k', '850k', '1700k')
    480 = @('950k', '1300k', '2600k')
    720 = @('1700k', '2400k', '4800k')
}
$target = $targets[$Height]
$filter = "scale=w=-2:h='trunc(min(ih,$Height)/2)*2'"
$arguments = @(
    '-nostdin', '-n', '-hide_banner', '-loglevel', 'warning',
    '-i', $media.FullName, '-map', '0:v:0', '-map', '0:a:0?',
    '-vf', $filter, '-c:v', 'libx264', '-pix_fmt', 'yuv420p',
    '-preset', 'fast', '-b:v', $target[0], '-maxrate', $target[1], '-bufsize', $target[2],
    '-force_key_frames', 'expr:gte(t,n_forced*4)',
    '-c:a', 'aac', '-b:a', '96k', '-ac', '2',
    '-f', 'hls', '-hls_time', '4', '-hls_playlist_type', 'vod',
    '-hls_flags', 'independent_segments',
    '-hls_segment_filename', (Join-Path $destination 'segment-%04d.ts'),
    (Join-Path $destination 'index.m3u8')
)
& $ffmpeg @arguments
if ($LASTEXITCODE -ne 0) {
    throw "FFmpeg conversion failed with code $LASTEXITCODE. Use a fresh output directory for the next attempt."
}

Write-Output (Join-Path $destination 'index.m3u8')
