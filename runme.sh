#!/usr/bin/env bash

sudo add-apt-repository universe
sudo apt update
sudo apt install python3-gi gir1.2-gtk-3.0 gir1.2-gtklayershell-0.1

chmod +x toggle-overlay start-yellow-overlay

mkdir -p "$HOME/.local/bin"

mv start-yellow-overlay yellow_overlay_daemon.py toggle-overlay yellow_overlay.py "$HOME/.local/bin"

AUTOSTART_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
mkdir -p "$AUTOSTART_DIR"
cat <<EOF > "$AUTOSTART_DIR/yellow-overlay-daemon.desktop"
[Desktop Entry]
Type=Application
Name=Yellow Overlay Daemon
Exec=$HOME/.local/bin/start-yellow-overlay
X-GNOME-Autostart-enabled=true
EOF

DIR="${XDG_CONFIG_HOME:-$HOME/.config}/cosmic/com.system76.CosmicSettings.Shortcuts/v1"
FILE="${DIR}/custom"
mkdir -p "$DIR"

MODS=("Super")
KEY="n"

build_entry() {
    local mods_ron="" m
    for m in "${MODS[@]}"; do
        mods_ron+=$'\n'"            ${m},"
    done
    cat <<EOF
    (
        modifiers: [${mods_ron}
        ],
        key: "${KEY}",
        description: Some("Night Light"),
    ): Spawn("$HOME/.local/bin/toggle-overlay"),
EOF
}

combo_label() {
    local IFS="+"
    echo "${MODS[*]}+${KEY^^}"
}

has_binding() {
    local mods_pat="" m
    for m in "${MODS[@]}"; do
        mods_pat+="${m},"
    done
    awk -v mpat="$mods_pat" -v key="$KEY" '
        {
            s = $0
            sub(/\/\/.*/, "", s)
            buf = buf " " s
        }
        END {
            gsub(/[[:space:]]+/, "", buf)
            mre = "modifiers:\\[" mpat "?\\]"
            kre = "key:\"" key "\""
            if (buf ~ mre "[^)]*" kre || buf ~ kre "[^)]*" mre) {
                exit 0
            }
            exit 1
        }
    ' "$FILE"
}

remove_binding() {
    local mods_pat="" m tmp
    for m in "${MODS[@]}"; do
        mods_pat+="${m},"
    done
    tmp=$(mktemp)
    awk -v mpat="$mods_pat" -v key="$KEY" '
        BEGIN {
            mre = "modifiers:\\[" mpat "?\\]"
            kre = "key:\"" key "\""
        }
        function flush_block(norm) {
            norm = block
            gsub(/\/\/[^\n]*/, "", norm)
            gsub(/[[:space:]]+/, "", norm)
            if (!(norm ~ mre "[^)]*" kre || norm ~ kre "[^)]*" mre)) {
                printf "%s", block
            }
            block = ""
            in_block = 0
        }
        {
            if (!in_block && $0 ~ /^[[:space:]]*\(/) {
                in_block = 1
                block = $0 "\n"
            } else if (in_block) {
                block = block $0 "\n"
                if ($0 ~ /\)[[:space:]]*:.*,[[:space:]]*$/) {
                    flush_block()
                }
            } else {
                print
            }
        }
        END {
            if (in_block) printf "%s", block
        }
    ' "$FILE" > "$tmp" && mv "$tmp" "$FILE"
}

insert_entry() {
    local entry tmp
    entry=$(build_entry)
    if [ ! -s "$FILE" ] || [ "$(tr -d '[:space:]' < "$FILE")" = "{}" ]; then
        printf '{\n%s\n}\n' "$entry" > "$FILE"
    else
        tmp=$(mktemp)
        awk -v entry="$entry" '
            { lines[NR] = $0 }
            /}/ { last = NR }
            END {
                for (i = 1; i <= NR; i++) {
                    if (i == last) {
                        sub(/}.*/, "", lines[i])
                        if (lines[i] ~ /[^[:space:]]/) print lines[i]
                        print entry
                        print "}"
                    } else {
                        print lines[i]
                    }
                }
            }
        ' "$FILE" > "$tmp" && mv "$tmp" "$FILE"
    fi
}

parse_shortcut() {
    local raw="$1" part lower raw_key
    local -a parts new_mods=()
    IFS='+' read -r -a parts <<< "${raw//[[:space:]]/}"
    if [ "${#parts[@]}" -lt 2 ]; then
        return 1
    fi
    local last_idx=$(( ${#parts[@]} - 1 ))
    raw_key="${parts[$last_idx]}"
    if [ "${#raw_key}" -eq 1 ]; then
        KEY="${raw_key,,}"
    else
        KEY="$raw_key"
    fi
    for ((i = 0; i < last_idx; i++)); do
        lower="${parts[$i],,}"
        case "$lower" in
            super|meta|win) new_mods+=("Super") ;;
            ctrl|control)   new_mods+=("Ctrl") ;;
            alt)            new_mods+=("Alt") ;;
            shift)          new_mods+=("Shift") ;;
            *)              return 1 ;;
        esac
    done
    MODS=("${new_mods[@]}")
}


while [ -s "$FILE" ] && has_binding; do
    read -r -p "Hey, $(combo_label) command is already taken by something. Do you want to replace it? [Y/n] " reply
    case "${reply:-Y}" in
        [Yy]*)
            remove_binding
            break
            ;;
        [Nn]*)
            while true; do
                read -r -p "Enter a new shortcut (e.g. Super+Shift+N): " custom_combo
                if parse_shortcut "$custom_combo"; then
                    break
                fi
                echo "Please use modifiers (Super, Ctrl, Alt, Shift) joined with +, like Super+Shift+N."
            done
            ;;
        *)
            echo "Please answer Y or n."
            ;;
    esac
done

insert_entry
