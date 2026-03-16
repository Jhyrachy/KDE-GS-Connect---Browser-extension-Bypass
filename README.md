# GSConnect/KDEConnect Setup for Flatpak Browsers

A setup script to enable GSConnect and KDEConnect integration with Flatpak browsers on Linux.

## ⚠️ Important: Understanding This Workaround

This script implements a **temporary workaround** to a fundamental limitation in how Flatpak sandboxed browsers communicate with system services. **Please read this section carefully** before using this script.

### The Problem

Flatpak browsers (Firefox, Chrome, Vivaldi, etc.) run in an isolated sandbox environment for security reasons. This sandbox prevents direct access to:
- System D-Bus services
- Native messaging hosts
- System devices and files

GSConnect and KDEConnect are browser extensions that need to communicate with native services running on the host system to control your connected devices. However, Flatpak's sandbox blocks this communication completely.

### The Temporary Solution: flatpak-spawn

This script uses `flatpak-spawn --host` to create a bridge that allows the sandboxed browser to execute native messaging on the host system. While this enables GSConnect/KDEConnect to work, **it comes with significant security implications** (see Security Risks below).

### The Proper Solution (Not Yet Available)

The correct, permanent fix is the **WebExtensions XDG Desktop Portal** specification, which would allow:
- Browser extensions to communicate with native services through a sandboxed, controlled interface
- Explicit user permission prompts for sensitive operations
- Proper capability-based access control
- No need to grant broad Flatpak D-Bus access

**Status**: This portal is still in development and not yet widely implemented in GSConnect or KDEConnect.

---

## ⚡ Security Risks

By using this script, you are granting the browser's WebExtensions **direct access to execute commands on your host system** through `flatpak-spawn`. This means:

### What Could Go Wrong

1. **A malicious browser extension could**:
   - Execute arbitrary commands on your system
   - Read/write files on your home directory
   - Control connected devices via KDEConnect/GSConnect
   - Interact with other D-Bus services

2. **A compromised website could**:
   - Exploit a bug in the browser extension API to execute code
   - Access the full capabilities of GSConnect/KDEConnect
   - Perform actions on your connected devices

3. **Browser vulnerabilities**:
   - Any sandbox escape exploit could now access host system commands
   - The threat surface is significantly larger than intended

### Risk Mitigation

- **Only install trusted extensions** from official sources (GNOME Extensions, Firefox Add-ons, Chrome Web Store)
- **Regularly update** your browser, extensions, and system
- **Keep an eye on the WebExtensions XDG Desktop Portal** progress and switch to it once available
- **Consider your threat model**: Is the convenience worth the risk for your use case?
- **Uninstall immediately** if you stop needing GSConnect/KDEConnect

---

## Installation

### Prerequisites

- **Linux system** with Flatpak installed
- **At least one supported Flatpak browser**: LibreWolf, Firefox, Chromium, Google Chrome, Microsoft Edge, Brave, Vivaldi, or Opera
- **Either:**
  - **GSConnect**: GNOME Shell Extension (install from [extensions.gnome.org](https://extensions.gnome.org/extension/1319/gsconnect/))
  - **KDEConnect**: System package (`sudo apt install kdeconnect` on Debian/Ubuntu)

### Quick Start

1. **Make the script executable**:
   ```bash
   chmod +x setupGsconnect.sh
   ```

2. **Run the setup script**:
   ```bash
   ./setupGsconnect.sh
   ```

3. **Follow the interactive menu**:
   - Choose your browser
   - Select GSConnect or KDEConnect
   - Review the security warning
   - Confirm installation

4. **Restart your browser** for changes to take effect

### What The Script Does

The script automates the following steps:

1. **Detects installed browsers** and extensions/services
2. **Creates wrapper directories** in the Flatpak app directory
3. **Generates a wrapper script** (`gsconnect-wrapper.sh`) that uses `flatpak-spawn --host` to bridge the sandbox
4. **Creates a manifest file** that registers the native messaging host with the browser
5. **Grants Flatpak D-Bus permissions** to allow communication with the wrapper

This replaces manual configuration using Flatseal or `flatpak override` commands.

---

## Uninstallation

### Why Uninstall?

If you:
- No longer need GSConnect/KDEConnect
- Want to reduce security risks
- Suspect your browser/system may be compromised
- Want to wait for the WebExtensions XDG Desktop Portal

...you should uninstall this workaround.

### How to Uninstall

1. **Run the setup script**:
   ```bash
   ./setupGsconnect.sh
   ```

2. **Select option "2) Uninstall GSConnect/KDEConnect"**

3. **Choose your browser** and what to remove

4. **Confirm the uninstallation**

The script will:
- **Remove wrapper scripts** and manifest files
- **Revoke Flatpak D-Bus permissions** (closing the security gap)
- Display confirmation messages

### Manual Uninstallation

If you prefer to uninstall manually:

1. **Remove the wrapper directory**:
   ```bash
   rm -rf ~/.var/app/[BROWSER_APP_ID]/data/bin
   rm -rf ~/.var/app/[BROWSER_APP_ID]/.librewolf/native-messaging-hosts
   ```
   Replace `[BROWSER_APP_ID]` with the actual ID (e.g., `org.mozilla.firefox`)

2. **Revoke Flatpak permissions** (⚠️ IMPORTANT for security):
   ```bash
   # For GSConnect:
   flatpak override --user --remove --talk-name=org.freedesktop.Flatpak [BROWSER_APP_ID]
   
   # For KDEConnect:
   flatpak override --user --remove --talk-name=org.kde.kdeconnect.service [BROWSER_APP_ID]
   flatpak override --user --remove --talk-name=org.freedesktop.DBus.Properties [BROWSER_APP_ID]
   ```

---

## Supported Browsers

The script supports the following Flatpak browsers (only available ones will be shown):

- LibreWolf
- Firefox
- Chromium
- Google Chrome
- Microsoft Edge
- Brave
- Vivaldi
- Opera

---

## Troubleshooting

### GSConnect extension not found
- Install GNOME Shell Extension: https://extensions.gnome.org/extension/1319/gsconnect/
- Enable it in GNOME Settings
- Log out and back in

### KDEConnect not found
- Install via package manager:
  - Debian/Ubuntu: `sudo apt install kdeconnect`
  - Fedora: `sudo dnf install kdeconnect`
  - Arch: `sudo pacman -S kdeconnect`

### Browser still not connecting after setup
- Completely close and restart the browser
- Check that the extension is enabled
- Verify in browser developer tools that the extension page loads without errors

### Permission errors when running the script
- Ensure you're running as your user (not root)
- The script uses `--user` flag for Flatpak overrides

---

## Environment Details

- **Script Language**: Bash
- **Distribution**: Any Linux distribution with Flatpak support
- **Requires**: `flatpak` command-line tool
- **Optional**: Flatseal or similar tool for permission management (this script replaces the need for it)

---

## Technical Details

### Directory Structure Created

For each browser, the script creates:

```
~/.var/app/[BROWSER_APP_ID]/
├── data/
│   └── bin/
│       └── gsconnect-wrapper.sh          # Wrapper script using flatpak-spawn
└── .librewolf/
    └── native-messaging-hosts/
        └── org.gnome.shell.extensions.gsconnect.json  # Manifest file
```

### The Wrapper Script

The wrapper script at `~/.var/app/[BROWSER_APP_ID]/data/bin/gsconnect-wrapper.sh`:

```bash
#!/bin/bash
exec flatpak-spawn --host "/path/to/gsconnect/nativeMessagingHost.js" "$@"
```

This uses `flatpak-spawn --host` to execute the native messaging host on the host system (outside the sandbox), allowing the browser extension to communicate with it.

### The Manifest File

The manifest file registers the wrapper script with the browser's native messaging system:

```json
{
  "name": "org.gnome.shell.extensions.gsconnect",
  "path": "/path/to/wrapper/gsconnect-wrapper.sh",
  "type": "stdio",
  "allowed_extensions": ["gsconnect@andyholmes.github.io"]
}
```

---

## Future: WebExtensions XDG Desktop Portal

Once the [WebExtensions XDG Desktop Portal](https://github.com/flatpak/xdg-desktop-portal/issues/...) is implemented and adopted by GSConnect/KDEConnect, you will be able to:

1. Remove this workaround entirely
2. Grant permissions through a proper sandboxed portal
3. Have explicit user approval for each action
4. Avoid the security risks associated with `flatpak-spawn`

Until then, this workaround is the best available option for Flatpak browser integration.

---

## License

This script is provided as-is for educational and personal use. Use at your own risk.

## Contributing

Found an issue? Have suggestions? Feel free to improve this script!

---

## Disclaimer

**Use at your own risk.** This script implements a security workaround that grants browsers elevated privileges. By using it, you acknowledge the security risks and accept responsibility for any consequences. The authors provide no warranty or guarantees.
