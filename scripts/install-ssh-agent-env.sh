#!/bin/sh
# Make the gpg-agent SSH socket (YubiKey keys) visible to GUI apps.
# Terminal shells get SSH_AUTH_SOCK from the user env, but apps launched from
# Finder/Dock inherit launchd's environment, which lacks it — so apps that
# spawn ssh (e.g. Rex Beta adding an ssh:// remote host) fail with
# "Permission denied (publickey)". This installs a LaunchAgent that runs at
# login: it starts gpg-agent if needed and exports SSH_AUTH_SOCK into launchd,
# so every subsequently launched app can use the agent.
set -eu
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST="$PLIST_DIR/eu.ricardoferreira.ssh-agent-env.plist"
mkdir -p "$PLIST_DIR"
cat > "$PLIST" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>eu.ricardoferreira.ssh-agent-env</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/zsh</string>
    <string>-c</string>
    <string>gpgconf --launch gpg-agent 2>/dev/null; launchctl setenv SSH_AUTH_SOCK "$(gpgconf --list-dirs agent-ssh-socket)"</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
EOF
launchctl unload "$PLIST" 2>/dev/null || true
launchctl load "$PLIST"
echo "SSH_AUTH_SOCK for GUI apps: $(launchctl getenv SSH_AUTH_SOCK)"
