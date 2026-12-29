# RouteSwitch

A macOS menu bar app for sending selected applications or all eligible traffic through NordVPN. RouteSwitch uses SwiftUI, OpenVPN profiles and an external Mihomo installation. It is an independent project for Apple Silicon Macs.

<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/overview-light.png">
  <img alt="RouteSwitch dashboard with a simulated connection" src="docs/overview.png">
</picture>

## Routing controls

| Control | Effect |
| --- | --- |
| Selected apps | Routes processes in the chosen app bundles through the VPN. Other apps and unidentified processes use the direct connection. |
| All apps | Routes eligible traffic and DNS through the VPN. |
| Disconnect | Stops routing. The current mode stays selected until you change it or quit. |

Disconnect before editing **Applications**. The initial list contains ChatGPT and Skydive. Helpers inside those bundles inherit the selection. A standalone CLI or browser is a separate app. Existing connections may need to be reopened after switching modes.

## Build from source

You need macOS 15 or later on Apple Silicon, a Swift toolchain with the macOS SDK, and an Apple Development signing identity in Keychain. Use an active NordVPN subscription for live connections.

1. Install Mihomo at `/opt/homebrew/bin/mihomo`. The tested Homebrew version is **1.19.34**. Compare `shasum -a 256 /opt/homebrew/bin/mihomo` with `Settings.digest` in [Config.swift](Config.swift). Both the app and the privileged helper reject a different binary. Review any engine update before changing the pin and rebuilding.
2. From the repository root, run the following commands.

   ```sh
   ./scripts/test.sh
   ./build.sh
   ```

3. Extract `dist/RouteSwitch.zip` and move RouteSwitch.app into Applications or your user Applications folder. Quit an older copy before replacing it. Launch the app from its permanent location.

The build selects the first Apple Development identity by default. Set `SIGNING_IDENTITY` to the desired identity hash to override it. Keep the same signing identity and bundle identifiers across upgrades for Keychain and helper continuity. The app and helper check each other's signing team. This is a local development build.

Both scripts download eight fallback profiles directly from NordVPN and verify them against [the checksum manifest](scripts/profiles.sha256). If a profile changes or is retired, review its replacement and update the manifest and server list together. The test suite uses dummy credentials. It checks 120 configurations, candidate selection, helper requests, startup rules and disconnect behavior. Live connections require separate verification.

## First connection

1. Disconnect any other VPN. Open **Connection** and choose **Set up once**. Approve the routing helper in macOS if prompted. The background item is separate from **Start at login**, which opens the app without connecting.
2. Enter your [NordVPN manual service credentials](https://support.nordvpn.com/hc/en-us/articles/19685514639633-How-to-find-your-service-credentials-for-manual-NordVPN-setup). **Save & test** stores them in the login Keychain. **Forget** removes the saved entry.
3. Choose a mode and location. Use **Connect** after a successful HTTPS test. Verify the exit location separately in a selected app and an unselected app.
4. Close the window to keep routing from the menu bar. Quitting stops routing. To uninstall, disconnect, forget credentials if desired, turn off Start at login and remove the helper under Connection before deleting the app.

## Locations

Search with ⌘F, filter by region, star a favorite or browse from a country to a city and individual server. Fastest US ranks eligible US servers and times a shortlist using HTTPS requests. This measures response time, not download speed. Availability and server loads change over time.

## Privacy and limitations

- **There is no kill switch.** Traffic can go direct during startup, location changes, disconnection or failure. A failed location switch leaves routing off.
- Both modes intercept ordinary DNS on port 53. Selected apps uses direct DNS over HTTPS through Cloudflare. All apps sends it through the VPN. The VPN upstream is IPv4-only, so while routing is active RouteSwitch rejects off-link IPv6; IPv6 connections fail fast and apps fall back to IPv4 instead of hanging.
- Testing briefly writes VPN settings to a private temporary directory. A crash can leave temporary files behind. Keep credentials, profiles, configuration files and logs out of Git.
- The privileged helper receives local relay credentials, app paths, server IP and routing mode. The VPN service login stays with the user process and local VPN engine. RouteSwitch has no affiliation with NordVPN. Its profile translation has not been verified for full parity with the official client.

## License and credits

RouteSwitch source is licensed under [GNU GPL version 3 only](LICENSE) (SPDX `GPL-3.0-only`). The globe uses [Natural Earth](https://www.naturalearthdata.com/) map data. [Mihomo](https://github.com/MetaCubeX/mihomo) is installed separately. NordVPN supplies the server directory and profiles. Third-party software, services and trademarks retain their own terms.

Country flags come from [flag-icons 7.10.0](https://github.com/lipis/flag-icons/tree/v7.10.0) under the [MIT license](Resources/FlagIcons-LICENSE.txt). The bundled plist maps two-letter country codes to 72 px PNGs rendered from the square SVGs with resvg 2.6.2. The US and US Minor Outlying Islands stars use explicit paths for renderer compatibility.
