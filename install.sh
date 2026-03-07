#!/bin/bash

# Ensure script is run as root
if [ "$EUID" -ne 0 ]; then
  echo "Please run as root (sudo ./install.sh)"
  exit 1
fi

echo "Welcome to the TCB Browser Server Installer"

# Configuration Options
TCBB_BIN="/usr/local/bin/tcbb"
CORE_DIR="/opt/tcbb"
CORE_BIN_DIR="/opt/tcbb/bin"
CORE_BIN_GZ="/opt/tcbb/bin/tcbb.gz"
CORE_BIN="/opt/tcbb/bin/tcbb"
BINARY_URL="https://raw.githubusercontent.com/TheCodingBeats/tcbb/main/tcbb.gz"

# 1. Gather configuration details interactively
read -p "Enter custom port to run the server on (default: 5113): " SERVER_PORT
SERVER_PORT=${SERVER_PORT:-5113}

read -p "Enter the static file path template (default: /var/www/public_html/{host}): " PUBLIC_PATH
PUBLIC_PATH=${PUBLIC_PATH:-/var/www/public_html/\{host\}}

echo -n "Enter a new Admin Password for the CLI tool: "
read -s ADMIN_PASS
echo
echo -n "Confirm Admin Password: "
read -s ADMIN_PASS_CONFIRM
echo

if [ "$ADMIN_PASS" != "$ADMIN_PASS_CONFIRM" ]; then
    echo "Passwords do not match. Aborting."
    exit 1
fi

echo "Creating directories..."
mkdir -p "$CORE_BIN_DIR"

echo "Downloading standalone TCB binary from GitHub..."
curl -L -o "$CORE_BIN_GZ" "$BINARY_URL"

if [ ! -f "$CORE_BIN_GZ" ]; then
    echo "Failed to download binary!"
    exit 1
fi

echo "Extracting binary..."
gunzip -f "$CORE_BIN_GZ"

chmod +x "$CORE_BIN"

# For CentOS/RHEL compatibility with sudo paths, link into /usr/bin rather than /usr/local/bin
TCBB_BIN="/usr/bin/tcbb"
ln -sf "$CORE_BIN" "$TCBB_BIN"

# Also link into /usr/local/bin for standard setups
ln -sf "$CORE_BIN" "/usr/local/bin/tcbb"

echo "Initializing configuration securely..."
"$TCBB_BIN" init "$SERVER_PORT" "$PUBLIC_PATH" "$ADMIN_PASS"

# Open port in firewall depending on what's available
if command -v ufw &> /dev/null; then
    echo "Opening port $SERVER_PORT in UFW..."
    ufw allow $SERVER_PORT/tcp
    ufw reload
elif command -v firewall-cmd &> /dev/null; then
    echo "Opening port $SERVER_PORT in firewalld..."
    firewall-cmd --permanent --add-port=$SERVER_PORT/tcp
    firewall-cmd --reload
else
    echo "No supported firewall tool found (ufw/firewalld). Please manually ensure port $SERVER_PORT is open."
fi

# Setup systemd service
echo "Setting up systemd service..."
cat << EOF > /etc/systemd/system/tcbb.service
[Unit]
Description=TCB Browser Secure Standalone Server
After=network.target

[Service]
Type=simple
User=root
WorkingDirectory=/opt/tcbb
ExecStart=/usr/local/bin/tcbb serve
Restart=on-failure
RestartSec=10
Environment=NODE_ENV=production

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable tcbb
systemctl restart tcbb

echo "------------------------------------------------------"
echo "Installation complete!"
echo "Server is running on port: $SERVER_PORT"
echo "Serving public files from mapping: $PUBLIC_PATH"
echo "You can now use 'sudo tcbb key-add <key>' to manage access."
echo "Service status: systemctl status tcbb"
echo "------------------------------------------------------"
