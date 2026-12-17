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
    # crux keeps API keys in its settings, so don't lose an existing file
    [ -f ~/.config/crux/settings.json ] && cp ~/.config/crux/settings.json ~/.config/crux/settings.json.bak
    cp -r ~/hyprcrux/.config/* ~/.config/
    # These need absolute paths
    sed -i "s|/home/teez|$HOME|" ~/.config/qt6ct/qt6ct.conf ~/.config/crux/settings.json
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

setup_nvidia() {
    if ! modinfo nvidia &>/dev/null; then
        echo ":: No NVIDIA driver installed, skipping NVIDIA setup..."
        return
    fi
    echo ":: Setting up NVIDIA modules..."
    sudo cp "$SCRIPT_DIR/src/nvidia.conf" /etc/modprobe.d/nvidia.conf
    if ! grep -q '^MODULES=.*nvidia_drm' /etc/mkinitcpio.conf; then
        sudo cp /etc/mkinitcpio.conf /etc/mkinitcpio.conf.bak
        sudo sed -i 's/^MODULES=(\(.*\))/MODULES=(\1 nvidia nvidia_modeset nvidia_uvm nvidia_drm)/' /etc/mkinitcpio.conf
    fi
    sudo mkinitcpio -P || die "mkinitcpio failed"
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
        echo ":: WARNING! These dotfiles are set up for Nvidia. Install the driver before running this."
        read -p ":: Continue? (Y/n) " confirm
        [[ -z "$confirm" ]] && confirm="Y"
        if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
            echo ":: Exiting..."
            exit 0
        fi

        install_yay

        echo ":: Installing packages..."
        yay -S --needed --noconfirm - < "$SCRIPT_DIR/src/yay.txt" || die "Package installation failed"

        clone_hyprcrux
        setup_zsh
        setup_nvidia

        echo ":: Installing Grub Theme..."
        sudo cp -r "$SCRIPT_DIR/src/cyberpunk_arcade/" /usr/share/grub/themes/
        sudo cp /etc/default/grub /etc/default/grub.bak
        sudo sed -i '/^#\?GRUB_THEME=/d' /etc/default/grub
        echo 'GRUB_THEME="/usr/share/grub/themes/cyberpunk_arcade/theme.txt"' | sudo tee -a /etc/default/grub >/dev/null
        sudo grub-mkconfig -o /boot/grub/grub.cfg || die "grub-mkconfig failed"

        sudo systemctl enable --now bluetooth

        prompt_finish "Installation complete!"
        ;;

    2)
        echo ""
        echo ":: Dotfiles-only install selected."

        install_yay

        echo ":: Installing crux-shell and the programs the dotfiles use..."
        yay -S --needed --noconfirm crux-shell adw-gtk-theme pixora-icons-git \
            hyprland hyprpm kitty yazi neovim pyprland starship fzf zoxide eza fastfetch jq \
            grimblast-git swappy kvantum qt5ct qt6ct oxygen-cursors xorg-xrandr \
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
