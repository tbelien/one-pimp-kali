# one-pimp-kali

Interactive post-install script for a fresh Kali Linux. It asks everything up front
in dialog windows, then installs unattended and finishes with a summary (what failed,
web UI addresses, reboot recommendation).

Inspired by [pimpmykali](https://github.com/Dewalt-arch/pimpmykali/tree/master)
and [one-kali-setup](https://github.com/mauzk0/one-kali-setup/tree/main).

## Usage

```bash
git clone https://github.com/tbelien/one-pimp-kali.git
cd one-pimp-kali
chmod +x kali-setup.sh
sudo ./kali-setup.sh
```

Run it as your regular user via `sudo`: per-user settings (`~/.zshrc`, `~/Git`,
Go tools, tmux) are then written to that user's home, not to `/root`.

> If the files were edited on Windows and the script fails with
> `bad interpreter: /bin/bash^M`, run `sed -i 's/\r$//' kali-setup.sh`.

## What the wizard offers

| Module   | Contents |
|----------|----------|
| update   | `apt full-upgrade` (also fixes a rotated Kali archive signing key automatically) |
| base     | `kali-linux-default` (for minimal/netinstall), guest tools for the detected hypervisor (VMware/KVM/VirtualBox/Hyper-V), Docker, Go, PowerShell, SecLists, Realtek RTL88xxAU driver, cvemap, nuclei-templates, `msfdb init` |
| utils    | jq, ripgrep, fzf, bat, btop, pipx, neovim, flameshot, keepassxc, rlwrap, ntpdate, mingw-w64, … |
| net      | nmap, masscan, naabu, wireshark/tshark (+ group), bettercap, dsniff, mitmproxy, yersinia, sslscan, testssl.sh, nuclei, dnsx, interactsh-client, ZAP |
| services | service enumeration clients: smbclient/rpcclient, smbmap, enum4linux(-ng), ldapsearch, NFS, redis, MySQL/MSSQL, xfreerdp3, VNC, SNMP (+ MIBs), IPMI, Oracle (odat, tnscmd10g), SMTP/finger enum, searchsploit |
| ad       | netexec, impacket, Responder, mitm6, evil-winrm, BloodHound + bloodhound-python, certipy, bloodyAD, kerbrute, windapsearch, Coercer, PetitPotam, ldapdomaindump, ldeep, pywhisker, pypykatz, PlumHound, DPAT |
| web      | ffuf, feroxbuster, gobuster, dirsearch, wfuzz, nikto, whatweb, wpscan, sqlmap, commix, Burp, httpx, katana, gowitness, EyeWitness, git-dumper, subjack/subzy, waybackurls, phpggc, BeEF, SSTImap, jwt_tool, PayloadsAllTheThings |
| wifi     | aircrack-ng, hcxtools/hcxdumptool, wifite, reaver/bully/pixiewps, mdk4, airgeddon, kismet (+ group), eaphammer, hostapd-mana, gpsd, kismon |
| osint    | amass 3.23.3 (binary), optionally amass from apt, theHarvester, recon-ng, sherlock, Maltego, SpiderFoot, metagoofil, sublist3r, assetfinder, dnsrecon/dnsenum/fierce, exiftool, shodan |
| pass     | hashcat, john, hydra, medusa, ncrack, crowbar, cewl, crunch, cupp, username-anarchy, hashid, wordlists + unpacked `rockyou.txt` |
| post     | ligolo-ng, chisel, proxychains4, sshuttle, socat, mimikatz, PowerSploit, nishang, windows-binaries, Sliver, PEASS-ng, PrivescCheck, LinEnum, optionally Empire and SharpCollection |
| dfir     | volatility3, yara, RegRipper, Autopsy, Sleuth Kit, oletools, binwalk, foremost, bulk_extractor |
| social   | GoPhish, swaks, evilginx2, SET |
| remote   | SSH (new host keys), xRDP, fail2ban (systemd backend), UFW firewall |
| vscode   | VS Code from the official Microsoft repository |
| nessus   | latest Nessus from tenable.com, optional activation code |
| gvm      | Greenbone/OpenVAS: install, custom user and password, optional network access |
| shell    | aliases (`zshrc_additions.txt`), tmux config + TPM + tmux-resurrect, optional tmux autostart |

The tool selection covers what is commonly used in pentests and incident response.
Packages missing from the Kali repositories are skipped (and listed in the summary).
For Go and Python tools the script tries apt first and falls back to `go install` /
`pipx install` only when the package is not available. Windows-only tools (Rubeus,
Seatbelt, Sysinternals, FTK Imager, …) are not installed; Rubeus/Seatbelt/SharpHound
are available in SharpCollection (optional, large repository).

The timezone and hostname are always configured; changing the user's password is optional.

**All** mode installs every module with its default selection; **Custom** mode lets
you pick individual modules and individual tools.

## Behaviour

- **Unattended:** all questions come first; apt runs non-interactively
  (preseeded `debconf`, `ufw --force`, no `dpkg-reconfigure`).
- **Resilient:** missing packages are skipped; if a batch install fails, packages
  are retried one by one and a broken package (e.g. a failed DKMS build) is removed
  so it doesn't block the rest. All failures are listed in the final summary.
- **Idempotent:** safe to re-run. Changes to `~/.zshrc`, `~/.profile` etc. live in
  marked blocks (`# >>> kali-setup:... >>>`) and are never duplicated; git
  repositories are just updated.
- **PostgreSQL:** after an upgrade the newest cluster is moved to port 5432
  automatically (required by both GVM and msfdb).
- **Log:** `/var/log/kali-setup.log` (mode 600).

## Files

- `kali-setup.sh` – main script
- `zshrc_additions.txt` – aliases added to `~/.zshrc`
- `profile_additions.txt` – PATH for Go binaries (`~/go/bin`)
- `dialogrc.txt` – wizard color scheme
- `legacy/` – previous versions of the scripts
