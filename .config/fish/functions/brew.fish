function brew --wraps brew --description 'Homebrew, plus Gatekeeper pre-approval of a verified Claude Code binary'
    command brew $argv
    set -l brew_status $status

    set -l subcommand (string match --invert -- '-*' $argv)[1]
    if contains -- "$subcommand" install upgrade reinstall bundle
        __brew_unquarantine_claude
    end

    return $brew_status
end

function __brew_unquarantine_claude --description 'Remove the quarantine flag from Claude Code when Anthropic signed it and Apple notarized it'
    set -l requirement 'anchor apple generic and certificate leaf[subject.OU] = "Q6L2SF6YDW" and notarized'

    # A quarantined binary waits for a Gatekeeper dialog, which can return after a macOS update.
    for binary in /opt/homebrew/Caskroom/claude-code*/*/claude
        /usr/bin/xattr -p com.apple.quarantine $binary >/dev/null 2>&1
        or continue

        if /usr/bin/codesign --verify --strict -R="$requirement" $binary 2>/dev/null
            /usr/bin/xattr -d com.apple.quarantine $binary
            and echo "brew: verified Claude Code and removed its quarantine flag"
        else
            echo "brew: Claude Code failed the signature check, quarantine flag kept: $binary" >&2
        end
    end
end
