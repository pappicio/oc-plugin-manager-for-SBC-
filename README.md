# OC Plugin Manager for SBC

> **Disclaimer**
>
> This program is provided "as is", without warranty of any kind, express or implied. Whoever installs or uses it does so entirely at
> their own risk and under their own full responsibility. To the maximum extent permitted by law, the author accepts no
> liability of any kind for any damage, loss or injury, direct or indirect, to the printer, to prints, to property, to data or
> to people, arising from installing it, using it or not being able to use it. By installing it you accept these terms.

`oc-plugin` for OpenCreator in **tunneled mode**: install, update and run plugins on the SBC (Raspberry Pi, Orange Pi, Radxa...) with the same command you have on the Creator.

> **Using tunneled mode? Install this first.** Without it no tunneled plugin can be installed or managed on the SBC.

> **OpenCreator now has its own `oc-plugin` for the SBC**, in new installs of [opencreator-tunnel](https://github.com/FlashForge-C5-Modding-Group/opencreator-tunnel). If you have that one you do not need this: the installer sees it and changes nothing.


## Which computer can be the SBC

Any one with Linux and systemd (Debian, Ubuntu, Raspberry Pi OS, Armbian, Mint), on the same network, with SSH on and a user that can use `sudo`: a Raspberry, an Orange Pi, a mini PC, an old notebook.

- **Without Klipper**: it runs the plugins for a printer in SoC mode. The API Server refuses to switch to tunneled mode, because nothing would drive the printer.
- **With Klipper and Moonraker** ([opencreator-tunnel](https://github.com/FlashForge-C5-Modding-Group/opencreator-tunnel)) and the USB cable: tunneled mode too. They can be installed later: the plugins that are already there are loaded at their next start.

The first plugin installed on the printer asks for it once: IP address, user, SSH port, password. It installs there the oc-plugin manager and the Mode Monitor, and links the two; after that nothing is asked any more. To add it later: **+ Add SBC** in the dashboard of the API Server.

## Install

One line, over SSH on the SBC, **as your normal user** (the one that owns Klipper, for example `pi`), not as root:

```sh
curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/install.sh | sh
```

It asks the `sudo` password if your system wants it. It does not restart Klipper or Moonraker.

<details>
<summary>Prefer to read the script first?</summary>

```sh
curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/install.sh -o install.sh
less install.sh
sh install.sh
```

</details>

## Update

**`oc-plugin` updates itself**: 3 minutes after the SBC starts and then every hour, it looks for a new official version.

- Only with the printer at rest: during a print, a pause or a calibration it waits for the next hour. The same if Moonraker does not answer.
- The new version is downloaded apart and tried on your plugins first. If it does not work, the one you have stays.
- Only the manager is updated. Plugins, Klipper and Moonraker are not touched or restarted: to update the plugins, `oc-plugin update`.

| Command | |
|---|---|
| `oc-plugin self-update` | look for a new version now |
| `oc-plugin self-update status` | on or off, version in use and last log lines |
| `oc-plugin self-update off` / `on` | turn automatic updates off and on |
| `oc-plugin self-update back` | go back to the version before |

Installed it before automatic updates? Run the install line again, once.

## Use

| Command | |
|---|---|
| `oc-plugin search` | plugins in the OpenCreator catalog |
| `oc-plugin install <id or link>` | install from the catalog or from a git link |
| `oc-plugin list` | installed plugins |
| `oc-plugin update` | update all plugins (or one: `oc-plugin update <id>`) |
| `oc-plugin status` | what is running |
| `oc-plugin logs <id>` | log of a plugin (`-f` to follow it) |
| `oc-plugin restart <id>` | restart a plugin |
| `oc-plugin disable <id>` / `enable <id>` | turn it off and on without removing it |
| `oc-plugin remove <id>` | uninstall it |

Never with `sudo`: `oc-plugin` asks for it when it is needed. Do not install, update or remove plugins during a print: some of them restart Klipper or Moonraker.

## Plugins to start with

- [oc-tunneled-kscreen-view](https://github.com/pappicio/oc-tunneled-kscreen-view): KlipperScreen in the browser, with touch
- [oc-tunneled-opi-pwm-fan](https://github.com/pappicio/oc-tunneled-opi-pwm-fan): PWM fan for the SBC, with web page and RPM

Only plugins made for the SBC work here. Those for the Creator (SoC), with `/usr/data` paths, must be installed on the Creator.

## Needs

- An SBC with OpenCreator in tunneled mode: Klipper, Moonraker and `printer_data` in the home folder of the user
- systemd and `sudo`
- `git`, `curl` and `python3`: if missing, the installer adds them with `apt`

## What it installs

| | |
|---|---|
| `~/oc-plugin-manager/` | the official `oc_plugin.py` with the files it needs (`oc_link.py`), unmodified, its launcher and `autoupdate.sh` |
| `~/printer_data/plugins/` | your plugins |
| `/usr/local/bin/oc-plugin` | the command |
| `oc-plugin-boot.service` | starts the plugins at boot |
| `oc-plugin-autoupdate.timer` and `.service` | update `oc-plugin` itself, at boot and every hour |
| `oc-plugin.conf` in `klipper.service.d` and `moonraker.service.d` | keeps plugin links and includes in order every time they start |

## If it does not work

- **`don't run as root`**: log in with your normal user, without `sudo`.
- **`klipper not found`**: you are using another user, or you are not on the SBC.
- **`oc-plugin: command not found`**: open a new SSH session.
- **`No module named 'oc_link'`**: run the install line again.
- **A plugin does not start**: `oc-plugin logs <id>`, or `journalctl -u oc-plugin-boot -n 30`.

## Moving to the official oc-plugin

OpenCreator now has [its own oc-plugin for the SBC](https://opencreatorcfw.github.io/cfw/rpi-klipper/link/), in `opencreator-tunnel`: it updates with opencreator-updater. On an SBC that has it, this installer uses that one. To move from this one, with nothing printing and after updating opencreator-updater in Fluidd or Mainsail:

```sh
curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/to-official.sh | sh
```

The plugins stay installed, in the same folder, with their settings. If something goes wrong, this one is put back.

## Uninstall

First remove the plugins with `oc-plugin remove <id>`, then:

```sh
curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/uninstall.sh | sh
```

## License

GNU General Public License v3.0 (GPL-3.0).

## Installed by the plugins too

The OpenCreator plugins of [pappicio](https://github.com/pappicio?tab=repositories) for the Creator 5 install this manager by themselves over SSH, if it is
missing on the SBC, followed by [oc-tunneled-mode-monitor](https://github.com/pappicio/oc-tunneled-mode-monitor).
This installer alone installs no plugin.
