#!/usr/bin/env bash
# =============================================================================
#  kali-setup.sh - interactive post-install script for a fresh Kali Linux
#
#  Usage:  sudo ./kali-setup.sh          (or just ./kali-setup.sh, it will ask for sudo)
#  Log:    /var/log/kali-setup.log
#
#  Asks for everything up front in dialog windows (modules, packages,
#  passwords, firewall, ...). Then it runs unattended and shows a summary.
#  The script is idempotent - it is safe to run it again (e.g. after a failure).
# =============================================================================

set -u
set -o pipefail

readonly SCRIPT_VERSION="2.0.0"
SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname -- "$SCRIPT_PATH")"
LOG_FILE="${LOG_FILE:-/var/log/kali-setup.log}"
START_TS=$(date +%s)

# ---------------------------------------------------------------------------
#  Module and tool catalog
#  Entry format:  "name|type|default(on/off)|description"
#  type:  apt             - package from the Kali repository (skipped if missing)
#         go:<module>     - go install <module>
#         aptgo:<module>  - from apt; if not available, go install <module>
#         aptpipx:<pkg>   - from apt; if not available, pipx install <pkg>
#         git:<url>       - git clone into ~/Git/<name>
#         fn:<function>   - custom install function
#  The selection covers tools commonly used in pentests and incident response.
# ---------------------------------------------------------------------------
MODULES=(
    "update|System update (apt full-upgrade)|on"
    "base|Base: kali-linux-default, VM tools, Docker, Go, SecLists, msfdb|on"
    "utils|Utilities: jq, ripgrep, fzf, btop, pipx, ntpdate, mingw, ...|on"
    "net|Network: nmap, masscan, wireshark, bettercap, nuclei, MITM, TLS|on"
    "services|Service enumeration: SMB, LDAP, SNMP, NFS, RDP, Oracle, SMTP, ...|on"
    "ad|Active Directory: netexec, impacket, certipy, bloodhound, bloodyAD, ...|on"
    "web|Web: ffuf, feroxbuster, sqlmap, wpscan, httpx, katana, gowitness, ...|on"
    "wifi|Wi-Fi: aircrack-ng, hcxtools, kismet, eaphammer, hostapd-mana, ...|on"
    "osint|OSINT: amass, theHarvester, recon-ng, sherlock, maltego, ...|on"
    "pass|Passwords: hashcat, john, hydra, cewl, wordlists + unpack rockyou|on"
    "post|Post-exploitation: ligolo-ng, chisel, mimikatz, PowerSploit, PEASS, ...|on"
    "dfir|DFIR: volatility3, yara, regripper, autopsy, oletools, ...|on"
    "social|Social engineering: gophish, swaks, evilginx2, SET|on"
    "remote|Remote access: SSH + xRDP + fail2ban + UFW firewall|on"
    "vscode|Visual Studio Code (official Microsoft repository)|on"
    "nessus|Tenable Nessus (latest .deb from tenable.com)|on"
    "gvm|Greenbone / OpenVAS (takes long, downloads GBs of data)|on"
    "shell|Zsh aliases + tmux config and plugins|on"
)
# modules that have a tool catalog (CAT_<name>)
TOOL_MODULES=(base utils net services ad web wifi osint pass post dfir social)

# shellcheck disable=SC2034  # catalogs are accessed via nameref
CAT_base=(
    "kali-linux-default|apt|on|Default Kali toolset (for minimal/netinstall)"
    "kali-linux-large|apt|off|Extended Kali toolset (tens of GB)"
    "vm-tools|fn:setup_vm_tools|on|Guest tools for the detected hypervisor"
    "docker|fn:setup_docker|on|Docker + compose (+ docker group)"
    "autoconf|apt|on|GNU autoconf"
    "automake|apt|on|GNU automake"
    "golang|apt|on|Go compiler (required for go install)"
    "jython|apt|on|Python for the JVM (Burp extensions)"
    "maven|apt|on|Java build tool"
    "powershell|apt|on|PowerShell (pwsh)"
    "xclip|apt|on|Clipboard from the terminal"
    "remmina|apt|on|RDP/VNC client"
    "fastfetch|apt|on|System info (neofetch successor)"
    "seclists|apt|on|SecLists wordlists"
    "realtek-rtl88xxau-dkms|apt|on|Alfa/Realtek USB Wi-Fi driver (DKMS)"
    "cvemap|go:github.com/projectdiscovery/cvemap/cmd/cvemap@latest|on|ProjectDiscovery cvemap (go)"
    "nuclei-templates|git:https://github.com/projectdiscovery/nuclei-templates.git|on|Nuclei templates (git)"
    "msfdb|fn:setup_msfdb|on|Initialize the Metasploit database"
)

CAT_utils=(
    "jq|apt|on|JSON processor"
    "ripgrep|apt|on|Fast grep (rg)"
    "fzf|apt|on|Fuzzy finder"
    "bat|apt|on|cat with syntax highlighting"
    "htop|apt|on|Process monitor"
    "btop|apt|on|System monitor"
    "ncdu|apt|on|Disk usage"
    "tree|apt|on|Directory tree"
    "net-tools|apt|on|ifconfig, netstat"
    "dnsutils|apt|on|dig, nslookup"
    "pipx|apt|on|Isolated Python applications"
    "python3-venv|apt|on|Python virtualenv"
    "python3-pip|apt|on|pip"
    "neovim|apt|on|Editor"
    "flameshot|apt|on|Screenshots for reports"
    "terminator|apt|on|Terminal with split panes"
    "keepassxc|apt|on|Password manager"
    "rlwrap|apt|on|History/readline for reverse shells"
    "p7zip-full|apt|on|7z archives"
    "zip|apt|on|zip"
    "ntpsec-ntpdate|apt|on|ntpdate (Kerberos clock skew)"
    "mingw-w64|apt|on|Cross-compile exploits for Windows"
    "gcc-multilib|apt|on|Compile 32-bit exploits"
)

CAT_net=(
    "nmap|apt|on|Port scanner"
    "masscan|apt|on|Very fast port scanner"
    "naabu|apt|on|Fast port scanner (ProjectDiscovery)"
    "netdiscover|apt|on|ARP discovery"
    "arp-scan|apt|on|ARP scan"
    "fping|apt|on|Ping sweep"
    "nbtscan|apt|on|NetBIOS scan"
    "tcpdump|apt|on|Packet capture"
    "wireshark|apt|on|Traffic analysis (+ wireshark group)"
    "tshark|apt|on|Wireshark in the terminal"
    "bettercap|apt|on|MITM framework"
    "dsniff|apt|on|arpspoof, macof, ..."
    "macchanger|apt|on|Change MAC address"
    "yersinia|apt|on|L2 attacks (STP, CDP, DTP, ...)"
    "mitmproxy|apt|on|HTTP(S) MITM proxy"
    "ettercap-graphical|apt|off|Ettercap"
    "sslscan|apt|on|TLS audit"
    "testssl.sh|apt|on|TLS audit"
    "ssh-audit|apt|on|SSH configuration audit"
    "sipvicious|apt|on|SIP/VoIP audit"
    "freeradius|apt|on|RADIUS server"
    "nuclei|apt|on|Template-based vulnerability scanner"
    "dnsx|aptgo:github.com/projectdiscovery/dnsx/cmd/dnsx@latest|on|DNS toolkit (ProjectDiscovery)"
    "interactsh-client|aptgo:github.com/projectdiscovery/interactsh/cmd/interactsh-client@latest|on|OOB interactions (blind SSRF/RCE)"
    "zaproxy|apt|on|OWASP ZAP"
)

CAT_services=(
    "smbclient|apt|on|SMB client"
    "samba-common-bin|apt|on|rpcclient, net"
    "smbmap|apt|on|SMB share mapper"
    "enum4linux|apt|on|SMB/RPC enumeration"
    "enum4linux-ng|apt|on|SMB/RPC enumeration (new version)"
    "ldap-utils|apt|on|ldapsearch"
    "nfs-common|apt|on|showmount, mount NFS"
    "rsync|apt|on|rsync"
    "redis-tools|apt|on|redis-cli"
    "default-mysql-client|apt|on|MySQL client"
    "sqsh|apt|on|MSSQL client"
    "freerdp3-x11|apt|on|xfreerdp3"
    "rdesktop|apt|on|RDP client"
    "tigervnc-viewer|apt|on|VNC client"
    "rdp-sec-check|apt|on|RDP audit"
    "snmp|apt|on|snmpwalk, snmpbulkwalk"
    "snmp-mibs-downloader|fn:setup_snmp_mibs|on|SNMP MIBs (readable OIDs)"
    "snmpcheck|apt|on|snmp-check"
    "onesixtyone|apt|on|SNMP community brute force"
    "braa|apt|on|Mass SNMP scanner"
    "ipmitool|apt|on|IPMI"
    "odat|apt|on|Oracle Database Attacking Tool"
    "oscanner|apt|on|Oracle scanner"
    "tnscmd10g|apt|on|Oracle TNS"
    "smtp-user-enum|apt|on|SMTP user enumeration"
    "finger|apt|on|finger client"
    "finger-user-enum|apt|on|finger user enumeration"
    "ftp|apt|on|FTP client"
    "tftp-hpa|apt|on|TFTP client"
    "telnet|apt|on|telnet"
    "exploitdb|apt|on|searchsploit"
)

CAT_ad=(
    "netexec|apt|on|NetExec (nxc)"
    "crackmapexec|apt|on|CrackMapExec (legacy, if still in the repo)"
    "impacket-scripts|apt|on|Impacket (secretsdump, ntlmrelayx, ...)"
    "python3-impacket|apt|on|Impacket library"
    "responder|apt|on|LLMNR/NBT-NS poisoning"
    "mitm6|apt|on|IPv6 DNS takeover"
    "evil-winrm|apt|on|WinRM shell"
    "bloodhound|apt|on|BloodHound (run bloodhound-setup after install)"
    "bloodhound.py|apt|on|bloodhound-python ingestor"
    "certipy-ad|apt|on|AD CS attacks"
    "bloodyad|aptpipx:bloodyAD|on|AD privesc/ACL tool"
    "kerbrute|aptgo:github.com/ropnop/kerbrute@latest|on|Kerberos enumeration/spraying"
    "windapsearch|aptgo:github.com/ropnop/go-windapsearch/cmd/windapsearch@latest|on|LDAP enumeration"
    "coercer|apt|on|Authentication coercion"
    "petitpotam|apt|on|PetitPotam"
    "ldapdomaindump|apt|on|Dump AD via LDAP"
    "ldeep|apt|on|LDAP enumeration"
    "adidnsdump|apt|on|Dump AD-integrated DNS"
    "pywhisker|apt|on|Shadow Credentials"
    "python3-pypykatz|apt|on|pypykatz (Mimikatz in Python)"
    "gpp-decrypt|apt|on|Decrypt GPP passwords"
    "krb5-user|apt|on|klist, kinit"
    "PlumHound|git:https://github.com/PlumHound/PlumHound.git|on|BloodHound reports (git)"
    "DPAT|git:https://github.com/clr2of8/DPAT.git|on|Domain Password Audit Tool (git)"
)

CAT_web=(
    "ffuf|apt|on|Fuzzer"
    "feroxbuster|apt|on|Recursive content discovery"
    "gobuster|apt|on|Directory/DNS/vhost brute force"
    "dirsearch|apt|on|Content discovery"
    "dirb|apt|on|Content discovery"
    "wfuzz|apt|on|Fuzzer"
    "nikto|apt|on|Web scanner"
    "whatweb|apt|on|Web fingerprinting"
    "wpscan|apt|on|WordPress scanner"
    "sqlmap|apt|on|SQL injection"
    "commix|apt|on|Command injection"
    "burpsuite|apt|on|Burp Suite Community"
    "cyberchef|apt|on|CyberChef (offline)"
    "subfinder|apt|on|Subdomain discovery"
    "httpx-toolkit|apt|on|HTTP prober (ProjectDiscovery httpx)"
    "katana|aptgo:github.com/projectdiscovery/katana/cmd/katana@latest|on|Web crawler"
    "gowitness|aptgo:github.com/sensepost/gowitness@latest|on|Web screenshots"
    "eyewitness|apt|on|Web screenshots"
    "git-dumper|apt|on|Dump exposed .git"
    "subjack|apt|on|Subdomain takeover"
    "subzy|aptgo:github.com/PentestPad/subzy@latest|on|Subdomain takeover"
    "waybackurls|aptgo:github.com/tomnomnom/waybackurls@latest|on|URLs from the Wayback Machine"
    "phpggc|apt|on|PHP deserialization gadget chains"
    "beef-xss|apt|on|Browser Exploitation Framework"
    "SSTImap|git:https://github.com/vladko312/SSTImap.git|on|SSTI exploitation (git)"
    "jwt_tool|git:https://github.com/ticarpi/jwt_tool.git|on|JWT attacks (git)"
    "PayloadsAllTheThings|git:https://github.com/swisskyrepo/PayloadsAllTheThings.git|on|Payloads and cheat sheets (git)"
)

CAT_wifi=(
    "aircrack-ng|apt|on|airmon/airodump/aireplay/aircrack"
    "hcxtools|apt|on|hcxpcapngtool (PMKID/handshake -> hashcat)"
    "hcxdumptool|apt|on|Capture PMKID/handshakes"
    "wifite|apt|on|Automated Wi-Fi attacks"
    "reaver|apt|on|WPS attacks (+ wash)"
    "bully|apt|on|WPS attacks"
    "pixiewps|apt|on|WPS Pixie Dust"
    "mdk4|apt|on|Deauth/beacon flood"
    "airgeddon|apt|on|Wi-Fi audit framework"
    "iw|apt|on|Wi-Fi interface configuration"
    "kismet|apt|on|Wireless sniffer/IDS (+ kismet group)"
    "eaphammer|apt|on|WPA2-Enterprise attacks"
    "hostapd-mana|apt|on|Rogue AP"
    "horst|apt|on|Wi-Fi analyzer"
    "asleap|apt|on|LEAP/PPTP cracker"
    "gpsd|apt|on|GPS daemon"
    "gpsd-clients|apt|on|GPS clients"
    "gpsd-tools|apt|on|GPS tools"
    "kismon|git:https://github.com/Kismon/kismon.git|on|GUI client for Kismet (git)"
)

CAT_osint=(
    "amass-v3|fn:install_amass_v3|on|Amass 3.23.3 (binary, replaces the apt version)"
    "amass|apt|off|Amass from the repository (newer v4+)"
    "theharvester|apt|on|Emails, subdomains, hosts"
    "recon-ng|apt|on|OSINT framework"
    "sherlock|apt|on|Username search"
    "maltego|apt|on|Maltego"
    "spiderfoot|apt|on|Automated OSINT"
    "metagoofil|apt|on|Document metadata"
    "sublist3r|apt|on|Subdomain enumeration"
    "assetfinder|aptgo:github.com/tomnomnom/assetfinder@latest|on|Domain and subdomain discovery"
    "dnsrecon|apt|on|DNS enumeration"
    "dnsenum|apt|on|DNS enumeration"
    "fierce|apt|on|DNS enumeration"
    "whois|apt|on|whois"
    "libimage-exiftool-perl|apt|on|exiftool"
    "python3-shodan|apt|on|Shodan CLI"
)

CAT_pass=(
    "hashcat|apt|on|GPU cracking"
    "john|apt|on|John the Ripper (+ *2john)"
    "hydra|apt|on|Online brute force"
    "medusa|apt|on|Online brute force"
    "ncrack|apt|on|Online brute force"
    "crowbar|apt|on|Brute force RDP/VNC/SSH keys"
    "cewl|apt|on|Wordlist from a website"
    "crunch|apt|on|Wordlist generator"
    "cupp|apt|on|Wordlist from personal info"
    "username-anarchy|apt|on|Username generator"
    "hashid|apt|on|Hash identification"
    "name-that-hash|apt|on|Hash identification"
    "wordlists|apt|on|Kali wordlists"
    "rockyou|fn:setup_rockyou|on|Unpack /usr/share/wordlists/rockyou.txt"
)

CAT_post=(
    "ligolo-ng|apt|on|Tunneling/pivoting"
    "chisel|apt|on|Tunneling over HTTP"
    "proxychains4|apt|on|Proxychains"
    "sshuttle|apt|on|VPN over SSH"
    "socat|apt|on|socat"
    "netcat-traditional|apt|on|nc"
    "mimikatz|apt|on|Mimikatz (Windows binaries)"
    "powersploit|apt|on|PowerView, PowerUp, ..."
    "nishang|apt|on|Offensive PowerShell scripts"
    "windows-binaries|apt|on|Windows binaries (nc.exe, ...)"
    "webshells|apt|on|Webshells"
    "linux-exploit-suggester|apt|on|Linux privesc"
    "sliver|apt|on|C2 framework"
    "powershell-empire|apt|off|Empire C2"
    "starkiller|apt|off|GUI for Empire"
    "PEASS-ng|git:https://github.com/peass-ng/PEASS-ng.git|on|LinPEAS / WinPEAS (git)"
    "PrivescCheck|git:https://github.com/itm4n/PrivescCheck.git|on|Windows privesc (git)"
    "LinEnum|git:https://github.com/rebootuser/LinEnum.git|on|Linux privesc (git)"
    "SharpCollection|git:https://github.com/Flangvik/SharpCollection.git|off|Rubeus, Seatbelt, SharpHound, ... (git, large)"
)

CAT_dfir=(
    "volatility3|aptpipx:volatility3|on|Memory analysis"
    "yara|apt|on|YARA"
    "regripper|apt|on|Registry analysis"
    "autopsy|apt|on|Forensics GUI"
    "sleuthkit|apt|on|The Sleuth Kit"
    "python3-oletools|apt|on|olevba, oleid (Office macros)"
    "binwalk|apt|on|Firmware/file analysis"
    "foremost|apt|on|File carving"
    "bulk-extractor|apt|on|Artifact extraction"
    "ewf-tools|apt|on|E01 images"
    "sqlitebrowser|apt|on|SQLite browser"
)

CAT_social=(
    "gophish|apt|on|Phishing campaigns"
    "swaks|apt|on|SMTP testing"
    "evilginx2|apt|on|AitM phishing"
    "set|apt|on|Social-Engineer Toolkit"
)

# Ports that can be opened in the firewall: "tag|port|description|default"
FW_PORTS=(
    "ssh|22/tcp|SSH|on"
    "rdp|3389/tcp|xRDP (remote desktop)|on"
    "nessus|8834/tcp|Nessus web UI|off"
    "gvm|9392/tcp|Greenbone web UI|off"
)

# ---------------------------------------------------------------------------
#  State
# ---------------------------------------------------------------------------
declare -A MOD=()        # selected modules
declare -A SEL=()        # selected catalog items
declare -A FW_OPEN=()    # ports reachable from the network
FAILED=()
WARNINGS=()
NOTES=()

CFG_MODE="all"
CFG_TZ="Europe/Prague"
CFG_HOSTNAME=""
CFG_USER_PW=""
CFG_SSH_REGEN=1
CFG_FW_POLICY="deny"
CFG_NESSUS_CODE=""
CFG_GVM_USER="admin"
CFG_GVM_PW=""
CFG_GVM_LISTEN_ALL=0
CFG_TMUX_AUTOSTART=1
GO_READY=0

# ---------------------------------------------------------------------------
#  Output and logging
# ---------------------------------------------------------------------------
if [[ -t 1 ]]; then
    C_RST=$'\e[0m'; C_RED=$'\e[1;31m'; C_GRN=$'\e[1;32m'
    C_YEL=$'\e[1;33m'; C_BLU=$'\e[1;34m'; C_CYN=$'\e[1;36m'
else
    C_RST=""; C_RED=""; C_GRN=""; C_YEL=""; C_BLU=""; C_CYN=""
fi

info()    { printf '%s[*]%s %s\n' "$C_BLU" "$C_RST" "$*"; }
ok()      { printf '%s[+]%s %s\n' "$C_GRN" "$C_RST" "$*"; }
warn()    { printf '%s[!]%s %s\n' "$C_YEL" "$C_RST" "$*"; WARNINGS+=("$*"); }
err()     { printf '%s[-]%s %s\n' "$C_RED" "$C_RST" "$*"; }
section() { printf '\n%s======== %s ========%s\n' "$C_CYN" "$*" "$C_RST"; }
note()    { NOTES+=("$*"); }

# try "description" command [args...]
# Runs the command, logs the result and records failures for the summary.
# (Arguments are not printed - they may contain passwords.)
try() {
    local desc=$1; shift
    info "$desc"
    if "$@"; then
        ok "$desc"
        return 0
    else
        local rc=$?
        err "$desc (exit code $rc)"
        FAILED+=("$desc")
        return "$rc"
    fi
}

is_mod() { [[ -n ${MOD[$1]:-} ]]; }
is_sel() { [[ -n ${SEL[$1]:-} ]]; }

# ---------------------------------------------------------------------------
#  Helpers: user, apt, files, git
# ---------------------------------------------------------------------------
require_root() {
    if [[ $EUID -ne 0 ]]; then
        if command -v sudo >/dev/null 2>&1; then
            echo "This script needs root - re-running via sudo..."
            exec sudo -- bash "$SCRIPT_PATH" "$@"
        fi
        echo "Run the script as root (sudo $0)." >&2
        exit 1
    fi
}

detect_user() {
    TARGET_USER="${SUDO_USER:-}"
    if [[ -z $TARGET_USER || $TARGET_USER == root ]]; then
        TARGET_USER=$(logname 2>/dev/null || true)
    fi
    if [[ -z $TARGET_USER || $TARGET_USER == root ]]; then
        TARGET_USER=$(getent passwd 1000 | cut -d: -f1)
    fi
    [[ -n $TARGET_USER ]] || TARGET_USER=root
    TARGET_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
    TARGET_GROUP=$(id -gn "$TARGET_USER")
    REPO_DIR="$TARGET_HOME/Git"
}

# Run a command as the target (unprivileged) user
as_user() {
    sudo -u "$TARGET_USER" -H -- env \
        "PATH=$TARGET_HOME/go/bin:$TARGET_HOME/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
        "GOPATH=$TARGET_HOME/go" \
        "$@"
}

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a
export NEEDRESTART_SUSPEND=1
export APT_LISTCHANGES_FRONTEND=none
APT_OPTS=(-y -q
    -o Dpkg::Options::=--force-confdef
    -o Dpkg::Options::=--force-confold
    -o DPkg::Lock::Timeout=600)

apt_get() { apt-get "${APT_OPTS[@]}" "$@"; }

pkg_installed() {
    [[ $(dpkg-query -W -f='${Status}' "$1" 2>/dev/null) == "install ok installed" ]]
}

pkg_available() {
    local cand
    cand=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
    [[ -n $cand && $cand != "(none)" ]]
}

# apt update + automatic fix for a rotated Kali archive signing key (2025)
apt_update() {
    local out rc
    out=$(apt-get -o DPkg::Lock::Timeout=600 update 2>&1); rc=$?
    printf '%s\n' "$out"
    if grep -qE 'NO_PUBKEY|EXPKEYSIG|KEYEXPIRED|is not signed' <<<"$out"; then
        warn "Repository signing key problem - downloading the current Kali archive keyring"
        if wget -q -O /tmp/kali-archive-keyring.gpg https://archive.kali.org/archive-keyring.gpg; then
            install -m 644 /tmp/kali-archive-keyring.gpg /usr/share/keyrings/kali-archive-keyring.gpg
            rm -f /tmp/kali-archive-keyring.gpg
            apt-get -o DPkg::Lock::Timeout=600 update; rc=$?
        fi
    fi
    return "$rc"
}

# apt_install pkg... - installs available packages, skips missing ones.
# If the batch fails, retries packages one by one and removes broken ones
# so they don't block further installs.
apt_install() {
    local p avail=()
    for p in "$@"; do
        if pkg_installed "$p"; then
            continue
        elif pkg_available "$p"; then
            avail+=("$p")
        else
            warn "Package '$p' is not in the repositories - skipping"
        fi
    done
    if ((${#avail[@]} == 0)); then
        ok "Already installed: $*"
        return 0
    fi
    info "apt install: ${avail[*]}"
    if apt_get install "${avail[@]}"; then
        ok "Installed: ${avail[*]}"
        return 0
    fi
    warn "Batch install failed - retrying packages one by one"
    dpkg --configure -a || true
    local rc=0
    for p in "${avail[@]}"; do
        pkg_installed "$p" && continue
        if apt_get install "$p"; then
            ok "Installed: $p"
        else
            err "Install failed: $p"
            FAILED+=("apt: $p")
            rc=1
            # remove the broken package (e.g. a failed DKMS build)
            apt_get purge "$p" >/dev/null 2>&1 || dpkg --remove --force-remove-reinstreq "$p" >/dev/null 2>&1 || true
            dpkg --configure -a || true
        fi
    done
    return "$rc"
}

# Insert/update a marked block in a file (idempotent)
put_block() {
    local file=$1 id=$2 content=$3
    local begin="# >>> kali-setup:$id >>>" end="# <<< kali-setup:$id <<<"
    remove_block "$file" "$id"
    printf '%s\n%s\n%s\n' "$begin" "$content" "$end" >> "$file"
}

remove_block() {
    local file=$1 id=$2
    local begin="# >>> kali-setup:$id >>>" end="# <<< kali-setup:$id <<<"
    [[ -f $file ]] || { touch "$file"; return 0; }
    local tmp; tmp=$(mktemp)
    awk -v b="$begin" -v e="$end" '$0==b{skip=1;next} $0==e{skip=0;next} !skip' "$file" > "$tmp"
    cat "$tmp" > "$file"   # keeps the file's owner and permissions
    rm -f "$tmp"
}

# Content of a helper file next to the script (without Windows CRLF)
read_asset() {
    local f="$SCRIPT_DIR/$1"
    if [[ -f $f ]]; then
        tr -d '\r' < "$f"
    else
        warn "File $1 not found next to the script - skipping"
        return 1
    fi
}

user_file_block() {   # file_in_home id content
    local f="$TARGET_HOME/$1"
    put_block "$f" "$2" "$3"
    chown "$TARGET_USER:$TARGET_GROUP" "$f"
}

git_sync() {   # url dest
    local url=$1 dest=$2
    if [[ -d $dest/.git ]]; then
        as_user git -C "$dest" pull --ff-only -q
    else
        as_user mkdir -p "$(dirname "$dest")" && as_user git clone --depth 1 -q "$url" "$dest"
    fi
}

ensure_go() {
    ((GO_READY)) && return 0
    command -v go >/dev/null 2>&1 || apt_install golang
    # PATH for Go binaries (~/go/bin)
    local profile_add
    profile_add=$(read_asset profile_additions.txt) || \
        profile_add=$'if [ -d "$HOME/go/bin" ] ; then\n    PATH="$HOME/go/bin:$PATH"\nfi'
    user_file_block .profile gopath "$profile_add"
    user_file_block .zshrc gopath "$profile_add"
    user_file_block .bashrc gopath "$profile_add"
    GO_READY=1
    command -v go >/dev/null 2>&1
}

primary_ip() {
    ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i=="src") {print $(i+1); exit}}'
}

# After a full-upgrade a new PostgreSQL cluster often ends up on port 5433
# while the old one stays on 5432. GVM and msfdb want the newest on 5432.
pg_fix_ports() {
    command -v pg_lsclusters >/dev/null 2>&1 || return 0
    local newest ver name port want next=5433 changed=0
    newest=$(pg_lsclusters -h | awk '{print $1}' | sort -V | tail -n1)
    [[ -n $newest ]] || return 0
    while read -r ver name port _; do
        if [[ $ver == "$newest" && $name == main ]]; then
            want=5432
        else
            want=$next; next=$((next + 1))
        fi
        if [[ $port != "$want" ]]; then
            info "PostgreSQL $ver/$name: port $port -> $want"
            pg_conftool "$ver" "$name" set port "$want"
            changed=1
        fi
    done < <(pg_lsclusters -h)
    if ((changed)); then
        systemctl restart postgresql
    fi
    return 0
}

# ---------------------------------------------------------------------------
#  Dialogs
# ---------------------------------------------------------------------------
DLG_BACKTITLE="Kali Setup v$SCRIPT_VERSION"

dlg() { dialog --cr-wrap --no-collapse --backtitle "$DLG_BACKTITLE" "$@" 3>&1 1>&2 2>&3; }

confirm_quit() {
    dialog --backtitle "$DLG_BACKTITLE" --title "Quit?" --defaultno \
        --yesno "Do you really want to quit the wizard?\n\nNothing has been changed yet." 9 50
    case $? in
        0) clear; echo "Cancelled by user, nothing was changed."; exit 0 ;;
        1) return 0 ;;
        *) dialog_abort 255 ;;
    esac
}

module_title() {   # module_name -> description from MODULES
    local e name desc def
    for e in "${MODULES[@]}"; do
        IFS='|' read -r name desc def <<<"$e"
        [[ $name == "$1" ]] && { echo "${desc%%:*}"; return; }
    done
    echo "$1"
}

# pick_catalog "title" ARRAY_NAME  -> fills SEL
pick_catalog() {
    local title=$1
    local -n _cat=$2
    local args=() e name type def desc out
    for e in "${_cat[@]}"; do
        IFS='|' read -r name type def desc <<<"$e"
        args+=("$name" "$desc" "$def")
    done
    while true; do
        if out=$(dlg --title "$title" --separate-output \
            --checklist "SPACE to select/deselect, ENTER to confirm:" 0 0 0 "${args[@]}"); then
            break
        fi
        confirm_quit
    done
    while IFS= read -r name; do
        [[ -n $name ]] && SEL[$name]=1
    done <<<"$out"
}

select_defaults() {
    local -n _cat=$1
    local e name type def desc
    for e in "${_cat[@]}"; do
        IFS='|' read -r name type def desc <<<"$e"
        [[ $def == on ]] && SEL[$name]=1
    done
    return 0
}

ask_input() {   # title text default -> REPLY_IN
    local out
    while true; do
        if out=$(dlg --title "$1" --inputbox "$2" 10 70 "$3"); then
            REPLY_IN=$out
            return 0
        fi
        confirm_quit
    done
}

ask_yesno() {   # title text default(1/0) -> exit code 0 = yes
    local def=()
    [[ $3 == 0 ]] && def=(--defaultno)
    dlg --title "$1" "${def[@]}" --yesno "$2" 0 0
}

ask_password() {   # title text allow_empty(1/0) -> REPLY_PW
    local p1 p2
    while true; do
        if ! p1=$(dlg --title "$1" --insecure --passwordbox "$2" 11 70); then
            confirm_quit; continue
        fi
        if [[ -z $p1 ]]; then
            if [[ $3 == 1 ]]; then REPLY_PW=""; return 0; fi
            dlg --title "$1" --msgbox "The password must not be empty." 6 40
            continue
        fi
        if ! p2=$(dlg --title "$1" --insecure --passwordbox "Enter the password again to confirm:" 9 70); then
            confirm_quit; continue
        fi
        if [[ $p1 != "$p2" ]]; then
            dlg --title "$1" --msgbox "Passwords do not match, try again." 6 45
            continue
        fi
        REPLY_PW=$p1
        return 0
    done
}

setup_dialog_theme() {
    [[ -n ${NO_THEME:-} ]] && return 0
    if [[ -f $SCRIPT_DIR/dialogrc.txt ]]; then
        DIALOGRC_TMP=$(mktemp)
        tr -d '\r' < "$SCRIPT_DIR/dialogrc.txt" > "$DIALOGRC_TMP"
        export DIALOGRC="$DIALOGRC_TMP"
    fi
}

# ---------------------------------------------------------------------------
#  Pre-flight checks
# ---------------------------------------------------------------------------
preflight() {
    if [[ ! -t 0 || ! -t 1 ]]; then
        echo "This script is interactive - run it in a terminal." >&2
        exit 1
    fi

    echo "[*] Checking internet connectivity..."
    if ! curl -sS --max-time 15 -o /dev/null http://http.kali.org/ 2>/dev/null \
        && ! getent hosts http.kali.org >/dev/null 2>&1; then
        echo "[!] http.kali.org is not reachable (no internet, DNS or proxy issue)." >&2
        local ans
        read -r -p "    Continue anyway? [y/N] " ans
        [[ $ans == [yYaA]* ]] || exit 1
    fi

    if ! command -v dialog >/dev/null 2>&1; then
        echo "[*] Installing 'dialog' for the interactive menu (apt may wait for a lock held by automatic updates)..."
        if ! apt_get install dialog; then
            echo "[*] Running apt update and retrying..."
            apt_update && apt_get install dialog
        fi
        if ! command -v dialog >/dev/null 2>&1; then
            echo "[-] Failed to install 'dialog' - see the apt output above." >&2
            exit 1
        fi
    fi
}

# Make sure dialog can actually draw; fall back to the default theme if the
# custom one breaks it, and show the real error instead of exiting silently.
check_dialog() {
    local errf rc
    errf=$(mktemp)
    dialog --infobox "Starting Kali Setup..." 3 40 2>"$errf"; rc=$?
    if ((rc != 0)) && [[ -n ${DIALOGRC:-} ]]; then
        unset DIALOGRC
        dialog --infobox "Starting Kali Setup..." 3 40 2>"$errf"; rc=$?
    fi
    if ((rc != 0)); then
        clear
        echo "[-] 'dialog' cannot start (exit code $rc):" >&2
        cat "$errf" >&2
        echo "    TERM=${TERM:-unset}, terminal size: $(stty size 2>/dev/null || echo unknown) (needs at least 24x80)" >&2
        rm -f "$errf"
        exit 1
    fi
    rm -f "$errf"
}

# Handle a non-zero dialog exit code: 1 = user pressed No/Exit, anything else
# (ESC, or a dialog error) must not vanish silently.
dialog_abort() {   # exit_code
    if [[ $1 == 1 ]]; then
        clear
        echo "Cancelled by user, nothing was changed."
        exit 0
    fi
    echo
    echo "[-] dialog exited with code $1 (ESC or error) - nothing was changed." >&2
    exit 1
}

# ---------------------------------------------------------------------------
#  Wizard - all questions up front
# ---------------------------------------------------------------------------
wizard() {
    DLG_BACKTITLE="Kali Setup v$SCRIPT_VERSION   |   user: $TARGET_USER   |   log: $LOG_FILE"
    local e name desc def out

    # --- welcome
    local rc=0
    dlg --title "Kali Setup" --yes-label "Continue" --no-label "Exit" --yesno \
"This wizard sets up a fresh Kali Linux.

It asks for everything first, then the installation
runs unattended (it may take tens of minutes).

Target user:  $TARGET_USER  ($TARGET_HOME)
Install log:  $LOG_FILE

Controls: arrows, SPACE = select, TAB = buttons, ENTER = OK" 17 64 || rc=$?
    ((rc == 0)) || dialog_abort "$rc"

    # --- distribution check
    if ! grep -q '^ID=kali' /etc/os-release 2>/dev/null; then
        ask_yesno "Warning" "This does not look like Kali Linux.\nContinue anyway?" 0 || { clear; exit 0; }
    fi

    # --- mode
    while true; do
        if out=$(dlg --title "Installation mode" --menu "What do you want to install?" 12 70 2 \
            all    "All (recommended) - every module and tool" \
            custom "Custom - pick modules and individual tools"); then
            CFG_MODE=$out; break
        fi
        confirm_quit
    done

    # --- modules and tools
    if [[ $CFG_MODE == all ]]; then
        for e in "${MODULES[@]}"; do
            IFS='|' read -r name desc def <<<"$e"
            MOD[$name]=1
        done
        for name in "${TOOL_MODULES[@]}"; do select_defaults "CAT_$name"; done
    else
        local args=()
        for e in "${MODULES[@]}"; do
            IFS='|' read -r name desc def <<<"$e"
            args+=("$name" "$desc" "$def")
        done
        while true; do
            if out=$(dlg --title "Modules" --separate-output \
                --checklist "Select modules (SPACE = select/deselect):" 0 0 0 "${args[@]}"); then
                [[ -n $out ]] && break
                dlg --msgbox "No module selected." 6 40
                continue
            fi
            confirm_quit
        done
        while IFS= read -r name; do [[ -n $name ]] && MOD[$name]=1; done <<<"$out"

        for name in "${TOOL_MODULES[@]}"; do
            is_mod "$name" && pick_catalog "$(module_title "$name")" "CAT_$name"
        done
    fi

    # --- system: timezone, hostname, password
    while true; do
        ask_input "Timezone" "Timezone (e.g. Europe/Prague, UTC):" "$CFG_TZ"
        if [[ -n $REPLY_IN && -f /usr/share/zoneinfo/$REPLY_IN ]]; then
            CFG_TZ=$REPLY_IN; break
        fi
        dlg --msgbox "Unknown timezone: '$REPLY_IN'" 6 50
    done

    while true; do
        ask_input "Hostname" "Computer name (hostname):" "$(hostname)"
        if [[ $REPLY_IN =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]]; then
            CFG_HOSTNAME=$REPLY_IN; break
        fi
        dlg --msgbox "Invalid hostname (letters, digits and hyphens only)." 6 60
    done

    local pw_default=0
    is_mod remote && pw_default=1
    if ask_yesno "User password" \
"Change the password of user '$TARGET_USER'?

If you enable SSH/RDP and the password is still the default
'kali', that is a security risk - changing it is recommended." "$pw_default"; then
        ask_password "Password for $TARGET_USER" "New password for user '$TARGET_USER':" 0
        CFG_USER_PW=$REPLY_PW
    fi

    # --- remote access + firewall
    if is_mod remote; then
        if ask_yesno "SSH keys" \
"Generate new SSH host keys?

Stock Kali images (VM/ISO) share the same keys across all
installs - YES is recommended. Old keys will be backed up." 1; then
            CFG_SSH_REGEN=1
        else
            CFG_SSH_REGEN=0
        fi

        while true; do
            if out=$(dlg --title "Firewall (UFW)" --menu "Default policy for incoming connections:" 12 74 2 \
                deny  "Block everything except selected services (recommended)" \
                allow "Allow everything except unselected services (old behaviour)"); then
                CFG_FW_POLICY=$out; break
            fi
            confirm_quit
        done

        local fargs=() tag port fdesc fdef
        for e in "${FW_PORTS[@]}"; do
            IFS='|' read -r tag port fdesc fdef <<<"$e"
            fargs+=("$tag" "$fdesc ($port)" "$fdef")
        done
        while true; do
            if out=$(dlg --title "Firewall (UFW)" --separate-output --checklist \
                "Which services should be reachable from the network?" 0 0 0 "${fargs[@]}"); then
                break
            fi
            confirm_quit
        done
        while IFS= read -r tag; do [[ -n $tag ]] && FW_OPEN[$tag]=1; done <<<"$out"

        if [[ -n ${SSH_CONNECTION:-} && -z ${FW_OPEN[ssh]:-} ]]; then
            FW_OPEN[ssh]=1
            dlg --title "Firewall" --msgbox \
"You are connected over SSH - keeping port 22 open,
otherwise you would be locked out once the firewall starts." 8 64
        fi
    fi

    # --- Nessus
    if is_mod nessus; then
        ask_input "Nessus" \
"Nessus activation code (Essentials/Pro).
Leave empty = activate later in the web UI (https://<ip>:8834)." ""
        CFG_NESSUS_CODE=$REPLY_IN
    fi

    # --- Greenbone
    if is_mod gvm; then
        local free_gb
        free_gb=$(df -BG --output=avail / | tail -n1 | tr -dc '0-9')
        if [[ -n $free_gb ]] && ((free_gb < 25)); then
            ask_yesno "Low disk space" \
"Only ${free_gb} GB free on /.
Greenbone needs more (the feeds take several GB).

Continue with GVM anyway?" 0 || unset 'MOD[gvm]'
        fi
    fi
    if is_mod gvm; then
        while true; do
            ask_input "Greenbone" "Username for the Greenbone web UI:" "$CFG_GVM_USER"
            [[ $REPLY_IN =~ ^[A-Za-z0-9._-]+$ ]] && { CFG_GVM_USER=$REPLY_IN; break; }
            dlg --msgbox "Invalid username." 6 30
        done
        ask_password "Greenbone" "Password for Greenbone user '$CFG_GVM_USER':" 0
        CFG_GVM_PW=$REPLY_PW
        local listen_def=0
        [[ -n ${FW_OPEN[gvm]:-} ]] && listen_def=1
        if ask_yesno "Greenbone" \
"Should the Greenbone web UI (port 9392) be reachable from
other machines? (otherwise only https://127.0.0.1:9392)" "$listen_def"; then
            CFG_GVM_LISTEN_ALL=1
        fi
    fi

    # --- shell
    if is_mod shell; then
        if ask_yesno "tmux" "Start tmux automatically when opening a terminal?" 1; then
            CFG_TMUX_AUTOSTART=1
        else
            CFG_TMUX_AUTOSTART=0
        fi
    fi

    # --- summary
    local summary="" mods=""
    for e in "${MODULES[@]}"; do
        IFS='|' read -r name desc def <<<"$e"
        is_mod "$name" && mods+="  [x] $desc\n"
    done
    summary+="Modules:\n$mods\n"
    summary+="Timezone:       $CFG_TZ\n"
    summary+="Hostname:       $CFG_HOSTNAME\n"
    summary+="User password:  $([[ -n $CFG_USER_PW ]] && echo change || echo unchanged)\n"
    if is_mod remote; then
        local open_list="" t
        for t in "${!FW_OPEN[@]}"; do open_list+="$t "; done
        summary+="SSH host keys:  $([[ $CFG_SSH_REGEN == 1 ]] && echo regenerate || echo keep)\n"
        summary+="Firewall:       $CFG_FW_POLICY, open: ${open_list:-none}\n"
    fi
    is_mod nessus && summary+="Nessus:         $([[ -n $CFG_NESSUS_CODE ]] && echo 'activate with code' || echo 'activate later')\n"
    is_mod gvm    && summary+="Greenbone:      user $CFG_GVM_USER, $([[ $CFG_GVM_LISTEN_ALL == 1 ]] && echo 'network access' || echo 'localhost only')\n"
    is_mod shell  && summary+="tmux autostart: $([[ $CFG_TMUX_AUTOSTART == 1 ]] && echo yes || echo no)\n"
    summary+="\nStart the installation? No further input will be needed."

    rc=0
    dlg --title "Summary" --yes-label "Start" --no-label "Exit" --yesno "$summary" 0 0 || rc=$?
    ((rc == 0)) || dialog_abort "$rc"
}

# ---------------------------------------------------------------------------
#  Installation steps
# ---------------------------------------------------------------------------
preseed_debconf() {
    debconf-set-selections <<EOF
libc6 libraries/restart-without-asking boolean true
libc6:amd64 libraries/restart-without-asking boolean true
wireshark-common wireshark-common/install-setuid boolean true
kismet-capture-common kismet-capture-common/install-setuid boolean true
kismet-capture-common kismet-capture-common/install-users string $TARGET_USER
macchanger macchanger/automatically_run boolean false
sslh sslh/inetd_or_standalone select standalone
iperf3 iperf3/start_daemon boolean false
jackd2 jackd/tweak_rt_limits boolean false
code code/add-microsoft-repo boolean true
krb5-config krb5-config/default_realm string
krb5-config krb5-config/add_servers_realm string
EOF
}

prepare_system() {
    dpkg --configure -a || true
    preseed_debconf
    try "apt update" apt_update
    apt_install git curl wget unzip gpg ca-certificates apt-transport-https psmisc
}

configure_system() {
    try "Timezone $CFG_TZ" timedatectl set-timezone "$CFG_TZ"

    if [[ $CFG_HOSTNAME != "$(hostname)" ]]; then
        try "Hostname -> $CFG_HOSTNAME" set_hostname
        note "Hostname changed to $CFG_HOSTNAME (fully applied after reboot)."
    fi

    if [[ -n $CFG_USER_PW ]]; then
        try "Change password of user $TARGET_USER" set_user_password
    fi

    as_user mkdir -p "$REPO_DIR"
}

set_hostname() {
    hostnamectl set-hostname "$CFG_HOSTNAME" || echo "$CFG_HOSTNAME" > /etc/hostname
    if grep -qE '^127\.0\.1\.1[[:space:]]' /etc/hosts; then
        sed -i -E "s/^127\.0\.1\.1[[:space:]].*/127.0.1.1\t$CFG_HOSTNAME/" /etc/hosts
    else
        printf '127.0.1.1\t%s\n' "$CFG_HOSTNAME" >> /etc/hosts
    fi
}

set_user_password() {
    printf '%s:%s\n' "$TARGET_USER" "$CFG_USER_PW" | chpasswd
}

module_update() {
    try "apt full-upgrade" apt_get full-upgrade
    note "System was upgraded - a reboot is recommended (new kernel)."
}

# Install the selected items of a catalog
install_catalog() {
    local -n _c=$1
    local e name type def desc apt=() deferred=()
    for e in "${_c[@]}"; do
        IFS='|' read -r name type def desc <<<"$e"
        is_sel "$name" || continue
        case $type in
            apt) apt+=("$name") ;;
            aptgo:*|aptpipx:*)
                # from apt if available; otherwise fall back to go/pipx
                if pkg_installed "$name" || pkg_available "$name"; then
                    apt+=("$name")
                else
                    deferred+=("$name|${type#apt}")
                fi ;;
            *) deferred+=("$name|$type") ;;
        esac
    done
    ((${#apt[@]})) && apt_install "${apt[@]}"
    for e in "${deferred[@]}"; do
        name=${e%%|*}; type=${e#*|}
        case $type in
            go:*)  ensure_go && try "go install $name" as_user go install "${type#go:}" ;;
            pipx:*) ensure_pipx && try "pipx install $name" as_user pipx install --force "${type#pipx:}" ;;
            git:*) try "git $name -> ~/Git/$name" git_sync "${type#git:}" "$REPO_DIR/$name" ;;
            fn:*)  "${type#fn:}" ;;
        esac
    done
    return 0
}

module_base() {
    if is_sel realtek-rtl88xxau-dkms; then
        # kernel headers for the DKMS driver build
        apt_install "linux-headers-$(dpkg --print-architecture)" dkms
    fi
    is_sel golang && ensure_go
    install_catalog CAT_base
}

setup_msfdb() {
    apt_install postgresql metasploit-framework
    pg_fix_ports
    try "Initialize Metasploit DB (msfdb init)" msfdb init
}

add_user_to_group() {
    local group=$1
    getent group "$group" >/dev/null || return 0
    [[ " $(id -nG "$TARGET_USER") " == *" $group "* ]] && return 0
    try "Add $TARGET_USER to group $group" usermod -aG "$group" "$TARGET_USER"
    note "User $TARGET_USER was added to group $group - takes effect after logging in again."
}

ensure_pipx() {
    command -v pipx >/dev/null 2>&1 || apt_install pipx
    as_user pipx ensurepath >/dev/null 2>&1 || true
    command -v pipx >/dev/null 2>&1
}

setup_vm_tools() {
    local virt
    virt=$(systemd-detect-virt 2>/dev/null || true)
    case $virt in
        vmware)           apt_install open-vm-tools open-vm-tools-desktop ;;
        kvm|qemu)         apt_install qemu-guest-agent spice-vdagent ;;
        oracle)           apt_install virtualbox-guest-x11 ;;
        microsoft)        apt_install hyperv-daemons ;;
        none|"")          ok "Physical machine - no guest tools needed" ;;
        *)                info "Virtualization '$virt' - not installing guest tools" ;;
    esac
    return 0
}

setup_docker() {
    apt_install docker.io docker-compose
    pkg_installed docker.io || return 0
    try "Docker: enable and start" systemctl enable --now docker
    add_user_to_group docker
}

setup_snmp_mibs() {
    apt_install snmp snmp-mibs-downloader
    # Debian disables MIBs by default with the line "mibs :" - enable them
    if [[ -f /etc/snmp/snmp.conf ]] && grep -q '^mibs *:' /etc/snmp/snmp.conf; then
        sed -i 's/^mibs *:/# mibs :/' /etc/snmp/snmp.conf
        ok "SNMP MIBs enabled in /etc/snmp/snmp.conf"
    fi
    return 0
}

setup_rockyou() {
    local wl=/usr/share/wordlists
    apt_install wordlists
    if [[ -f $wl/rockyou.txt ]]; then
        ok "rockyou.txt is already unpacked"
    elif [[ -f $wl/rockyou.txt.gz ]]; then
        try "Unpack rockyou.txt" gunzip -k "$wl/rockyou.txt.gz"
    else
        warn "rockyou.txt.gz not found in $wl"
    fi
    return 0
}

module_net() {
    install_catalog CAT_net
    add_user_to_group wireshark
}

module_wifi() {
    install_catalog CAT_wifi
    add_user_to_group kismet
}

module_ad() {
    install_catalog CAT_ad
    is_sel bloodhound && pkg_installed bloodhound && \
        note "BloodHound: run 'sudo bloodhound-setup' once before first use (sets up the DB and password)."
    return 0
}

module_pass() { install_catalog CAT_pass; }

install_amass_v3() {
    local arch tmp url
    case $(dpkg --print-architecture) in
        amd64) arch=amd64 ;;
        arm64) arch=arm64 ;;
        *) err "Amass v3: unsupported architecture"; FAILED+=("Amass v3"); return 1 ;;
    esac
    if [[ -x /usr/local/bin/amass ]] && [[ $(/usr/local/bin/amass -version 2>&1) == *v3.23.3* ]]; then
        ok "Amass 3.23.3 is already installed"
        return 0
    fi
    # the apt version would clash with the binary - remove it like the original script did
    if pkg_installed amass && ! is_sel amass; then
        try "Remove apt version of amass" apt_get remove amass
    fi
    tmp=$(mktemp -d)
    url="https://github.com/owasp-amass/amass/releases/download/v3.23.3/amass_Linux_${arch}.zip"
    try "Amass 3.23.3 -> /usr/local/bin/amass" bash -c \
        'curl -fsSL --retry 3 -o "$1/amass.zip" "$2" && unzip -q -o "$1/amass.zip" -d "$1" && install -m 755 "$1"/amass_Linux_*/amass /usr/local/bin/amass' \
        _ "$tmp" "$url"
    rm -rf "$tmp"
    is_sel amass && note "Both apt amass and the v3 binary are installed - /usr/local/bin/amass (v3) wins in PATH."
    return 0
}

module_remote() {
    apt_install openssh-server xrdp xorgxrdp ufw fail2ban python3-systemd

    if ((CFG_SSH_REGEN)); then
        if [[ -f /etc/ssh/.kali-setup-keys-regenerated ]]; then
            ok "SSH host keys were already regenerated earlier - skipping"
        else
            try "Regenerate SSH host keys" regen_ssh_keys
        fi
    fi
    try "SSH: enable and start" systemctl enable --now ssh

    # xRDP: certificate access + XFCE session
    usermod -aG ssl-cert xrdp 2>/dev/null || true
    if [[ ! -f $TARGET_HOME/.xsession ]] && command -v xfce4-session >/dev/null 2>&1; then
        echo "xfce4-session" > "$TARGET_HOME/.xsession"
        chown "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.xsession"
    fi
    try "xRDP: enable and start" systemctl enable --now xrdp
    systemctl restart xrdp 2>/dev/null || true

    # fail2ban: Kali has no /var/log/auth.log -> systemd backend
    cat > /etc/fail2ban/jail.d/kali-setup.local <<'EOF'
# Managed by kali-setup.sh
[DEFAULT]
backend  = systemd
bantime  = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled = true
EOF
    try "fail2ban: enable" systemctl enable fail2ban
    try "fail2ban: restart with new config" systemctl restart fail2ban

    try "UFW firewall" configure_ufw
    note "Remote access: ssh $TARGET_USER@$(primary_ip), RDP at $(primary_ip):3389"
}

regen_ssh_keys() {
    local bk
    bk="/etc/ssh/old_keys_$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$bk"
    mv /etc/ssh/ssh_host_* "$bk"/ 2>/dev/null || true
    ssh-keygen -A || return 1
    touch /etc/ssh/.kali-setup-keys-regenerated
    systemctl restart ssh 2>/dev/null || true
    info "Old keys backed up to $bk"
}

configure_ufw() {
    local e tag port fdesc fdef
    ufw --force reset >/dev/null
    ufw default "$CFG_FW_POLICY" incoming
    ufw default allow outgoing
    for e in "${FW_PORTS[@]}"; do
        IFS='|' read -r tag port fdesc fdef <<<"$e"
        if [[ -n ${FW_OPEN[$tag]:-} ]]; then
            [[ $CFG_FW_POLICY == deny ]] && ufw allow "$port" comment "$fdesc"
        else
            [[ $CFG_FW_POLICY == allow ]] && ufw deny "$port" comment "$fdesc"
        fi
    done
    ufw --force enable
    systemctl enable ufw >/dev/null 2>&1 || true
    ufw status verbose
}

module_vscode() {
    try "VS Code: Microsoft GPG key" install_ms_key
    local arch
    arch=$(dpkg --print-architecture)
    # an old .list with a different Signed-By would conflict with .sources (apt update error)
    rm -f /etc/apt/sources.list.d/vscode.list
    cat > /etc/apt/sources.list.d/vscode.sources <<EOF
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: $arch
Signed-By: /usr/share/keyrings/microsoft.gpg
EOF
    try "apt update (Microsoft repo)" apt_update
    apt_install code
}

install_ms_key() {
    local tmp
    tmp=$(mktemp)
    wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --batch --yes --dearmor -o "$tmp" \
        && install -D -o root -g root -m 644 "$tmp" /usr/share/keyrings/microsoft.gpg
    local rc=$?
    rm -f "$tmp"
    return "$rc"
}

module_nessus() {
    if pkg_installed nessus; then
        ok "Nessus is already installed (updates are done via the web UI)"
    else
        try "Nessus: download and install" install_nessus_deb || return 0
    fi
    try "Nessus: enable and start" systemctl enable --now nessusd

    if [[ -n $CFG_NESSUS_CODE ]]; then
        systemctl stop nessusd
        try "Nessus: register with activation code" /opt/nessus/sbin/nessuscli fetch --register "$CFG_NESSUS_CODE"
        systemctl start nessusd
    fi
    note "Nessus: https://$(primary_ip):8834 - finish account creation; the first plugin compilation takes a long time."
}

install_nessus_deb() {
    local pattern file tmp
    case $(dpkg --print-architecture) in
        amd64) pattern='Nessus-[0-9]+\.[0-9]+\.[0-9]+-debian10_amd64\.deb' ;;
        arm64) pattern='Nessus-[0-9]+\.[0-9]+\.[0-9]+-(debian10_arm64|ubuntu1804_aarch64)\.deb' ;;
        *) err "Nessus: unsupported architecture"; return 1 ;;
    esac
    file=$( { curl -fsSL https://www.tenable.com/downloads/api/v2/pages/nessus
              curl -fsSL https://www.tenable.com/downloads/api/v1/public/pages/nessus; } 2>/dev/null \
            | grep -oE "$pattern" | sort -uV | tail -n1)
    if [[ -z $file ]]; then
        err "Could not determine the latest Nessus version from tenable.com"
        return 1
    fi
    info "Latest version: $file"
    tmp=$(mktemp -d)
    chmod 755 "$tmp"
    curl -fL --retry 3 -o "$tmp/$file" "https://www.tenable.com/downloads/api/v2/pages/nessus/files/$file" || { rm -rf "$tmp"; return 1; }
    chmod 644 "$tmp/$file"
    apt_get install "$tmp/$file"
    local rc=$?
    rm -rf "$tmp"
    return "$rc"
}

module_gvm() {
    apt_install gvm || return 0
    pg_fix_ports

    if gvm-check-setup >/dev/null 2>&1; then
        ok "GVM is already set up - only updating feeds"
        try "GVM: feed update" gvm-feed-update
    else
        try "GVM: gvm-setup (feed download may take tens of minutes)" gvm-setup
    fi

    try "GVM: configure user $CFG_GVM_USER" set_gvm_user

    if ((CFG_GVM_LISTEN_ALL)); then
        try "GVM: web UI reachable from the network (0.0.0.0)" gsad_listen_all
    else
        rm -f /etc/systemd/system/gsad.service.d/kali-setup.conf
        systemctl daemon-reload
    fi

    local svc units=()
    for svc in ospd-openvas notus-scanner gvmd gsad; do
        systemctl cat "$svc.service" >/dev/null 2>&1 && units+=("$svc")
    done
    try "GVM: enable services (${units[*]})" systemctl enable "${units[@]}"
    try "GVM: restart services" systemctl restart "${units[@]}"

    if gvm-check-setup; then
        ok "gvm-check-setup: OK"
    else
        warn "gvm-check-setup reports a problem - see the log; often you just need to wait for the feed import to finish"
    fi
    local host=127.0.0.1
    ((CFG_GVM_LISTEN_ALL)) && host=$(primary_ip)
    note "Greenbone: https://$host:9392 (user $CFG_GVM_USER). The feed import keeps running in the background long after the install."
}

set_gvm_user() {
    if grep -qx -- "$CFG_GVM_USER" < <(runuser -u _gvm -- gvmd --get-users 2>/dev/null); then
        runuser -u _gvm -- gvmd --user="$CFG_GVM_USER" --new-password="$CFG_GVM_PW"
    else
        runuser -u _gvm -- gvmd --create-user="$CFG_GVM_USER" --password="$CFG_GVM_PW"
    fi
}

gsad_listen_all() {
    local exec_line
    exec_line=$(systemctl cat gsad.service 2>/dev/null | grep -m1 '^ExecStart=')
    if [[ -z $exec_line || $exec_line != *127.0.0.1* ]]; then
        warn "gsad.service does not contain --listen 127.0.0.1 - leaving it unchanged"
        return 0
    fi
    # drop-in instead of editing /usr/lib/... (survives package updates)
    mkdir -p /etc/systemd/system/gsad.service.d
    printf '[Service]\nExecStart=\n%s\n' "${exec_line//127.0.0.1/0.0.0.0}" \
        > /etc/systemd/system/gsad.service.d/kali-setup.conf
    systemctl daemon-reload
}

module_shell() {
    apt_install tmux xsel git psmisc

    local aliases
    if aliases=$(read_asset zshrc_additions.txt); then
        user_file_block .zshrc aliases "$aliases"
        ok "Aliases added to ~/.zshrc"
    fi

    if ((CFG_TMUX_AUTOSTART)); then
        user_file_block .zshrc tmux-autostart \
'# Start tmux automatically in interactive terminals (not in VS Code)
if command -v tmux &> /dev/null \
    && [ -n "$PS1" ] && [[ ! "$TERM" =~ screen ]] \
    && [[ ! "$TERM" =~ tmux ]] \
    && [ -z "$TMUX" ] \
    && ! pstree -s $$ | grep -wq code; then
        exec tmux new-session -A -s main
fi'
        ok "tmux autostart enabled"
    else
        remove_block "$TARGET_HOME/.zshrc" tmux-autostart
    fi

    try "tmux: one-tmux-conf configuration" git_sync https://github.com/mauzk0/one-tmux-conf.git "$REPO_DIR/one-tmux-conf"
    try "tmux: TPM (plugin manager)" git_sync https://github.com/tmux-plugins/tpm "$TARGET_HOME/.tmux/plugins/tpm"
    try "tmux: ~/.tmux.conf" write_tmux_conf
    if ! try "tmux: install plugins (tmux-resurrect)" as_user "$TARGET_HOME/.tmux/plugins/tpm/bin/install_plugins"; then
        note "Install the tmux plugins from inside tmux with Prefix + I."
    fi
}

write_tmux_conf() {
    local conf="$TARGET_HOME/.tmux.conf" repo_conf="$REPO_DIR/one-tmux-conf/.tmux.conf"
    [[ -f $repo_conf ]] || { err "Missing $repo_conf"; return 1; }

    # back up a foreign config (not ours and not a symlink to the repo)
    if [[ -e $conf && ! -L $conf ]] && ! grep -q 'kali-setup' "$conf"; then
        mv "$conf" "$conf.bak.$(date +%Y%m%d-%H%M%S)"
    fi
    rm -f "$conf"

    if grep -q 'tmux-resurrect' "$repo_conf" && grep -q 'tpm/tpm' "$repo_conf"; then
        ln -s "$repo_conf" "$conf"
    else
        # don't modify the file in the git repo - our own ~/.tmux.conf just sources it
        cat > "$conf" <<EOF
# Managed by kali-setup.sh
source-file $repo_conf

# Tmux Plugin Manager
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'tmux-plugins/tmux-resurrect'

# Initialize TPM (must be last)
run '~/.tmux/plugins/tpm/tpm'
EOF
    fi
    chown -h "$TARGET_USER:$TARGET_GROUP" "$conf"
}

cleanup_system() {
    apt_get autoremove || true
    apt-get clean || true
}

# ---------------------------------------------------------------------------
#  Run and summary
# ---------------------------------------------------------------------------
run_step() {   # "name" function [args]
    section "$1"
    shift
    "$@"
}

run_install() {
    clear
    touch "$LOG_FILE" && chmod 600 "$LOG_FILE"
    exec 4>&1 5>&2
    exec > >(tee -a "$LOG_FILE") 2>&1

    printf '\n##### kali-setup v%s - %s - user %s #####\n' "$SCRIPT_VERSION" "$(date '+%F %T')" "$TARGET_USER"

    run_step "Preparation"              prepare_system
    run_step "System configuration"     configure_system
    is_mod update && run_step "System update"         module_update
    local m
    for m in "${TOOL_MODULES[@]}"; do
        is_mod "$m" || continue
        if declare -F "module_$m" >/dev/null; then
            run_step "$(module_title "$m")" "module_$m"
        else
            run_step "$(module_title "$m")" install_catalog "CAT_$m"
        fi
    done
    is_mod vscode && run_step "Visual Studio Code"    module_vscode
    is_mod nessus && run_step "Nessus"                module_nessus
    is_mod gvm    && run_step "Greenbone / OpenVAS"   module_gvm
    is_mod shell  && run_step "Shell and tmux"        module_shell
    # firewall last, so that all services are already installed
    is_mod remote && run_step "Remote access + firewall" module_remote
    run_step "Cleanup" cleanup_system
}

finish() {
    local elapsed=$(( $(date +%s) - START_TS ))
    local report i
    report="Installation finished in $((elapsed / 60)) min $((elapsed % 60)) s.\n\n"
    if ((${#FAILED[@]})); then
        report+="FAILED (${#FAILED[@]}):\n"
        for i in "${FAILED[@]}"; do report+="  - $i\n"; done
        report+="\nThe script is safe to run again - completed steps are skipped.\n\n"
    else
        report+="Everything completed without errors.\n\n"
    fi
    if ((${#WARNINGS[@]})); then
        report+="Warnings:\n"
        for i in "${WARNINGS[@]}"; do report+="  - $i\n"; done
        report+="\n"
    fi
    if ((${#NOTES[@]})); then
        report+="Notes:\n"
        for i in "${NOTES[@]}"; do report+="  - $i\n"; done
        report+="\n"
    fi
    report+="Full log: $LOG_FILE\n"

    section "Summary"
    printf '%b' "$report"

    # back to the terminal without tee (dialogs must not go to the log)
    sleep 1
    exec 1>&4 2>&5

    local tmp; tmp=$(mktemp)
    printf '%b' "$report" > "$tmp"
    dialog --backtitle "$DLG_BACKTITLE" --title "Done" --exit-label "OK" --textbox "$tmp" 0 0
    rm -f "$tmp"

    if dialog --backtitle "$DLG_BACKTITLE" --title "Reboot" --yesno \
        "A reboot is recommended to finish (new kernel, groups, hostname).\n\nReboot now?" 9 60; then
        clear
        echo "Rebooting..."
        reboot
    fi
    clear
    printf '%b' "$report"
}

on_exit() {
    [[ -n ${DIALOGRC_TMP:-} ]] && rm -f "$DIALOGRC_TMP"
    return 0
}

on_interrupt() {
    echo
    echo "Interrupted (Ctrl+C). Log: $LOG_FILE - the script can be run again."
    exit 130
}

usage() {
    cat <<EOF
kali-setup.sh v$SCRIPT_VERSION - interactive setup for a fresh Kali Linux

Usage:  sudo ./kali-setup.sh [--no-theme]

  --no-theme   use the default dialog colors instead of dialogrc.txt
  -V           print the version

All options are chosen in the wizard at the start, then the installation
runs unattended. Log: $LOG_FILE (override with the LOG_FILE variable).
EOF
}

main() {
    case ${1:-} in
        -h|--help)    usage; exit 0 ;;
        -V|--version) echo "$SCRIPT_VERSION"; exit 0 ;;
        --no-theme)   NO_THEME=1 ;;
    esac
    require_root "$@"
    trap on_exit EXIT
    trap on_interrupt INT TERM
    detect_user
    preflight
    setup_dialog_theme
    check_dialog
    wizard
    run_install
    finish
}

main "$@"
