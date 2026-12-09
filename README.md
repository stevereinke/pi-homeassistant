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
| Network           | FRITZ!Box 7490 behind the LTE router, Pi wired | The Telekom LTE router (Huawei E5785, temporary until fiber) has no LAN port and cannot hand out a custom DNS. The old 7490 gets internet from it via Wi-Fi and provides the home network: LAN ports, DNS setting, final Wi-Fi name. |
| Remote access     | Tailscale add-on                           | No open ports, free, encrypted, works behind any router (LTE now, fiber later). Nabu Casa would cost money; port forwarding would expose HA directly. |
| DNS for AdGuard   | FRITZ!Box hands out the Pi as DNS + Tailscale DNS | Every home device shows up by name in AdGuard and can get its own rules. Tailscale DNS adds ad blocking on the road. Rejected: AdGuard as upstream of the FRITZ!Box (all queries appear as the FRITZ!Box), AdGuard as DHCP server (Pi down = no DHCP). |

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

- [ ] Reserve a fixed IP for the Pi in the router.
      Huawei E5785: `http://192.168.8.1/#/dhcp` → **Bind IP and MAC address**, use the Pi's current IP.
      FRITZ!Box: see [step 10](#10-interim-network-fritzbox-behind-the-lte-router).
- [ ] Set up automatic backups and keep a copy off the Pi – see [Backups to Nextcloud](#8-backups-to-nextcloud)
- [ ] Install the **AdGuard Home** add-on – see [Ad blocking with AdGuard Home](#9-ad-blocking-with-adguard-home)
- [ ] Later: move to a USB SSD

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

### 9. Ad blocking with AdGuard Home

**Add-on:**

1. **Settings → Add-ons → Add-on store → AdGuard Home → Install.**
2. **Info** tab: enable **Start on boot**, **Watchdog** (restarts AdGuard if it crashes – without DNS nothing loads),
   **Auto update** and **Show in sidebar**, then **Start**. No setup wizard; the dashboard opens from the sidebar.
3. Test from a machine on the LAN:

   ```bash
   dig +short @<IP> example.com       # normal IPs
   dig +short @<IP> doubleclick.net   # 0.0.0.0 = blocked
   ```

**Making devices use it:**

- **At home:** the FRITZ!Box hands out the Pi as DNS server – see [step 10](#10-interim-network-fritzbox-behind-the-lte-router).
  (The Huawei E5785 alone cannot: its DHCP page only has LAN IP, range, lease time and IP/MAC binding.)
- **On the road:** the tailnet hands out AdGuard as DNS to all Tailscale devices:

1. [Admin console → DNS](https://login.tailscale.com/admin/dns): **MagicDNS** on.
2. **Nameservers → Add nameserver → Custom:** the Pi's `100.x.y.z`, without "Restrict to domain".
3. **Global nameservers → Override DNS servers:** on – otherwise devices keep using the router's/carrier's DNS.
4. iPhone: Tailscale app → **Settings → Use Tailscale DNS** on (default).
5. Check: browse a bit, then look at the **Query log** in the AdGuard dashboard for requests from the iPhone.

If the Pi is down, Tailscale devices have no DNS: disconnect Tailscale until the Pi is back.

**Local names** (`fritz.box`, `<device>.fritz.box`): AdGuard would ask the internet, where `fritz.box` is a public AVM
host. **Settings → DNS settings:**

- **Upstream DNS servers:** add a line `[/fritz.box/]192.168.188.1` (keep the existing lines).
- **Private reverse DNS servers:** `192.168.188.1`, **Use private reverse DNS resolvers** on – the query log then shows
  device names instead of IPs.

### 10. Interim network: FRITZ!Box behind the LTE router

Until fiber, an old FRITZ!Box 7490 gets internet from the E5785 via Wi-Fi and provides the home network.

**FRITZ!Box:**

1. Laptop by cable to the FRITZ!Box, `http://192.168.178.1`. Reset: **System → Backup → Factory settings** (the 7490
   has no reset button). Log in with the password from the label, store a new one in the password manager.
2. Setup wizard → **Internet: Other internet providers → Existing access via WLAN**, pick the E5785's Wi-Fi, enter its
   password, IP settings automatic (DHCP), operating mode **router**.
3. In this mode the FRITZ!Box moves its home network to **`192.168.188.x`** and is reachable at `http://192.168.188.1`.
   Kept as is.
4. **WLAN → Wireless network:** the final Wi-Fi name and password (reuse them on the fiber router, then Wi-Fi devices
   reconnect by themselves). **Security:** WPA2 + WPA3, active Wi-Fi devices may communicate with each other: on,
   AVM Stick & Surf: off.
5. No guest Wi-Fi in this mode (only guest LAN on LAN 4) – see the fiber checklist.

**Moving the Pi:**

1. Make a backup, then **Settings → System → ⏻ → Shut down**, unplug once the green LED is calm.
   Meanwhile disconnect Tailscale on the iPhone (no DNS while the Pi is off).
2. LAN cable to the FRITZ!Box, power on, wait 3–5 minutes.
3. **Home network → Network → Network connections → homeassistant → edit → Always assign this network device the
   same IPv4 address.**
4. HA: **Settings → System → Network → `wlan0`**: IPv4 and IPv6 **disabled**, so the Pi is not also on the E5785's
   Wi-Fi. Leave `end0` (cable) alone.
5. **Restart the AdGuard add-on.** It keeps listening on the old IP until restarted – see Known pitfalls.
6. HA app: change or clear the **Internal URL** (step 7).

**DNS for all devices:**

1. **Home network → Network → Network settings → IPv4 settings → Local DNS server:** the Pi's IP.
2. **Restart the FRITZ!Box** (**System → Backup → Restart**) – before that it kept handing out itself as DNS.
3. Check from a client: `nmcli -f DHCP4 device show <interface> | grep domain_name_servers` shows the Pi's IP,
   `dig +short doubleclick.net` returns `0.0.0.0`.
4. AdGuard entries for local names – see step 9.


### 11. IKEA lights via the TRÅDFRI gateway

The existing IKEA devices (lamps, plugs, remotes) are Zigbee and paired to an old TRÅDFRI gateway. For now HA uses the
gateway; a Zigbee stick (Home Assistant Connect ZBT-2 + USB extension cable, ZHA) replaces it later.

| Option                       | Decision | Why                                                                                                     |
| ---------------------------- | -------- | ------------------------------------------------------------------------------------------------------- |
| TRÅDFRI gateway              | for now  | Costs nothing. Lamps and plugs work in HA; remotes keep switching their lamps directly via Zigbee.      |
| Zigbee stick (ZBT-2, ZHA)    | later    | Remotes deliver button presses to HA, no discontinued hub. Every device has to be re-paired once.       |
| DIRIGERA                     | no       | Another hub to buy; the stick does the same without one.                                                |

Limits of the gateway: remotes, shortcut buttons and motion sensors only report their battery in HA (no events), groups
from the IKEA app are not imported, and IKEA stopped developing the gateway (support promised until June 2026).

1. Gateway by LAN cable to the FRITZ!Box (100 Mbit/s port, enough). Fixed IP and a readable name in the FRITZ!Box.
2. HA: **Settings → Devices & services → Add integration → IKEA TRÅDFRI** (not *HomeKit Device* – that would lock the
   gateway to HA and block Apple Home). **Host:** the gateway's IP, **Security code:** the 16-character code on the
   label underneath (not the HomeKit code).
3. Identify each lamp/plug: open the device, toggle it, see which one reacts. Rename it `<Room> <Light>` and assign
   an area; let HA update the entity IDs.

### 12. Radiator thermostats: Shelly BLU TRV via BLU Gateway Gen3

The Shelly BLU TRVs talk Bluetooth to a **Shelly BLU Gateway Gen3**, which sits on Wi-Fi. HA only talks to the
gateway, locally through the **Shelly** integration; each TRV shows up as its own device with a climate entity
(target/current temperature, valve position, battery).

**Gateway:**

1. Place the gateway centrally between the radiators (Bluetooth range, walls dampen it). It is a USB-A stick and only
   needs power from the port, not data:
   - **USB wall charger** (any phone charger with a USB-A port, the stick plugs straight in): most flexible placement,
     any socket will do.
   - **FRITZ!Box USB 2.0 port:** fine if the FRITZ!Box is central enough. Not the USB 3.0 port (interferes with
     2.4 GHz, like Bluetooth). Moves along when the router is replaced for fiber.
   - **Not on the Pi:** a Pi restart would cut off all TRVs, and USB 3 interferes there too.

   If TRVs show a weak signal (RSSI worse than about −85 dBm) or keep going unavailable, move the gateway closer.
2. Power the gateway. It opens a Wi-Fi `ShellyBluGatewayG3-…`; connect to it and open `http://192.168.33.1`.
3. **Settings → WiFi:** pick the home Wi-Fi from step 10, enter the password and **turn on the Enable switch** – without
   it nothing happens. Save and wait until the status shows connected; the gateway then appears in the FRITZ!Box. It
   only supports 2.4 GHz. Then **Settings → Firmware:** update.
4. Set a device password (**Settings → Authentication**) and store it in the password manager.
5. FRITZ!Box: fixed IP and a readable name for the gateway (as in step 10).

**Removing the old heads (Danfoss):**

The old heads are beige Danfoss heads with "DANFOSS" on the cap. They are held by the **large metal hex nut** at the
bottom – not by the plastic ring, the black pin or the small tab, which do nothing. No water comes out; only the head
comes off.

1. Turn the head to maximum, so it no longer presses on the valve pin.
2. Unscrew the large hex nut counterclockwise with an open-end wrench or water pump pliers, then lift the head off.
3. Check the valve pin: it should press in easily and spring back. If it sticks, press it a few times.
4. Our valves have a standard M30×1.5 thread under the nut: the TRV screws on directly, **no adapter needed**. Other
   Danfoss valves need one; Danfoss's exchange brochure tells them apart: **RAV** (1965–1978) 34 mm neck, **RAVL**
   (1979–1986) 26 mm neck, **RA 2000** (from 1987) clamped with a hex screw or snap-on.

**Thermostats:**

1. The batteries come pre-installed: pull the plastic tab only when you are ready to mount and pair that TRV. Then
   screw it onto the valve (adapter only if needed, see above). It calibrates itself (watch the display); if it shows
   an error, recalibrate in the gateway's web UI or the Shelly app.
2. Open the gateway's web UI via its IP and add the TRVs with **+ BLE device**. To make a TRV show up there, take off
   its cap and press the button underneath. Only then are they paired: a mounted, calibrated TRV alone shows up
   neither in the gateway nor under Shelly in HA. Update their firmware from the gateway afterwards.

**Home Assistant:**

1. **Settings → Devices & services:** the gateway usually appears under **Discovered → Shelly**. Otherwise **Add
   integration → Shelly** with the gateway's IP and the device password.
2. HA also offers each TRV as a **BTHome** device under Discovered (it hears their Bluetooth directly): **Ignore**
   them – that would only give readings, not control, and duplicate every TRV.
3. Identify each TRV by changing its target temperature in HA and watching which display reacts. Name it after the
   radiator (e.g. `Heizung Küche`; two in one room: `Heizung Wohnzimmer links` / `… rechts`), assign the area, let HA update
   the entity IDs.

### 13. Heating schedule

One schedule helper for all rooms, a game-night toggle and one automation that applies both. The times are edited
with the mouse, so no YAML is needed for everyday changes; per-room temperatures live in the automation.

| Option                              | Decision | Why                                                                         |
| ----------------------------------- | -------- | --------------------------------------------------------------------------- |
| Schedule helper + automation        | yes      | Times editable in the UI; easy to add a second schedule (e.g. bathroom).    |
| All times as YAML in the automation | no       | Every change means editing YAML.                                            |
| Schedules in the TRVs / Shelly app  | no       | Would fight the HA schedule.                                                |

1. **Settings → Devices & services → Helpers → Create helper → Schedule**, name `Heizplan` (entity
   `schedule.heizplan`). Drag the comfort blocks per weekday, e.g. Mon–Fri 06:30–08:00 and 16:00–22:30, Sat–Sun
   08:00–23:00. Outside the blocks the setback temperature applies.
2. **Settings → Devices & services → Helpers → Create helper → Toggle**, name `Spieleabend`
   (`input_boolean.spieleabend`), and add it as a tile to the dashboard. On game nights it keeps living room and
   kitchen at 21 °C and the bathroom at 20 °C past the schedule; it switches itself off at 02:00.
3. **Automations → Create automation → ⋮ → Edit in YAML**, name `Heizautomatik`:

   ```yaml
   alias: Heizautomatik
   description: >-
     Setzt alle Heizungen nach dem Zeitplan "Heizplan" auf Komfort- oder Absenktemperatur.
     Schalter "Spieleabend" hält Wohnzimmer und Küche auf 21 °C und das Bad auf 20 °C, bis 02:00 Uhr.
     Zeiten im Zeitplan ändern, Temperaturen hier.
   mode: queued
   triggers:
     - trigger: state
       entity_id:
         - schedule.heizplan
         - input_boolean.spieleabend
       to: ~
     - trigger: homeassistant
       event: start
     - trigger: time
       at: "02:00:00"
       id: spieleabend_ende
   actions:
     - if: "{{ trigger.id == 'spieleabend_ende' }}"
       then:
         - action: input_boolean.turn_off
           target:
             entity_id: input_boolean.spieleabend
         - stop: Spieleabend beendet, das Ausschalten löst den Plan erneut aus.
     - variables:
         an: "{{ is_state('schedule.heizplan', 'on') }}"
         spiel: "{{ is_state('input_boolean.spieleabend', 'on') }}"
     - action: climate.set_temperature
       target:
         entity_id:
           - climate.heizung_wohnzimmer_links
           - climate.heizung_wohnzimmer_rechts
       data:
         temperature: "{{ 21 if an or spiel else 17 }}"
     - action: climate.set_temperature
       target:
         entity_id: climate.heizung_kuche
       data:
         temperature: "{{ 21 if spiel else (20 if an else 17) }}"
     - action: climate.set_temperature
       target:
         entity_id: climate.heizung_bad
       data:
         temperature: "{{ 22 if an else (20 if spiel else 18) }}"
   ```

   Behaviour: temperatures are set only when the schedule or the toggle switches and after an HA restart. Manual
   changes on a TRV or in HA stay until the next switch. **⋮ → Run** applies the current plan immediately.
4. Test: drag an extra block around the current time, save, watch the TRVs switch; delete only that block afterwards.
   The battery TRVs can take a few minutes to pick up a new target.

**Second user (e.g. family):** **Settings → People → Add person**, allow login, HA app on their phone. Editing
schedules needs **administrator** rights (helpers are admin-only); without them they can still change temperatures.
Remote control needs Tailscale on their phone and an invite to the tailnet (step 7).

## When switching to fiber

Telekom fiber, 300 Mbit/s. The fiber outlet needs a fiber modem (ONT) – the 7490 has none. Options: Telekom fiber
modem + 7490 on **LAN 1** (**Internet → Existing access via LAN**; the 7490 is near its limit at 300 Mbit/s and barely
gets updates), or a FRITZ!Box with built-in fiber modem (e.g. 5530/5590 Fiber). Avoid routers that cannot hand out a
custom DNS (Telekom Speedports usually cannot).

- [ ] New router: same Wi-Fi name and password as the 7490.
- [ ] Reserve the Pi's fixed IP again; set the Pi as **Local DNS server**, restart the router.
- [ ] If the Pi's IP changed: **restart the AdGuard add-on**, update `[/fritz.box/]…` and the private reverse DNS
      server in AdGuard to the new router IP, update the HA app's internal URL.
- [ ] Set up a guest Wi-Fi (**WLAN → Guest access**) – not available while a FRITZ!Box gets its internet via Wi-Fi.
- [ ] Decide on Tailscale DNS: keep it for ad blocking on the road, or turn off **Override DNS servers**.

## Known pitfalls

- **DNS outage on restart:** With AdGuard on the Pi, its clients have no DNS during HA updates/restarts. Tailscale
  devices: disconnect Tailscale briefly. Home network: wait, or temporarily clear the FRITZ!Box's local DNS server.
- **AdGuard stops answering after the Pi's IP changed:** the add-on fixes its listen addresses at start. The next
  "Apply" in the AdGuard settings then fails (`listen udp <old IP>:53: bind: cannot assign requested address` in the
  add-on log) and DNS is down for the whole network. Fix: restart the add-on after every IP change.
- **Zigbee/Thread stick:** connect it via a USB extension cable, otherwise USB 3 interferes with the radio.
- **State triggers on schedules:** without `to: ~` they also fire when the schedule's attributes change (e.g. after
  editing it), which resets all thermostats.
- **Text files in the CONFIG folder** need Unix line endings (LF).

## License

[MIT](LICENSE)
