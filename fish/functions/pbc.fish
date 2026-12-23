function pbc --description 'Copy file contents to clipboard'
    if not test -f $argv[1]
        echo "File not found: $argv[1]"
        return 1
    end
    if command -q pbcopy
        pbcopy < $argv[1]
    else if command -q wl-copy
        wl-copy < $argv[1]
    else if command -q xclip
        xclip -selection clipboard < $argv[1]
    else
        echo "No clipboard tool found (pbcopy, wl-copy, xclip)" >&2
        return 1
    end
    echo "Copied $argv[1] to clipboard"
end
