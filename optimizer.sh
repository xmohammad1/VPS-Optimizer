#!/bin/bash
# 
# VPS OPtimizer Bash Script
# Author: github.com/opiran-club
#
# For more information and updates, visit github.com/opiran-club and @opiranclub on telegram.
CYAN="\e[96m"
GREEN="\e[92m"
YELLOW="\e[93m"
RED="\e[91m"
BLUE="\e[94m"
MAGENTA="\e[95m"
WHITE="\e[97m"
NC="\e[0m"
BOLD=$(tput bold)
check_qdisc_support() {
    local algorithm="$1"

    if tc qdisc add dev lo root "$algorithm" 2>/dev/null; then
        echo && echo -e "$GREEN $algorithm is supported by your kernel. $NC"
        # Remove the test qdisc immediately
        tc qdisc del dev lo root 2>/dev/null
        return 0
    else
        echo && echo -e "$RED $algorithm is not supported by your kernel. $NC"
        return 1
    fi
}
ask_bbr_version_1() {
    cp /etc/sysctl.conf /etc/sysctl.conf.bak
    echo && echo -e "${YELLOW}Installing and configuring BBRv1 + FQ...${NC}"
    sed -i '/^net.core.default_qdisc/d' /etc/sysctl.conf
    sed -i '/^net.ipv4.tcp_congestion_control/d' /etc/sysctl.conf
    echo "net.core.default_qdisc=fq" >> /etc/sysctl.conf
    echo "net.ipv4.tcp_congestion_control=bbr" >> /etc/sysctl.conf
    sysctl -p
        if [ $? -eq 0 ]; then
            echo && echo -e "${GREEN}Kernel parameter optimization for OpenVZ was successful.${NC}"
        else
            echo && echo -e "${RED}Optimization failed. Restoring original sysctl configuration.${NC}"
            mv /etc/sysctl.conf.bak /etc/sysctl.conf
        fi
}
fun_bar() {
    local title="$1"
    local command1="$2"
    local command2="$3"
    (
        [[ -e $HOME/fim ]] && rm $HOME/fim
        $command1 -y > /dev/null 2>&1
        $command2 -y > /dev/null 2>&1
        touch $HOME/fim
    ) &
    tput civis
    echo -ne "  ${BOLD}${YELLOW}$title${BOLD} - ${YELLOW}["
    while true; do
        for ((i = 0; i < 18; i++)); do
            echo -ne "${RED}#"
            sleep 0.1
        done
        if [[ -e "$HOME/fim" ]]; then
            rm "$HOME/fim"
            break
        fi
        echo -e "${YELLOW}]"
        sleep 0.5
        tput cuu1
        tput el 
        echo -ne "  ${BOLD}${YELLOW}$title${BOLD} - ${YELLOW}["
    done
    echo -e "${YELLOW}]${WHITE} -${GREEN} DONE!${WHITE}"
    tput cnorm
}
if [ "$EUID" -ne 0 ]; then
echo && echo -e "\n ${RED}This script must be run as root.${NC}"
exit 1
fi

sourcelist() {
    clear
    title="Source List Adjustment to Official Repositories"
    logo 
    echo ""
    echo -e "${MAGENTA}$title${NC}"
    echo ""
    echo -e "\e[93m+-------------------------------------+\e[0m"
    echo ""

    cp /etc/apt/sources.list /etc/apt/sources.list.bak || {
        echo && echo -e "${RED}Error backing up sources.list. Aborting.${NC}"
        return 1
    }

    if ! command -v jq >/dev/null 2>&1; then
        echo && echo -e "${YELLOW}jq not found, attempting to install...${NC}"
        if ! apt-get install -y jq; then
            echo && echo -e "${RED}Error installing jq. Aborting.${NC}"
            return 1
        fi
    fi

    get_release_codename() {
        if [ -f /etc/os-release ]; then
            source /etc/os-release
            case "$ID" in
                "ubuntu")
                    release=$(lsb_release -cs)
                    ;;
                "debian")
                    release=$(lsb_release -cs)
                    ;;
                *)
                    echo && echo -e "${RED}Unsupported OS. Cannot determine release codename.${NC}"
                    return 1
                    ;;
            esac
            echo "$release"
        else
            echo && echo -e "${RED}Unable to detect OS. No changes made.${NC}"
            return 1
        fi
    }

    release=$(get_release_codename)
    if [ $? -ne 0 ]; then
        return 1
    fi

    update_ubuntu_sources() {
        local mirror_url
        if [ "$1" = "iran" ]; then
            mirror_url="http://mirror.arvancloud.ir/ubuntu"
        else
            mirror_url="http://archive.ubuntu.com/ubuntu"
        fi
        temp_file=$(mktemp)
        cat <<EOL > "$temp_file"
deb $mirror_url $release main restricted
deb $mirror_url $release-updates main restricted
deb $mirror_url $release universe
deb $mirror_url $release-updates universe
deb $mirror_url $release multiverse
deb $mirror_url $release-updates multiverse
deb $mirror_url $release-backports main restricted universe multiverse
deb $mirror_url $release-security main restricted
deb $mirror_url $release-security universe
deb $mirror_url $release-security multiverse
EOL
        mv "$temp_file" /etc/apt/sources.list || {
            echo && echo -e "${RED}Error writing to sources.list.  Changes not saved.${NC}"
            rm -f "$temp_file"
            return 1
        }
    }

    update_debian_sources() {
        local mirror_url
        local security_mirror_url
        if [ "$1" = "iran" ]; then
            mirror_url="http://mirror.arvancloud.ir/debian"
            security_mirror_url="http://mirror.arvancloud.ir/debian-security"
        else
            mirror_url="http://deb.debian.org/debian"
            security_mirror_url="http://security.debian.org/debian-security"
        fi
        temp_file=$(mktemp)
        cat <<EOL > "$temp_file"
deb $mirror_url $release main
deb $mirror_url $release-updates main
deb $mirror_url $release-backports main
deb $security_mirror_url $release-security main
EOL
        mv "$temp_file" /etc/apt/sources.list || {
            echo && echo -e "${RED}Error writing to sources.list. Changes not saved.${NC}"
            rm -f "$temp_file"
            return 1
        }
    }

    if [ -f /etc/os-release ]; then
        source /etc/os-release
        location_info=$(curl -s "http://ipwho.is")
        if [[ $? -ne 0 ]]; then
            echo && echo -e "${RED}Error fetching location information. Using default mirrors.${NC}"
            location="Unknown"
        else
            public_ip=$(echo "$location_info" | jq -r '.ip')
            location=$(echo "$location_info" | jq -r '.country')
        fi
        if [[ "$location" == "Iran" ]]; then
             echo && echo -ne "${YELLOW}Location detected as ${GREEN}Iran${YELLOW}. Update sources list to Iranian mirrors? ${GREEN}[SUGGESTED Y] ${YELLOW}[y/n]: ${NC}"
        else
            echo && echo -ne "${YELLOW}Location detected as ${GREEN}$location${YELLOW}. Update sources list to default mirrors? ${GREEN}[SUGGESTED Y] ${YELLOW}[y/n]: ${NC}"
        fi
        read -r update_choice

        case $update_choice in
            [Yy]*)
                case "$ID" in
                    "ubuntu")
                        update_ubuntu_sources "$([[ "$location" == "Iran" ]] && echo "iran" || echo "non-iran")"
                        echo && echo -e "${GREEN}Ubuntu sources list updated.${NC}"
                        ;;
                    "debian")
                        update_debian_sources "$([[ "$location" == "Iran" ]] && echo "iran" || echo "non-iran")"
                        echo && echo -e "${GREEN}Debian sources list updated.${NC}"
                        ;;
                    *)
                        echo && echo -e "${RED}Unsupported OS detected. No changes made.${NC}"
                        ;;
                esac
                ;;
            [Nn]*)
                echo && echo -e "${YELLOW}Skipping sources list update.${NC}"
                ;;
            *)
                echo && echo -e "${RED}Invalid input. No changes made.${NC}"
                ;;
        esac
    else
        echo && echo -e "${RED}Unable to detect OS. No changes made.${NC}"
    fi
    press_enter
}

press_enter() {
    echo -e "\n ${MAGENTA}Press Enter to continue... ${NC}"
    read
}

ask_reboot() {
echo && echo -e "\n ${YELLOW}Reboot now? (Recommended) ${GREEN}[y/n]${NC}"
read reboot
case "$reboot" in
        [Yy]) 
        systemctl reboot
        ;;
        *) 
        return 
        ;;
    esac
exit
}
set_timezone() {
    clear
    title="Timezone Adjustment"
    logo 
    echo && printf "${MAGENTA}%s ${NC}\n" "$title"
    echo && printf "\e[93m+-------------------------------------+\e[0m\n"
    current_timezone=$(timedatectl | awk '/Time zone/ {print $3}')
    echo && printf "${YELLOW}Your current timezone is ${GREEN}%s${NC}\n" "$current_timezone"
    if ! command -v curl &> /dev/null; then
        echo && printf "${RED}Error: curl is not installed. Please install curl to proceed.${NC}\n"
        return 1
    fi
    sources=("http://ipwho.is" "http://ip-api.com/json")
    for source in "${sources[@]}"; do
        content=$(curl -s "$source" 2>/dev/null)
        if [[ $? -eq 0 ]]; then
            case "$source" in
                "http://ipwho.is")
                    public_ip=$(echo "$content" | jq -r '.ip' 2>/dev/null)
                    location=$(echo "$content" | jq -r '.city' 2>/dev/null)
                    timezone=$(echo "$content" | jq -r '.timezone.id' 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                    ;;
                "http://ip-api.com/json")
                    public_ip=$(echo "$content" | jq -r '.query' 2>/dev/null)
                    location=$(echo "$content" | jq -r '.city' 2>/dev/null)
                    timezone=$(echo "$content" | jq -r '.timezone' 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                    ;;
            esac
            if [[ -n "$location" && -n "$timezone" && -n "$public_ip" ]]; then
                break
            fi
        fi
    done
    if [[ -n "$location" && -n "$timezone" && -n "$public_ip" ]]; then
        printf "${YELLOW}Your public IP is ${GREEN}%s${NC}\n" "$public_ip"
        printf "${YELLOW}Your location is ${GREEN}%s${NC}\n" "$location"
        printf "${YELLOW}Your detected timezone is ${GREEN}%s${NC}\n" "$timezone"
        date_time=$(TZ="$timezone" date "+%Y-%m-%d %H:%M:%S")
        echo && printf "${YELLOW}The current date and time in your detected timezone is ${GREEN}%s${NC}\n" "$date_time"
    else
        echo && printf "${RED}Error: Failed to fetch location and timezone information from all sources.${NC}\n"
    fi
    press_enter
}
logo1="     ______    _______    __      _______        __      _____  ___   "
logo2="    /      \  |   __  \  |  \    /       \      /  \     \    \|   \  "
logo3="   /  ____  \ (  |__)  ) |   |  |         |    /    \    |.\   \    | "
logo4="  /  /    )  )|   ____/  |   |  |_____/   )   /' /\  \   |: \   \   | "
logo5=" (  (____/  / (   /      |.  |   //      /   //  __'  \  |.  \    \.| "
logo6="  \        / /    \      /\  |\ |:  __   \  /   /  \\   \ |    \    \| "
logo7="   \_____/ (_______)    (__\_|_)|__|  \___)(___/    \___)\___|\____\) "

logo() {
echo -e "${BLUE}${logo1:0:24}${RED}${logo1:24:19}${WHITE}${logo1:43:14}${GREEN}${logo1:57}${NC}"
echo -e "${BLUE}${logo2:0:24}${RED}${logo2:24:19}${WHITE}${logo2:43:14}${GREEN}${logo2:57}${NC}"
echo -e "${BLUE}${logo3:0:24}${RED}${logo3:24:19}${WHITE}${logo3:43:14}${GREEN}${logo3:57}${NC}"
echo -e "${BLUE}${logo4:0:24}${RED}${logo4:24:19}${WHITE}${logo4:43:14}${GREEN}${logo4:57}${NC}"
echo -e "${BLUE}${logo5:0:24}${RED}${logo5:24:19}${WHITE}${logo5:43:14}${GREEN}${logo5:57}${NC}"
echo -e "${BLUE}${logo6:0:24}${RED}${logo6:24:19}${WHITE}${logo6:43:14}${GREEN}${logo6:57}${NC}"
echo -e "${BLUE}${logo7:0:24}${RED}${logo7:24:19}${WHITE}${logo7:43:14}${GREEN}${logo7:57}${NC}"
}

spin() {
    SPINNER="⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
    for i in $(seq 1 30); do
        c=${SPINNER:i%${#SPINNER}:1}
        echo -ne "${RED}${c}${NC}"
        sleep 0.1
        echo -ne "\b"
    done
}

fix_dns() {
    clear
    HOST_PATH="/etc/hosts"
    if ! grep -qwF -- "$(hostname)" $HOST_PATH; then
        echo "127.0.1.1 $(hostname)" >> $HOST_PATH
        echo "Hosts Fixed."
        echo 
        sleep 0.5
    else
        echo "Hosts OK. No changes made."
        echo 
        sleep 0.5
    fi
    title="DNS Replacement"
    logo
    echo && echo -e "${MAGENTA}$title${NC}"
    echo && printf "\e[93m+-------------------------------------+\e[0m\n"
    echo && echo -e "${YELLOW}Select DNS provider:${NC}"
    echo -e "$RED 1. $CYAN Google Public DNS (8.8.8.8, 8.8.4.4)${NC}"
    echo -e "$RED 2. $CYAN Cloudflare DNS (1.1.1.1, 1.1.1.2)${NC}"
    echo -e "$RED 3. $CYAN Quad9 DNS (9.9.9.9, 149.112.112.112)${NC}"
    echo -e "$RED 4. $CYAN 403 online DNS (Iranians anti tahrim) (10.202.10.202, 10.202.10.102)${NC}"
    echo -e "$RED 0. $CYAN Keep the current DNS${NC}"
    echo && read -p "Enter your choice (0-4): " choice
    case $choice in
        1)
            dns_servers="8.8.8.8 8.8.4.4"
            ;;
        2)
            dns_servers="1.1.1.1 1.1.1.2"
            ;;
        3)
            dns_servers="9.9.9.9 149.112.112.112"
            ;;
        4)
            dns_servers="10.202.10.202 10.202.10.102"
            ;;
        0)
            echo && echo -e "${YELLOW}DNS left unchanged.${NC}"
            return 0
            ;;
        *)
            echo && echo -e "${RED}Invalid choice.${NC}"
            return 1
            ;;
    esac
    if ! command -v resolvconf >/dev/null 2>&1; then
        echo && echo -e "${YELLOW}resolvconf not found, attempting to install...${NC}"
        if ! DEBIAN_FRONTEND=noninteractive apt-get install -y resolvconf; then
            echo && echo -e "${RED}Error installing resolvconf.${NC}"
        fi
    fi
    if command -v resolvconf >/dev/null 2>&1; then
        echo && echo -e "${YELLOW}Using resolvconf to configure DNS...${NC}"
        # resolvconf manages /etc/resolv.conf only while it links to /run/resolvconf/resolv.conf.
        # The head file survives reboots; records added with "resolvconf -a" live in /run.
        mkdir -p /etc/resolvconf/resolv.conf.d /run/resolvconf
        [ -e /run/resolvconf/resolv.conf ] || : > /run/resolvconf/resolv.conf
        if [ "$(readlink -f /etc/resolv.conf)" != /run/resolvconf/resolv.conf ]; then
            rm -f /etc/resolv.conf
            ln -s /run/resolvconf/resolv.conf /etc/resolv.conf
        fi
        printf 'nameserver %s\n' $dns_servers > /etc/resolvconf/resolv.conf.d/head
        resolvconf -u
    fi
    # Without resolvconf, or when it did not write the servers, use a plain file rather than
    # leave /etc/resolv.conf pointing at an empty one.
    if ! grep -qxF "nameserver ${dns_servers%% *}" /etc/resolv.conf 2>/dev/null; then
        echo && echo -e "${YELLOW}Writing /etc/resolv.conf directly...${NC}"
        rm -f /etc/resolv.conf
        printf 'nameserver %s\n' $dns_servers > /etc/resolv.conf
    fi
    spin & SPIN_PID=$!
    wait $SPIN_PID
    echo && echo -e "${GREEN}System DNS Optimized.${NC}"
    sleep 1
    press_enter
}

complete_update() {
    clear
    title="Update and upgrade packages"
    logo
    echo && echo -e "${CYAN}$title ${NC}"
    echo && printf "\e[93m+-------------------------------------+\e[0m\n" 
    echo && echo -e "${RED}Please wait, it might take a couple of minutes${NC}" && echo
    apt-get update
    # Keep locally changed config files (sshd_config...) instead of stopping at dpkg's question,
    # which nobody can answer when 1-click runs this in the background.
    DEBIAN_FRONTEND=noninteractive apt-get -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade -y
    DEBIAN_FRONTEND=noninteractive apt-get autoremove -y
    apt-get clean -y
    grep -qE '[[:space:]]github\.com([[:space:]]|$)' /etc/hosts ||
        echo "140.82.114.4 github.com" >> /etc/hosts
    grep -qE '[[:space:]]raw\.githubusercontent\.com([[:space:]]|$)' /etc/hosts ||
        echo "185.199.108.133 raw.githubusercontent.com" >> /etc/hosts
    echo && echo -e "${GREEN}System update & upgrade completed.${NC}"
    sleep 1
    press_enter
}
installations() {
    clear
    title="Install necessary packages"
    logo
    echo && echo -e "${MAGENTA}$title ${NC}"
    echo && printf "\e[93m+-------------------------------------+\e[0m\n"
    echo && echo -e "${YELLOW}Please wait, it might take a while${NC}"
    apt-get install jq nload nethogs autossh ssh iperf software-properties-common apt-transport-https \
                    lsb-release ca-certificates gnupg2 bash-completion curl git unzip \
                    zip wget locales nano python3 net-tools haveged htop dnsutils iputils-ping -y
    echo && echo -e "${GREEN}Installation of useful and necessary packages completed.${NC}"
    sleep 1
    press_enter
}
# Removes the /etc/fstab lines whose first field is $1.
fstab_drop() {
    local tmp
    tmp=$(mktemp) || return 1
    awk -v dev="$1" '$1 != dev' /etc/fstab > "$tmp" && cat "$tmp" > /etc/fstab
    rm -f "$tmp"
}
# Turns off and deletes the active swap files and their fstab lines. Swap partitions are left
# alone: "rm" on them would only delete the device node.
remove_swap_files() {
    local f
    for f in $(swapon --noheadings --show=NAME,TYPE 2>/dev/null | awk '$2 == "file" {print $1}'); do
        swapoff "$f" && rm -f "$f" && fstab_drop "$f" ||
            echo -e "${RED}Error removing swap file: $f. Skipping.${NC}"
    done
}
# Creates a swap file of $1 MiB at $2, turns it on and adds it to /etc/fstab once.
make_swap_file() {
    local mb=$1 file=$2
    rm -f "$file"
    touch "$file" && chmod 600 "$file" || return 1
    chattr +C "$file" 2>/dev/null   # btrfs only accepts a swap file without copy-on-write
    if ! dd if=/dev/zero of="$file" bs=1M count="$mb" status=progress 2>&1 ||
       ! mkswap "$file" > /dev/null || ! swapon "$file"; then
        rm -f "$file"
        return 1
    fi
    fstab_drop "$file"
    echo "$file none swap sw 0 0" >> /etc/fstab
}
set_swappiness() {
    sed -i -E '/^[[:space:]]*vm\.swappiness[[:space:]]*=/d' /etc/sysctl.conf
    echo "vm.swappiness = $1" >> /etc/sysctl.conf
    sysctl -q -w vm.swappiness="$1"
}
swap_maker() {
    clear
    title="Setup and Configure Swap File to Boost Performance"
    logo
    echo && echo -e "${MAGENTA}$title${NC}"
    echo && printf "\e[93m+-------------------------------------+\e[0m\n"
    
    if [[ -n "$(swapon --noheadings --show=NAME 2>/dev/null)" ]]; then
        echo -e "${YELLOW}Removing existing swap files...${NC}"
        remove_swap_files
    fi
    
    while true; do
        echo && echo -e "$RED TIP! $NC"
        echo -e "$CYAN It is just a suggestion, choose 2 GB if you have enough space and 512MB < RAM < 2GB $NC"
        echo && echo -e "${YELLOW}Please select the swap file size (depends on your disk space and RAM):${NC}"
        echo -e "${RED}1.${NC} 512MB"
        echo -e "${RED}2.${NC} 1GB"
        echo -e "${RED}3.${NC} 2GB"
        echo -e "${RED}4.${NC} 4GB"
        echo -e "${RED}5.${NC} Manually enter value (e.g., 300M, 1G)"
        echo -e "${RED}6.${NC} No Swap"
        echo && read -r choice

        case $choice in
            1) swap_size="512M" ;;
            2) swap_size="1G" ;;
            3) swap_size="2G" ;;
            4) swap_size="4G" ;;
            5)
                echo -ne "${YELLOW}Please enter the swap file size (e.g., 300M for MB, 1G for GB): ${NC}" 
                read swap_size
                ;;
            6)
                echo && echo -e "${RED}No swap file will be created. Exiting...${NC}"
                return 0
                ;;
            *) 
                echo && echo -e "${RED}Invalid choice. Please try again.${NC}" 
                continue
                ;;
        esac

        if [[ "$swap_size" =~ ([0-9]+)(M|G) ]]; then
            size=${BASH_REMATCH[1]}
            unit=${BASH_REMATCH[2]}
            if [[ "$unit" == "G" ]]; then
                count=$((size * 1024))  # Convert GB to MB
            elif [[ "$unit" == "M" ]]; then
                count=$size  # Already in MB
            fi
        else
            echo -e "${RED}Invalid swap size format. Exiting...${NC}"
            return 1
        fi

        echo "Calculated swap size: $swap_size"
        echo "Calculated count in MB: $count"

        if [[ -z "$count" || $count -le 0 ]]; then
            echo -e "${RED}Invalid swap size calculated. Exiting...${NC}"
            return 1
        fi
        
        swap_file="/swapfile"
        
        make_swap_file "$count" "$swap_file" || {
            echo && echo -e "${RED}Error creating swap file: $swap_file. Exiting...${NC}"
            return 1
        }
        
        echo && echo -e "${BLUE}Modifying swap usage threshold (vm.swappiness)...${NC}"
        echo && printf "\e[93m+-------------------------------------+\e[0m\n"
        
        swap_value=10
        set_swappiness "$swap_value"
        
        echo && echo -e "${GREEN}Swap file created and vm.swappiness set to ${RED}$swap_value${NC}."
        break
    done
    
    sleep 1
    press_enter
}
swap_maker_1() {
    # Keep a swap that is already active (e.g. the installer's /swap.img); otherwise add 512 MB.
    if [[ -z "$(swapon --noheadings --show=NAME 2>/dev/null)" ]]; then
        make_swap_file 512 /swap
    fi
    # Older versions added /swap to /etc/fstab without creating it, which fails at every boot.
    [[ -f /swap ]] || fstab_drop /swap
    set_swappiness 10
}
# Applies every sysctl file in the order the boot uses (systemd-sysctl), so files that sort
# after 99-sysctl.conf, such as 99-zz-*.conf, keep their values. "sysctl -p" would put
# /etc/sysctl.conf on top of them until the next reboot.
apply_sysctl() {
    # Debian 13 no longer links /etc/sysctl.conf into /etc/sysctl.d, so systemd skips it.
    if [ -d /etc/sysctl.d ] && [ ! -e /etc/sysctl.d/99-sysctl.conf ] && [ ! -L /etc/sysctl.d/99-sysctl.conf ]; then
        ln -s ../sysctl.conf /etc/sysctl.d/99-sysctl.conf
    fi
    if [ -d /run/systemd/system ]; then
        systemctl restart systemd-sysctl.service ||
            echo -e "${RED}Some sysctl values were rejected; see: journalctl -u systemd-sysctl${NC}"
    else
        sysctl -p > /dev/null
    fi
}
remove_old_sysctl() {
    clear
    title=" Network Optimizing "
    logo
    echo && echo -e "${MAGENTA}$title${NC}"
    echo && echo -e "\e[93m+-------------------------------------+\e[0m"
    sed -i '/1000000/d' /etc/profile
    [ -f /etc/sysctl.conf ] && cp -a /etc/sysctl.conf "/etc/sysctl.conf.bak-$(date +%Y%m%d-%H%M%S)"
    local mem_pages mem_limits reserved_ports nofile
    # tcp_mem and udp_mem count pages, not bytes. Sized from RAM, so socket buffers cannot
    # take all memory on a busy server.
    mem_pages=$(awk -v page="$(getconf PAGESIZE)" '/^MemTotal:/ {printf "%d", $2 * 1024 / page}' /proc/meminfo)
    mem_limits="$((mem_pages / 16)) $((mem_pages / 8)) $((mem_pages / 4))"
    reserved_ports=$(ss -Hltn 2>/dev/null | awk '{n = split($4, a, ":"); if (a[n] >= 10240) print a[n]}' | sort -un | paste -sd, -)
cat <<EOL > /etc/sysctl.conf
# System Configuration Settings for Improved Performance and Security

# File limits
fs.file-max = 67108864

# Network core settings
net.core.default_qdisc = fq
net.core.netdev_max_backlog = 32768
net.core.optmem_max = 262144
net.core.somaxconn = 65536
net.core.rmem_max = 33554432
net.core.rmem_default = 1048576
net.core.wmem_max = 33554432
net.core.wmem_default = 1048576

# Increase IP Fragmentation Timeout
# (ipfrag_high_thresh/ipfrag_low_thresh keep the kernel's 4 MB/3 MB: a high mark below the
# default low mark is rejected at boot and makes systemd-sysctl fail)
net.ipv4.ipfrag_time = 60

# Memory Optimization
vm.dirty_background_ratio = 5
vm.dirty_expire_centisecs = 3000
vm.dirty_writeback_centisecs = 500

# TCP settings
net.ipv4.tcp_rmem = 16384 1048576 33554432
net.ipv4.tcp_wmem = 16384 1048576 33554432
net.ipv4.tcp_congestion_control = bbr
net.ipv4.tcp_fin_timeout = 25
net.ipv4.tcp_keepalive_time = 1200
net.ipv4.tcp_keepalive_probes = 7
net.ipv4.tcp_keepalive_intvl = 30
net.ipv4.tcp_max_orphans = 819200
net.ipv4.tcp_max_syn_backlog = 20480
net.ipv4.tcp_max_tw_buckets = 1440000
net.ipv4.tcp_mem = 65536 1048576 33554432
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_notsent_lowat = 32768
net.ipv4.tcp_retries1 = 3
net.ipv4.tcp_retries2 = 8
net.ipv4.tcp_fastopen = 1
net.ipv4.tcp_sack = 1
net.ipv4.tcp_dsack = 1
net.ipv4.tcp_slow_start_after_idle = 0
net.ipv4.tcp_window_scaling = 1
net.ipv4.tcp_adv_win_scale = 1
net.ipv4.tcp_ecn = 0
# net.ipv4.tcp_ecn_fallback = 1
net.ipv4.tcp_syncookies = 1

# UDP settings
net.ipv4.udp_mem = 65536 1048576 33554432

# IPv6 settings
net.ipv6.conf.all.disable_ipv6 = 0
net.ipv6.conf.default.disable_ipv6 = 0
net.ipv6.conf.lo.disable_ipv6 = 0

# Unix domain sockets
net.unix.max_dgram_qlen = 256

# VM settings
vm.min_free_kbytes = 65536
vm.swappiness = 10
vm.vfs_cache_pressure = 100

# Packet filtering
# net.ipv4.conf.default.rp_filter = 0
# net.ipv4.conf.all.rp_filter = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0

# ARP settings
net.ipv4.neigh.default.gc_thresh1 = 512
net.ipv4.neigh.default.gc_thresh2 = 2048
net.ipv4.neigh.default.gc_thresh3 = 16384
net.ipv4.neigh.default.gc_stale_time = 60
net.ipv4.conf.default.arp_announce = 2
net.ipv4.conf.lo.arp_announce = 2
net.ipv4.conf.all.arp_announce = 2

# Kernel settings
kernel.printk = 4 4 1 7
kernel.panic = 1
vm.dirty_ratio = 15
# ports above that which were listening at setup time are reserved.
net.ipv4.ip_local_port_range = 1024 65535
${reserved_ports:+net.ipv4.ip_local_reserved_ports = $reserved_ports}
net.netfilter.nf_conntrack_max = 1048576
net.netfilter.nf_conntrack_buckets = 262144
net.netfilter.nf_conntrack_tcp_timeout_established = 14400
net.netfilter.nf_conntrack_tcp_timeout_time_wait = 30
net.netfilter.nf_conntrack_tcp_timeout_close_wait = 15
net.ipv4.tcp_timestamps = 1
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_mtu_probe_floor = 1024
net.core.netdev_budget = 600
net.core.netdev_budget_usecs = 8000
net.ipv4.tcp_no_metrics_save = 1
EOL

cat <<EOL > /etc/security/limits.conf
* soft nproc 655350
* hard nproc 655350
* soft nofile 655350
* hard nofile 655350
root soft nproc 655350
root hard nproc 655350
root soft nofile 655350
root hard nofile 655350
EOL
    # limits.conf only covers login sessions. Services (x-ui, xray, ...) get systemd's default
    # hard limit of 524288 open files, and Xray uses about 4 per relayed connection. The limit
    # cannot exceed fs.nr_open, or the services would fail to start.
    nofile=$(cat /proc/sys/fs/nr_open 2>/dev/null || echo 1048576)
    [ "$nofile" -gt 1048576 ] && nofile=1048576
    mkdir -p /etc/systemd/system.conf.d
    printf '[Manager]\nDefaultLimitNOFILE=%s\n' "$nofile" > /etc/systemd/system.conf.d/90-vps-optimizer.conf
    [ -d /run/systemd/system ] && systemctl daemon-reexec
    # The net.netfilter keys exist only while nf_conntrack is loaded. Loading it at boot, before
    # systemd-sysctl runs, makes them apply even when ufw or docker load it later.
    if modprobe nf_conntrack 2> /dev/null; then
        echo nf_conntrack > /etc/modules-load.d/vps-optimizer.conf
    fi
    apply_sysctl
    echo && echo -e "${GREEN}Sysctl configuration and optimization complete.${NC}"
    [ -n "$reserved_ports" ] && echo -e "${YELLOW}Reserved listening ports: ${GREEN}$reserved_ports${NC}"
    echo -e "${YELLOW}Services get the new open-file limit when they restart (or after a reboot).${NC}"
    press_enter
}
optimize_ssh_configuration() {
    clear
    SSH_PATH="/etc/ssh/sshd_config"
    title="Improve SSH Configuration and Optimize SSHD"
    logo
    echo && echo -e "${MAGENTA}$title${NC}\n"
    echo && echo -e "\e[93m+-------------------------------------+\e[0m\n"
    if [ -f "$SSH_PATH" ]; then
        cp "$SSH_PATH" "${SSH_PATH}.bak"
        echo && echo -e "${YELLOW}Backup of the original SSH configuration created at ${SSH_PATH}.bak${NC}"
    else
        echo && echo -e "${RED}Error: SSH configuration file not found at ${SSH_PATH}.${NC}"
        return 1
    fi
echo && cat <<EOL > "$SSH_PATH"
# Optimized SSH configuration for improved security and performance

Protocol 2
HostKeyAlgorithms ssh-ed25519-cert-v01@openssh.com,ssh-ed25519,ecdsa-sha2-nistp256,ssh-rsa
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com
MACs hmac-sha2-256,hmac-sha2-512
KexAlgorithms curve25519-sha256,ecdh-sha2-nistp256,diffie-hellman-group-exchange-sha256
UseDNS no
MaxSessions 10
Compression no
TCPKeepAlive yes
ClientAliveInterval 300
ClientAliveCountMax 3
AllowAgentForwarding no
AllowTcpForwarding no
GatewayPorts no
PermitTunnel no
PermitRootLogin no
Banner /etc/ssh/banner
X11Forwarding no
PrintMotd no
PrintLastLog yes
MaxAuthTries 3
LoginGraceTime 1m
MaxStartups 10:30:60
EOL
    echo "WARNING: Unauthorized access to this system is prohibited." > /etc/ssh/banner
    if service ssh restart; then
        echo && echo -e "${GREEN}SSH and SSHD configuration and optimization complete.${NC}"
    else
        echo && echo -e "${RED}Failed to restart SSH service. Please check the configuration.${NC}"
        return 1
    fi
    press_enter
}

grub_tuning() {
  clear
  logo
  title="CPU Optimizing and Tuning (GRUB)"
  echo && echo -e "${MAGENTA}$title${NC}"
  echo && echo -e "\e[93m+-------------------------------------+\e[0m\n"
  cp /etc/default/grub /etc/default/grub.bak
  echo && echo -e "${YELLOW}Backup of the original grub configuration created at /etc/default/grub.bak${NC}" && echo
  # Add to the existing parameters instead of replacing them: providers put console=ttyS0,
  # net.ifnames=0 and the like there, and losing them can cost the console or the network.
  local cmdline tmp
  cmdline=$(sed -n 's/^GRUB_CMDLINE_LINUX_DEFAULT=//p' /etc/default/grub | tail -n 1)
  cmdline=${cmdline#[\"\']}
  cmdline=${cmdline%[\"\']}
  case " $cmdline " in
    *" intel_pstate="*) ;;
    *) cmdline="${cmdline:+$cmdline }intel_pstate=active" ;;
  esac
  tmp=$(mktemp) || return 1
  GRUB_LINE="GRUB_CMDLINE_LINUX_DEFAULT=\"$cmdline\"" awk '
    /^GRUB_CMDLINE_LINUX_DEFAULT=/ { if (!done) print ENVIRON["GRUB_LINE"]; done = 1; next }
    { print }
    END { if (!done) print ENVIRON["GRUB_LINE"] }' /etc/default/grub > "$tmp" && cat "$tmp" > /etc/default/grub || {
    rm -f "$tmp"
    echo && echo -e "${RED}Error modifying GRUB parameter: GRUB_CMDLINE_LINUX_DEFAULT${NC}"
    return 1
  }
  rm -f "$tmp"
  echo && echo -e "${YELLOW}Updating GRUB configuration...${NC}"
  update-grub || {
    echo && echo -e "${RED}Error updating GRUB configuration.${NC}"
    return 1
  }
  echo && echo -e "${GREEN}GRUB configuration updated successfully!${NC}"
  echo && echo -e "${YELLOW}Reboot your system to apply the changes.${NC}"
  press_enter
}
# Saves the default qdisc and congestion control in /etc/sysctl.conf and applies them. The live
# values are checked rather than the exit code of "sysctl -p", which is non-zero for any missing
# key (nf_conntrack not loaded, for one) and zero for a rejected value.
set_qdisc_cc() {
    local qdisc=$1 cc=$2 f LC_ALL=C
    local key_re='^[[:space:]]*net\.(core\.default_qdisc|ipv4\.tcp_congestion_control)[[:space:]]*='
    if [ -z "$qdisc" ]; then
        echo -e "${YELLOW}No queuing algorithm selected. No changes made.${NC}"
        return 0
    fi
    cp /etc/sysctl.conf /etc/sysctl.conf.bak
    sed -i -E "/$key_re/d" /etc/sysctl.conf
    printf 'net.core.default_qdisc = %s\nnet.ipv4.tcp_congestion_control = %s\n' "$qdisc" "$cc" >> /etc/sysctl.conf
    apply_sysctl
    if [ "$(sysctl -n net.ipv4.tcp_congestion_control)" = "$cc" ] && [ "$(sysctl -n net.core.default_qdisc)" = "$qdisc" ]; then
        echo -e "${GREEN}$cc and $qdisc are saved and active (interfaces switch to $qdisc after a reboot).${NC}"
    elif ! grep -qw "$cc" /proc/sys/net/ipv4/tcp_available_congestion_control; then
        echo -e "${RED}This kernel has no $cc. Restoring the previous sysctl configuration.${NC}"
        mv /etc/sysctl.conf.bak /etc/sysctl.conf
        apply_sysctl
    else
        echo -e "${YELLOW}Saved in /etc/sysctl.conf, but a sysctl file that loads after it overrides the value:${NC}"
        for f in /etc/sysctl.d/*.conf /run/sysctl.d/*.conf /usr/local/lib/sysctl.d/*.conf /usr/lib/sysctl.d/*.conf; do
            [[ -f $f && ${f##*/} > 99-sysctl.conf ]] && grep -qE "$key_re" "$f" && echo "  $f"
        done
    fi
}
ask_bbr_version() {
    check_Hybla() {
        local param=$(sysctl net.ipv4.tcp_congestion_control | awk '{print $3}')
        if [[ x"${param}" == x"hybla" ]]; then
            return 0
        else
            return 1
        fi
    }
   check_os() {
        # Check virtualization and warn if LXC or OpenVZ, as they may not support some features
        if _exists "virt-what"; then
            virt="$(virt-what)"
        elif _exists "systemd-detect-virt"; then
            virt="$(systemd-detect-virt)"
        fi
        if [ -n "${virt}" ] && [[ "${virt}" == "lxc" || "${virt}" == "openvz" ]]; then
            echo -e "${RED}Virtualization method ${virt} is not supported.${NC}"
        fi
    }

queuing() {
    algorithm=""
    while true; do
        echo && echo -e "${CYAN}Select Queuing Algorithm${NC}"
        echo -e "${RED}1. ${CYAN}FQ${NC}"
        echo && echo -e "${RED}2. ${CYAN}FQ codel${NC}"
        echo -e "${RED}3. ${CYAN}Cake${NC}"
        echo -e "${RED}4. ${CYAN}HTB${NC}"
        echo -e "${RED}5. ${CYAN}SFQ${NC}"
        echo -e "${RED}6. ${CYAN}DRR${NC}"
        echo -e "${RED}7. ${CYAN}PFIFO FAST${NC}"
        echo -e "${RED}0. ${CYAN}Back (no change)${NC}"
        echo && echo -ne "${YELLOW}Enter your choice [0-7]: ${NC}"
        read -r choice
        case $choice in
            1) algorithm="fq";;
            2) algorithm="fq_codel";;
            3) algorithm="cake";;
            4) algorithm="htb";;
            5) algorithm="sfq";;
            6) algorithm="drr";;
            7) algorithm="pfifo_fast";;
            0) return 0;;
            *) echo -e "${RED}Invalid choice. Enter 0-7.${NC}"; continue;;
        esac
        if check_qdisc_support "$algorithm"; then
            echo -e "${GREEN}$algorithm will be applied after $MAGENTA reboot the server.${NC}"
            return 0
        else
            echo -e "${RED}$algorithm is not supported. Please select another option.${NC}"
            algorithm=""
        fi
    done
}
    clear
    title="TCP Congestion Control Optimization"
    logo
    echo ""
    echo -e "${MAGENTA}${title}${NC}"
    echo ""
    echo -e "\e[93m+-------------------------------------+\e[0m"
    echo ""
    echo -e "${RED} TIP ! $NC
    $GREEN FQ (Fair Queuing): $NC Allocates bandwidth fairly among flows; good for balancing latency and throughput.
    $GREEN FQ-CoDel: $NC Combines fair queuing with delay management, reducing buffer bloat—suitable for VPNs and general traffic.
    $GREEN CAKE: $NC Manages buffer bloat and bandwidth effectively for WAN links; more CPU-intensive but great for high-latency links.
    $GREEN SFQ (Stochastic Fairness Queuing): $NC Simple fairness-based queuing with low overhead; works well in low-latency setups.
    $GREEN PFIFO_FAST: $NC Simple priority-based queuing, prioritizing critical packets; suitable for basic traffic handling.
    $GREEN DRR (Deficit Round Robin): $NC Balances fairness across flows; good for smooth packet delivery, though less commonly used.
    $GREEN HTB (Hierarchical Token Bucket): $NC Allows bandwidth control with multiple classes; ideal for shaping bandwidth distribution.

    $MAGENTA My Suggestion for VPN servers : $GREEN Fq_codel / sfq / cake $NC"
    echo
    echo -e "${RED}1. ${CYAN} BBR [FQ codel / FQ / cake / Sfq / drr / htb / pfifo fast] ${NC}"
    echo -e "${RED}2. ${CYAN} BBRv3 [XanMod kernel]${NC}"
    echo -e "${RED}3. ${CYAN} HYBLA [FQ codel / FQ / cake / Sfq / drr / htb / pfifo fast] ${NC}"
    echo ""
    echo -e "${RED}4. ${CYAN} BBR [OpenVZ] ${NC}"
    echo -e "${RED}0. ${CYAN} Without BBR ${NC}"
    echo ""
    echo -ne "${YELLOW}Enter your choice [0-4]: ${NC}"
    read -r choice

case $choice in
      1)
            # BBR with selected queuing algorithm
            queuing
            set_qdisc_cc "$algorithm" bbr
            ;;
    2)
        echo -e "${YELLOW}Installing and configuring XanMod & BBRv3...${NC}"
        if grep -Ei 'ubuntu|debian' /etc/os-release >/dev/null; then
            bash <(curl -s https://raw.githubusercontent.com/opiran-club/VPS-Optimizer/main/bbrv3.sh --ipv4) || { echo -e "${RED}XanMod & BBRv3 installation failed.${NC}"; exit 1; }
            echo -e "${GREEN}XanMod & BBRv3 installation was successful.${NC}"
        else
            echo -e "${RED}This script is intended for Ubuntu or Debian systems only.${NC}"
        fi
        ;;
    3)
        queuing
        set_qdisc_cc "$algorithm" hybla
        ;;
    4)
        echo -e "${YELLOW}Optimizing kernel parameters for OpenVZ BBR...${NC}"
        if [[ -d "/proc/vz" && -e /sys/class/net/venet0 ]]; then
            cp /etc/sysctl.conf /etc/sysctl.conf.bak
            sed -i '/net.core.default_qdisc/d' /etc/sysctl.conf
            sed -i '/net.ipv4.tcp_congestion_control/d' /etc/sysctl.conf
            tc qdisc add dev venet0 root fq_codel
            sysctl -w net.ipv4.tcp_congestion_control=bbr || { echo -e "${RED}Optimization failed.${NC}"; mv /etc/sysctl.conf.bak /etc/sysctl.conf; exit 1; }
            sysctl -p
            echo -e "${GREEN}Kernel parameter optimization for OpenVZ was successful.${NC}"
        else
            echo -e "${RED}This system is not OpenVZ or lacks venet0 support. No changes were made.${NC}"
        fi
        ;;
    0)
        echo -e "${YELLOW}No TCP congestion control selected.${NC}"
        ;;
    *)
        echo -e "${RED}Invalid choice. Please enter a number between 0 and 4.${NC}"
        return 1
        ;;
esac
press_enter
}
speedtestcli() {
if ! command -v speedtest &>/dev/null; then
    local pkg_manager=""
    local speedtest_install_script=""
if command -v dnf &>/dev/null; then
    pkg_manager="dnf"
    speedtest_install_script="https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.rpm.sh"
elif command -v yum &>/dev/null; then
    pkg_manager="yum"
    speedtest_install_script="https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.rpm.sh"
elif command -v apt-get &>/dev/null; then
    pkg_manager="apt-get"
    speedtest_install_script="https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh"
else
    echo && echo -e "$RED Error: Supported package manager not found. You may need to install Speedtest manually. $NC"
    return 1
fi
if curl -s $speedtest_install_script | bash; then
    echo && echo -e "$GREEN Speedtest repository added successfully. $NC"
else
    echo && echo -e "$RED Error: Failed to add the Speedtest repository.$NC"
    return 1
fi
    $pkg_manager install -y speedtest
fi
if command -v speedtest &>/dev/null; then
    speedtest
else
    echo && echo -e "$RED Error: Speedtest is not installed.$NC"
fi
}
benchmark() {
    clear
    title="Benchmark (iperf test)"
    logo
    echo && echo -e "${MAGENTA}${title}${NC}"
    echo && echo -e "\e[93m+-------------------------------------+\e[0m"
    if ! command -v wget &>/dev/null; then
        apt-get install wget -y
    fi
    echo && echo -e "${MAGENTA} TIP! ${NC}"
    echo -e "${YELLOW} THIS TEST TAKES A LONG TIME, SO PLEASE BE PATIENT ${NC}"
    echo && echo -e "${GREEN}Valid Regions: ${YELLOW} na, sa, eu, au, asia, africa, middle-east, india, china, iran${NC}"
    echo && echo -ne "Please type the destination: "
    read -r location
    if wget -qO- network-speed.xyz | bash -s -- -r "$location"; then
        echo && echo -e "${GREEN}Benchmark test completed successfully.${NC}"
    else
        echo && echo -e "${RED}Error: Failed to run the benchmark test.${NC}"
    fi
    press_enter
}
final() {
clear
logo
echo && echo -e "    ${MAGENTA} Your server fully optimized successfully${NC}"
printf "\e[93m+-------------------------------------+\e[0m\n" 
echo && echo -e "${MAGENTA}Please reboot the system to take effect, by running the following command: ${GREEN}reboot${NC}"
echo && echo -e "${MAGENTA}Please visit me at: ${GREEN}https://t.me/OPIranCluB ${NC}"
echo && printf "\e[93m+-------------------------------------+\e[0m\n" 
echo && ask_reboot
}
while true; do
    clear
    tg_title="https://t.me/OPIranCluB"
    yt_title="youtube.com/@opiran-institute"
    clear
    logo
    echo -e "\e[93m╔═══════════════════════════════════════════════╗\e[0m"  
    echo -e "\e[93m║            \e[94mVPS OPTIMIZER                      \e[93m║\e[0m"   
    echo -e "\e[93m╠═══════════════════════════════════════════════╣\e[0m"
    echo && echo -e "${BLUE}   ${tg_title}   ${NC}"
    echo -e "${BLUE}   ${yt_title}   ${NC}"
    echo && echo -e "\e[93m+-----------------------------------------------+\e[0m" 
    echo && printf "${GREEN} 1) ${NC} Optimizer (1-click)${NC}\n"
    printf "${GREEN} 2) ${NC} Optimizer (step by step)${NC}\n"
    echo && printf "${GREEN} 3) ${NC} Swap Management${NC}\n"
    printf "${GREEN} 4) ${NC} Grub Tuning ${NC}\n"
    printf "${GREEN} 5) ${NC} BBR Optimization${NC}\n"
    echo && printf "${GREEN} 6) ${NC} Speedtest${NC}\n"
    printf "${GREEN} 7) ${NC} Benchmark VPS${NC}\n"
    printf "${GREEN} 8) ${NC} Unbound DNS ${NC}\n"
    printf "${GREEN} 9) ${NC} DNS Test V4 ${NC}\n"
    printf "${GREEN} 10) ${NC}DNS Test V6 ${NC}\n"
    printf "${GREEN} 11) ${NC} Optimize Network ${NC}\n"
    printf "${GREEN} 12) ${NC} Kia Abuse Defender ${NC}\n"
    printf "${GREEN} 13) ${NC} Pasarguard Node Install ${NC}\n"
    printf "${GREEN} 14) ${NC} Hawshemi LinuxOptimizer ${NC}\n"
    printf "${GREEN} 15) ${NC} Hetzner anti abuse for pg-node ${NC}\n"
    printf "${GREEN} 16) ${NC} pg-node auto restart every night ${NC}\n"
    printf "${GREEN} 17) ${NC} pin hosts ${NC}\n"
    echo && echo -e "\e[93m+-----------------------------------------------+\e[0m" 
    echo && printf "${GREEN} E) ${NC} Exit the menu${NC}\n"
    echo && echo -ne "${GREEN}Select an option: ${NC}"
    read -r choice
    case $choice in
        1)
            clear
            # fix_dns asks which DNS to use, so it cannot run behind fun_bar (no input there).
            fix_dns
            fun_bar "Complete system update and upgrade" complete_update
            fun_bar "Installing useful packages" installations
            fun_bar "Creating swap file with 512MB" swap_maker_1
            fun_bar "Updating sysctl configuration" remove_old_sysctl
            ask_bbr_version
            final
            ;;
        2)
            sourcelist
            complete_update
            installations
            fix_dns
            set_timezone
            swap_maker
            remove_old_sysctl
            grub_tuning
            ask_bbr_version
            final
            ;;
        3)
            swap_maker
            ;;
        5)
            ask_bbr_version
            ;;
        4)
            grub_tuning
            ;;
        6)
            speedtestcli
            ;;
        7)
            benchmark
            ;;        
        8)
            bash <(curl -LS https://raw.githubusercontent.com/xmohammad1/bbr/main/set-unbound-dns.sh)
            ;;
        9)
            bash <(curl -LS https://raw.githubusercontent.com/xmohammad1/bbr/refs/heads/main/find-good-dns.sh)
            ;;
        10)
            bash <(curl -LS https://raw.githubusercontent.com/xmohammad1/bbr/refs/heads/main/find-good-dns.sh) --AAAA
            ;;
        11)
            bash <(curl -LS https://raw.githubusercontent.com/xmohammad1/bbr/refs/heads/main/optimize_net.sh)
            ;;
        12)
            bash <(curl -s https://raw.githubusercontent.com/Kiya6955/Abuse-Defender/main/abuse-defender.sh)
            ;;
        13)
            sudo bash -c "$(curl -sL https://github.com/PasarGuard/scripts/raw/main/pg-node.sh)" @ install
            ;;
        14)
            bash <(curl -s https://raw.githubusercontent.com/xmohammad1/Linux-Optimizer/main/linux-optimizer.sh)
            ;;
        15)
            bash <(curl -s https://raw.githubusercontent.com/xmohammad1/pgnode_antiabuse/refs/heads/main/v2.sh)
            ;;
        16)
            bash <(curl -fsSL https://raw.githubusercontent.com/xmohammad1/pg-node-auto-restart/main/pg-node-auto-restart.sh) install
            ;;
        17)
            bash <(curl -fsSL https://raw.githubusercontent.com/xmohammad1/pin-hosts/main/pin-hosts.sh) install
            ;;
        E|e)
            echo && echo -e "$RED Exiting...$NC"
            exit 0
            ;;
        *)
            echo && echo -e "${RED}Invalid choice. Please enter a valid option.${NC}"
            ;;
    esac
    echo && echo -e "\n${RED}Press Enter to continue...${NC}"
    read -r
done
