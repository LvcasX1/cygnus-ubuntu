#!/bin/bash
# Twingate VPN status and toggle script for Waybar

run_sudo() {
    local cmd="$1"
    local password=$(rofi -dmenu -password -config ~/.config/rofi/config-twingate.rasi)
    if [ -n "$password" ]; then
        echo "$password" | sudo -S $cmd 2>/dev/null
        return $?
    fi
    return 1
}

get_status() {
    # Check if twingate service is running
    if systemctl is-active --quiet twingate.service; then
        # Check connection status
        status=$(twingate status 2>/dev/null)
        if echo "$status" | grep -qi "online"; then
            echo '{"text": "󰖂", "tooltip": "Twingate: Connected\nLeft click: Disconnect\nRight click: Stop service", "class": "connected"}'
        else
            echo '{"text": "󰖂", "tooltip": "Twingate: Connecting...\nLeft click: Disconnect\nRight click: Stop service", "class": "connecting"}'
        fi
    else
        echo '{"text": "󰖃", "tooltip": "Twingate: Disconnected\nClick to connect", "class": "disconnected"}'
    fi
}

toggle() {
    if systemctl is-active --quiet twingate.service; then
        # Check if we need to authenticate
        status=$(twingate status 2>&1)
        if echo "$status" | grep -qi "authenticating"; then
            # Extract and open the auth URL
            auth_url=$(echo "$status" | grep -oP 'https://[^\s]+')
            if [ -n "$auth_url" ]; then
                notify-send -u normal -i network-vpn "Twingate" "Opening browser for authentication..."
                xdg-open "$auth_url" &
            fi
        else
            # Already connected, disconnect
            if run_sudo "twingate stop"; then
                notify-send -u normal -i network-vpn "Twingate" "VPN Disconnected"
            fi
        fi
    else
        # Start the service
        if run_sudo "systemctl start twingate.service"; then
            notify-send -u normal -i network-vpn "Twingate" "Service started, checking auth..."
            sleep 2
            # Check if auth is needed and open browser
            status=$(twingate status 2>&1)
            auth_url=$(echo "$status" | grep -oP 'https://[^\s]+')
            if [ -n "$auth_url" ]; then
                notify-send -u normal -i network-vpn "Twingate" "Opening browser for authentication..."
                xdg-open "$auth_url" &
            fi
        fi
    fi
}

stop_service() {
    if run_sudo "systemctl stop twingate.service"; then
        notify-send -u normal -i network-vpn "Twingate" "Service stopped"
    fi
}

case "$1" in
    status)
        get_status
        ;;
    toggle)
        toggle
        ;;
    stop)
        stop_service
        ;;
    *)
        get_status
        ;;
esac
