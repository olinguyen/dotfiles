# Early PATH setup - runs before other conf.d scripts
if status is-interactive
    # Homebrew (Apple Silicon macOS vs Linuxbrew)
    if test -d /opt/homebrew
        set -gx HOMEBREW_PREFIX /opt/homebrew
        set -gx HOMEBREW_CELLAR /opt/homebrew/Cellar
        set -gx HOMEBREW_REPOSITORY /opt/homebrew
        fish_add_path -gP /opt/homebrew/bin /opt/homebrew/sbin
    else if test -d /home/linuxbrew/.linuxbrew
        set -gx HOMEBREW_PREFIX /home/linuxbrew/.linuxbrew
        set -gx HOMEBREW_CELLAR /home/linuxbrew/.linuxbrew/Cellar
        set -gx HOMEBREW_REPOSITORY /home/linuxbrew/.linuxbrew/Homebrew
        fish_add_path -gP /home/linuxbrew/.linuxbrew/bin /home/linuxbrew/.linuxbrew/sbin
    end
end
