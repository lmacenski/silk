#!/usr/bin/env bash

set -euo pipefail

# Define paths
SILK_SCRIPT="$(pwd)/silk"
BASHRC="$HOME/.bashrc"
SILK_CONFIG="$HOME/.silkrc"

echo "Installing silk search utility."

# 1. Verify the silk script actually exists in the current directory
if [[ ! -f "$SILK_SCRIPT" ]]; then
    echo "Error: 'silk' script not found in $(pwd)"
    echo "Please run this installer from the directory containing the 'silk' script."
    exit 1
fi

# Ensure it is executable
chmod +x "$SILK_SCRIPT"

# 2. Add the alias to .bashrc if it doesn't already exist
ALIAS_LINE="alias silk='$SILK_SCRIPT'"

if grep -Fxq "$ALIAS_LINE" "$BASHRC" 2>/dev/null; then
    echo "Alias for 'silk' already exists in $BASHRC"
else
    echo "" >> "$BASHRC"
    echo "# Silk search tool alias" >> "$BASHRC"
    echo "$ALIAS_LINE" >> "$BASHRC"
    echo "Added silk alias to $BASHRC"
fi

# 3. Create a blank .silkrc file if it doesn't exist
if [[ -f "$SILK_CONFIG" ]]; then
    echo "Configuration file already exists at $SILK_CONFIG"
else
    touch "$SILK_CONFIG"
    echo "Created blank configuration file at $SILK_CONFIG"
fi

echo "Installation complete!"
echo "Run 'source ~/.bashrc' or open a new terminal window to start using silk."
