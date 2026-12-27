#!/bin/sh

green=$(tput setaf 2)
yellow=$(tput setaf 3)
reset=$(tput sgr0)

echo "${yellow}==>${reset} apt update..."
sudo apt update

echo "${yellow}==>${reset} Running full-upgrade..."
sudo apt full-upgrade -y

echo "${yellow}==>${reset} Removing unused packages..."
sudo apt autoremove -y

echo "${yellow}==>${reset} Cleaning package cache..."
sudo apt autoclean -y
sudo apt clean

echo "${yellow}==>${reset} Checking journal size..."
journalctl --disk-usage

echo "${yellow}==>${reset} Removing journal logs older than 30 days..."
sudo journalctl --vacuum-time=30d

echo "${green}==>${reset} Journal cleanup finished."

# rEFInd frissítése, ha telepítve van
if command -v refind-install >/dev/null 2>&1; then
    echo "${yellow}==>${reset} Updating rEFInd..."
    sudo refind-install
    sudo refind-mkdefault
fi

echo "${green}==>${reset} Current kernel: $(uname -r)"
echo "${green}==>${reset} All Updates & Cleanups Finished"

