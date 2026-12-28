# ALTIMA playback recovery

- Favorite a live channel in its source list. ALTIMA Link shows the favorite channels while Parked Mode is active. Previous and Next cycle through the favorites.
- Continue Watching stores the content identifier and timestamp locally. Reopening the entry requests fresh links from the add-ons before playback.
- The live player retries once after a recoverable failure. After that, it shows a lighter-source option when it already has an alternative.
- Player messages identify blocked HTTP, denied access, connection problems and unsupported media when the player reports one of those causes.

## Compatibility options

1. Try the native player first for standard HLS and MP4.
2. The optional build with VideoLAN handles additional local and HTTPS formats. Generate it with xcodegen generate --spec project.vlc.yml, or use the compatibility_player input in the manual CI workflow.
3. For a video you can export locally, Scripts/prepare_cinema_hls.ps1 converts it to H.264/AAC HLS on Windows. FFmpeg must be installed. Example:

       powershell -ExecutionPolicy Bypass -File Scripts/prepare_cinema_hls.ps1 -InputPath sample.mkv -OutputDirectory work/ready-video -Height 480

4. Put index.m3u8 and its segment files together on a trusted HTTPS media host that the iPad can reach. Choose Play via relay URL in the error dialog and use the HTTPS URL to index.m3u8. The original add-on URL stays intact. The conversion script prepares local files. It does not deploy or operate a live relay.

A live upstream HTTP stream or torrent-only result requires a separate authorized relay that produces a playable feed. Protected content requires the provider's official playback access. Re-encoding needs to happen upstream of a slow link to reduce the traffic over that link.
