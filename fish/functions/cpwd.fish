function cpwd --description 'Copy current directory path to local clipboard'
    printf '%s' $PWD | cf 2>/dev/null
    or begin
        echo "cpwd: copy failed" >&2
        return 1
    end
    echo "cpwd: copied $PWD" >&2
end
