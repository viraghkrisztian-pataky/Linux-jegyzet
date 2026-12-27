# Modern Bash Configuration

A practical, feature-rich and portable `.bashrc` configuration for Linux users, system administrators and DevOps enthusiasts.

Designed for **Debian, Ubuntu, Linux Mint and Kali Linux**, with a focus on productivity, usability and a clean terminal experience.

## Features

- **Two-line colored prompt** inspired by Kali Linux.
- Different prompt colors for root and regular users.
- Displays the exit status of the previous command.
- Improved command history with 10,000 entries.
- History synchronization between multiple terminal sessions.
- Enhanced Bash auto-completion.
- Case-insensitive TAB completion.
- Colored output for `ls`, `grep`, `diff` and `ip`.
- Useful directory navigation shortcuts.
- Interactive file operation aliases.
- Archive extraction helper.
- Network and system information commands.
- CPU and memory process monitoring shortcuts.
- Optional Rust/Cargo environment integration.

## Installation

### 1. Backup your existing configuration

```bash
cp ~/.bashrc ~/.bashrc.backup
```

### 2. Download the configuration

Get the file:

```bash
wget https://raw.githubusercontent.com/viraghkrisztian-pataky/Linux-jegyzet/refs/heads/main/basrc/bashrc
```

### 3. Install

```bash
cp .bashrc ~/.bashrc
```

### 4. Reload Bash

```bash
source ~/.bashrc
```

Alternatively, open a new terminal session.

## Available Commands

### System Information

| Command | Description |
|---|---|
| `sysinfo` | Displays system, uptime, memory, disk and network information |
| `ver` | Shows Linux distribution and kernel version |
| `topcpu` | Lists the top 10 CPU-consuming processes |
| `topmem` | Lists the top 10 memory-consuming processes |

### Network Administration

| Command | Description |
|---|---|
| `netinfo` | Displays network interfaces, routes and DNS configuration |
| `myip` | Shows local IP addresses |
| `publicip` | Displays the public IP address |
| `ports` | Lists listening TCP and UDP sockets |
| `listening` | Shows listening network ports |
| `routes` | Displays the routing table |
| `mounted` | Displays mounted filesystems |

### File Management

| Command | Description |
|---|---|
| `ll` | Detailed file listing |
| `la` | Lists all files, including hidden ones |
| `lt` | Sorts files by modification time |
| `lsize` | Sorts files by size |
| `du1` | Displays directory sizes |
| `extract FILE` | Extracts supported archive formats |
| `ff NAME` | Searches for files and directories |
| `ftext TEXT` | Recursively searches file contents |

### Directory Navigation

| Command | Description |
|---|---|
| `..` | Go up one directory |
| `...` | Go up two directories |
| `....` | Go up three directories |
| `home` | Go to the home directory |
| `up N` | Go up N directory levels |
| `mkcd NAME` | Creates a directory and enters it |

### Shell Utilities

| Command | Description |
|---|---|
| `h` | Displays command history |
| `psg NAME` | Searches running processes |
| `now` | Displays current date and time |
| `ebrc` | Opens `.bashrc` in the configured editor |
| `reload` | Reloads the Bash configuration |

## Prompt Preview

The prompt uses two lines to keep the terminal readable:

```text
┌──user㉿hostname [~/projects]
└─$ 
```

Root sessions use a different color scheme:

```text
┌──root㉿hostname [/etc]
└─# 
```

Failed commands display their exit status:

```text
[exit 127]
┌──user㉿hostname [~/projects]
└─$
```

## History Configuration

The configuration improves Bash history management:

- 10,000 commands in memory.
- 20,000 commands stored in the history file.
- Duplicate commands are removed.
- Commands beginning with a space are ignored.
- History is appended rather than overwritten.
- Multiple interactive sessions synchronize their history.

## Compatibility

| Distribution | Support |
|---|---|
| Debian 12 / 13 | Yes |
| Ubuntu | Yes |
| Linux Mint | Yes |
| Kali Linux | Yes |
| Other Bash-based Linux distributions | Expected, but not extensively tested |

**Requirements:**

- Bash 4 or newer recommended.
- Standard GNU/Linux command-line utilities.
- Optional: `curl`, `wget`, `tree`, `unzip`, `7z`, `unrar`.

Some optional commands require additional packages.

## Customization

Machine-specific aliases can be added to:

```bash
~/.bash_aliases
```

This keeps the main `.bashrc` clean and makes it easier to maintain the configuration across multiple machines.

The editor can be customized through:

```bash
export EDITOR=nano
export VISUAL=nano
```

## Safety Notes

- Interactive `cp`, `mv` and `rm` aliases provide additional confirmation.
- No automatic package installation is performed.
- No system configuration files are modified.
- The configuration only applies to interactive Bash sessions.
- Always keep a backup of your original `.bashrc`.

## License

MIT License

Feel free to use, modify and distribute this configuration.

Contributions, suggestions and improvements are welcome!

# SystemUpdate

A simple yet powerful Linux system maintenance and update script for Debian-based distributions.

`systemupdate` automates package updates, system cleanup, journal maintenance and rEFInd bootloader updates in a single command.

Designed for Linux users and system administrators who want to keep their systems up to date and clean with minimal effort.

## Features

- Updates package repositories.
- Performs a complete system upgrade using `apt full-upgrade`.
- Automatically removes unused packages.
- Cleans the APT package cache.
- Displays current system journal disk usage.
- Removes journal entries older than 30 days.
- Automatically detects and updates rEFInd when installed.
- Displays the currently running Linux kernel.
- Uses colored terminal output for better readability.

## Requirements

- Debian-based Linux distribution.
- APT package manager.
- Bash-compatible system environment with `/bin/sh`.
- `sudo` privileges.
- `systemd` journal (`journalctl`) for journal maintenance.
- Optional: rEFInd boot manager.

## Installation

### 1. Clone the repository

```bash
wget https://raw.githubusercontent.com/viraghkrisztian-pataky/Linux-jegyzet/refs/heads/main/basrc/systemupdate.sh
```

### 2. Install the script

Copy the script to `/usr/local/bin`:

```bash
sudo install -m 755 systemupdate /usr/local/bin/systemupdate
```

### 3. Run the updater

```bash
sudo systemupdate
```

## Usage

Simply execute:

```bash
sudo systemupdate
```

The script performs the following maintenance operations automatically.

### Update process

**1. Update package repositories**

```bash
sudo apt update
```

**2. Perform a full system upgrade**

```bash
sudo apt full-upgrade -y
```

**3. Remove unused packages**

```bash
sudo apt autoremove -y
```

**4. Clean package cache**

```bash
sudo apt autoclean -y
sudo apt clean
```

**5. Check system journal usage**

```bash
journalctl --disk-usage
```

**6. Remove journal entries older than 30 days**

```bash
sudo journalctl --vacuum-time=30d
```

**7. Update rEFInd (if installed)**

The script checks whether `refind-install` is available. If detected, it executes:

```bash
sudo refind-install
sudo refind-mkdefault
```

**8. Display current kernel version**

```bash
uname -r
```

## Example Output

```text
==> apt update...
==> Running full-upgrade...
==> Removing unused packages...
==> Cleaning package cache...
==> Checking journal size...
Archived and active journals take up ...
==> Removing journal logs older than 30 days...
==> Journal cleanup finished.
==> Updating rEFInd...
==> Current kernel: 6.x.x
==> All Updates & Cleanups Finished
```

The exact output depends on the system configuration and available updates.

## Important Notes

- `apt full-upgrade` may install or remove packages to complete dependency changes. Review package changes before running automated upgrades on critical systems.
- The script requires administrative privileges.
- Journal cleanup permanently removes older journal entries.
- rEFInd maintenance is performed only when `refind-install` is available.
- A reboot may be necessary after kernel or bootloader updates.
- This script is manually executed. It does not configure automatic updates or a systemd timer.

## Compatibility

| Distribution | Compatibility |
|---|---|
| Debian | Yes |
| Ubuntu | Yes |
| Linux Mint | Yes |
| Kali Linux | Yes |
| Other APT-based distributions | Expected, not extensively tested |

## License

MIT License

Free to use, modify and distribute.

Contributions and improvements are welcome!
