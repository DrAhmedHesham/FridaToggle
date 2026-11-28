<p align="center">
  <img src=".github/icon.png" width="96" alt="FridaToggle icon">
</p>

<h1 align="center">FridaToggle</h1>

<p align="center">
  Turn <code>frida-server</code> on and off from Control Center.<br>
  Rootless jailbreaks (Dopamine, palera1n) &middot; iOS 15 and up
</p>

---

I got tired of frida-server running as root in the background all the time, so I made a Control Center button for it. Tap it to start frida when you need it, tap again to stop it. When it's off, it stays off after a reboot too.

There are no settings. Install it, add **Frida Server** in Control Center, and that's it.

## Features

- One tap to start or stop frida-server
- Orange when it's running, grey when it's stopped
- Small banner at the top of the screen telling you it's on or off
- Stays off across reboots (sets `Disabled` in frida's launch daemon plist)
- Keeps itself in sync if you start or stop frida from the terminal
- Doesn't touch frida's listen address, it always stays on `127.0.0.1:27042`

## Requirements

- A rootless jailbreak (`/var/jb`). I use it on iOS 16.5 with Dopamine.
- [CCSupport](https://github.com/opa334/CCSupport)
- Frida from `https://build.frida.re`

## Install

1. Grab the `.deb` from [Releases](../../releases/latest) and open it in Sileo, Zebra or Filza. Or over SSH:
   ```sh
   dpkg -i com.drahmedhesham.fridatoggle_1.1.0_iphoneos-arm64.deb
   ```
2. Respring.
3. Go to **Settings > Control Center** and add **Frida Server**.

## Terminal

The package comes with a small helper you can use directly:

```sh
/var/jb/usr/libexec/fridactl status   # prints on/off
/var/jb/usr/libexec/fridactl on       # start now and at boot
/var/jb/usr/libexec/fridactl off      # stop now and keep it off at boot
```

## How it works

Control Center runs as `mobile`, which can't start or stop system daemons. So the button calls `fridactl`, a tiny setuid-root helper. I kept it as limited as I could:

- It only accepts `on`, `off` or `status`. Anything else is rejected.
- Paths and the daemon label are hard-coded, the environment is cleared, and there's no shell involved.
- The only file it writes is `/var/jb/Library/LaunchDaemons/re.frida.server.plist`.

App Store apps are sandboxed and can't run it.

## Building

You need [Theos](https://theos.dev) and an iOS 16.5 SDK.

```sh
make package FINALPACKAGE=1
```

## Uninstall

```sh
dpkg -r com.drahmedhesham.fridatoggle
```

Frida keeps whatever state it was in. If you want it starting at boot again, run `fridactl on` before removing the package.

## License

MIT
