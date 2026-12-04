# Raspberry Pi 4 with Home Assistant

Setting up a Raspberry Pi 4 with **Home Assistant OS** on a microSD card, with first boot over Wi-Fi.
The ad blocker (AdGuard Home) follows as an add-on; Nextcloud goes on a separate device.

First done on 2026-12-04 with Home Assistant OS 18.5.

## Decisions

| Topic             | Decision                                   | Rationale                                                                                                                                  |
| ----------------- | ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------ |
| Installation type | Home Assistant OS (not Docker)             | Add-on store (Zigbee2MQTT, Mosquitto, ESPHome …), built-in backups and updates, one system instead of two.                                 |
| Ad blocker        | AdGuard Home add-on instead of Pi-hole     | The official Pi-hole add-on was discontinued. AdGuard Home does the same job and is updated and backed up through Home Assistant.         |
| Nextcloud         | Not on this Pi, on a separate device       | No official add-on, bloats HA backups, exposing it to the internet would expose the smart home device, competes for resources.            |
| Storage           | 32 GB microSD (for now)                    | Fine to start with. Move to a USB SSD later, since SD cards wear out under constant writes. Migrate via HA backup.                         |
| Network           | Wi-Fi                                      | The current Telekom LTE router (Huawei E5785) has no LAN port. Wired is better later, since AdGuard provides DNS for the whole network.    |
| Remote access     | Tailscale add-on                           | No open ports, free, encrypted, works behind any router (LTE now, fiber later). Nabu Casa would cost money; port forwarding would expose HA directly. |

### Changing your mind later

- **Easy:** Nextcloud on a second device, HA on other hardware (restore backup), swap AdGuard ↔ Pi-hole.
- **Some manual work:** HA OS → Docker (take the config folder, rebuild add-ons as containers).
- **Costly:** Moving Nextcloud once it holds data – so settle its location before filling it.

## Requirements

- Linux machine with `curl`, `jq`, `xz`, `zstd`, `udisksctl`, `sudo`
- USB card reader with a microSD card (≥ 32 GB, A2)
- Raspberry Pi 4 (≥ 2 GB RAM) with the official power supply

Plug in the card reader and find the device (column `TRAN` = `usb`):

```bash
lsblk -o NAME,SIZE,TRAN,RM,MODEL,LABEL
```

Every script that touches the card aborts unless the device is a removable USB disk.

## Steps

### 1. Back up the existing card

```bash
scripts/01-backup-sd.sh /dev/sdX
```

Reads the whole card with `dd`, compresses it with `zstd` to `~/Backups/pi-sd-<DATE>.img.zst` and verifies integrity
and size. Close any file manager windows showing the card first, otherwise it cannot be unmounted.

Restore:

```bash
zstd -dc ~/Backups/pi-sd-<DATE>.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
```

### 2. Download the image

```bash
scripts/02-download-haos.sh          # latest release
scripts/02-download-haos.sh 18.5     # specific version
```

Downloads `haos_rpi4-64-<VERSION>.img.xz` to `images/` and compares its SHA-256 checksum with the one on GitHub.

### 3. Flash the card

```bash
scripts/03-flash-sd.sh /dev/sdX images/haos_rpi4-64-<VERSION>.img.xz
```

**Erases everything on the card.** You have to type the device name to confirm.

### 4. Configure Wi-Fi (only without a LAN cable)

```bash
scripts/04-configure-wifi.sh /dev/sdX "<SSID>"
```

Reads the password without echo and creates `CONFIG/network/my-network` on the boot partition. Home Assistant OS
imports this folder on boot
([docs: configuration](https://developers.home-assistant.io/docs/operating-system/configuration),
[docs: network](https://developers.home-assistant.io/docs/operating-system/network)). The script ejects the card
afterwards.

With a LAN cable, skip this step and eject the card:

```bash
sync && udisksctl power-off -b /dev/sdX
```

Wi-Fi can then be set up later under **Settings → System → Network**.

### 5. First boot

1. Card into the Pi, (optionally LAN cable), power on.
2. After 1–3 minutes the Pi shows up as `homeassistant` in the router's device list
   (Huawei LTE router: `http://192.168.8.1`).
3. Wait until onboarding is reachable (10–20 minutes over LTE):

   ```bash
   scripts/05-wait-for-ha.sh <IP>
   ```

4. Open `http://<IP>:8123`, create the account, set location/time zone/units.

Optional HDMI for troubleshooting: use the micro-HDMI port right next to USB-C (HDMI0) and connect it before powering
on. The console shows the IP address after boot.

**Troubleshooting:**

| Symptom                                           | Cause / fix                                                                               |
| ------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Pi not in the device list after 10 min            | Wrong Wi-Fi password → repeat step 4; or connect HDMI and check the console.              |
| `:8123` shows "Preparing Home Assistant" for long | It downloads the current version, normal over LTE. Status: `http://<IP>:4357` (observer). |
| `homeassistant.local` does not resolve            | Use the IP from the router's device list.                                                 |

### 6. After setup

- [ ] Reserve a fixed IP for the Pi in the router (on Wi-Fi: for the Wi-Fi MAC)
- [ ] Set up automatic backups and keep a copy off the Pi – see [Backups to Nextcloud](#8-backups-to-nextcloud)
- [ ] Install the **AdGuard Home** add-on, point the router's DNS at the Pi (check whether the E5785 allows it –
      otherwise set DNS on the clients)
- [ ] Later: move to a USB SSD, connect the Pi by cable

### 7. Remote access with Tailscale

No port forwarding: Home Assistant is reachable from outside only through the Tailscale network (tailnet),
encrypted with WireGuard.

**Pi:**

1. Install the **Tailscale** add-on (**Settings → Add-ons → Add-on store**), start it, open the web UI and log in.
2. In the [admin console](https://login.tailscale.com/admin/machines) the Pi shows up under **Machines** with a
   `100.x.y.z` IP.
3. On the Pi's row: **⋯ → Disable key expiry**. Otherwise the key expires after about 180 days and the headless Pi
   drops out of the tailnet – with no way to renew it remotely.

**iPhone:**

1. Install **Tailscale** from the App Store, log in with the same account, allow the VPN configuration.
2. Test: Wi-Fi off, open `http://100.x.y.z:8123` in Safari → HA login appears.
3. Tailscale app → **Settings → VPN On Demand** on, so the tunnel comes up automatically.
4. Keep key expiry **on** for the iPhone: re-login every ~180 days takes two taps, and a lost phone drops out of the
   tailnet by itself.

**Home Assistant app** (Companion App, App Store):

1. **Settings → Companion App → (server) → External URL:** `http://100.x.y.z:8123`
2. iPhone **Settings → Home Assistant → Location: Never** – the app is only used to control HA, no presence
   automations.

Without location the app cannot detect the home Wi-Fi and always uses the Tailscale address. That works at home too
(Tailscale connects directly within the LAN). For presence automations later: set location to **Always** and add the
local address as **Internal URL** with the home Wi-Fi under **SSIDs**.

**Security:**

- [ ] 2FA on the account used to log in to Tailscale – whoever has it gets into the tailnet
- [ ] MFA in HA (**Profile → Security → Multi-factor authentication → Authenticator app**). HA has no recovery
      codes – store the TOTP secret (text key below the QR code) in a password manager, e.g. as the 2FA field of the
      HA login in Proton Pass. Secure the password manager account itself with 2FA.
- [ ] Leave **Funnel** off and open no ports in the router – both would expose HA to the internet
- [ ] Lost phone: remove it in the admin console and delete its token in HA under **Profile → Security**
- Push notifications go through the HA relay and Apple – keep their texts free of sensitive details.

### 8. Backups to Nextcloud

Daily backups, kept on the Pi (fast restore after a bad update) and on a Nextcloud via WebDAV (survives a dead SD
card). Proton Drive does not work: no HA integration, no WebDAV.

**Nextcloud:**

1. Create a backup folder, e.g. `HA-Backups`.
2. **Personal settings → Security → Devices & sessions:** create an app password named `Home Assistant`.
3. WebDAV URL: **Files → Files settings → WebDAV**, e.g. `https://<nextcloud>/remote.php/dav/files/<username>/`.

**Home Assistant:**

1. **Settings → Devices & services → Add integration → WebDAV:**
   - **URL:** the WebDAV URL from above
   - **Username / Password:** Nextcloud username and the app password
   - **Backup path:** `/<backup-folder>`, e.g. `/HA-Backups`
2. **Settings → System → Backups → Settings** (`/config/backup/settings`):
   - **Schedule:** daily, time: system optimum
   - **Retention:** custom, 7 backups
   - **Locations:** this system **and** WebDAV
   - **Backup before updates:** on
   - **Encryption key:** download it and store it in the password manager – without it the Nextcloud copy cannot
     be restored.
3. Test: **Backup now → Automatic backup**, then check that a `.tar` file shows up in the Nextcloud folder.

Moving the Nextcloud later: only the URL in the WebDAV integration changes.

## Known pitfalls

- **DNS outage on restart:** With AdGuard on the Pi, the network has no DNS during HA updates/restarts. Add a secondary
  DNS in the router – then some ads occasionally slip through.
- **Zigbee/Thread stick:** connect it via a USB extension cable, otherwise USB 3 interferes with the radio.
- **Text files in the CONFIG folder** need Unix line endings (LF).

## License

[MIT](LICENSE)
