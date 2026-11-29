#!/usr/bin/env bash
set -euo pipefail

# Use the distribution package, not npm's global lifecycle scripts.
case "${1:-}" in
    '') [[ $# == 0 ]] || exit 2 ;;
    --migrate-npm) [[ $# == 1 ]] || exit 2 ;;
    *) echo "Usage: $0 [--migrate-npm]" >&2; exit 2 ;;
esac

if ! pacman -Q pnpm >/dev/null 2>&1; then
    status=0
    pending=$(pacman -Qu 2>&1) || status=$?
    # Pacman may return 1 when the query has no matches.
    if (( status > 1 )) || { (( status != 0 )) && [[ -n "$pending" ]]; }; then
        echo 'Cannot check pending system updates.' >&2
        exit 1
    fi
    if [[ -n "$pending" ]]; then
        echo 'Complete the full system upgrade before installing pnpm (avoid a partial upgrade).' >&2
        exit 1
    fi
    pacman -Si pnpm >/dev/null
    module=/usr/lib/node_modules/pnpm
    links=()
    for name in pnpm pnpx pn pnx; do
        path="/usr/bin/$name"
        if [[ -e "$path" || -L "$path" ]]; then links+=("$path"); fi
    done
    if [[ -e "$module" || -L "$module" || ${#links[@]} -ne 0 ]]; then
        if [[ "${1:-}" != --migrate-npm ]]; then
            echo 'Existing pnpm installation; review it, then use --migrate-npm for the legacy system-wide npm copy.' >&2
            exit 1
        fi
        # Refuse unexpected files rather than shadowing or removing another installation.
        if [[ -e "$module" || -L "$module" ]]; then
            [[ -d "$module" && ! -L "$module" && "$(jq -r .name "$module/package.json")" == pnpm ]] || { echo 'Unexpected pnpm module; migration refused.' >&2; exit 1; }
        fi
        for path in "${links[@]}"; do
            # Compare the link text so a leftover dangling alias can be resumed.
            [[ -L "$path" && "$(readlink -- "$path")" == "../lib/node_modules/pnpm/${path##*/}" ]] || { echo "Unexpected $path; migration refused." >&2; exit 1; }
        done
        owned=$(pacman -Qlq)
        if grep -Eq '^/usr/(bin/(pnpm|pnpx|pn|pnx)$|lib/node_modules/pnpm(/|$))' <<< "$owned"; then
            echo 'Pacman owns files in the legacy installation; migration refused.' >&2
            exit 1
        fi
        sudo -v
        backup=$(sudo mktemp -d /var/tmp/pnpm-npm.XXXXXXXX)
        echo "Legacy pnpm backup: $backup"
        sudo mkdir -- "$backup/bin" "$backup/modules"
        if (( ${#links[@]} )); then sudo mv -- "${links[@]}" "$backup/bin/"; fi
        if [[ -d "$module" ]]; then sudo mv -- "$module" "$backup/modules/"; fi
    fi
    # Assumes a coherent, fully updated Arch/CachyOS installation. Do not sync
    # databases in this targeted installer or bypass signature verification.
    sudo pacman -S --needed pnpm
fi
pacman -Qo /usr/bin/pnpm
/usr/bin/pnpm --version
