#!/usr/bin/env bash
set -euo pipefail

readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly NC='\033[0m'

readonly NPM_REGISTRY_URL="https://registry.npmjs.org"
readonly PACKAGE_NAME="@gitlawb/openclaude"
readonly PACKAGE_SLUG="openclaude"

readonly MAX_RETRIES=3
readonly RETRY_BASE_DELAY=2

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

retry() {
    local max_attempts="$1"
    local base_delay="$2"
    shift 2

    for ((attempt = 1; attempt <= max_attempts; attempt++)); do
        local result
        result=$("$@") && [ -n "$result" ] && { echo "$result"; return 0; }

        if ((attempt < max_attempts)); then
            local delay=$((base_delay ** attempt))
            log_warn "Attempt $attempt/$max_attempts failed, retrying in ${delay}s..."
            sleep "$delay"
        fi
    done

    return 1
}

get_current_version() {
    sed -n 's/.*version = "\([^"]*\)".*/\1/p' package.nix | head -1 || echo "unknown"
}

fetch_npm_version() {
    if command -v curl >/dev/null 2>&1; then
        curl -sf --max-time 10 "$NPM_REGISTRY_URL/$PACKAGE_NAME/latest" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p'
    else
        npm view "$PACKAGE_NAME" version 2>/dev/null
    fi
}

get_latest_version_from_npm() {
    retry "$MAX_RETRIES" "$RETRY_BASE_DELAY" fetch_npm_version
}

fetch_tarball_hash() {
    local version="$1"
    local tarball_url="${NPM_REGISTRY_URL}/${PACKAGE_NAME}/-/${PACKAGE_SLUG}-${version}.tgz"
    # Returns SRI sha256 (sha256-<base64>) required by fetchurl's `hash` field.
    nix store prefetch-file --hash-type sha256 --json "$tarball_url" 2>/dev/null \
        | sed -n 's/.*"hash":"\([^"]*\)".*/\1/p'
}

regenerate_package_lock() {
    local version="$1"
    local tarball_url="${NPM_REGISTRY_URL}/${PACKAGE_NAME}/-/${PACKAGE_SLUG}-${version}.tgz"

    log_info "Regenerating package-lock.json for v${version}..."
    local tmpdir
    tmpdir=$(mktemp -d)
    # shellcheck disable=SC2064
    trap "rm -rf $tmpdir" RETURN

    curl -sf "$tarball_url" | tar -xzf - -C "$tmpdir" --strip-components=1
    (cd "$tmpdir" && npm install --package-lock-only --ignore-scripts --silent 2>/dev/null)
    cp "$tmpdir/package-lock.json" ./package-lock.json
    log_info "  package-lock.json updated"
}

fetch_npm_deps_hash() {
    prefetch-npm-deps ./package-lock.json 2>/dev/null
}

update_package_version() {
    local version="$1"
    sed -i.bak "s/version = \".*\"/version = \"$version\"/" package.nix
}

update_tarball_hash() {
    local hash="$1"
    sed -i.bak2 "s|hash = \"sha256-[^\"]*\"|hash = \"$hash\"|" package.nix
}

update_npm_deps_hash() {
    local hash="$1"
    sed -i.bak3 "s|npmDepsHash = \"sha256-[^\"]*\"|npmDepsHash = \"$hash\"|" package.nix
}

cleanup_backup_files() {
    rm -f package.nix.bak package.nix.bak2 package.nix.bak3
}

update_to_version() {
    local new_version="$1"

    log_info "Updating to version $new_version..."

    update_package_version "$new_version"

    log_info "Fetching tarball hash..."
    local tarball_hash
    tarball_hash=$(retry "$MAX_RETRIES" "$RETRY_BASE_DELAY" fetch_tarball_hash "$new_version")
    if [ -z "$tarball_hash" ]; then
        log_error "Failed to fetch tarball hash"
        mv package.nix.bak package.nix 2>/dev/null || true
        exit 1
    fi
    log_info "  hash: $tarball_hash"
    update_tarball_hash "$tarball_hash"

    regenerate_package_lock "$new_version"

    log_info "Computing npmDepsHash..."
    local deps_hash
    deps_hash=$(retry "$MAX_RETRIES" "$RETRY_BASE_DELAY" fetch_npm_deps_hash)
    if [ -z "$deps_hash" ]; then
        log_error "Failed to compute npmDepsHash"
        exit 1
    fi
    log_info "  npmDepsHash: $deps_hash"
    update_npm_deps_hash "$deps_hash"

    cleanup_backup_files

    log_info "Verifying build..."
    if ! nix build .#openclaude > /dev/null 2>&1; then
        log_error "Build verification failed"
        return 1
    fi

    log_info "Build successful!"
    return 0
}

ensure_in_repository_root() {
    if [ ! -f "flake.nix" ] || [ ! -f "package.nix" ]; then
        log_error "flake.nix or package.nix not found. Please run this script from the repository root."
        exit 1
    fi
}

ensure_required_tools_installed() {
    command -v nix >/dev/null 2>&1 || { log_error "nix is required but not installed."; exit 1; }
    command -v prefetch-npm-deps >/dev/null 2>&1 || { log_error "prefetch-npm-deps is required. Run: nix-env -iA nixpkgs.prefetch-npm-deps"; exit 1; }
    command -v npm >/dev/null 2>&1 || { log_error "npm is required for regenerating package-lock.json. Run: nix-env -iA nixpkgs.nodejs"; exit 1; }
}

print_usage() {
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --version VERSION  Update to specific version"
    echo "  --check           Only check for updates, don't apply"
    echo "  --help            Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0                    # Update to latest version"
    echo "  $0 --check            # Check if update is available"
    echo "  $0 --version 0.7.0    # Update to specific version"
}

parse_arguments() {
    local target_version=""
    local check_only=false

    while [[ $# -gt 0 ]]; do
        case $1 in
            --version)
                target_version="$2"
                shift 2
                ;;
            --check)
                check_only=true
                shift
                ;;
            --help)
                print_usage
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                print_usage
                exit 1
                ;;
        esac
    done

    echo "$target_version|$check_only"
}

update_flake_lock() {
    if command -v nix >/dev/null 2>&1; then
        log_info "Updating flake.lock..."
        nix flake update
    fi
}

show_changes() {
    echo ""
    log_info "Changes made:"
    git diff --stat package.nix package-lock.json flake.lock 2>/dev/null || true
}

main() {
    ensure_in_repository_root
    ensure_required_tools_installed

    local args
    args=$(parse_arguments "$@")
    local target_version
    target_version=$(echo "$args" | cut -d'|' -f1)
    local check_only
    check_only=$(echo "$args" | cut -d'|' -f2)

    local current_version
    current_version=$(get_current_version)
    local latest_version

    if [ -n "$target_version" ]; then
        latest_version="$target_version"
    else
        latest_version=$(get_latest_version_from_npm) || true
        if [ -z "$latest_version" ]; then
            log_error "Failed to fetch latest version from npm after $MAX_RETRIES attempts"
            exit 1
        fi
    fi

    log_info "Current version: $current_version"
    log_info "Latest version: $latest_version"

    if [ "$current_version" = "$latest_version" ]; then
        log_info "Already up to date!"
        exit 0
    fi

    if [ "$check_only" = true ]; then
        log_info "Update available: $current_version → $latest_version"
        exit 1  # Non-zero signals that an update is available
    fi

    update_to_version "$latest_version"

    log_info "Successfully updated openclaude from $current_version to $latest_version"

    update_flake_lock
    show_changes
}

main "$@"
