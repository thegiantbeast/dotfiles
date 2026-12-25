function k9s-use --description 'Switch the k9s function between the brew build and the local dev build'
    switch "$argv[1]"
        case dev
            set -U K9S_BIN ~/.local/bin/k9s-dev
        case brew
            set -e -U K9S_BIN
        case ''
        case '*'
            echo "usage: k9s-use [dev|brew]" >&2
            return 1
    end
    if set -q K9S_BIN
        echo "k9s -> dev ($K9S_BIN)"
    else
        echo "k9s -> brew ("(command -s k9s)")"
    end
end
