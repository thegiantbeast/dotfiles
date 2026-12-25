function k9s --wraps k9s --description 'Pin k9s to tequity-test by default; skip injection for subcommands (info/help/version/…)'
    # $K9S_BIN (set by k9s-use) selects the binary; unset means the one on PATH.
    set -l bin (command -s k9s)
    set -q K9S_BIN; and set bin $K9S_BIN
    # If the first arg is a subcommand (bare word, not a flag), pass through unchanged.
    if set -q argv[1]; and not string match -q -- '-*' $argv[1]
        $bin $argv
        return
    end
    $bin --context gke_tequity-test-390410_europe-west4-a_cluster $argv
end
