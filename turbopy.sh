#!/bin/bash

source ./common.sh
assert_not_root
parse_common_args "$@"

TURBOCORE_BRANCH=${TURBOCORE_BRANCH:-'main'}
RASADAPTER_BRANCH=${RASADAPTER_BRANCH:-'main'}

parse_turbopy_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --turbocore-branch)
                shift
                TURBOCORE_BRANCH="$1"
                shift
                ;;
            --turbocore-branch=*)
                TURBOCORE_BRANCH="${1#*=}"
                shift
                ;;
            --rasadapter-branch)
                shift
                RASADAPTER_BRANCH="$1"
                shift
                ;;
            --rasadapter-branch=*)
                RASADAPTER_BRANCH="${1#*=}"
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                _ASRC_remaining_args+=("$1")
                shift
                ;;
        esac
    done
}

_remaining_args_temp=("${_ASRC_remaining_args[@]}")
_ASRC_remaining_args=()
parse_turbopy_args "${_remaining_args_temp[@]}"

sudo_nopasswd() {
    assert_nz "${_ASRC_PUSER}" "_ASRC_PUSER"
    if [ ! -f /etc/sudoers.d/020_"${_ASRC_PUSER}" ]; then
        echo "INFO: Adding ${_ASRC_PUSER} to sudoers"
        ensure echo "${_ASRC_PUSER} ALL=(ALL) NOPASSWD: ALL" \
        | ensure do_sudo tee /etc/sudoers.d/020_"${_ASRC_PUSER}" > /dev/null
    fi
    if [ ! -f /etc/sudoers.d/020_"${_ASRC_PUSER}" ]; then
        echo "WARNING: Could not create /etc/sudoers.d/020_${_ASRC_PUSER}"
    fi
}

main() {
    echo "Turbopy install script."
    echo "Checking for sudo access"
    sudo_nopasswd
    echo "INFO: Updating package index"
    do_sudo apt update

    set -e  # exit on error

    # this didn't work but i didn't try it fully:
    # https://www.reddit.com/r/debian/comments/166cuem/help_easy_vnc_steps/

    # CONFIGURE VNC AND I2C
    # (
    # INTERACTIVE=False
    # source /usr/bin/raspi-config
    # do_vnc 0  # enable
    # )
    # oh wait we can actually just add nonint lol
    # https://loganmarchione.com/2021/07/raspi-configs-mostly-undocumented-non-interactive-mode/
    # of course i find this after figuring out how to do it a different way
    echo Enabling VNC
    do_sudo raspi-config nonint do_vnc 0  # enable wayvnc
    echo Enabling I2C
    do_sudo raspi-config nonint do_i2c 0  # enable i2c
    # sudo apt install tigervnc-standalone-server

    command -v batt > /dev/null \
    && command -v stop > /dev/null
    _ASRC_ALIASES_ALREADY_INSTALLED=$?

    install_uv
    double_deactivate
    uninstall_buttonman
    remove_turbopy
    install_turbopy
    install_buttonman
    echo "======================="
    echo "Done installing turbopy"
    echo "======================="
}


# chsh -s /usr/bin/fish

install_uv() {
    echo Installing uv
    curl -LsSf https://astral.sh/uv/install.sh | sh
    source $HOME/.local/bin/env
}

double_deactivate() {
    # deactivate any virtual environments
    echo Deactivating virtual environments
    if command -v deactivate &> /dev/null; then deactivate ; fi
    if command -v deactivate &> /dev/null; then deactivate ; fi
}

uninstall_buttonman() {
    if [ -f /turbopy/core/scripts/uninstall_buttonman.sh ]; then
    echo Uninstalling buttonman \& TurboPi core services
    try_sudo bash /turbopy/core/scripts/uninstall_buttonman.sh
    fi
}

remove_turbopy() {
    echo Removing /turbopy/\*\*
    try_sudo rm -rf /turbopy
}

install_turbopy() {
    # sudo rm -rf /home/pi/.venv
    # uv tool install swig
    echo Creating user virtual environment in /home/"${_ASRC_PUSER}"/.venv
    do_venv /home/"${_ASRC_PUSER}"/.venv --prompt "${_ASRC_PUSER}" --clear --system-site-packages

    echo Creating /turbopy
    do_sudo mkdir -p /turbopy
    do_sudo chown :"${_ASRC_PUSER}" /turbopy
    do_sudo chmod 775 /turbopy
    echo Creating CORE virtual environment in /turbopy/.venv
    do_venv /turbopy/.venv --prompt CORE --clear --system-site-packages

    echo Cloning turbopi-driver to /turbopy/rasadapter
    git clone https://github.com/GMU-ASRC/turbopi-driver.git /turbopy/rasadapter
    echo Switching to the $RASADAPTER_BRANCH branch
    git -C /turbopy/rasadapter switch $RASADAPTER_BRANCH --force

    echo Cloning turbopi-coreservices to /turbopy/core
    git clone https://github.com/GMU-ASRC/turbopi-coreservices.git /turbopy/core
    echo Switching to the $TURBOCORE_BRANCH branch
    git -C /turbopy/core switch $TURBOCORE_BRANCH --force

    echo Activating CORE virtual environment
    source /turbopy/.venv/bin/activate
    echo Installing turbopi-driver and turbopi-coreservices
    do_pip install -e /turbopy/rasadapter
    do_pip install -e /turbopy/core
    echo Deactivating CORE virtual environment
    deactivate

    activate_user_venv
    echo Installing turbopi-driver and turbopi-coreservices
    do_pip install -e /turbopy/rasadapter
    do_pip install -e /turbopy/core
}

activate_user_venv() {
    echo Activating user virtual environment
    source /home/"${_ASRC_PUSER}"/.venv/bin/activate
}

install_buttonman() {
    echo Installing buttonman \& TurboPi core services
    do_sudo bash /turbopy/core/scripts/install_buttonman.sh
}

# TODO: custom environment marker perhaps using pi symbol for default env

if [ ! "${_ASRC_nomain}" = "0" ]; then
    main
fi
