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
