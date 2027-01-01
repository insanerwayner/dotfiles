# vi: ft=zsh
# Switch H4MIDI-WC presets using Program Change on MIDI channel 16.
# Uses the USB cable when it is connected, otherwise WIDI (Bluetooth).
h4midi() (
    emulate -L zsh
    local preset=${1:-toggle} label program port usbid via=USB lock_fd
    local state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/h4midi
    local state_file=$state_dir/last-sent-preset

    if (( $# > 1 )) || [[ $preset != (board|edit|toggle) ]]; then
        print -u2 'Usage: h4midi [board|edit|toggle]'
        return 2
    fi

    umask 077
    mkdir -p -- "$state_dir" || return
    exec {lock_fd}> "$state_dir/lock" || return
    flock "$lock_fd" || return

    if [[ $preset == toggle ]]; then
        if [[ -r $state_file ]]; then
            preset=$(< "$state_file")
        fi
        case $preset in
            board) preset=edit ;;
            edit) preset=board ;;
            *) print -u2 'Start with h4midi board or h4midi edit.'; return 2 ;;
        esac
    fi

    case $preset in
        board) program=00; label=Pedalboard ;;
        edit) program=01; label='edit' ;;
    esac

    # Port 1 of the H4 on USB, found by its USB ID, because its name can be changed.
    for usbid in /proc/asound/card<->/usbid(N); do
        [[ $(< $usbid) == 7104:2100 ]] && port+=${port:+$'\n'}hw:${${usbid:h:t}#card},0,0
    done
    if [[ -z $port ]]; then
        # The virtual port that wayneboard-midi-bridge has linked to the H4's Bluetooth input.
        via=WIDI
        port=$(command pw-link -l | awk '
            /^[^ ]/ { head = $0 }
            /^ +\|-> bluez_midi\..*:in$/ && head ~ /VirMIDI [0-9]+-[0-9]+ \(capture\)$/ {
                sub(/ \(capture\)$/, "", head); sub(/.*VirMIDI /, "", head); sub(/-/, ",", head)
                print "hw:" head
            }')
    fi
    if [[ -z $port || $port == *$'\n'* ]]; then
        print -u2 'Expected one H4MIDI-WC on USB, or one WIDI link in pw-link -l.'
        return 1
    fi

    command amidi -p "$port" -S "CF $program" || return
    if ! print -r -- "$preset" > "$state_file.next" || ! mv -f -- "$state_file.next" "$state_file"; then
        print -u2 "Sent $label, but could not save the toggle state."
        return 1
    fi
    print -r -- "Sent H4MIDI-WC preset selection for $label over $via ($port)."
)
