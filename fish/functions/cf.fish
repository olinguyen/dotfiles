function cf --description 'Copy file (or stdin) to local clipboard via OSC 52'
    set -l data
    if test (count $argv) -eq 0
        if isatty stdin
            echo "Usage: cf <file>  |  cmd | cf" >&2
            return 1
        end
        # Not a command substitution: in fish, those read the shell's stdin, not the pipe.
        base64 | tr -d '\n' | read -z data
    else if not test -f $argv[1] -a -r $argv[1]
        echo "cf: not a readable file: $argv[1]" >&2
        return 1
    else
        set data (base64 < $argv[1] | string join '')
    end

    set -l len (string length -- "$data")
    if test $len -gt 100000
        echo "cf: payload too large ($len bytes base64), may be truncated" >&2
    end

    if not printf '\e]52;c;%s\a' "$data" > /dev/tty 2>/dev/null
        echo "cf: no terminal to write to" >&2
        return 1
    end
    echo "cf: copied "(test (count $argv) -gt 0; and echo $argv[1]; or echo stdin) >&2
end
