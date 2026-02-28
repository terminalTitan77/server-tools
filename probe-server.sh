#!/bin/bash

export PATH=$PATH:/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin

echo "Starting comprehensive system information and firewall check..."
sleep 1

# Updated EOL_VERSIONS array with major versions only (excluding Ubuntu and Amazon Linux for special handling)
declare -A EOL_VERSIONS=(
    [centos]="6 7 8"
    [cloudlinux]="6 7"
    [debian]="6 7 8 9 10"
    [rocky]="7"
    [almalinux]="7"
)

# Amazon Linux AMI versions that are EOL (ended by Dec 31, 2020)
AMAZON_LINUX_EOL_VERSIONS=(
    "2010.11" "2011.09" "2012.03" "2012.09" "2013.03" "2013.09"
    "2014.03" "2014.09" "2015.03" "2015.09" "2016.03" "2016.09"
    "2017.03" "2017.09" "2018.03"
)

# Ubuntu versions that are EOL as of June 3, 2025
UBUNTU_EOL_VERSIONS=(
    "14.04" "14.10" "15.04" "15.10" "16.04" "16.10" "17.04" "17.10"
    "18.04" "18.10" "19.04" "19.10" "20.04" "20.10" "21.04" "21.10"
    "22.10" "23.04" "23.10"
)

# Function to collect OS and control panel details
collect_os_cp_details() {
    OS_NAME=""
    OS_VERSION=""
    CONTROL_PANEL_NAME=""
    CONTROL_PANEL_VERSION=""

    # Detect OS
    if [ -f /etc/redhat-release ]; then
        if grep -iq "Rocky" /etc/redhat-release; then
            OS_NAME="rocky"
            OS_VERSION=$(awk '{print $4}' /etc/redhat-release)
        elif grep -iq "AlmaLinux" /etc/redhat-release; then
            OS_NAME="almalinux"
            OS_VERSION=$(awk '{for (i=1; i<=NF; i++) if ($i ~ /^[0-9]+\.[0-9]+$/) {print $i; break}}' /etc/redhat-release)
        else
            OS_NAME=$(awk '{print $1}' /etc/redhat-release)
            OS_VERSION=$(awk '{for (i=1; i<=NF; i++) if ($i ~ /^[0-9]+\.[0-9]+(\.[0-9]+)?$/) {print $i; break}}' /etc/redhat-release)
        fi
    elif [ -f /etc/lsb-release ]; then
        OS_NAME=$(awk -F"=" '/DISTRIB_ID/{print $2}' /etc/lsb-release)
        OS_VERSION=$(awk -F"=" '/DISTRIB_RELEASE/{print $2}' /etc/lsb-release)
    elif [ -f /etc/debian_version ]; then
        OS_NAME="debian"
        OS_VERSION=$(head -1 /etc/debian_version)
    elif [ -f /etc/os-release ]; then
        . /etc/os-release
        OS_NAME=${ID,,}
        OS_VERSION=${VERSION_ID}
    fi

    # Normalize Amazon Linux OS name
    if [[ "$OS_NAME" == "amzn" ]]; then
        OS_NAME="amazon_linux"
    fi

    # Detect Control Panel
    if [ -f /usr/local/psa/version ]; then
        CONTROL_PANEL_NAME="plesk"
        CONTROL_PANEL_VERSION=$(awk '{print $1}' /usr/local/psa/version | cut -d "." -f 1)
    elif [ -f /usr/local/cpanel/cpanel ]; then
        CONTROL_PANEL_NAME="cpanel"
        CONTROL_PANEL_VERSION=$(/usr/local/cpanel/cpanel -V)
    elif [ -f /usr/local/directadmin/directadmin ]; then
        CONTROL_PANEL_NAME="directadmin"
    elif [ -f /usr/local/cwpsrv/htdocs/resources/admin/include/version.php ]; then
        CONTROL_PANEL_NAME="cwp"
    elif [ -f /usr/local/vesta/bin/v-list-sys-vesta-updates ]; then
        CONTROL_PANEL_NAME="vestacp"
    elif [ -f /usr/local/ispconfig/server/lib/config.inc.php ]; then
        CONTROL_PANEL_NAME="ispconfig"
    elif [ -d /usr/local/CyberCP ]; then
        CONTROL_PANEL_NAME="cyberpanel"
    elif [ -d /usr/libexec/webmin ]; then
        CONTROL_PANEL_NAME="webmin"
    elif [ -d /opt/bitnami ]; then
        CONTROL_PANEL_NAME="bitnami"
    elif [ -d /etc/pve ]; then
        CONTROL_PANEL_NAME="proxmox"
    elif [ -d /usr/local/solusvm ]; then
        CONTROL_PANEL_NAME="solusvm"
    elif [ -d /usr/local/virtualizor ]; then
        CONTROL_PANEL_NAME="virtualizor"
    elif [ -d /opt/zimbra ]; then
        CONTROL_PANEL_NAME="zimbra"
    # === AMP Game Server Control Panel (no version) ===
    elif [ -f /etc/ampinstmgr.conf ] && [ -d /home/amp/.ampdata ]; then
        CONTROL_PANEL_NAME="AMP - Game Server Control Panel"
    elif [ -d /www/server/panel ]; then
        CONTROL_PANEL_NAME="aapanel"
    elif [ -d /usr/local/hestia ] || [ -d /usr/local/vesta ]; then
        CONTROL_PANEL_NAME="hestia"
    elif [ -d /usr/local/webuzo ] || [ -d /usr/local/ampps ]; then
        CONTROL_PANEL_NAME="webuzo"
    elif [ -d /var/lib/ajenti ] || [ -d /etc/ajenti ]; then
        CONTROL_PANEL_NAME="ajenti"
    elif [ -d /home/interworx ] || [ -d /usr/local/interworx ]; then
        CONTROL_PANEL_NAME="interworx"
    elif [ -d /usr/share/webmin/virtual-server ]; then
        CONTROL_PANEL_NAME="virtualmin"
    elif [ -d /usr/local/mgr5 ]; then
        CONTROL_PANEL_NAME="ispmanager"
    elif [ -d /var/www/froxlor ] || [ -d /etc/froxlor ]; then
        CONTROL_PANEL_NAME="froxlor"
    elif [ -d /opt/RunCloud/rc-agent ]; then
        CONTROL_PANEL_NAME="runcloud"
    elif [ -d /usr/local/apnscp ]; then
        CONTROL_PANEL_NAME="apnscp"
    elif [ -d /var/local/enhance ]; then
        CONTROL_PANEL_NAME="enhance"
    elif [ -d /var/aegir ]; then
        CONTROL_PANEL_NAME="aegir"
    fi
}

# Function to detect if the system is a virtual machine
detect_vm() {
    if command -v hostnamectl >/dev/null 2>&1 && hostnamectl | grep -iq "virtualization"; then
        VM_STATUS="Virtual Machine"
    else
        VM_STATUS="Physical Machine"
    fi
}

# Function to check if OS is EOL with Ubuntu and Amazon Linux special handling
check_eol_status() {
    EOL_STATUS="Supported"
    OS_NAME_LOWER=$(echo "$OS_NAME" | tr '[:upper:]' '[:lower:]')
    
    # Special handling for Ubuntu
    if [[ "$OS_NAME_LOWER" == "ubuntu" ]]; then
        for eol_version in "${UBUNTU_EOL_VERSIONS[@]}"; do
            if [[ "$OS_VERSION" == "$eol_version" ]]; then
                EOL_STATUS="End of Life"
                break
            fi
        done
    # Special handling for Amazon Linux
    elif [[ "$OS_NAME_LOWER" == "amazon_linux" ]]; then
        for eol_version in "${AMAZON_LINUX_EOL_VERSIONS[@]}"; do
            if [[ "$OS_VERSION" == "$eol_version" ]]; then
                EOL_STATUS="End of Life"
                break
            fi
        done
        if [[ "$OS_VERSION" == "2" ]]; then
            EOL_STATUS="Supported"
        fi
    # Handle other OS versions
    elif [[ -n "${EOL_VERSIONS[$OS_NAME_LOWER]}" ]]; then
        OS_MAJOR_VERSION=$(echo "$OS_VERSION" | cut -d '.' -f 1)
        for eol_version in ${EOL_VERSIONS[$OS_NAME_LOWER]}; do
            if [[ "$OS_MAJOR_VERSION" == "$eol_version" ]]; then
                EOL_STATUS="End of Life"
                break
            fi
        done
    fi
}

# Function to check firewall services
check_firewalls() {
    local active_services=()
    local inactive_services=()
    local firewalls=("iptables" "firewalld" "csf" "apf" "bitninja" "ufw" "imunify360" "psa-firewall" "cphulk" "fail2ban")

    for fw in "${firewalls[@]}"; do
        case $fw in
            "iptables")
                if iptables -nL &>/dev/null; then active_services+=("iptables")
                elif command -v iptables &>/dev/null; then inactive_services+=("iptables"); fi ;;
            "firewalld")
                if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet firewalld 2>/dev/null; then active_services+=("firewalld")
                elif command -v systemctl >/dev/null 2>&1 && systemctl list-unit-files | grep -q firewalld; then inactive_services+=("firewalld"); fi ;;
            "csf")
                if csf -l &>/dev/null; then active_services+=("CSF")
                elif command -v csf &>/dev/null; then inactive_services+=("CSF"); fi ;;
            "apf")
                if apf -s &>/dev/null; then active_services+=("APF")
                elif command -v apf &>/dev/null; then inactive_services+=("APF"); fi ;;
            "bitninja")
                if command -v bitninjacli &>/dev/null && bitninjacli --module=System --status | grep -q "running"; then active_services+=("BitNinja")
                elif command -v bitninjacli &>/dev/null; then inactive_services+=("BitNinja"); fi ;;
            "ufw")
                if command -v ufw &>/dev/null && ufw status | grep -q "Status: active"; then active_services+=("UFW")
                elif command -v ufw &>/dev/null; then inactive_services+=("UFW"); fi ;;
            "imunify360")
                if command -v imunify360-agent &>/dev/null && imunify360-agent ip-list local list --limit 100 &>/dev/null; then active_services+=("Imunify360")
                elif command -v imunify360-agent &>/dev/null; then inactive_services+=("Imunify360"); fi ;;
            "psa-firewall")
                if [ "$CONTROL_PANEL_NAME" = "plesk" ]; then
                    PLESK_FW_DB_STATUS=$(plesk db "SELECT status FROM Modules WHERE name='firewall'" 2>/dev/null | awk 'NR==4 {print $2}')
                    if [ "$PLESK_FW_DB_STATUS" = "true" ] && /usr/local/psa/bin/modules/firewall/settings --is-enabled >/dev/null 2>&1; then
                        active_services+=("Plesk_Firewall")
                    elif [ "$PLESK_FW_DB_STATUS" = "true" ]; then
                        inactive_services+=("Plesk_Firewall")
                    fi
                fi ;;
            "cphulk")
                if ps aux | grep -i cphulk | grep -vq grep; then active_services+=("cPHulk")
                elif [[ -f /usr/local/cpanel/scripts/cphulkdwhitelist ]]; then inactive_services+=("cPHulk"); fi ;;
            "fail2ban")
                if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet fail2ban 2>/dev/null; then active_services+=("Fail2Ban")
                elif command -v systemctl >/dev/null 2>&1 && systemctl list-unit-files | grep -q fail2ban; then inactive_services+=("Fail2Ban"); fi ;;
        esac
    done

    ACTIVE_FIREWALLS="${active_services[*]:-None}"
    INACTIVE_FIREWALLS="${inactive_services[*]:-None}"
}

# Get IP address with Akamai fallback
get_ip_address() {
    if [ ! -f /tmp/main_ip.txt ]; then
        wget -q -O /tmp/main_ip.txt http://whatismyip.akamai.com
    fi
    MAIN_IP=$(cat /tmp/main_ip.txt 2>/dev/null || hostname -I | awk '{print $1}')
}

# Main Script Execution
echo "Collecting system information..."
collect_os_cp_details

echo "Detecting system type..."
detect_vm

echo "Checking EOL status..."
check_eol_status

echo "Scanning firewalls..."
check_firewalls

echo "Getting IP address..."
get_ip_address

# Display Results
echo -e "\nSystem Information:"
echo "-------------------"
echo "Hostname         : $HOSTNAME"
echo "Main IP         : $MAIN_IP"
echo "Operating System : $OS_NAME"
echo "OS Version      : $OS_VERSION"
echo "EOL Status      : $EOL_STATUS"
echo "System Type     : $VM_STATUS"
echo "Control Panel   : ${CONTROL_PANEL_NAME:-None} ${CONTROL_PANEL_VERSION:-}"
echo "Kernel Version  : $(uname -r)"
echo -e "\nFirewall Status:"
echo "---------------"
echo "Active Firewalls   : $ACTIVE_FIREWALLS"
echo "Inactive Firewalls : $INACTIVE_FIREWALLS"

echo -e "\nSystem information check completed!"
