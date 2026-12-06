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

# Treat unset variables as errors and let a failure anywhere in a pipeline fail
# the pipeline. Errors are handled explicitly (set -e is not used) so that the
# validation can report every problem in one run.
set -uo pipefail

# FUNCTIONS
function ozo-log {
    # Function   : ozo-log
    # Description: Logs output to the system log and to standard error
    # Arguments  :
    #   LEVEL    : The log level. Allowed values are "err", "info", or "warning". Defaults to "info".
    #   MESSAGE  : The message to log.

    local LOGLEVEL="${LEVEL:-info}"
    # Determine if MESSAGE is not null
    if [[ -n "${MESSAGE:-}" ]]
    then
        # Message is not null; log the MESSAGE with LEVEL and show it to the operator
        logger -p "local0.${LOGLEVEL}" -t "OZO Virt-Install" -- "${MESSAGE}"
        printf '%s: %s\n' "${LOGLEVEL}" "${MESSAGE}" >&2
    fi
}

function ozo-virt-install-is-ipv4 {
    # Function   : ozo-virt-install-is-ipv4
    # Description: Returns 0 (TRUE) if the argument is a dotted-quad IPv4 address and 1 (FALSE) if not.
    local OCTET
    local -a OCTETS
    [[ "${1}" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || return 1
    IFS='.' read -r -a OCTETS <<< "${1}"
    for OCTET in "${OCTETS[@]}"
    do
        (( 10#${OCTET} <= 255 )) || return 1
    done
    return 0
}

# The VM_* and OS_* settings are assigned by the sourced configuration file.
# shellcheck disable=SC2153
function ozo-virt-install-validate-values {
    # Function   : ozo-virt-install-validate-values
    # Description: Checks the user-defined values against strict patterns, so that no value can add arguments to the installer's
    #              kernel command line or sub-options to a virt-install option. Returns 0 (TRUE) if all values are valid and 1
    #              (FALSE) if any is not.

    local RETURN=0
    local HOSTPART='[A-Za-z0-9]([A-Za-z0-9_-]*[A-Za-z0-9])?'
    # Values that go on the installer's kernel command line or into a comma-separated virt-install option
    if [[ ! "${VM_HOSTNAME}" =~ ^${HOSTPART}(\.${HOSTPART})*$ ]] || (( ${#VM_HOSTNAME} > 253 ))
    then
        LEVEL="err" MESSAGE="VM_HOSTNAME '${VM_HOSTNAME}' is not a valid host name." ozo-log
        RETURN=1
    fi
    if ! ozo-virt-install-is-ipv4 "${VM_IP}"
    then
        LEVEL="err" MESSAGE="VM_IP '${VM_IP}' is not a valid IPv4 address." ozo-log
        RETURN=1
    fi
    if ! ozo-virt-install-is-ipv4 "${VM_GATEWAY}"
    then
        LEVEL="err" MESSAGE="VM_GATEWAY '${VM_GATEWAY}' is not a valid IPv4 address." ozo-log
        RETURN=1
    fi
    if ! ozo-virt-install-is-ipv4 "${VM_NETMASK}" && [[ ! "${VM_NETMASK}" =~ ^([0-9]|[12][0-9]|3[0-2])$ ]]
    then
        LEVEL="err" MESSAGE="VM_NETMASK '${VM_NETMASK}' is not a valid netmask or prefix length." ozo-log
        RETURN=1
    fi
    if ! ozo-virt-install-is-ipv4 "${VM_NAMESERVER}" && [[ ! "${VM_NAMESERVER}" =~ ^[0-9A-Fa-f:]*:[0-9A-Fa-f:]*:[0-9A-Fa-f:]*$ ]]
    then
        LEVEL="err" MESSAGE="VM_NAMESERVER '${VM_NAMESERVER}' is not a valid IPv4 or IPv6 address." ozo-log
        RETURN=1
    fi
    if [[ ! "${VM_NETDEV}" =~ ^[A-Za-z0-9_.-]{1,15}$ ]]
    then
        LEVEL="err" MESSAGE="VM_NETDEV '${VM_NETDEV}' is not a valid interface name." ozo-log
        RETURN=1
    fi
    if [[ "${OS_KICKSTART}" =~ [[:space:]] ]]
    then
        LEVEL="err" MESSAGE="OS_KICKSTART '${OS_KICKSTART}' must not contain spaces." ozo-log
        RETURN=1
    fi
    if [[ -n "${VM_MAC:-}" && ! "${VM_MAC}" =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]
    then
        LEVEL="err" MESSAGE="VM_MAC '${VM_MAC}' is not a valid MAC address." ozo-log
        RETURN=1
    fi
    # Values that become a single virt-install argument
    if [[ ! "${VM_MEMORY}" =~ ^[1-9][0-9]*(,[^[:space:]]*)?$ ]]
    then
        LEVEL="err" MESSAGE="VM_MEMORY '${VM_MEMORY}' must be a number of MiB." ozo-log
        RETURN=1
    fi
    if [[ ! "${VM_CPUS}" =~ ^[1-9][0-9]*(,[^[:space:]]*)?$ ]]
    then
        LEVEL="err" MESSAGE="VM_CPUS '${VM_CPUS}' must be a number of virtual CPUs." ozo-log
        RETURN=1
    fi
    local VARNAME
    for VARNAME in KVM_NETWORK KVM_NETDEV_MODEL VM_DISK
    do
        if [[ "${!VARNAME}" =~ [,[:space:]] ]]
        then
            LEVEL="err" MESSAGE="${VARNAME} '${!VARNAME}' must not contain commas or spaces." ozo-log
            RETURN=1
        fi
    done
    for VARNAME in OS_LOCATION VM_CPU VM_OSINFO
    do
        if [[ "${!VARNAME:-}" =~ [[:space:]] ]]
        then
            LEVEL="err" MESSAGE="${VARNAME} '${!VARNAME}' must not contain spaces." ozo-log
            RETURN=1
        fi
    done
    # Warn (but don't refuse) when the installer or kickstart would be fetched without encryption
    for VARNAME in OS_LOCATION OS_KICKSTART
    do
        if [[ "${!VARNAME}" =~ ^(http|ftp|nfs): ]]
        then
            LEVEL="warning" MESSAGE="${VARNAME} uses plain HTTP, FTP or NFS (${!VARNAME}); anyone on the network path could alter what the guest installs. Use https:// where the server offers it." ozo-log
        fi
    done
    # Return
    return ${RETURN}
}

function ozo-virt-install-check-configuration-file {
    # Function   : ozo-virt-install-check-configuration-file
    # Description: Warns if the configuration file (which is run as root when it is sourced) is not owned by root or can be
    #              written by group or others.
    local OWNER MODE
    if read -r OWNER MODE < <(stat -L -c '%u %a' "${CONFIGURATION}")
    then
        if [[ "${OWNER}" != "0" ]]
        then
            LEVEL="warning" MESSAGE="Configuration file ${CONFIGURATION} is not owned by root; it is run as root. Use chown root: ${CONFIGURATION}." ozo-log
        fi
        if (( (8#${MODE} & 8#022) != 0 ))
        then
            LEVEL="warning" MESSAGE="Configuration file ${CONFIGURATION} is writable by group or others; it is run as root. Use chmod go-w ${CONFIGURATION}." ozo-log
        fi
    fi
}

function ozo-virt-install-check-libvirt {
    # Function   : ozo-virt-install-check-libvirt
    # Description: Makes sure the libvirt daemon answers. EL9 and later use the modular daemons (virtqemud and its sockets), where
    #              libvirtd.service is normally inactive, and starting it would stop virtqemud; so libvirtd is only started when
    #              libvirt doesn't answer and the host uses the monolithic daemon. Returns 0 (TRUE) if libvirt answers and 1
    #              (FALSE) if it does not.

    local SERVICE
    # Determine if libvirt answers already (directly or through socket activation)
    if virsh version > /dev/null 2>&1
    then
        return 0
    fi
    # Choose the service to start: virtqemud.socket on a modular host, libvirtd otherwise
    SERVICE="libvirtd"
    if systemctl cat virtqemud.socket > /dev/null 2>&1 && ! systemctl is-enabled --quiet libvirtd.service
    then
        SERVICE="virtqemud.socket"
    fi
    LEVEL="warning" MESSAGE="libvirt is not answering; attempting to start ${SERVICE}." ozo-log
    # Determine if attempting to start the service fails
    if ! systemctl start --quiet "${SERVICE}"
    then
        # Attempting to start the service fails
        LEVEL="err" MESSAGE="Unable to start ${SERVICE}." ozo-log
        return 1
    fi
    if ! virsh version > /dev/null 2>&1
    then
        LEVEL="err" MESSAGE="Started ${SERVICE}, but libvirt still does not answer." ozo-log
        return 1
    fi
    return 0
}

function ozo-virt-install-list-guests {
    # Function   : ozo-virt-install-list-guests
    # Description: Prints the names of all guests (running or not), one per line. Returns 1 (FALSE) if libvirt can't list them.
    local LIST
    LIST="$(virsh list --all --name)" || return 1
    printf '%s\n' "${LIST}" | sed '/^[[:space:]]*$/d'
}

function ozo-virt-install-guest-exists {
    # Function   : ozo-virt-install-guest-exists
    # Description: Returns 0 (TRUE) if a guest named VM_HOSTNAME exists, 1 (FALSE) if it does not, and 2 if libvirt can't tell.
    local LIST
    LIST="$(ozo-virt-install-list-guests)" || return 2
    if printf '%s\n' "${LIST}" | grep -qxF -- "${VM_HOSTNAME}"
    then
        return 0
    fi
    return 1
}

function ozo-virt-install-check-disk {
    # Function   : ozo-virt-install-check-disk
    # Description: Refuses a VM_DISK that is in use: mounted or used as swap (itself or a partition), held by another device
    #              (LVM, dm-crypt, RAID or multipath on top), an LVM physical volume or RAID member, or a disk of another guest.
    #              Returns 0 (TRUE) if the disk is free and 1 (FALSE) if not.

    local RETURN=0 DEVICE LINES GUEST SOURCE
    DEVICE="$(readlink -f -- "${VM_DISK}")"
    # Mounted or swap, including any partition of the device
    if ! LINES="$(lsblk -nr -o MOUNTPOINT -- "${DEVICE}")"
    then
        LEVEL="err" MESSAGE="Unable to inspect VM disk device ${VM_DISK} with lsblk." ozo-log
        return 1
    fi
    if [[ -n "${LINES//[[:space:]]/}" ]]
    then
        LEVEL="err" MESSAGE="VM disk device ${VM_DISK} (or a partition of it) is mounted or used as swap." ozo-log
        RETURN=1
    fi
    # Anything other than plain partitions below the device is a holder that is using it
    if ! LINES="$(lsblk -nr -o TYPE -- "${DEVICE}")"
    then
        LEVEL="err" MESSAGE="Unable to inspect VM disk device ${VM_DISK} with lsblk." ozo-log
        return 1
    fi
    if printf '%s\n' "${LINES}" | sed '1d' | grep -qvxE 'part|[[:space:]]*'
    then
        LEVEL="err" MESSAGE="VM disk device ${VM_DISK} is in use by another device (LVM, dm-crypt, RAID or multipath)." ozo-log
        RETURN=1
    fi
    # The device itself carries an LVM or RAID signature
    if ! LINES="$(lsblk -nd -o FSTYPE -- "${DEVICE}")"
    then
        LEVEL="err" MESSAGE="Unable to inspect VM disk device ${VM_DISK} with lsblk." ozo-log
        return 1
    fi
    if [[ "${LINES}" =~ (LVM2_member|linux_raid_member) ]]
    then
        LEVEL="err" MESSAGE="VM disk device ${VM_DISK} is a ${BASH_REMATCH[1]} (part of an LVM volume group or RAID array)." ozo-log
        RETURN=1
    fi
    # A disk of another guest
    if ! LINES="$(ozo-virt-install-list-guests)"
    then
        LEVEL="err" MESSAGE="Unable to list the existing guests." ozo-log
        return 1
    fi
    while read -r GUEST
    do
        [[ -n "${GUEST}" ]] || continue
        while read -r SOURCE
        do
            if [[ "${SOURCE}" == /* && "$(readlink -f -- "${SOURCE}")" == "${DEVICE}" ]]
            then
                LEVEL="err" MESSAGE="VM disk device ${VM_DISK} is used by guest ${GUEST}." ozo-log
                RETURN=1
            fi
        done < <(virsh domblklist --details "${GUEST}" 2> /dev/null | awk 'NR > 2 { print $4 }')
    done <<< "${LINES}"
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
        # Configuration provided; check that it exists
        if [[ -f "${CONFIGURATION}" && -r "${CONFIGURATION}" ]]
        then
            # Configuration exists; warn about unsafe ownership or mode, then source it (without set -u, so that a
            # configuration written for earlier versions keeps working)
            ozo-virt-install-check-configuration-file
            set +u
            # shellcheck source=/dev/null
            source "${CONFIGURATION}"
            set -u
            # Determine if all user-defined variables are set
            local USERDEFVAR MISSING=0
            for USERDEFVAR in OS_LOCATION OS_KICKSTART KVM_NETWORK KVM_NETDEV_MODEL VM_HOSTNAME VM_MEMORY VM_CPUS VM_DISK VM_IP VM_GATEWAY VM_NETMASK VM_NAMESERVER VM_NETDEV
            do
                if [[ -z "${!USERDEFVAR:-}" ]]
                then
                    LEVEL="err" MESSAGE="User-defined variable ${USERDEFVAR} is not set." ozo-log
                    RETURN=1
                    MISSING=1
                fi
            done
            # Determine if the values are well formed (only when all are present)
            if [[ "${MISSING}" == 0 ]] && ! ozo-virt-install-validate-values
            then
                RETURN=1
            fi
            # Determine if the VM_DISK variable is defined
            if [[ -n "${VM_DISK:-}" ]]
            then
                # Variable is defined; determine if the device exists
                if [[ ! -b "${VM_DISK}" ]]
                then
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
            # Iterate through the required binaries
            local BINARY MISSINGBINARY=0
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
            # Determine if libvirt answers (starting it if needed), then check the guest name and disk
            if [[ "${RETURN}" == 0 && "${MISSINGBINARY}" == 0 ]]
            then
                if ! ozo-virt-install-check-libvirt
                then
                    RETURN=1
                else
                    ozo-virt-install-guest-exists
                    case $? in
                        0)
                            LEVEL="err" MESSAGE="A guest named ${VM_HOSTNAME} already exists; refusing to install over it. Choose another VM_HOSTNAME, or remove the existing guest first." ozo-log
                            RETURN=1
                            ;;
                        2)
                            LEVEL="err" MESSAGE="Unable to list the existing guests, so cannot check that ${VM_HOSTNAME} is unused." ozo-log
                            RETURN=1
                            ;;
                    esac
                    if [[ "${RETURN}" == 0 ]] && ! ozo-virt-install-check-disk
                    then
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

    # Control variable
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
            # virt-install is successful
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
            while IFS= read -r LINE
            do
                [[ -n "${LINE//[[:space:]]/}" ]] && LEVEL="err" MESSAGE="virt-install: ${LINE}" ozo-log
            done < "${ERRFILE}"
            RETURN=1
            # Clean up the failed VM, but only if this run defined it (the name was checked as unused before virt-install ran)
            if ozo-virt-install-guest-exists
            then
                LEVEL="warning" MESSAGE="Removing the partly created guest ${VM_HOSTNAME}." ozo-log
                virsh destroy "${VM_HOSTNAME}" > /dev/null 2>&1
                if ! virsh undefine --nvram "${VM_HOSTNAME}"
                then
                    LEVEL="err" MESSAGE="Unable to undefine the partly created guest ${VM_HOSTNAME}; remove it with virsh undefine." ozo-log
                fi
            fi
        fi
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
    return ${EXIT}
}

# MAIN
# Run only when executed, not when sourced (the tests source the functions)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]
then
    ozo-virt-install-main "$@"
    exit $?
fi
