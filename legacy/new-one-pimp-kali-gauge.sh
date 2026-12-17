#!/bin/bash

# Volitelná změna barevného schématu pro dialog
create_dialogrc_themes() {
    mkdir -p "$HOME/.pimp-kali-themes"
    cat <<EOF > "$HOME/.pimp-kali-themes/default"
screen_color = (WHITE,BLUE,ON)
EOF
    cat <<EOF > "$HOME/.pimp-kali-themes/dark"
screen_color = (BLACK,WHITE,ON)
EOF
    cat <<EOF > "$HOME/.pimp-kali-themes/green"
screen_color = (BLACK,GREEN,ON)
EOF
    cat <<EOF > "$HOME/.pimp-kali-themes/red"
screen_color = (BLACK,RED,ON)
EOF
cat <<EOF > "$HOME/.pimp-kali-themes/black-yellow"
screen_color = (BLACK,YELLOW,ON)
EOF
cat <<EOF > "$HOME/.pimp-kali-themes/blue-white"
screen_color = (BLUE,WHITE,ON)
EOF
}

set_dialog_color() {
    CHOICE=$(dialog --clear --title "Dialog Color Theme" --menu "Select color theme:" 20 50 6 \
    1 "Default (white on blue)" \
    2 "Dark (black on white)" \
    3 "Green (black on green)" \
    4 "Red (black on red)" \
    5 "Black on yellow" \
    6 "Blue on white" \
    2>&1 >/dev/tty)

    case "$CHOICE" in
    1) export DIALOGRC="$HOME/.pimp-kali-themes/default" ;;
    2) export DIALOGRC="$HOME/.pimp-kali-themes/dark" ;;
    3) export DIALOGRC="$HOME/.pimp-kali-themes/green" ;;
    4) export DIALOGRC="$HOME/.pimp-kali-themes/red" ;;
    5) export DIALOGRC="$HOME/.pimp-kali-themes/black-yellow" ;;
    6) export DIALOGRC="$HOME/.pimp-kali-themes/blue-white" ;;
    *) unset DIALOGRC ;; # fallback na výchozí dialog
    esac
}

# Check if the dialog is installed
if ! command -v dialog &> /dev/null; then
    echo "The dialog is not installed."
    echo "Installing dialog..."
    sudo apt-get update && sudo apt-get install -y dialog
fi

create_dialogrc_themes
set_dialog_color

# Function to display the checklist menu
show_checklist() {
    dialog --backtitle "Selection of tools" \
        --title "Installation of tools" \
        --checklist "Select the tools you want to install (space bar to select):" \
        15 50 5 \
        1 "Installation of tools and system update" off \
        2 "Remote access configuration + firewall" off \
        3 "VSCode installation" off \
        4 "Nessus installation" off \
        5 "Greenbone installation" off \
        6 "TMUX configuration" off 2>checklist_choices.txt

    # Loading selection
    CHOICES=$(<checklist_choices.txt)
    if [ -z "$CHOICES" ]; then
        dialog --msgbox "You have not selected any tools." 10 30
    else
        dialog --msgbox "You have chosen: $CHOICES" 10 50
        # Processing the selection
        for CHOICE in $CHOICES; do
            case $CHOICE in
                1) system_update_tools_install ;;
                2) remote_access ;;
                3) vscode_install ;;
                4) nessus_install ;;
                5) greenbone_install ;;
                6) tmux_config ;;
                *) echo "Invalid choice: $CHOICE" ;;
            esac
        done
    fi
}

system_update_tools_install() {
{
    echo 5; echo "XXX"; echo "Updating system..."; echo "XXX"
    sudo apt update > /dev/null 2>&1

    echo 10; echo "XXX"; echo "Upgrading system..."; echo "XXX"
    sudo DEBIAN_FRONTEND=noninteractive apt upgrade -y > /dev/null 2>&1
    sudo DEBIAN_FRONTEND=noninteractive apt full-upgrade -y > /dev/null 2>&1
    sudo timedatectl set-timezone Europe/Prague

    echo 20; echo "XXX"; echo "Installing default apps..."; echo "XXX"
    sudo apt install -y realtek-rtl88xxau-dkms autoconf automake neofetch golang jython maven powershell xclip remmina > /dev/null 2>&1
    mkdir -p ~/Git
    cat profile_additions.txt >> "$HOME/.profile"

    echo 30; echo "XXX"; echo "Installing additional tools and repos..."; echo "XXX"
    sudo apt install -y seclists > /dev/null 2>&1
    go install github.com/projectdiscovery/cvemap/cmd/cvemap@latest > /dev/null 2>&1
    git clone https://github.com/projectdiscovery/nuclei-templates.git $HOME/Git/nuclei-templates > /dev/null 2>&1
    git clone https://github.com/peass-ng/PEASS-ng.git $HOME/Git/PEAS-ng > /dev/null 2>&1
    sudo msfdb init > /dev/null 2>&1

    echo 50; echo "XXX"; echo "Installing network tools..."; echo "XXX"
    sudo apt install -y yersinia zaproxy nuclei naabu bettercap sipvicious ssh-audit freeradius > /dev/null 2>&1

    echo 65; echo "XXX"; echo "Installing wireless tools..."; echo "XXX"
    sudo apt install -y eaphammer horst asleap hostapd-mana gpsd-clients gpsd-tools gpsd > /dev/null 2>&1
    git clone https://github.com/Kismon/kismon.git $HOME/Git/kismon > /dev/null 2>&1
    sudo usermod -aG kismet kali

    echo 75; echo "XXX"; echo "Installing web tools..."; echo "XXX"
    sudo apt install -y gobuster cyberchef seclists subfinder httpx-toolkit beef-xss > /dev/null 2>&1
    go install github.com/projectdiscovery/katana/cmd/katana@latest > /dev/null 2>&1

    echo 85; echo "XXX"; echo "Installing OSINT tools..."; echo "XXX"
    sudo apt install -y python2.7 sublist3r > /dev/null 2>&1
    curl -s https://bootstrap.pypa.io/pip/2.7/get-pip.py -o get-pip.py
    sudo runuser -u root -- python2.7 get-pip.py > /dev/null 2>&1
    rm get-pip.py
    sudo runuser -u root -- pip2 install --upgrade setuptools bluto > /dev/null 2>&1

    echo 95; echo "XXX"; echo "Installing Amass 3.23.3..."; echo "XXX"
    sudo apt remove amass -y > /dev/null 2>&1
    wget -q https://github.com/owasp-amass/amass/releases/download/v3.23.3/amass_Linux_amd64.zip
    unzip -q amass_Linux_amd64.zip
    sudo mv amass_Linux_amd64/amass /usr/local/bin/
    rm -rf amass*

    echo 100; echo "XXX"; echo "Installation completed."; echo "XXX"
} | dialog --title "System & Tools Installation" --gauge "Initializing..." 15 70 0
}

remote_access() {
#    dialog --msgbox "Remote access + firewall..." 10 30
    
    echo "SSH keys reconfiguration"
    sudo mkdir /etc/ssh/old_keys
    sudo mv /etc/ssh/ssh_host_* /etc/ssh/old_keys
    sudo dpkg-reconfigure openssh-server
    echo "SSH keys reconfiguration done"
    echo "setup remote access with firewall"
    sudo apt install -y \
        xrdp \
        ufw \
        fail2ban
    sudo systemctl enable ssh
    sudo systemctl start ssh
    sudo systemctl enable xrdp
    sudo systemctl start xrdp
    # Instalation and setting up Fail2Ban
    sudo apt install fail2ban
    sudo systemctl enable fail2ban
    sudo systemctl start fail2ban
    # add ufw with allowed SSH access
    sudo ufw default allow incoming
    sudo ufw default allow outgoing
    # nessus and greenbone deny
    sudo ufw deny 8834
    sudo ufw deny 9392
    sudo ufw allow OpenSSH # just sanity check if someone would change default incoming
    sudo ufw enable
    echo "firewall and remote access installed and configured"
}

vscode_install() {
#    dialog --msgbox "VSCode installation..." 10 30
    
    echo "VSCode installation"
    # MS apt repository and key manual installation
    sudo apt install -y \
        wget \
        gpg
    wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > packages.microsoft.gpg
    sudo install -D -o root -g root -m 644 packages.microsoft.gpg /etc/apt/keyrings/packages.microsoft.gpg
    echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" |sudo tee /etc/apt/sources.list.d/vscode.list > /dev/null
    rm -f packages.microsoft.gpg
    # Update the package cache and install the package using
    sudo apt install -y \
        apt-transport-https
    sudo apt clean -y && sudo apt autoclean -y && sudo apt autoremove -y && sudo apt update -y
    sudo apt install -y code # or code-insiders
    # Set vscode as default editor
    sudo update-alternatives --set editor /usr/bin/code
    echo "VSCode installed"
}

nessus_install() {
#    dialog --msgbox "Nessus installation..." 10 30
    
    echo "Installing Nessus"
    nessus_latest_deb=$(curl -s https://www.tenable.com/downloads/api/v1/public/pages/nessus | grep -Po 'Nessus-\d+\.\d+\.\d+-debian10_amd64\.deb' | head -n 1)
    sudo curl -o /tmp/$nessus_latest_deb --request GET https://www.tenable.com/downloads/api/v2/pages/nessus/files/$nessus_latest_deb
    sudo dpkg -i /tmp/$nessus_latest_deb
    sudo systemctl enable nessusd
    sudo systemctl start nessusd
    echo "Nessus Installed"
}

greenbone_install() {
#    dialog --msgbox "Greenbone installation..." 10 30
    
    echo "Updating (apt update && apt upgrade)"
    sudo apt update && sudo DEBIAN_FRONTEND=noninteractive apt upgrade -y
    echo "Installation of GVM services"
    sudo apt install -y gvm*
    echo "Changing default ports of postgresql, so GVM uses postgresql 17"
    sudo sed -i 's/^port = 5432/port = 5433/' "/etc/postgresql/16/main/postgresql.conf"
    sudo sed -i 's/^port = 5433/port = 5432/' "/etc/postgresql/17/main/postgresql.conf"
    sudo systemctl restart postgresql
    echo "GVM installation"
    sudo gvm-setup
    echo "Updating GVM feeds"
    sudo runuser -u _gvm -- greenbone-nvt-sync --rsync
    sudo greenbone-scapdata-sync
    sudo greenbone-certdata-sync
    sudo greenbone-feed-sync --type GVMD_DATA
    echo "Starting and enabling GVM services"
    sudo systemctl enable gsad.service
    sudo systemctl start gsad.service
    sudo systemctl enable gvmd.service
    sudo systemctl start gvmd.service
    sudo systemctl enable ospd-openvas.service
    sudo systemctl start ospd-openvas.service
    echo "Creating user kali:kali"
    runuser -u _gvm -- gvmd --create-user=kali --password=kali
    echo "Changing options to set access not only from localhost"
    sudo sed -i 's/127.0.0.1/0.0.0.0/' /usr/lib/systemd/system/greenbone-security-assistant.service
    sudo systemctl daemon-reload
}

tmux_config() {
    sudo apt update
    echo ".zshrc file additions"
    cat zshrc_additions.txt >> ~/.zshrc
    echo ".zshrc additions complete"
    echo "tmux configuration"
    sudo apt install -y xsel
    git clone https://github.com/mauzk0/one-tmux-conf.git $HOME/Git/one-tmux-conf
    ln -s ~/Git/one-tmux-conf/.tmux.conf ~/.tmux.conf
    echo "tmux configuration ready"
    if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
        echo "Installation of TPM (Tmux Plugin Manager)..."
        git clone https://github.com/tmux-plugins/tpm $HOME/.tmux/plugins/tpm
    else
        echo "TPM already installed."
    fi

    # Add configuration to .tmux.conf, if it does not exist yet
    TMUX_CONF="$HOME/.tmux.conf"
    if ! grep -q "set -g @plugin 'tmux-plugins/tmux-resurrect'" "$TMUX_CONF"; then
        echo "Adding configuration of tmux-resurrect to .tmux.conf..."
        cat <<EOL >> "$TMUX_CONF"

    # Tmux Plugin Manager
    set -g @plugin 'tmux-plugins/tmux-resurrect'

    # Initialization TPM
    run '~/.tmux/plugins/tpm/tpm' 
EOL
        else
            echo "Configuration of tmux-resurrect already exists in .tmux.conf."
        fi

        # Plugin installation using TPM
        echo "\Installation of tmux-resurrect using TPM..."
        ~/.tmux/plugins/tpm/bin/install_plugins

        echo "Instalace tmux-resurrect dokončena!"
    }

cleanup_and_exit() {
    rm -f checklist_choices.txt
    sudo apt clean -y && sudo apt autoclean -y && sudo apt autoremove -y
    dialog --msgbox "Skript ukončen." 10 30
    clear
    exit 0
}

# Main functions
show_checklist
cleanup_and_exit