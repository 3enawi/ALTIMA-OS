# ALTIMA OS cockpit redesign

## Product design

The default screen pairs a live map with a single audio and trip panel at full iPad width. The driver can move the panel to either edge, expand the map, and pause audio without leaving the map. Text continues to respect the selected language. The app uses graphite surfaces and red accents. The cockpit and phone headers give their space to controls and connection state. The vehicle marker draws a lightweight sedan and follows the existing camera and interpolation engine.

Audio has its own searchable library, direct Files import, volume, seek, playback status, and a separate equalizer. Parked Cinema starts at the local library, offers Continue Watching, and keeps Zyryn one tap away in Apps. In-app video can use the native player for files and compatible direct HTTPS streams. The web theater has a full-screen mode and a collapsible queue.

ALTIMA Link opens on the car and connection state. Its Remote tab controls audio and video sessions that ALTIMA plays. Its Send tab transfers destinations and links and can receive the selected iPad destination for Google Maps on iPhone.

## Source map

| Area | Files |
|---|---|
| iPad app shell and drive split | ALTIMAOS/App/AppCoordinator.swift, ALTIMAOS/UI/Components |
| Live map, sedan marker and handoff | ALTIMAOS/Features/Navigation/NavigationDriveView.swift, Shared/AltimaLinkProtocol.swift |
| Music, EQ, AUX player gain and seeking | ALTIMAOS/Features/Music/MusicAndAudioView.swift, ALTIMAOS/Core/Audio/AudioEngineService.swift |
| Parked Cinema, media library and playback | ALTIMAOS/Features/Entertainment, ALTIMAOS/Core/Persistence/CinemaLibraryStore.swift |
| iPhone connection, remote and destination flow | ALTIMALink/Features/LinkHomeView.swift, ALTIMALink/Core/AltimaLinkClient.swift |
| Setup and measurements | ALTIMAOS/Features/Connections, Settings, Performance and Diagnostics |
| Parking and return-to-car | ALTIMAOS/UI/Components/ParkingSpotControls.swift, ALTIMALink/Features/LinkHomeView.swift |

## Platform behavior

- The in-app map uses MapKit with location from ALTIMA Link. Google Maps handoff requests navigation in the official app on iPhone using the phone’s location. The app uses Google Maps URLs, which require no API key or billing account. Google does not draw the in-app map.
- Local audio can continue as the map changes layout or the app enters the background. AUX stereo gain is set on the stereo. The in-app player gain is adjustable from the companion.
- YouTube uses the web theater while parked, subject to YouTube's playback behavior. Free background YouTube is outside the app's playback controls.
- Zyryn opens through its app link. Its account, library and native playback session belong to Zyryn. Use an authorized direct media URL or local media in ALTIMA for full companion playback controls.
- Parked confirmation is explicit. Detected driving motion ends the in-app cinema session. GPS cannot verify gear selection or the parking brake.
- Apple frameworks, deployment targets, signing setup and the existing SideStore workflow are retained.

## Save parking

On the iPad, select **Save parking**, then **Save current spot**. The iPad accepts a stopped, recent, accurate fix from the iPhone; simulation is excluded. Use **Send parking to iPhone** before leaving the car. In ALTIMA Link, the Car tab retains the pin on the device after disconnecting and opens walking directions in Google Maps. Both apps allow removal of their local copy. The spot is never synced to a server by ALTIMA.

## Build and acceptance

The repository validation script and Swift syntax parsing can run on Windows. On macOS, use the existing GitHub Actions pull-request workflow to build both targets, run the test suite and produce the unsigned IPAs. Install compatible revisions of both apps together.

Test 4:3 landscape in Arabic and English, iPhone lock/reconnect, idle and turning GPS, loss of fresh fixes, the Google Maps destination handoff, AUX with local audio in full map, video seek and gain from the phone, media resume after reopening, and the transition from parked cinema to driving. Test power and memory use on the A12 iPad. The browser preview uses synthetic map and media state and does not test native rendering or device performance.
