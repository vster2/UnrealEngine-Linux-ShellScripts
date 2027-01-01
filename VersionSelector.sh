#!/bin/sh
UPROJECT_FILE="$PWD/*.uproject"
UPROJECT_BASENAME=$(basename $UPROJECT_FILE)
PROJECT_NAME="${UPROJECT_BASENAME%.uproject}"

MANIFEST_FILE=""
if [ -f "$HOME/.config/Unreal Engine/Install.ini" ]; then
    MANIFEST_FILE="$HOME/.config/Unreal Engine/Install.ini"
elif [ -f "$HOME/.config/Epic/UnrealEngine/Install.ini" ]; then
    MANIFEST_FILE="$HOME/.config/Epic/UnrealEngine/Install.ini"
fi

ENGINE_ASSOC=$(sed -n '2p' "$MANIFEST_FILE" | tr -d '\r')

if [ -n "$MANIFEST_FILE" ]; then
    ENGINE_DIR=$(grep -F "$ENGINE_ASSOC" "$MANIFEST_FILE" | awk -F'=' '{print $2}' | tr -d '\r')
fi

if [ -z "$ENGINE_DIR" ]; then
    if [ -n "$UNREAL_ENGINE_HOME" ] && [ -d "$UNREAL_ENGINE_HOME" ]; then
        ENGINE_DIR="$UNREAL_ENGINE_HOME"
    elif [ -d "/opt/UnrealEngine-$ENGINE_ASSOC" ]; then
        ENGINE_DIR="/opt/UnrealEngine-$ENGINE_ASSOC"
    elif [ -d "/opt/unreal-engine" ]; then
        ENGINE_DIR="/opt/unreal-engine"
    fi
fi

if [ -z "$ENGINE_DIR" ] || [ ! -d "$ENGINE_DIR" ]; then
    echo "Error: Could not resolve valid engine directory for association: '$ENGINE_ASSOC'." >&2
    echo "Inspected config manifest: $MANIFEST_FILE" >&2
    exit 1
fi

"$ENGINE_DIR"/Engine/Binaries/Linux/UnrealVersionSelector-Linux-Shipping -switchversion "$PWD/$PROJECT_NAME.uproject"
