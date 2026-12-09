function glowc --description 'glow with a centered text column'
    set -l w 90
    # Use glow's own pager so its stdout stays a terminal: full colors and the
    # config style. glow splits $PAGER on spaces, so the padding lives in a script.
    set -l pad (math "max(0, floor(($COLUMNS - $w) / 2))")
    GLOWC_PAD=$pad PAGER=$HOME/.config/glow/center-pager.sh glow -p -w $w $argv
end
