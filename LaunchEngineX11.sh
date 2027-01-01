#!/bin/sh
UPROJECT_FILE="$PWD/*.uproject"

if [ ! -f $UPROJECT_FILE ]; then
    echo "Error: .uproject file not found!" >&2
    exit 1
fi

ENGINE_ASSOC=$(grep '"EngineAssociation":' $UPROJECT_FILE | sed -E 's/.*"EngineAssociation"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/' | tr -d '\r{}')

if [ -z "$ENGINE_ASSOC" ]; then
    echo "Error: Could not extract EngineAssociation from .uproject file." >&2
    exit 1
fi

if [[ "$ENGINE_ASSOC" == /* ]]; then
    echo "$ENGINE_ASSOC"
    exit 0
fi

MANIFEST_FILE=""
if [ -f "$HOME/.config/Unreal Engine/Install.ini" ]; then
    MANIFEST_FILE="$HOME/.config/Unreal Engine/Install.ini"
elif [ -f "$HOME/.config/Epic/UnrealEngine/Install.ini" ]; then
    MANIFEST_FILE="$HOME/.config/Epic/UnrealEngine/Install.ini"
fi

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

Exec= QT_SCALE_FACTOR=unset QT_AUTO_SCREEN_SCALE_FACTOR=unset GDK_SCALE=unset GDK_DPI_SCALE=unset SDL_VIDEODRIVER=x11 $ENGINE_DIR/Engine/Binaries/Linux/UnrealEditor $UPROJECT_FILE
killall dotnet
