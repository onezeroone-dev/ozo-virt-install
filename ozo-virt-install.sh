#!/bin/bash
# Script Name: ozo-virt-install.sh
# Version    : 1.1.0
# Description: This script assists with virtual server deployment using virt-install to define and start a guest (domain) on a Linux KVM host.
# Usage      : /usr/sbin/ozo-virt-install.sh /path/to/guest.conf
# Author     : Andy Lievertz <alievertz@onezeroone.dev>
# Link       : https://github.com/onezeroone-dev/ozo-virt-install/blob/main/README.md
# Copyright  : Copyright (C) 2023-2026 Andy Lievertz
# License    : GNU General Public License, version 2 only (GPL-2.0-only). This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the LICENSE file or https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
# SPDX-License-Identifier: GPL-2.0-only

# Treat unset variables as errors and fail a pipeline if any part fails; errors are handled explicitly (set -e is not used) so that the validation can report every problem in one run
set -uo pipefail

# FUNCTIONS
function ozo-log {
    # Function   : ozo-log
    # Description: Logs output to the system log and to standard error.
    # Arguments  :
    #   LEVEL    : The log level. Allowed values are "err", "info", or "warning". Defaults to "info".
    #   MESSAGE  : The message to log.

    # Set the level, defaulting to "info"
    local LOGLEVEL="${LEVEL:-info}"
    # Determine if MESSAGE is not null
    if [[ -n "${MESSAGE:-}" ]]
    then
        # Message is not null; log the MESSAGE with LEVEL and show it to the operator
        logger -p "local0.${LOGLEVEL}" -t "ozo-virt-install" -- "${MESSAGE}"
        printf '%s: %s\n' "${LOGLEVEL}" "${MESSAGE}" >&2
    fi
}

function ozo-virt-install-is-ipv4 {
    # Function   : ozo-virt-install-is-ipv4
    # Description: Returns 0 (TRUE) if the argument is a dotted-quad IPv4 address and 1 (FALSE) if not.
    # Control variables
    local OCTET
    local -a OCTETS
    # Return false unless the address is four dotted numbers
    [[ "${1}" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || return 1
    # Split the address into octets
    IFS='.' read -r -a OCTETS <<< "${1}"
    # Iterate over the octets; return false if any is over 255
    for OCTET in "${OCTETS[@]}"
    do
        (( 10#${OCTET} <= 255 )) || return 1
    done
    # Return
    return 0
}

# Tell ShellCheck that the VM_* and OS_* settings are assigned by the sourced configuration file
# shellcheck disable=SC2153
function ozo-virt-install-validate-values {
    # Function   : ozo-virt-install-validate-values
    # Description: Checks the user-defined values against strict patterns, so that no value can add arguments to the installer's kernel command line or sub-options to a virt-install option. Returns 0 (TRUE) if all values are valid and 1 (FALSE) if any is not.

    # Control variables
    local RETURN=0
    local HOSTPART='[A-Za-z0-9]([A-Za-z0-9_-]*[A-Za-z0-9])?'
    # Determine if VM_HOSTNAME is not a valid host name; this value and the next ones go on the installer's kernel command line or into a comma-separated virt-install option
    if [[ ! "${VM_HOSTNAME}" =~ ^${HOSTPART}(\.${HOSTPART})*$ ]] || (( ${#VM_HOSTNAME} > 253 ))
    then
        # VM_HOSTNAME is not valid; log
        LEVEL="err" MESSAGE="VM_HOSTNAME '${VM_HOSTNAME}' is not a valid host name." ozo-log
        RETURN=1
    fi
    # Determine if VM_IP is not a valid IPv4 address
    if ! ozo-virt-install-is-ipv4 "${VM_IP}"
    then
        # VM_IP is not valid; log
        LEVEL="err" MESSAGE="VM_IP '${VM_IP}' is not a valid IPv4 address." ozo-log
        RETURN=1
    fi
    # Determine if VM_GATEWAY is not a valid IPv4 address
    if ! ozo-virt-install-is-ipv4 "${VM_GATEWAY}"
    then
        # VM_GATEWAY is not valid; log
        LEVEL="err" MESSAGE="VM_GATEWAY '${VM_GATEWAY}' is not a valid IPv4 address." ozo-log
        RETURN=1
    fi
    # Determine if VM_NETMASK is neither a netmask nor a prefix length
    if ! ozo-virt-install-is-ipv4 "${VM_NETMASK}" && [[ ! "${VM_NETMASK}" =~ ^([0-9]|[12][0-9]|3[0-2])$ ]]
    then
        # VM_NETMASK is not valid; log
        LEVEL="err" MESSAGE="VM_NETMASK '${VM_NETMASK}' is not a valid netmask or prefix length." ozo-log
        RETURN=1
    fi
    # Determine if VM_NAMESERVER is neither an IPv4 nor an IPv6 address
    if ! ozo-virt-install-is-ipv4 "${VM_NAMESERVER}" && [[ ! "${VM_NAMESERVER}" =~ ^[0-9A-Fa-f:]*:[0-9A-Fa-f:]*:[0-9A-Fa-f:]*$ ]]
    then
        # VM_NAMESERVER is not valid; log
        LEVEL="err" MESSAGE="VM_NAMESERVER '${VM_NAMESERVER}' is not a valid IPv4 or IPv6 address." ozo-log
        RETURN=1
    fi
    # Determine if VM_NETDEV is not a valid interface name
    if [[ ! "${VM_NETDEV}" =~ ^[A-Za-z0-9_.-]{1,15}$ ]]
    then
        # VM_NETDEV is not valid; log
        LEVEL="err" MESSAGE="VM_NETDEV '${VM_NETDEV}' is not a valid interface name." ozo-log
        RETURN=1
    fi
    # Determine if OS_KICKSTART contains spaces
    if [[ "${OS_KICKSTART}" =~ [[:space:]] ]]
    then
        # OS_KICKSTART contains spaces; log
        LEVEL="err" MESSAGE="OS_KICKSTART '${OS_KICKSTART}' must not contain spaces." ozo-log
        RETURN=1
    fi
    # Determine if VM_MAC is set and is not a valid MAC address
    if [[ -n "${VM_MAC:-}" && ! "${VM_MAC}" =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]
    then
        # VM_MAC is not valid; log
        LEVEL="err" MESSAGE="VM_MAC '${VM_MAC}' is not a valid MAC address." ozo-log
        RETURN=1
    fi
    # Determine if VM_MEMORY is not a number of MiB; this value and the next ones each become a single virt-install argument
    if [[ ! "${VM_MEMORY}" =~ ^[1-9][0-9]*(,[^[:space:]]*)?$ ]]
    then
        # VM_MEMORY is not valid; log
        LEVEL="err" MESSAGE="VM_MEMORY '${VM_MEMORY}' must be a number of MiB." ozo-log
        RETURN=1
    fi
    # Determine if VM_CPUS is not a number of virtual CPUs
    if [[ ! "${VM_CPUS}" =~ ^[1-9][0-9]*(,[^[:space:]]*)?$ ]]
    then
        # VM_CPUS is not valid; log
        LEVEL="err" MESSAGE="VM_CPUS '${VM_CPUS}' must be a number of virtual CPUs." ozo-log
        RETURN=1
    fi
    # Control variable
    local VARNAME
    # Iterate over the values that must not contain commas or spaces
    for VARNAME in KVM_NETWORK KVM_NETDEV_MODEL VM_DISK
    do
        # Determine if the value contains a comma or a space
        if [[ "${!VARNAME}" =~ [,[:space:]] ]]
        then
            # Value contains a comma or a space; log
            LEVEL="err" MESSAGE="${VARNAME} '${!VARNAME}' must not contain commas or spaces." ozo-log
            RETURN=1
        fi
    done
    # Iterate over the values that must not contain spaces
    for VARNAME in OS_LOCATION VM_CPU VM_OSINFO
    do
        # Determine if the value contains a space
        if [[ "${!VARNAME:-}" =~ [[:space:]] ]]
        then
            # Value contains a space; log
            LEVEL="err" MESSAGE="${VARNAME} '${!VARNAME}' must not contain spaces." ozo-log
            RETURN=1
        fi
    done
    # Iterate over the installer and kickstart locations; warn, but don't refuse, when either would be fetched without encryption
    for VARNAME in OS_LOCATION OS_KICKSTART
    do
        # Determine if the location uses plain HTTP, FTP or NFS
        if [[ "${!VARNAME}" =~ ^(http|ftp|nfs): ]]
        then
            # Location is not encrypted; log a warning
            LEVEL="warning" MESSAGE="${VARNAME} uses plain HTTP, FTP or NFS (${!VARNAME}); anyone on the network path could alter what the guest installs. Use https:// where the server offers it." ozo-log
        fi
    done
    # Return
    return ${RETURN}
}

function ozo-virt-install-is-block-device {
    # Function   : ozo-virt-install-is-block-device
    # Description: Returns 0 (TRUE) if the argument is a block device and 1 (FALSE) if not. It is a function of its own so that the unit tests can replace it and run without a real device.

    # Return 0 if the argument is a block device and 1 if not
    [[ -b "${1}" ]]
}

function ozo-virt-install-check-configuration-file {
    # Function   : ozo-virt-install-check-configuration-file
    # Description: Checks that the configuration file (which is run as root when it is sourced) is owned by root and not writable by group or others. Returns 0 (TRUE) if it is safe and 1 (FALSE) if it is not, or if its owner and mode can't be read.
    # Control variables
    local OWNER MODE RETURN=0
    # Determine if the owner and mode can't be read
    if ! read -r OWNER MODE < <(stat -L -c '%u %a' "${CONFIGURATION}")
    then
        # Owner and mode can't be read; log and return
        LEVEL="err" MESSAGE="Could not read the owner and mode of ${CONFIGURATION}; refusing to use it." ozo-log
        return 1
    fi
    # Determine if the owner is not root
    if [[ "${OWNER}" != "0" ]]
    then
        # Owner is not root; log
        LEVEL="err" MESSAGE="Configuration file ${CONFIGURATION} is not owned by root; it is run as root, so refusing to use it. Use chown root: ${CONFIGURATION}." ozo-log
        RETURN=1
    fi
    # Determine if group or others can write to the file
    if (( (8#${MODE} & 8#022) != 0 ))
    then
        # File is writable by group or others; log
        LEVEL="err" MESSAGE="Configuration file ${CONFIGURATION} is writable by group or others; it is run as root, so refusing to use it. Use chmod go-w ${CONFIGURATION}." ozo-log
        RETURN=1
    fi
    # Return
    return "${RETURN}"
}

function ozo-virt-install-check-libvirt {
    # Function   : ozo-virt-install-check-libvirt
    # Description: Makes sure the libvirt daemon answers. EL9 and later use the modular daemons (virtqemud, virtnetworkd, virtstoraged and their sockets), where libvirtd.service is normally inactive, and starting it would stop virtqemud; so libvirtd is only started when libvirt doesn't answer and the host uses the monolithic daemon, and on a modular host the sockets of the daemons virt-install uses are started instead. Returns 0 (TRUE) if libvirt answers and 1 (FALSE) if it does not.

    # Control variables
    local UNIT
    local -a UNITS
    # Determine if libvirt answers already (directly or through socket activation)
    if virsh version > /dev/null 2>&1
    then
        # Libvirt answers; return
        return 0
    fi
    # Set the units to start: the modular daemons' sockets on a modular host, libvirtd otherwise
    UNITS=("libvirtd")
    # Determine if this is a modular host: virtqemud.socket exists and libvirtd.service is not enabled
    if systemctl cat virtqemud.socket > /dev/null 2>&1 && ! systemctl is-enabled --quiet libvirtd.service
    then
        # Host is modular; start virtqemud.socket for the guest
        UNITS=("virtqemud.socket")
        # Iterate over the sockets of the daemons virt-install also uses: virtnetworkd for the libvirt network and virtstoraged for the disk
        for UNIT in virtnetworkd.socket virtstoraged.socket
        do
            # Determine if the socket is installed
            if systemctl cat "${UNIT}" > /dev/null 2>&1
            then
                # Socket is installed; add it to the units to start
                UNITS+=("${UNIT}")
            fi
        done
    fi
    # Log the attempt
    LEVEL="warning" MESSAGE="libvirt is not answering; attempting to start ${UNITS[*]}." ozo-log
    # Determine if attempting to start the units fails
    if ! systemctl start --quiet "${UNITS[@]}"
    then
        # Attempting to start the units fails; log and return
        LEVEL="err" MESSAGE="Unable to start ${UNITS[*]}." ozo-log
        return 1
    fi
    # Determine if libvirt still does not answer
    if ! virsh version > /dev/null 2>&1
    then
        # Libvirt still does not answer; log and return
        LEVEL="err" MESSAGE="Started ${UNITS[*]}, but libvirt still does not answer." ozo-log
        return 1
    fi
    # Return
    return 0
}

function ozo-virt-install-list-guests {
    # Function   : ozo-virt-install-list-guests
    # Description: Prints the names of all guests (running or not), one per line. Returns 1 (FALSE) if libvirt can't list them.
    # Control variable
    local LIST
    # List the guests; return 1 if libvirt can't
    LIST="$(virsh list --all --name)" || return 1
    # Print the names without blank lines
    printf '%s\n' "${LIST}" | sed '/^[[:space:]]*$/d'
}

function ozo-virt-install-guest-exists {
    # Function   : ozo-virt-install-guest-exists
    # Description: Returns 0 (TRUE) if a guest named VM_HOSTNAME exists, 1 (FALSE) if it does not, and 2 if libvirt can't tell.
    # Control variable
    local LIST
    # List the guests; return 2 if libvirt can't
    LIST="$(ozo-virt-install-list-guests)" || return 2
    # Determine if VM_HOSTNAME is in the list
    if printf '%s\n' "${LIST}" | grep -qxF -- "${VM_HOSTNAME}"
    then
        # Guest exists; return
        return 0
    fi
    # Guest does not exist; return
    return 1
}

function ozo-virt-install-check-disk {
    # Function   : ozo-virt-install-check-disk
    # Description: Refuses a VM_DISK that is in use: mounted or used as swap (itself or a partition), held by another device (LVM, dm-crypt, RAID or multipath on top), an LVM physical volume or RAID member, or a disk of another guest. Returns 0 (TRUE) if the disk is free and 1 (FALSE) if not.

    # Control variables
    local RETURN=0 DEVICE LINES GUEST SOURCE
    # Resolve VM_DISK to its device
    DEVICE="$(readlink -f -- "${VM_DISK}")"
    # Determine if lsblk can't list the mount points of the device and its partitions
    if ! LINES="$(lsblk -nr -o MOUNTPOINT -- "${DEVICE}")"
    then
        # Device can't be inspected; log and return
        LEVEL="err" MESSAGE="Unable to inspect VM disk device ${VM_DISK} with lsblk." ozo-log
        return 1
    fi
    # Determine if the device or one of its partitions is mounted or used as swap
    if [[ -n "${LINES//[[:space:]]/}" ]]
    then
        # Device is in use; log
        LEVEL="err" MESSAGE="VM disk device ${VM_DISK} (or a partition of it) is mounted or used as swap." ozo-log
        RETURN=1
    fi
    # Determine if lsblk can't list the types of the device and the devices below it
    if ! LINES="$(lsblk -nr -o TYPE -- "${DEVICE}")"
    then
        # Device can't be inspected; log and return
        LEVEL="err" MESSAGE="Unable to inspect VM disk device ${VM_DISK} with lsblk." ozo-log
        return 1
    fi
    # Determine if anything other than a plain partition is below the device; such a holder is using it
    if printf '%s\n' "${LINES}" | sed '1d' | grep -qvxE 'part|[[:space:]]*'
    then
        # Device is held by another device; log
        LEVEL="err" MESSAGE="VM disk device ${VM_DISK} is in use by another device (LVM, dm-crypt, RAID or multipath)." ozo-log
        RETURN=1
    fi
    # Determine if lsblk can't read the device's own signature
    if ! LINES="$(lsblk -nd -o FSTYPE -- "${DEVICE}")"
    then
        # Device can't be inspected; log and return
        LEVEL="err" MESSAGE="Unable to inspect VM disk device ${VM_DISK} with lsblk." ozo-log
        return 1
    fi
    # Determine if the device carries an LVM or RAID signature
    if [[ "${LINES}" =~ (LVM2_member|linux_raid_member) ]]
    then
        # Device is an LVM or RAID member; log
        LEVEL="err" MESSAGE="VM disk device ${VM_DISK} is a ${BASH_REMATCH[1]} (part of an LVM volume group or RAID array)." ozo-log
        RETURN=1
    fi
    # Determine if the guests can't be listed
    if ! LINES="$(ozo-virt-install-list-guests)"
    then
        # Guests can't be listed; log and return
        LEVEL="err" MESSAGE="Unable to list the existing guests." ozo-log
        return 1
    fi
    # Iterate over the guests to find any that uses the device
    while read -r GUEST
    do
        # Skip blank names
        [[ -n "${GUEST}" ]] || continue
        # Iterate over the guest's disk sources
        while read -r SOURCE
        do
            # Determine if the source is this device
            if [[ "${SOURCE}" == /* && "$(readlink -f -- "${SOURCE}")" == "${DEVICE}" ]]
            then
                # Device is used by this guest; log
                LEVEL="err" MESSAGE="VM disk device ${VM_DISK} is used by guest ${GUEST}." ozo-log
                RETURN=1
            fi
        done < <(virsh domblklist --details "${GUEST}" 2> /dev/null | awk 'NR > 2 { print $4 }')
    done <<< "${LINES}"
    # Return
    return ${RETURN}
}

function ozo-virt-install-validate-configuration {
    # Function   : ozo-virt-install-validate-configuration
    # Description: Performs a series of checks against the script configuration. Returns 0 (TRUE) if all checks pass and 1 (FALSE) if any check fails.

    # Control variable
    local RETURN=0
    # Determine if we are not root
    if [[ "$(id -u)" != "0" ]]
    then
        # We are not root; log
        LEVEL="err" MESSAGE="Please run this script as root." ozo-log
        RETURN=1
    fi
    # Determine if a configuration has been provided
    if [[ -n "${CONFIGURATION}" ]]
    then
        # Configuration provided; determine if it exists and is readable
        if [[ -f "${CONFIGURATION}" && -r "${CONFIGURATION}" ]]
        then
            # Configuration exists; determine if its ownership or mode is unsafe
            if ! ozo-virt-install-check-configuration-file
            then
                # Ownership or mode is unsafe; return without running it
                return 1
            fi
            # Ownership and mode are safe; source it without set -u, so that a configuration written for earlier versions keeps working
            set +u
            # shellcheck source=/dev/null
            source "${CONFIGURATION}"
            set -u
            # Control variables
            local USERDEFVAR MISSING=0
            # Iterate over the required user-defined variables
            for USERDEFVAR in OS_LOCATION OS_KICKSTART KVM_NETWORK KVM_NETDEV_MODEL VM_HOSTNAME VM_MEMORY VM_CPUS VM_DISK VM_IP VM_GATEWAY VM_NETMASK VM_NAMESERVER VM_NETDEV
            do
                # Determine if the variable is not set
                if [[ -z "${!USERDEFVAR:-}" ]]
                then
                    # Variable is not set; log
                    LEVEL="err" MESSAGE="User-defined variable ${USERDEFVAR} is not set." ozo-log
                    RETURN=1
                    MISSING=1
                fi
            done
            # Determine if the values are well formed (only when all are present)
            if [[ "${MISSING}" == 0 ]] && ! ozo-virt-install-validate-values
            then
                # Values are not well formed; set return
                RETURN=1
            fi
            # Determine if the VM_DISK variable is defined
            if [[ -n "${VM_DISK:-}" ]]
            then
                # Variable is defined; determine if the device exists
                if ! ozo-virt-install-is-block-device "${VM_DISK}"
                then
                    # Device does not exist; log
                    LEVEL="err" MESSAGE="VM disk device ${VM_DISK} does not exist." ozo-log
                    RETURN=1
                fi
            fi
            # Set default value for MAC_OPTION
            MAC_OPTION=""
            # Determine if VM_MAC is not null
            if [[ -n "${VM_MAC:-}" ]]
            then
                # VM_MAC is not null; set MAC_OPTION
                MAC_OPTION=",mac=${VM_MAC}"
            fi
            # Control variables
            local BINARY MISSINGBINARY=0
            # Iterate over the required binaries
            for BINARY in virsh virt-install systemctl lsblk logger
            do
                # Determine if the required binary is not present
                if ! command -v "${BINARY}" > /dev/null 2>&1
                then
                    # Required binary is not present; log
                    LEVEL="err" MESSAGE="Missing ${BINARY} binary." ozo-log
                    RETURN=1
                    MISSINGBINARY=1
                fi
            done
            # Determine if everything so far is valid and every binary is present
            if [[ "${RETURN}" == 0 && "${MISSINGBINARY}" == 0 ]]
            then
                # Everything is valid; determine if libvirt does not answer, starting it if needed
                if ! ozo-virt-install-check-libvirt
                then
                    # Libvirt does not answer; set return
                    RETURN=1
                else
                    # Libvirt answers; determine if a guest named VM_HOSTNAME exists
                    ozo-virt-install-guest-exists
                    # Switch on the result to refuse an existing name or an unreadable guest list
                    case $? in
                        0)
                            # Result 0 is an existing guest; log
                            LEVEL="err" MESSAGE="A guest named ${VM_HOSTNAME} already exists; refusing to install over it. Choose another VM_HOSTNAME, or remove the existing guest first." ozo-log
                            RETURN=1
                            ;;
                        2)
                            # Result 2 is an unreadable guest list; log
                            LEVEL="err" MESSAGE="Unable to list the existing guests, so cannot check that ${VM_HOSTNAME} is unused." ozo-log
                            RETURN=1
                            ;;
                    esac
                    # Determine if everything is still valid and the disk is in use
                    if [[ "${RETURN}" == 0 ]] && ! ozo-virt-install-check-disk
                    then
                        # Disk is in use; set return
                        RETURN=1
                    fi
                fi
            fi
        else
            # Configuration file does not exist; log
            LEVEL="err" MESSAGE="Cannot find/read configuration file ${CONFIGURATION}." ozo-log
            RETURN=1
        fi
    else
        # Configuration file is not specified; log
        LEVEL="err" MESSAGE="Please specify a configuration file e.g., ${0} /path/to/guest.conf" ozo-log
        RETURN=1
    fi
    # Return
    return ${RETURN}
}

function ozo-virt-install {
    # Function   : ozo-virt-install
    # Description: Performs the virt-install for a given configuration. Returns 0 (TRUE) if the virt-install succeeds and 1 (FALSE) if it fails.

    # Control variables
    local RETURN=0 ERRFILE LINE
    local -a ARGS
    # Determine if the configuration validates
    if ozo-virt-install-validate-configuration
    then
        # Configuration validates; log
        LEVEL="info" MESSAGE="Configuration validates. Attempting to virt-install ${VM_HOSTNAME}." ozo-log
        # Build the virt-install arguments, one array element per argument
        ARGS=(
            --name "${VM_HOSTNAME}"
            --memory "${VM_MEMORY}"
            --vcpus "${VM_CPUS}"
            --location "${OS_LOCATION}"
            --disk "path=${VM_DISK}"
            --network "network=${KVM_NETWORK},model=${KVM_NETDEV_MODEL}${MAC_OPTION}"
            --noautoconsole
            --extra-args "inst.ks=${OS_KICKSTART} inst.text console=ttyS0,115200n8 ip=${VM_IP}::${VM_GATEWAY}:${VM_NETMASK}:${VM_HOSTNAME}:${VM_NETDEV}:none nameserver=${VM_NAMESERVER}"
            --graphics none
            --boot menu=on
        )
        # Determine if an optional CPU model is set (for example host-passthrough,disable=tsc-deadline for nested KVM)
        if [[ -n "${VM_CPU:-}" ]]
        then
            ARGS+=(--cpu "${VM_CPU}")
        fi
        # Determine if an optional OS name is set (virt-install 4 and later refuse to run when they can't detect the OS)
        if [[ -n "${VM_OSINFO:-}" ]]
        then
            ARGS+=(--osinfo "${VM_OSINFO}")
        fi
        # Keep virt-install's errors so they can be logged as well as shown
        ERRFILE="$(mktemp)" || ERRFILE="/dev/null"
        # Determine if virt-install is successful
        if virt-install "${ARGS[@]}" 2> "${ERRFILE}"
        then
            # virt-install succeeded; show its messages and log
            cat "${ERRFILE}" >&2
            LEVEL="info" MESSAGE="Successfully virt-installed ${VM_HOSTNAME}." ozo-log
            # Determine if autostart is set for VM
            if virsh autostart "${VM_HOSTNAME}"
            then
                # Autostart is set for VM; log
                LEVEL="info" MESSAGE="Set guest ${VM_HOSTNAME} autostart = TRUE." ozo-log
            else
                # Autostart is not set for VM; log
                LEVEL="err" MESSAGE="Unable to set guest ${VM_HOSTNAME} autostart = TRUE." ozo-log
                RETURN=1
            fi
            # List all VMs
            virsh list --all
            # Display a helpful message
            echo "To interact with your new VM, execute \"virsh console ${VM_HOSTNAME}\""
        else
            # virt-install failed; log its error output
            LEVEL="err" MESSAGE="Error performing virt-install." ozo-log
            # Iterate over the error lines and log each one that isn't blank
            while IFS= read -r LINE
            do
                [[ -n "${LINE//[[:space:]]/}" ]] && LEVEL="err" MESSAGE="virt-install: ${LINE}" ozo-log
            done < "${ERRFILE}"
            RETURN=1
            # Clean up the failed VM, but only if this run defined it (the name was checked as unused before virt-install ran)
            if ozo-virt-install-guest-exists
            then
                # Guest exists; log, stop it and determine if undefining it fails
                LEVEL="warning" MESSAGE="Removing the partly created guest ${VM_HOSTNAME}." ozo-log
                virsh destroy "${VM_HOSTNAME}" > /dev/null 2>&1
                if ! virsh undefine --nvram "${VM_HOSTNAME}"
                then
                    # Undefine failed; log
                    LEVEL="err" MESSAGE="Unable to undefine the partly created guest ${VM_HOSTNAME}; remove it with virsh undefine." ozo-log
                fi
            fi
        fi
        # Remove the error file
        [[ "${ERRFILE}" == "/dev/null" ]] || rm -f -- "${ERRFILE}"
    else
        # Configuration does not validate
        LEVEL="err" MESSAGE="Error validating configuration." ozo-log
        RETURN=1
    fi
    # Return
    return ${RETURN}
}

function ozo-virt-install-main {
    # Function   : ozo-virt-install-main
    # Description: Runs the script. Returns 0 on success and 1 on any failure.
    # Control variable
    local EXIT=0
    # Set variables
    CONFIGURATION="${1:-}"
    # Log a process start message
    LEVEL="info" MESSAGE="OZO Virt-Install starting process." ozo-log
    # Determine if ozo-virt-install is successful
    if ozo-virt-install
    then
        # ozo-virt-install was successful
        LEVEL="info" MESSAGE="OZO Virt-Install finished with success." ozo-log
    else
        # ozo-virt-install failed
        LEVEL="err" MESSAGE="OZO Virt-Install finished with errors." ozo-log
        EXIT=1
    fi
    # Log a process complete message
    LEVEL="info" MESSAGE="OZO Virt-Install process complete." ozo-log
    # Return
    return ${EXIT}
}

# MAIN
# Run only when executed, not when sourced (the tests source the functions)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]
then
    ozo-virt-install-main "$@"
    exit $?
fi
