# Privacy: Binteca OnAir

This page covers the Binteca builds of OnAir (`io.binteca.onair`) for iPhone and Mac, published by Binteca (Pty) Ltd. It describes what the source code in this repository does. Last updated 7 December 2026.

Binteca OnAir contains no analytics, advertising or crash-reporting kit. Binteca runs no server for the app and receives no data from it.

## iPhone

- The app makes one kind of network connection: to the rtl_tcp or SpyServer radio whose address you type, normally on your own network. It receives radio samples from it.
- It has no account, uses no location, microphone or camera, and makes no internet connection of its own.
- Nothing you type is saved between launches.

## Mac

The Mac app is the full desktop receiver. It keeps its settings, recordings and logs on your Mac.

### Connections made without you switching anything on

| What | Where | What the other side sees |
|---|---|---|
| Map tiles, when a map is on screen ("Fetch online map tiles", on by default) | tile.openstreetmap.org, or the tile server you set | Your IP address and which map area you are viewing |
| List of navigation aids, once, when a navigation mode's hint panel first opens | davidmegginson.github.io (OurAirports data) | Your IP address |

The check for new upstream releases is switched off in the App Store build.

### Features that send data only after you switch them on

Each of these is off until you enable it, and each sends data to a service run by someone other than Binteca:

- **Live map** (map.on-air.dev, run by the OnAir project): positions and identifiers of the aircraft, ships and stations your radio decodes, with a random station id created on your Mac. Your own position is not sent. Optional extras, each its own switch: a public name you type, message text, voice transcripts, ham contacts and your locator square.
- **Sign-in for badges and the plug-in store** (GitHub device sign-in through plugins.on-air.dev).
- **Live rooms** (rooms.on-air.dev) and **OnAir Web sharing** (a Cloudflare tunnel, and a public directory listing if you choose one).
- **Feeds to community networks**: ADS-B Exchange, AISHub, APRS-IS, SondeHub and other sonde sites, PSK Reporter, WSPRnet, weather networks, OpenCelliD. These send what your radio decodes and, where the network requires it, the callsign, locator, position or key you entered.
- **Ham radio services**: logbook uploads (QRZ, Club Log, eQSL), callbook lookups, EchoLink, using the account details you enter.
- **Alerts and automation**: ntfy, Telegram, Discord, webhooks or an MQTT broker you configure.
- **Downloads of public data** (satellite orbits, databases, speech models, terrain): the server sees your IP address.

### Permissions on the Mac

- Location: only when you press "Locate (Wi-Fi)", to set the receiver position.
- Microphone and camera: only for sound-card input and for transmit features you start yourself.
- USB: to reach your radio.
- Network: for network radios and the features above.

### Data kept on your Mac

Settings (including any callsigns, positions, passwords and keys you enter), recordings, logs and caches stay in the app's own storage on your Mac. Deleting the app's data removes them. OnAir masks personal identifiers it decodes from nearby devices by default.

## Contact

Questions: open an issue at https://github.com/chmjdev/OnAir/issues

Based on OnAir by Kristijonas Adomaitis - https://on-air.dev
