#!/bin/bash

# Resolve script directory (works regardless of where it's cloned)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Error helper
die() { echo ":: ERROR: $1" >&2; exit 1; }

# Reject root
if [ "$EUID" -eq 0 ]; then
    echo "Please do not run this script as root"
    exit 1
fi

# --- Shared functions ---

install_yay() {
    if ! command -v yay &>/dev/null; then
        echo ":: Installing Yay AUR helper..."
        sudo pacman -S --needed --noconfirm git base-devel
        rm -rf "$SCRIPT_DIR/yay-bin"
        git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$SCRIPT_DIR/yay-bin"
        cd "$SCRIPT_DIR/yay-bin"
        makepkg -si --noconfirm || die "Failed to build yay"
        cd "$SCRIPT_DIR"
        rm -rf "$SCRIPT_DIR/yay-bin"
    else
        echo ":: Yay already installed, skipping..."
    fi
}

clone_hyprcrux() {
    echo ":: Cloning Hyprcrux configuration..."
    if [ -d ~/hyprcrux ]; then
        echo ":: hyprcrux already cloned, pulling latest changes..."
        git -C ~/hyprcrux pull
    else
        git clone https://github.com/teezlabs/HyprCrux ~/hyprcrux
    fi
    mkdir -p ~/.config
    cp -r ~/hyprcrux/.config/* ~/.config/
    # qt6ct needs an absolute path to its color scheme
    sed -i "s|/home/teez|$HOME|" ~/.config/qt6ct/qt6ct.conf
}

setup_zsh() {
    echo ":: Restoring ZSH..."
    sudo pacman -S --noconfirm zsh
    cp ~/hyprcrux/src/.zshrc ~/
    # antidote installs these plugins the first time zsh starts
    cp ~/hyprcrux/src/.zsh_plugins.txt ~/
    sudo usermod -s "$(which zsh)" "$USER"
}

prompt_finish() {
    local msg="$1"
    local in_hyprland=false
    [[ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]] && in_hyprland=true

    echo ""
    echo ":: $msg"
    echo "  :: What would you like to do?"
    if ! $in_hyprland; then
        echo "  1) Start Hyprland"
    fi
    echo "  2) Reboot"
    echo "  3) Exit"
    echo ""
    if $in_hyprland; then
        read -p "  Enter choice [2/3]: " finish_choice
    else
        read -p "  Enter choice [1/2/3]: " finish_choice
    fi

    case $finish_choice in
        1)
            if $in_hyprland; then
                echo ":: Already inside a Hyprland session. Reboot or exit instead."
                prompt_finish "$msg"
            else
                echo ":: Starting Hyprland..."
                cd "$HOME" && exec start-hyprland
            fi
            ;;
        2)
            echo ":: Rebooting..."
            sleep 1 && reboot
            ;;
        *)
            echo ":: Exiting. Enjoy Hyprcrux!"
            cd "$HOME" && exec zsh -l
            ;;
    esac
}

# --- Banner ---

PYTHONPATH="$SCRIPT_DIR/src/tte" python -m terminaltexteffects beams << "EOF"
-----------------------------------------------------------------------
 ██░ ██▓██   ██▓ ██▓███   ██▀███   ▄████▄   ██▀███   █    ██ ▒██   ██▒
▓██░ ██▒▒██  ██▒▓██░  ██▒▓██ ▒ ██▒▒██▀ ▀█  ▓██ ▒ ██▒ ██  ▓██▒▒▒ █ █ ▒░
▒██▀▀██░ ▒██ ██░▓██░ ██▓▒▓██ ░▄█ ▒▒▓█    ▄ ▓██ ░▄█ ▒▓██  ▒██░░░  █   ░
░▓█ ░██  ░ ▐██▓░▒██▄█▓▒ ▒▒██▀▀█▄  ▒▓▓▄ ▄██▒▒██▀▀█▄  ▓▓█  ░██░ ░ █ █ ▒
░▓█▒░██▓ ░ ██▒▓░▒██▒ ░  ░░██▓ ▒██▒▒ ▓███▀ ░░██▓ ▒██▒▒▒█████▓ ▒██▒ ▒██▒
 ▒ ░░▒░▒  ██▒▒▒ ▒▓▒░ ░  ░░ ▒▓ ░▒▓░░ ░▒ ▒  ░░ ▒▓ ░▒▓░░▒▓▒ ▒ ▒ ▒▒ ░ ░▓ ░
 ▒ ░▒░ ░▓██ ░▒░ ░▒ ░       ░▒ ░ ▒░  ░  ▒     ░▒ ░ ▒░░░▒░ ░ ░ ░░   ░▒ ░
 ░  ░░ ░▒ ▒ ░░  ░░         ░░   ░ ░          ░░   ░  ░░░ ░ ░  ░    ░
 ░  ░  ░░ ░                 ░     ░ ░         ░        ░      ░    ░
        ░ ░                       ░
                           The Future Is Now
                               ©Teez 2026
-----------------------------------------------------------------------
EOF

echo ""
echo "  :: Select an option:"
echo "  1) Total Install"
echo "  2) Dotfiles Only"
echo ""
read -p "  Enter choice [1/2]: " mode

case $mode in
    1)
        echo ""
        echo ":: WARNING! This script is meant for Nvidia users only!"
        echo ":: It no longer installs the nvidia-dkms and nvidia-utils packages, but it does apply Nvidia modules."
        read -p ":: Continue? (Y/n) " confirm
        [[ -z "$confirm" ]] && confirm="Y"
        if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
            echo ":: Exiting..."
            exit 0
        fi

        echo ":: Configuring mkinitcpio..."
        sudo cp "$SCRIPT_DIR/src/mkinitcpio.conf" /etc/mkinitcpio.conf

        echo ":: Setting up NVIDIA modules..."
        sudo cp "$SCRIPT_DIR/src/nvidia.conf" /etc/modprobe.d/nvidia.conf

        sudo mkinitcpio -P || die "mkinitcpio failed"

        install_yay

        echo ":: Installing packages..."
        yay -S --needed --noconfirm - < "$SCRIPT_DIR/src/yay.txt" || die "Package installation failed"

        clone_hyprcrux
        setup_zsh

        echo ":: Installing Grub Theme..."
        sudo cp -r "$SCRIPT_DIR/src/cyberpunk_arcade/" /usr/share/grub/themes/
        sudo cp "$SCRIPT_DIR/src/grub" /etc/default/
        sudo grub-mkconfig -o /boot/grub/grub.cfg || die "grub-mkconfig failed"

        echo ":: Configuring greetd..."
        sudo cp /usr/share/crux/greetd/config.toml /etc/greetd/config.toml

        sudo systemctl enable --now bluetooth
        # Not --now: the login screen would take over this terminal
        sudo systemctl enable greetd

        prompt_finish "Installation complete!"
        ;;

    2)
        echo ""
        echo ":: Dotfiles-only install selected."

        install_yay

        echo ":: Installing crux-shell..."
        yay -S --needed --noconfirm crux-shell adw-gtk-theme pixora-icons-git \
            otf-departure-mono noto-fonts noto-fonts-cjk noto-fonts-emoji ttf-nerd-fonts-symbols || die "Failed to install crux-shell"

        clone_hyprcrux
        setup_zsh

        prompt_finish "Dotfiles applied!"
        ;;

    *)
        echo ":: Invalid choice. Exiting."
        exit 1
        ;;
esac
