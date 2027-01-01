#!/bin/bash
# ============================================================================
# LinuxBuildLightFix v3.0 — Shell Script Version
# ============================================================================
#
# Patches libUnrealLightmass-Core.so to fix the FTaskTagScope crash
# that prevents lighting builds on Linux.
#
# Usage:
#   chmod +x fix-lightmass.sh
#   ./fix-lightmass.sh
#
# Or with explicit engine path:
#   ./fix-lightmass.sh /path/to/UnrealEngine/Engine
#
# Works on ANY UE5 version — scans for byte patterns, no hardcoded offsets.
# ============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

echo ""
echo -e "${CYAN}============================================================${NC}"
echo -e "${CYAN}  LinuxBuildLightFix v3.0 — Lightmass Binary Patcher${NC}"
echo -e "${CYAN}============================================================${NC}"
echo ""

# ---------------------------------------------------------------------------
# Step 1: Find the Lightmass library
# ---------------------------------------------------------------------------

LIGHTMASS_LIB=""

if [ -n "$1" ]; then
    # User provided engine path
    LIGHTMASS_LIB="$1/Binaries/Linux/libUnrealLightmass-Core.so"
else
    # Auto-detect: search common locations
    #SEARCH_PATHS=(
        #"$HOME/UnrealEngine/Engine"
        #"$HOME/EpicGames/UE_5.8/Engine"
        #"$HOME/EpicGames/UE_5.7/Engine"
        #"$HOME/EpicGames/UE_5.6/Engine"
        #"$HOME/EpicGames/UE_5.5/Engine"
        #"/opt/UnrealEngine/Engine"
        #"/opt/EpicGames/UE_5.8/Engine"
        #"/usr/local/UnrealEngine/Engine"
        #"$HOME/.config/Epic/UnrealEngine/5.8/Engine"
        #"$HOME/.config/Epic/UnrealEngine/5.7/Engine"
    #)
    
    SEARCH_PATHS=("Engine")

    for P in "${SEARCH_PATHS[@]}"; do
        if [ -f "$P/Binaries/Linux/libUnrealLightmass-Core.so" ]; then
            LIGHTMASS_LIB="$P/Binaries/Linux/libUnrealLightmass-Core.so"
            break
        fi
    done

    # Fallback: use find
    if [ -z "$LIGHTMASS_LIB" ]; then
        echo -e "${YELLOW}  Searching for libUnrealLightmass-Core.so...${NC}"
        LIGHTMASS_LIB=$(find "$HOME" -name "libUnrealLightmass-Core.so" -path "*/Binaries/Linux/*" 2>/dev/null | head -1)
    fi

    if [ -z "$LIGHTMASS_LIB" ]; then
        LIGHTMASS_LIB=$(find /opt /usr/local -name "libUnrealLightmass-Core.so" -path "*/Binaries/Linux/*" 2>/dev/null | head -1)
    fi
fi

if [ -z "$LIGHTMASS_LIB" ] || [ ! -f "$LIGHTMASS_LIB" ]; then
    echo -e "${RED}  ERROR: libUnrealLightmass-Core.so not found!${NC}"
    echo ""
    echo -e "${YELLOW}  Please provide the Engine path:${NC}"
    echo -e "${CYAN}    ./fix-lightmass.sh /path/to/UnrealEngine/Engine${NC}"
    echo ""
    exit 1
fi

echo -e "${GREEN}  Found: $LIGHTMASS_LIB${NC}"
LIB_SIZE=$(stat -c%s "$LIGHTMASS_LIB")
echo -e "${GREEN}  Size:  $LIB_SIZE bytes${NC}"
echo ""

# ---------------------------------------------------------------------------
# Step 2: Create backup
# ---------------------------------------------------------------------------

BACKUP="${LIGHTMASS_LIB}.bak"
if [ ! -f "$BACKUP" ]; then
    cp "$LIGHTMASS_LIB" "$BACKUP"
    echo -e "${GREEN}  Backup created: $BACKUP${NC}"
else
    echo -e "${YELLOW}  Backup already exists: $BACKUP${NC}"
fi
echo ""

# ---------------------------------------------------------------------------
# Step 3: Check if already patched
# ---------------------------------------------------------------------------

# Strategy 1: Check for the setne → movb patch (byte 0xc6 at the right spot)
# We search for the pattern first, then check if it's patched

# Search for: cmpl $2 / setne / jne rel32
# Pattern: 83 ?? ?? 02 0f 95 ?? ?? 0f 85
PATTERN1=$(python3 -c "
import sys
data = open('$LIGHTMASS_LIB', 'rb').read()
pattern = bytes([0x83, 0x00, 0x00, 0x02, 0x0f, 0x95, 0x00, 0x00, 0x0f, 0x85])
mask =   bytes([0xff, 0x00, 0x00, 0xff, 0xff, 0xff, 0x00, 0x00, 0xff, 0xff])
for i in range(64, len(data) - len(pattern)):
    match = True
    for j in range(len(pattern)):
        if (data[i+j] & mask[j]) != (pattern[j] & mask[j]):
            match = False
            break
    if match:
        print(i)
        sys.exit(0)
print(-1)
" 2>/dev/null)

# Search for: cmpl $2 / setne / jne rel8
PATTERN2=$(python3 -c "
import sys
data = open('$LIGHTMASS_LIB', 'rb').read()
pattern = bytes([0x83, 0x00, 0x00, 0x02, 0x0f, 0x95, 0x00, 0x00, 0x75])
mask =   bytes([0xff, 0x00, 0x00, 0xff, 0xff, 0xff, 0x00, 0x00, 0xff])
for i in range(64, len(data) - len(pattern)):
    match = True
    for j in range(len(pattern)):
        if (data[i+j] & mask[j]) != (pattern[j] & mask[j]):
            match = False
            break
    if match:
        print(i)
        sys.exit(0)
print(-1)
" 2>/dev/null)

# Also search for the ALREADY-PATCHED version (setne replaced with movb)
# Patched pattern: cmpl $2 / movb $0 / NOPs
# 83 ?? ?? 02 C6 ?? ?? 00 90 90 90
PATCHED_PATTERN1=$(python3 -c "
import sys
data = open('$LIGHTMASS_LIB', 'rb').read()
pattern = bytes([0x83, 0x00, 0x00, 0x02, 0xC6, 0x00, 0x00, 0x00, 0x90, 0x90, 0x90])
mask =   bytes([0xff, 0x00, 0x00, 0xff, 0xff, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff])
for i in range(64, len(data) - len(pattern)):
    match = True
    for j in range(len(pattern)):
        if (data[i+j] & mask[j]) != (pattern[j] & mask[j]):
            match = False
            break
    if match:
        print(i)
        sys.exit(0)
print(-1)
" 2>/dev/null)

PATCHED_PATTERN2=$(python3 -c "
import sys
data = open('$LIGHTMASS_LIB', 'rb').read()
pattern = bytes([0x83, 0x00, 0x00, 0x02, 0xC6, 0x00, 0x00, 0x00, 0x90, 0x90])
mask =   bytes([0xff, 0x00, 0x00, 0xff, 0xff, 0x00, 0x00, 0xff, 0xff, 0xff])
for i in range(64, len(data) - len(pattern)):
    match = True
    for j in range(len(pattern)):
        if (data[i+j] & mask[j]) != (pattern[j] & mask[j]):
            match = False
            break
    if match:
        print(i)
        sys.exit(0)
print(-1)
" 2>/dev/null)

# Also detect the OLD broken patch (v3.0 before bugfix)
# Old broken: C6 95 43 00 (wrong movb byte layout) + partially NOP'd jne
OLD_BROKEN_PATTERN=$(python3 -c "
import sys
data = open('$LIGHTMASS_LIB', 'rb').read()
# cmpl $2 / old-broken-movb / jne still partially present
pattern = bytes([0x83, 0x00, 0x00, 0x02, 0xC6, 0x95, 0x43, 0x00, 0x0F, 0x85])
mask =   bytes([0xff, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff])
for i in range(64, len(data) - len(pattern)):
    match = True
    for j in range(len(pattern)):
        if (data[i+j] & mask[j]) != (pattern[j] & mask[j]):
            match = False
            break
    if match:
        print(i)
        sys.exit(0)
print(-1)
" 2>/dev/null)

# Choose the pattern that was found
SETNE_OFFSET=-1
JNE_SIZE=0
ALREADY_PATCHED=false

if [ "$PATTERN1" != "-1" ]; then
    SETNE_OFFSET=$((PATTERN1 + 4))
    JNE_SIZE=6
    echo -e "${GREEN}  Strategy 1: Found cmpl/setne/jne-rel32 at offset 0x$(printf '%X' $SETNE_OFFSET)${NC}"
elif [ "$PATTERN2" != "-1" ]; then
    SETNE_OFFSET=$((PATTERN2 + 4))
    JNE_SIZE=2
    echo -e "${GREEN}  Strategy 2: Found cmpl/setne/jne-rel8 at offset 0x$(printf '%X' $SETNE_OFFSET)${NC}"
elif [ "$PATCHED_PATTERN1" != "-1" ]; then
    SETNE_OFFSET=$((PATCHED_PATTERN1 + 4))
    ALREADY_PATCHED=true
    echo -e "${GREEN}  Binary already patched (rel32 variant) at offset 0x$(printf '%X' $SETNE_OFFSET)${NC}"
elif [ "$PATCHED_PATTERN2" != "-1" ]; then
    SETNE_OFFSET=$((PATCHED_PATTERN2 + 4))
    ALREADY_PATCHED=true
    echo -e "${GREEN}  Binary already patched (rel8 variant) at offset 0x$(printf '%X' $SETNE_OFFSET)${NC}"
elif [ "$OLD_BROKEN_PATTERN" != "-1" ]; then
    echo -e "${YELLOW}  Detected old broken patch (v3.0 before bugfix). Restoring and re-patching...${NC}"
    cp "$BACKUP" "$LIGHTMASS_LIB"
    echo -e "${GREEN}  Restored from backup.${NC}"
    # Re-run the pattern search on the restored binary
    PATTERN1=$(python3 -c "
import sys
data = open('$LIGHTMASS_LIB', 'rb').read()
pattern = bytes([0x83, 0x00, 0x00, 0x02, 0x0f, 0x95, 0x00, 0x00, 0x0f, 0x85])
mask =   bytes([0xff, 0x00, 0x00, 0xff, 0xff, 0xff, 0x00, 0x00, 0xff, 0xff])
for i in range(64, len(data) - len(pattern)):
    match = True
    for j in range(len(pattern)):
        if (data[i+j] & mask[j]) != (pattern[j] & mask[j]):
            match = False
            break
    if match:
        print(i)
        sys.exit(0)
print(-1)
" 2>/dev/null)
    if [ "$PATTERN1" != "-1" ]; then
        SETNE_OFFSET=$((PATTERN1 + 4))
        JNE_SIZE=6
        echo -e "${GREEN}  Re-found pattern at offset 0x$(printf '%X' $SETNE_OFFSET). Will apply correct patch.${NC}"
    else
        echo -e "${RED}  ERROR: Could not re-find pattern after restore.${NC}"
        exit 1
    fi
else
    # Strategy 3: Search for the error string
    echo -e "${YELLOW}  Strategies 1-2: Pattern not found. Trying Strategy 3 (string search)...${NC}"
    
    STRATEGY3=$(python3 -c "
import struct, sys

data = open('$LIGHTMASS_LIB', 'rb').read()

# Find the error string
search_str = b'Gamethread can only be tagged'
str_offset = data.find(search_str)
if str_offset < 0:
    print(-1)
    sys.exit(0)

print(f'STRING_FOUND:{str_offset}')

# Parse ELF64 to convert file offset to virtual address
if data[:4] != b'\x7fELF' or data[4] != 2:
    print(-1)
    sys.exit(0)

e_phoff = struct.unpack('<Q', data[32:40])[0]
e_phentsize = struct.unpack('<H', data[54:56])[0]
e_phnum = struct.unpack('<H', data[56:58])[0]

string_va = 0
for i in range(e_phnum):
    off = e_phoff + i * e_phentsize
    if off + 56 > len(data):
        break
    p_type, p_flags = struct.unpack('<II', data[off:off+8])
    p_offset, p_vaddr = struct.unpack('<QQ', data[off+8:off+24])
    p_filesz = struct.unpack('<Q', data[off+32:off+40])[0]
    if p_type == 1 and p_offset <= str_offset < p_offset + p_filesz:
        string_va = p_vaddr + (str_offset - p_offset)
        break

if string_va == 0:
    print(-1)
    sys.exit(0)

print(f'STRING_VA:{string_va}')

# Search for LEA instruction referencing the string
# LEA reg, [RIP + disp32] = 8d ModRM disp32
# ModRM & 0xC7 == 0x05 for RIP-relative
for i in range(64, len(data) - 7):
    if data[i] != 0x8D:
        continue
    modrm = data[i+1]
    if (modrm & 0xC7) != 0x05:
        continue
    
    disp32 = struct.unpack('<i', data[i+4:i+8])[0]
    
    # Convert LEA file offset to VA
    lea_va = 0
    for j in range(e_phnum):
        off2 = e_phoff + j * e_phentsize
        if off2 + 56 > len(data):
            break
        p_type2 = struct.unpack('<I', data[off2:off2+4])[0]
        p_offset2, p_vaddr2 = struct.unpack('<QQ', data[off2+8:off2+24])
        p_filesz2 = struct.unpack('<Q', data[off2+32:off2+40])[0]
        if p_type2 == 1 and p_offset2 <= i < p_offset2 + p_filesz2:
            lea_va = p_vaddr2 + (i - p_offset2)
            break
    
    if lea_va == 0:
        continue
    
    target_va = lea_va + 7 + disp32
    if target_va == string_va:
        # Found the LEA. Search backward for setne + cmpl
        search_start = max(0, i - 512)
        for k in range(search_start, i - 2):
            if data[k] == 0x0F and data[k+1] == 0x95:  # setne
                # Look backward for cmpl
                for m in range(max(search_start, k - 10), k):
                    if data[m] == 0x83:
                        modrm_cmp = data[m+1]
                        if (modrm_cmp >> 3 & 7) == 7:  # /7 = cmp
                            # Find jne after setne
                            setne_modrm = data[k+1]
                            mod_field = (setne_modrm >> 6) & 3
                            disp_bytes = 1 if mod_field == 1 else (4 if mod_field == 2 else 0)
                            jne_off = k + 2 + disp_bytes
                            if jne_off < len(data) - 1:
                                if data[jne_off] == 0x0F and data[jne_off+1] == 0x85:
                                    print(f'SETNE_OFFSET:{k}')
                                    print(f'JNE_SIZE:6')
                                    sys.exit(0)
                                elif data[jne_off] == 0x75:
                                    print(f'SETNE_OFFSET:{k}')
                                    print(f'JNE_SIZE:2')
                                    sys.exit(0)

print(-1)
" 2>/dev/null)

    if echo "$STRATEGY3" | grep -q "SETNE_OFFSET:"; then
        SETNE_OFFSET=$(echo "$STRATEGY3" | grep "SETNE_OFFSET:" | cut -d: -f2)
        JNE_SIZE=$(echo "$STRATEGY3" | grep "JNE_SIZE:" | cut -d: -f2)
        echo -e "${GREEN}  Strategy 3: Found via string xref at offset 0x$(printf '%X' $SETNE_OFFSET)${NC}"
    fi
fi

if [ "$SETNE_OFFSET" = "-1" ] || [ -z "$SETNE_OFFSET" ]; then
    echo ""
    echo -e "${RED}  ERROR: Could not find the assertion pattern in the binary.${NC}"
    echo -e "${YELLOW}  This UE version may not be affected by this bug.${NC}"
    echo -e "${YELLOW}  If lighting builds still fail, the issue is different.${NC}"
    echo ""
    exit 1
fi

# ---------------------------------------------------------------------------
# Step 4: Check if already patched
# ---------------------------------------------------------------------------

if [ "$ALREADY_PATCHED" = true ]; then
    echo -e "${GREEN}  Binary is already patched. No changes needed.${NC}"
    echo -e "${GREEN}  Lighting builds should work.${NC}"
    echo ""
    exit 0
fi

CURRENT_BYTE=$(python3 -c "
data = open('$LIGHTMASS_LIB', 'rb').read()
print(data[$SETNE_OFFSET])
" 2>/dev/null)

if [ "$CURRENT_BYTE" = "198" ]; then  # 198 = 0xC6 = movb opcode
    echo -e "${GREEN}  Binary is already patched. No changes needed.${NC}"
    echo -e "${GREEN}  Lighting builds should work.${NC}"
    echo ""
    exit 0
fi

# ---------------------------------------------------------------------------
# Step 5: Apply patches
# ---------------------------------------------------------------------------

echo -e "${YELLOW}  Applying patches...${NC}"
echo ""

python3 -c "
import struct, sys

data = bytearray(open('$LIGHTMASS_LIB', 'rb').read())
offset = $SETNE_OFFSET
jne_size = $JNE_SIZE

# --- Verify original bytes ---
# setne encoding: 0F 95 ModRM disp8 (4 bytes)
#   byte 0: 0F (prefix)
#   byte 1: 95 (setne opcode)
#   byte 2: ModRM (mod|r/m|reg)
#   byte 3: displacement
orig = bytes(data[offset:offset+4])
if orig[0] != 0x0F or orig[1] != 0x95:
    print(f'  ERROR: Expected setne (0F 95) at offset 0x{offset:06X}, found {orig[0]:02X} {orig[1]:02X}')
    sys.exit(1)

# Extract ModRM and displacement from the original setne
setne_modrm = orig[2]
disp_byte = orig[3]
mod_field = (setne_modrm >> 6) & 3
disp_bytes_count = 1 if mod_field == 1 else (4 if mod_field == 2 else 0)

# Verify displacement matches expected size
if disp_bytes_count != 1:
    # For safety, only handle disp8 (mod=01) which is the common case
    print(f'  WARNING: Unexpected ModRM mod field {mod_field} (disp{disp_bytes_count*8})')
    print(f'  ModRM byte: 0x{setne_modrm:02X}')

# --- Patch A: setne → movb \$0x0 ---
# Original: 0F 95 ModRM disp8
# Target:   C6 ModRM disp8 0x00
#   byte 0: C6 (movb opcode, replaces 0F)
#   byte 1: ModRM (same as original byte 2, shifted left)
#   byte 2: displacement (same as original byte 3, shifted left)
#   byte 3: 0x00 (immediate \$0, replaces displacement)
data[offset]   = 0xC6          # movb opcode
data[offset+1] = setne_modrm   # ModRM (preserved from original byte 2)
data[offset+2] = disp_byte     # displacement (preserved from original byte 3)
data[offset+3] = 0x00          # immediate \$0

patched_a = bytes(data[offset:offset+4])
print(f'  Patch A: setne → movb \$0x0  (TagOnlyIfNone = false)')
print(f'    Before: {\" \".join(f\"{b:02X}\" for b in orig)}')
print(f'    After:  {\" \".join(f\"{b:02X}\" for b in patched_a)}')
print(f'    Verify: C6 {setne_modrm:02X} {disp_byte:02X} 00')

# --- Patch B: jne → NOP ---
# jne is immediately after the 4-byte setne/movb instruction
jne_offset = offset + 4

# Verify jne bytes
orig_jne = bytes(data[jne_offset:jne_offset+jne_size])
if jne_size == 6:
    if orig_jne[0] != 0x0F or orig_jne[1] != 0x85:
        print(f'  WARNING: Expected jne-rel32 (0F 85) at 0x{jne_offset:06X}, found {orig_jne[0]:02X} {orig_jne[1]:02X}')
elif jne_size == 2:
    if orig_jne[0] != 0x75:
        print(f'  WARNING: Expected jne-rel8 (75) at 0x{jne_offset:06X}, found {orig_jne[0]:02X}')

for n in range(jne_size):
    data[jne_offset + n] = 0x90

print(f'')
print(f'  Patch B: jne → NOP x{jne_size}  (skip checkf assertion)')
print(f'    Before: {\" \".join(f\"{b:02X}\" for b in orig_jne)}')
print(f'    After:  {\" \".join([\"90\"] * jne_size)}')

# --- Verify full patched region ---
final = bytes(data[offset:offset+4+jne_size])
print(f'')
print(f'  Full patched region (0x{offset:06X}):')
print(f'    {\" \".join(f\"{b:02X}\" for b in final)}')

# Write back
open('$LIGHTMASS_LIB', 'wb').write(data)

print(f'')
print(f'  DONE! Binary patched successfully.')
"

echo ""
echo -e "${GREEN}============================================================${NC}"
echo -e "${GREEN}  SUCCESS! UnrealLightmass is now patched.${NC}"
echo -e "${GREEN}  Build lighting normally in the editor.${NC}"
echo -e "${GREEN}============================================================${NC}"
echo ""
echo -e "${YELLOW}  If you need to restore the original:${NC}"
echo -e "${CYAN}    cp \"$BACKUP\" \"$LIGHTMASS_LIB\"${NC}"
echo ""
