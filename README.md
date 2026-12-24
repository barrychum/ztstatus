# ZTStatus

## Overview

[ZeroTier](https://www.zerotier.com/) is a peer-to-peer VPN that creates virtual Ethernet (layer 2) networks between your devices. On a private network, devices don't have to sign in with a username and password. Instead, an administrator approves each one in ZeroTier Central.

On macOS, the official ZeroTier client lets you join and leave networks, but I wanted to see at a glance from the menu bar whether a network is connected. That's why I created ZTStatus. It also lists the authorized members of each network.

## Features

A tiny native macOS menu bar app for ZeroTier.

- 🟢 at least one joined network is connected, 🔴 none is
- Click the icon to see your networks and their authorized members with IP addresses
- Click a member to copy its IP, or a network to copy its ID
- Refreshes every 30 seconds

A green dot next to a member means ZeroTier Central saw it in the last 5 minutes. It is an estimate, not a live ping.

This is an unofficial tool, not affiliated with ZeroTier, Inc.

## Requirements

- macOS 11 or later
- [ZeroTier One](https://www.zerotier.com/download/) installed, running and joined to a network
- Apple's command line tools: `xcode-select --install`
- A ZeroTier Central API token (only needed for the member list)

## Install

1. Get the code (or use **Code → Download ZIP** on this page and unzip it):

   ```bash
   git clone https://github.com/barrychum/ztstatus.git
   cd ztstatus
   ```

2. Save your API token. Create a [service account token](https://docs.zerotier.com/tokens/) (New Central) or a personal token at [my.zerotier.com](https://my.zerotier.com) (Legacy Central), then run:

   ```bash
   printf 'api=%s\ncloudnet=%s\n' 'YOUR_TOKEN' 'YOUR_NETWORK_ID' > ~/.ztstatus-token
   chmod 600 ~/.ztstatus-token
   ```

3. Build and install:

   ```bash
   bash build.sh
   ```

The app is installed as `~/Applications/ZTStatus.app` and opens automatically. It has no Dock icon.

To start it at login, go to **System Settings → General → Login Items** and add ZTStatus.

## Helper script

`members.sh` prints every member of one network, including unauthorized ones, with the seconds since each was last seen:

```bash
zsh members.sh
```

It reads `api` and `cloudnet` (the network ID) from `~/.ztstatus-token`. The app only needs `api`.

## Troubleshooting

**Local auth token not found.** Copy it to your user folder, then choose Refresh:

```bash
mkdir -p ~/Library/Application\ Support/ZeroTier/One
sudo cat "/Library/Application Support/ZeroTier/One/authtoken.secret" > ~/Library/Application\ Support/ZeroTier/One/authtoken.secret
chmod 600 ~/Library/Application\ Support/ZeroTier/One/authtoken.secret
```

**ACCESS_DENIED.** This Mac is not authorized on that network. Authorize it in ZeroTier Central, or ask the network's owner to. Run `sudo zerotier-cli listnetworks` to see which network it is.

**Could not load members.** Check that the token is correct and has access to the network. The app uses the v1 API at `api.zerotier.com`, which may not work with every New Central account.

## Security

Never commit your API token or `authtoken.secret` to Git. The app reads both from your home folder, so neither belongs in this repository.

## Uninstall

Quit the app, remove it from Login Items, delete `~/Applications/ZTStatus.app` and `~/.ztstatus-token`.
